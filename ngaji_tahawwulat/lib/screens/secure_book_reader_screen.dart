import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/reader_paper_theme.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/offline_license_service.dart';
import '../services/otbook_crypto.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../services/screen_security_service.dart';
import '../widgets/app_loader.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/quote_card_dialog.dart';
import '../widgets/reader_overlays.dart';

enum _InspectorTab { toc, search, annotations, settings }

class SecureBookReaderScreen extends StatefulWidget {
  const SecureBookReaderScreen({
    super.key,
    required this.book,
    this.isSampleOnly = false,
    this.sampleFile,
    this.initialPdfPage,
    this.vaultService,
    this.licenseService,
  });

  final MaktabahBook book;
  final bool isSampleOnly;
  final File? sampleFile;
  final int? initialPdfPage;
  final OtbookVaultService? vaultService;
  final OfflineLicenseService? licenseService;

  @override
  State<SecureBookReaderScreen> createState() => _SecureBookReaderScreenState();
}

class _SecureBookReaderScreenState extends State<SecureBookReaderScreen> {
  late final OtbookVaultService _vault =
      widget.vaultService ?? OtbookVaultService();
  late final OfflineLicenseService _licenseService =
      widget.licenseService ?? OfflineLicenseService();
  final ReadingProgressService _progressService = ReadingProgressService();
  final OtbookSearchService _searchService = OtbookSearchService();

  PdfDocument? _pdfDoc;
  Uint8List? _cekBytes;
  List<TocEntry> _toc = const [];
  ReflowDocument? _reflowDoc;
  List<({int pdfPage, int printedPage, List<ReflowBlock> blocks})> _reflowPages =
      const [];
  final Map<String, Uint8List> _decodedImageCache = {};
  String _watermarkLabel = '';

  ReaderPreferences _prefs = const ReaderPreferences();
  ReaderEngineMode _engineMode = ReaderEngineMode.printedPdf;

  bool _loading = true;
  String? _errorMessage;
  bool _chromeVisible = true;
  int _currentPdfPage = 1;
  int? _scrubPage;
  int? _jumpBackPdfPage;
  bool _isBookmarked = false;

  // In-reader annotations state
  List<BookPageBookmark> _bookBookmarks = const [];
  List<BookPageNote> _bookNotes = const [];
  List<ReflowHighlight> _bookHighlights = const [];

  // Desktop floating footnote popover
  ({String id, String text, ReaderPaperStyle paperStyle})? _activeFootnote;

  // Desktop docked side inspector
  bool _inspectorOpen = false;
  _InspectorTab _inspectorTab = _InspectorTab.toc;

  // Zoom & fit state
  double _zoomScale = 1.0;
  bool _fitWidth = false;

  // Inline Audio Dars player state
  BookAudioTrack? _activeAudioTrack;

  PageController? _singlePageController;
  PageController? _spreadPageController;
  PageController? _reflowPageController;
  final ScrollController _verticalController = ScrollController();
  final ScrollController _reflowScrollController = ScrollController();
  final TransformationController _zoomController = TransformationController();
  final FocusNode _keyboardFocus = FocusNode();

  static final RegExp _footnoteRefRe = RegExp(r'\[\^([^\]]+)\]');
  static final RegExp _harakatStripRe =
      RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]');

  @override
  void initState() {
    super.initState();
    _zoomController.addListener(_onZoomChanged);
    _initReader();
  }

  void _onZoomChanged() {
    final s = _zoomController.value.getMaxScaleOnAxis();
    if ((s - _zoomScale).abs() > 0.02 && mounted) {
      setState(() => _zoomScale = s);
    }
  }

  Future<void> _openExternalAudioUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _reloadAnnotations() async {
    final bm = await _progressService.loadBookmarks(bookId: widget.book.bookId);
    final notes = await _progressService.loadNotes(bookId: widget.book.bookId);
    final highlights =
        await _progressService.loadHighlights(bookId: widget.book.bookId);
    if (!mounted) return;
    setState(() {
      _bookBookmarks = bm;
      _bookNotes = notes;
      _bookHighlights = highlights;
      _isBookmarked = bm.any((b) => b.pdfPage == _currentPdfPage);
    });
  }

  void _exportBookMarkdown() {
    final md = _progressService.exportBookNotesMarkdown(
      bookTitle: widget.book.titleId.isNotEmpty
          ? widget.book.titleId
          : widget.book.titleAr,
      bookmarks: _bookBookmarks,
      notes: _bookNotes,
      highlights: _bookHighlights,
    );
    Clipboard.setData(ClipboardData(text: md));
    AppSnackBar.show(
      context,
      message: 'Catatan, markah, dan sorotan kitab disalin dalam format Markdown.',
    );
  }

  Future<void> _initReader() async {
    final integrityOk =
        await ScreenSecurityService.instance.checkRuntimeIntegrity();
    if (!integrityOk) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'Lingkungan runtime tidak aman terdeteksi (debugger aktif).';
          _loading = false;
        });
      }
      return;
    }
    await ScreenSecurityService.instance.enableProtection();
    final loadedPrefs = await _progressService.loadPreferences();
    if (loadedPrefs.keepScreenOn) {
      unawaited(WakelockPlus.enable().catchError((_) {}));
    }

    int startPage = widget.initialPdfPage ?? 1;
    if (widget.initialPdfPage == null && !widget.isSampleOnly) {
      final allProg = await _progressService.loadAllProgress();
      final saved = allProg[widget.book.bookId];
      if (saved != null && saved.pdfPage >= 1) {
        startPage = saved.pdfPage;
      }
    }

    try {
      if (widget.isSampleOnly) {
        final sample = widget.sampleFile ??
            await _vault.getSamplePdfFile(
              widget.book.bookId,
              widget.book.bookVersion,
            );
        if (!await sample.exists()) {
          throw StateError(
            'Berkas sampel gratis belum tersedia di perangkat.',
          );
        }
        final doc = await PdfDocument.openFile(sample.path);
        final rawToc = await doc.loadOutline();
        final toc = <TocEntry>[];
        void flattenOutline(List<PdfOutlineNode> nodes, int level) {
          for (final n in nodes) {
            final pNum = n.dest?.pageNumber ?? 1;
            toc.add(TocEntry(
              id: toc.length + 1,
              level: level,
              title: n.title,
              pdfPage: pNum,
              printedPage: widget.book.toPrintedPage(pNum),
            ));
            if (n.children.isNotEmpty) {
              flattenOutline(n.children, level + 1);
            }
          }
        }

        flattenOutline(rawToc, 1);
        _pdfDoc = doc;
        _toc = toc;
        _watermarkLabel = 'Sampel Gratis · Ngaji Tahawwulat';
      } else {
        final check = await _licenseService.verifyAndUnwrapLicense(
          bookId: widget.book.bookId,
        );
        if (!check.isValid) {
          throw StateError(switch (check.status) {
            LicenseValidationStatus.missing =>
              'Lisensi offline belum diaktifkan untuk kitab ini.',
            LicenseValidationStatus.expired =>
              'Masa verifikasi offline habis. Hubungkan ke internet sebentar untuk memperbarui.',
            LicenseValidationStatus.clockRollback =>
              'Jam perangkat terdeteksi mundur. Periksa pengaturan waktu perangkat Anda.',
            LicenseValidationStatus.deviceMismatch =>
              'Lisensi terikat ke perangkat lain.',
            _ => 'Lisensi kitab tidak valid atau rusak.',
          });
        }
        final cek = check.cekBytes!;
        _cekBytes = cek;
        _watermarkLabel = check.license?.watermarkLabel ?? 'Ngaji Tahawwulat';

        final otbFile = await _vault.getOtbookFile(
          widget.book.bookId,
          widget.book.bookVersion,
        );
        if (!await otbFile.exists()) {
          throw StateError(
            'Berkas kitab terenkripsi belum diunduh ke ruang simpan lokal.',
          );
        }

        final doc = await _vault.openEncryptedPdfDocument(
          otbookFile: otbFile,
          cekBytes: cek,
        );
        final toc = await _vault.readToc(otbookFile: otbFile, cekBytes: cek);
        unawaited(_searchService
            .loadBookIndex(vault: _vault, book: widget.book, cekBytes: cek)
            .catchError((_) {}));
        if (widget.book.hasReflow) {
          unawaited(_vault
              .readReflowDocument(otbookFile: otbFile, cekBytes: cek)
              .then((r) {
            if (mounted && r != null) {
              final grouped = <int, List<ReflowBlock>>{};
              for (final blk in r.blocks) {
                grouped.putIfAbsent(blk.pdfPage, () => []).add(blk);
              }
              final pages = grouped.entries
                  .map((e) => (
                        pdfPage: e.key,
                        printedPage: widget.book.toPrintedPage(e.key),
                        blocks: e.value,
                      ))
                  .toList()
                ..sort((a, b) => a.pdfPage.compareTo(b.pdfPage));
              setState(() {
                _reflowDoc = r;
                _reflowPages = pages;
              });
            }
          }).catchError((_) {}));
        }
        unawaited(MaktabahApiService.instance
            .silentRefreshLicenseIfNeeded(widget.book.bookId));
        _pdfDoc = doc;
        _toc = toc;
      }

      final total = _pdfDoc!.pages.length;
      final clampedStart = startPage.clamp(1, total);
      _singlePageController = PageController(initialPage: clampedStart - 1);
      _spreadPageController =
          PageController(initialPage: (clampedStart - 1) ~/ 2);

      final bmList =
          await _progressService.loadBookmarks(bookId: widget.book.bookId);
      final noteList =
          await _progressService.loadNotes(bookId: widget.book.bookId);
      final hlList =
          await _progressService.loadHighlights(bookId: widget.book.bookId);
      if (mounted) {
        setState(() {
          _prefs = loadedPrefs;
          _currentPdfPage = clampedStart;
          _bookBookmarks = bmList;
          _bookNotes = noteList;
          _bookHighlights = hlList;
          _isBookmarked = bmList.any((b) => b.pdfPage == clampedStart);
          _loading = false;
        });
        if (loadedPrefs.layoutMode == ReaderLayoutMode.verticalScroll &&
            clampedStart > 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _syncActiveControllerToPage(clampedStart);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _prefs = loadedPrefs;
          _errorMessage = e.toString().replaceFirst('Bad state: ', '');
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _zoomController.removeListener(_onZoomChanged);
    _singlePageController?.dispose();
    _spreadPageController?.dispose();
    _reflowPageController?.dispose();
    _verticalController.dispose();
    _reflowScrollController.dispose();
    _zoomController.dispose();
    _keyboardFocus.dispose();
    _searchService.dispose();
    _decodedImageCache.clear();
    OtbookCrypto.zeroFill(_cekBytes);
    _cekBytes = null;
    unawaited(_pdfDoc?.dispose());
    _pdfDoc = null;
    unawaited(WakelockPlus.disable().catchError((_) {}));
    unawaited(ScreenSecurityService.instance.disableProtection());
    super.dispose();
  }

  String _chapterForPage(int pdfPage) {
    String chap = widget.book.titleAr;
    for (final e in _toc) {
      if (e.pdfPage <= pdfPage) {
        chap = e.title;
      } else {
        break;
      }
    }
    return chap;
  }

  /// Menghitung posisi halaman di dalam bab aktif (mis. `4 / 18 hal bab`).
  ({int current, int total})? _chapterProgressForPage(int pdfPage) {
    if (_toc.isEmpty) return null;
    int startIdx = -1;
    for (int i = 0; i < _toc.length; i++) {
      if (_toc[i].pdfPage <= pdfPage) {
        startIdx = i;
      } else {
        break;
      }
    }
    if (startIdx < 0) return null;
    final startPage = _toc[startIdx].pdfPage;
    final totalBookPages = _pdfDoc?.pages.length ?? widget.book.pageCount;
    int endPage = totalBookPages;
    for (int i = startIdx + 1; i < _toc.length; i++) {
      if (_toc[i].pdfPage > startPage) {
        endPage = _toc[i].pdfPage - 1;
        break;
      }
    }
    final chapterLen = (endPage - startPage + 1).clamp(1, totalBookPages);
    final posInChapter = (pdfPage - startPage + 1).clamp(1, chapterLen);
    return (current: posInChapter, total: chapterLen);
  }

  Future<void> _onPageChanged(int pdfPage) async {
    final total = _pdfDoc?.pages.length ?? 1;
    final clamped = pdfPage.clamp(1, total);
    if (!mounted) return;
    setState(() {
      _currentPdfPage = clamped;
      _isBookmarked = _bookBookmarks.any((b) => b.pdfPage == clamped);
    });
    if (!widget.isSampleOnly) {
      unawaited(_progressService.saveProgress(BookReadingProgress(
        bookId: widget.book.bookId,
        bookTitle: widget.book.titleAr,
        pdfPage: clamped,
        printedPage: widget.book.toPrintedPage(clamped),
        totalPages: total,
        chapterTitle: _chapterForPage(clamped),
        updatedAt: DateTime.now(),
      )));
    }
  }

  int _reflowIndexForPdfPage(int pdfPage) {
    if (_reflowPages.isEmpty) return 0;
    int best = 0;
    for (int i = 0; i < _reflowPages.length; i++) {
      if (_reflowPages[i].pdfPage <= pdfPage) {
        best = i;
      } else {
        break;
      }
    }
    return best;
  }

  /// Menyelaraskan controller halaman aktif persis ke [targetPage] saat ganti
  /// mode layout atau mesin pembaca (perbaikan BUG #6).
  void _syncActiveControllerToPage(int targetPage) {
    final total = _pdfDoc?.pages.length ?? 1;
    final clamped = targetPage.clamp(1, total);
    if (_engineMode == ReaderEngineMode.printedPdf) {
      if (_prefs.layoutMode == ReaderLayoutMode.rtlSinglePage &&
          _singlePageController?.hasClients == true) {
        _singlePageController!.jumpToPage(clamped - 1);
      } else if (_prefs.layoutMode == ReaderLayoutMode.rtlTwoPageSpread &&
          _spreadPageController?.hasClients == true) {
        _spreadPageController!.jumpToPage((clamped - 1) ~/ 2);
      } else if (_prefs.layoutMode == ReaderLayoutMode.verticalScroll &&
          _verticalController.hasClients) {
        final maxExtent = _verticalController.position.maxScrollExtent;
        final ratio = total <= 1 ? 0.0 : (clamped - 1) / (total - 1);
        _verticalController.jumpTo(maxExtent * ratio);
      }
    } else if (_reflowPageController?.hasClients == true) {
      _reflowPageController!.jumpToPage(_reflowIndexForPdfPage(clamped));
      if (_reflowScrollController.hasClients) {
        _reflowScrollController.jumpTo(0);
      }
    }
  }

  void _jumpToPdfPage(int targetPdfPage, {bool recordJumpBack = false}) {
    final total = _pdfDoc?.pages.length ?? 1;
    final clamped = targetPdfPage.clamp(1, total);
    if (recordJumpBack && clamped != _currentPdfPage) {
      _jumpBackPdfPage = _currentPdfPage;
    }
    _zoomController.value = Matrix4.identity();
    _syncActiveControllerToPage(clamped);
    unawaited(_onPageChanged(clamped));
  }

  Future<void> _updatePrefs(ReaderPreferences next) async {
    final layoutChanged = next.layoutMode != _prefs.layoutMode;
    final pageToKeep = _currentPdfPage;
    if (layoutChanged) {
      _zoomController.value = Matrix4.identity();
      _singlePageController?.dispose();
      _singlePageController = PageController(initialPage: pageToKeep - 1);
      _spreadPageController?.dispose();
      _spreadPageController =
          PageController(initialPage: (pageToKeep - 1) ~/ 2);
    }
    setState(() => _prefs = next);
    if (layoutChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncActiveControllerToPage(pageToKeep);
      });
    }
    await _progressService.savePreferences(next);
    if (next.keepScreenOn) {
      unawaited(WakelockPlus.enable().catchError((_) {}));
    } else {
      unawaited(WakelockPlus.disable().catchError((_) {}));
    }
  }

  void _switchEngineMode(ReaderEngineMode mode) {
    if (mode == _engineMode) return;
    final pageToKeep = _currentPdfPage;
    _zoomController.value = Matrix4.identity();
    if (mode == ReaderEngineMode.reflowText && _reflowPages.isNotEmpty) {
      _reflowPageController?.dispose();
      _reflowPageController = PageController(
        initialPage: _reflowIndexForPdfPage(pageToKeep),
      );
    } else if (mode == ReaderEngineMode.printedPdf) {
      _singlePageController?.dispose();
      _singlePageController = PageController(initialPage: pageToKeep - 1);
      _spreadPageController?.dispose();
      _spreadPageController =
          PageController(initialPage: (pageToKeep - 1) ~/ 2);
    }
    setState(() => _engineMode = mode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncActiveControllerToPage(pageToKeep);
    });
  }

  Future<void> _toggleBookmark() async {
    final bm = BookPageBookmark(
      id: '${widget.book.bookId}_p$_currentPdfPage',
      bookId: widget.book.bookId,
      bookTitle: widget.book.titleAr,
      pdfPage: _currentPdfPage,
      printedPage: widget.book.toPrintedPage(_currentPdfPage),
      chapterTitle: _chapterForPage(_currentPdfPage),
      createdAt: DateTime.now(),
    );
    await _progressService.toggleBookmark(bm);
    await _reloadAnnotations();
    if (mounted) {
      AppSnackBar.show(
        context,
        message: _isBookmarked
            ? 'Markah halaman ${toArabicIndicDigits(bm.printedPage)} disimpan.'
            : 'Markah halaman dihapus.',
      );
    }
  }

  Future<void> _openNoteDialog({BookPageNote? existing, String? initialBody}) async {
    final titleCtrl = TextEditingController(
      text: existing?.title ??
          'Hal. ${toArabicIndicDigits(widget.book.toPrintedPage(_currentPdfPage))} · ${_chapterForPage(_currentPdfPage)}',
    );
    final bodyCtrl = TextEditingController(
      text: existing?.body ?? initialBody ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Catat Faedah Halaman' : 'Ubah Catatan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Judul Catatan'),
            ),
            const SizedBox(height: OTSpacing.md),
            TextField(
              controller: bodyCtrl,
              maxLines: 5,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Isi Faedah / Catatan',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (saved == true && bodyCtrl.text.trim().isNotEmpty) {
      await _progressService.saveNote(BookPageNote(
        id: existing?.id ??
            '${widget.book.bookId}_n_${DateTime.now().millisecondsSinceEpoch}',
        bookId: widget.book.bookId,
        bookTitle: widget.book.titleAr,
        pdfPage: existing?.pdfPage ?? _currentPdfPage,
        printedPage: existing?.printedPage ??
            widget.book.toPrintedPage(_currentPdfPage),
        chapterTitle: existing?.chapterTitle ?? _chapterForPage(_currentPdfPage),
        title: titleCtrl.text.trim(),
        body: bodyCtrl.text.trim(),
        updatedAt: DateTime.now(),
      ));
      await _reloadAnnotations();
      if (mounted) {
        AppSnackBar.show(context, message: 'Catatan disimpan.');
      }
    }
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _openJumpPageDialog() async {
    final ctrl = TextEditingController();
    final target = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lompat ke Halaman Cetak'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText:
                'Contoh: 120 atau ١٢٠ (maks. ${widget.book.toPrintedPage(_pdfDoc?.pages.length ?? 1)})',
          ),
          onSubmitted: (v) =>
              Navigator.of(ctx).pop(parseFlexiblePageNumber(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop(parseFlexiblePageNumber(ctrl.text)),
            child: const Text('Buka'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (target != null && target > 0) {
      _jumpToPdfPage(widget.book.toPdfPage(target), recordJumpBack: true);
    }
  }

  bool get _isWideDesktop => MediaQuery.of(context).size.width >= 960;

  void _openInspectorOrSheet(_InspectorTab tab) {
    if (tab == _InspectorTab.search &&
        (widget.isSampleOnly || !_searchService.isReady)) {
      AppSnackBar.show(
        context,
        message: widget.isSampleOnly
            ? 'Pencarian penuh tersedia pada edisi kitab lengkap.'
            : 'Indeks pencarian sedang disiapkan…',
      );
      return;
    }

    if (_isWideDesktop) {
      setState(() {
        if (_inspectorOpen && _inspectorTab == tab) {
          _inspectorOpen = false;
        } else {
          _inspectorTab = tab;
          _inspectorOpen = true;
        }
      });
      return;
    }

    switch (tab) {
      case _InspectorTab.toc:
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
          builder: (ctx) => SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.82,
            child: ReaderTocSheet(
              entries: _toc,
              currentPdfPage: _currentPdfPage,
              onSelectEntry: (entry) =>
                  _jumpToPdfPage(entry.pdfPage, recordJumpBack: true),
            ),
          ),
        );
      case _InspectorTab.search:
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
          builder: (ctx) => SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.85,
            child: ReaderSearchSheet(
              searchService: _searchService,
              onSelectHit: (hit) =>
                  _jumpToPdfPage(hit.pdfPage, recordJumpBack: true),
            ),
          ),
        );
      case _InspectorTab.annotations:
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
          builder: (ctx) => SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.82,
            child: ReaderAnnotationsPanel(
              bookmarks: _bookBookmarks,
              notes: _bookNotes,
              highlights: _bookHighlights,
              onJumpToPage: (p) => _jumpToPdfPage(p, recordJumpBack: true),
              onAddNote: () {
                Navigator.of(ctx).pop();
                unawaited(_openNoteDialog());
              },
              onEditNote: (note) {
                Navigator.of(ctx).pop();
                unawaited(_openNoteDialog(existing: note));
              },
              onDeleteNote: (note) async {
                await _progressService.deleteNote(note.id);
                await _reloadAnnotations();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              onDeleteBookmark: (bm) async {
                await _progressService.deleteBookmarkById(bm.id);
                await _reloadAnnotations();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              onDeleteHighlight: (h) async {
                await _progressService.deleteHighlight(h.id);
                await _reloadAnnotations();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              onExportMarkdown: _exportBookMarkdown,
            ),
          ),
        );
      case _InspectorTab.settings:
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setSheetState) => ReaderSettingsSheet(
              prefs: _prefs,
              engineMode: _engineMode,
              hasReflow: !widget.isSampleOnly && _reflowDoc != null,
              onPrefsChanged: (next) {
                setSheetState(() {});
                unawaited(_updatePrefs(next));
              },
              onEngineChanged: (mode) {
                setSheetState(() {});
                _switchEngineMode(mode);
              },
            ),
          ),
        );
    }
  }

  void _openThumbnailsSheet() {
    final doc = _pdfDoc;
    if (doc == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.85,
        child: ReaderThumbnailGridSheet(
          document: doc,
          book: widget.book,
          currentPdfPage: _currentPdfPage,
          onSelectPage: (p) => _jumpToPdfPage(p, recordJumpBack: true),
        ),
      ),
    );
  }

  void _toggleAudioPlayer() {
    if (widget.book.audioTracks.isEmpty) return;
    if (_activeAudioTrack != null) {
      setState(() => _activeAudioTrack = null);
      return;
    }
    // Pilih rekaman yang paling mendekati halaman aktif
    BookAudioTrack picked = widget.book.audioTracks.first;
    for (final t in widget.book.audioTracks) {
      if (t.chapterPdfPage <= _currentPdfPage) {
        picked = t;
      }
    }
    setState(() => _activeAudioTrack = picked);
  }

  void _toggleDoubleTapZoom() {
    final currentScale = _zoomController.value.getMaxScaleOnAxis();
    if (currentScale > 1.15) {
      _zoomController.value = Matrix4.identity();
    } else {
      _zoomController.value = Matrix4.identity()
        ..scaleByDouble(1.75, 1.75, 1.0, 1.0);
    }
  }

  void _adjustZoom(double delta) {
    final current = _zoomController.value.getMaxScaleOnAxis();
    final next = (current + delta).clamp(1.0, 4.0);
    _zoomController.value = Matrix4.identity()
      ..scaleByDouble(next, next, 1.0, 1.0);
  }

  void _resetZoom() {
    _zoomController.value = Matrix4.identity();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // Jangan bajak tombol ketikan saat fokus sedang di TextField inspector
    final primaryFocus = FocusManager.instance.primaryFocus;
    if (primaryFocus != null &&
        primaryFocus != _keyboardFocus &&
        primaryFocus.context?.widget is EditableText) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final metaOrCtrl = HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    final total = _pdfDoc?.pages.length ?? 1;

    if ((metaOrCtrl && key == LogicalKeyboardKey.keyF) ||
        key == LogicalKeyboardKey.keyF) {
      _openInspectorOrSheet(_InspectorTab.search);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyT) {
      _openInspectorOrSheet(_InspectorTab.toc);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyB) {
      unawaited(_toggleBookmark());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyG) {
      unawaited(_openJumpPageDialog());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyZ) {
      setState(() {
        final enteringZen = _chromeVisible || _inspectorOpen;
        _chromeVisible = !enteringZen;
        if (enteringZen) _inspectorOpen = false;
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN) {
      unawaited(_openNoteDialog());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.add) {
      _adjustZoom(0.25);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus) {
      _adjustZoom(-0.25);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit0) {
      _resetZoom();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _jumpToPdfPage(1, recordJumpBack: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _jumpToPdfPage(total, recordJumpBack: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.pageDown) {
      if (_engineMode == ReaderEngineMode.reflowText &&
          _reflowScrollController.hasClients) {
        final pos = _reflowScrollController.position;
        if (pos.pixels + 32 < pos.maxScrollExtent) {
          _reflowScrollController.animateTo(
            (pos.pixels + 360).clamp(0.0, pos.maxScrollExtent),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          );
          return KeyEventResult.handled;
        }
      }
      _jumpToPdfPage(_currentPdfPage + 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      if (_engineMode == ReaderEngineMode.reflowText &&
          _reflowScrollController.hasClients) {
        final pos = _reflowScrollController.position;
        if (pos.pixels > 32) {
          _reflowScrollController.animateTo(
            (pos.pixels - 360).clamp(0.0, pos.maxScrollExtent),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          );
          return KeyEventResult.handled;
        }
      }
      _jumpToPdfPage(_currentPdfPage - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _jumpToPdfPage(_currentPdfPage + 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _jumpToPdfPage(_currentPdfPage - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_inspectorOpen) {
        setState(() => _inspectorOpen = false);
      } else if (!_chromeVisible) {
        setState(() => _chromeVisible = true);
      } else {
        Navigator.of(context).pop();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final paperStyle = ReaderPaperTheme.of(_prefs.paperPreset);

    if (_loading) {
      return Scaffold(
        backgroundColor: paperStyle.background,
        body: const Center(child: AppLoader()),
      );
    }

    if (_errorMessage != null || _pdfDoc == null) {
      return Scaffold(
        backgroundColor: paperStyle.background,
        appBar: AppBar(
          backgroundColor: paperStyle.background,
          foregroundColor: paperStyle.ink,
          title: Text(widget.book.titleId),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(OTSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: QuietStateView.error(
                title: 'Kitab belum dapat dibuka',
                message: _errorMessage ?? 'Terjadi gangguan memuat dokumen.',
                actionLabel: 'Kembali',
                onAction: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ),
      );
    }

    final totalPages = _pdfDoc!.pages.length;
    final shownPdfPage = _scrubPage ?? _currentPdfPage;
    final printedPage = widget.book.toPrintedPage(shownPdfPage);
    final chapterTitle = _chapterForPage(shownPdfPage);
    final chapterProg = _chapterProgressForPage(shownPdfPage);
    final colorMatrix = ReaderPaperTheme.composePdfMatrix(
      paperStyle,
      _prefs.inkBoldness,
      highContrast: _prefs.highContrastInk,
    );
    final isWide = _isWideDesktop;

    final readerCanvas = Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => setState(() => _chromeVisible = !_chromeVisible),
            onDoubleTap: _engineMode == ReaderEngineMode.printedPdf
                ? _toggleDoubleTapZoom
                : null,
            child: _engineMode == ReaderEngineMode.reflowText &&
                    _reflowDoc != null
                ? _buildReflowCanvas(paperStyle)
                : _buildPdfCanvas(paperStyle, colorMatrix),
          ),
        ),

        // Watermark forensik 2 lapis
        Positioned.fill(
          child: ForensicWatermarkOverlay(
            label: _watermarkLabel,
            pageNumber: _currentPdfPage,
            inkColor: paperStyle.ink,
          ),
        ),

        // Dimmer layar malam
        if (_prefs.brightnessOverlay > 0.01)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: OTColors.shadow
                    .withValues(alpha: _prefs.brightnessOverlay),
              ),
            ),
          ),

        // Zona hover desktop tepi atas untuk memunculkan toolbar
        if (isWide && !_chromeVisible)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 28,
            child: MouseRegion(
              onEnter: (_) => setState(() => _chromeVisible = true),
              child: const SizedBox.expand(),
            ),
          ),

        // Zona hover desktop tepi bawah untuk memunculkan scrubber
        if (isWide && !_chromeVisible)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 28,
            child: MouseRegion(
              onEnter: (_) => setState(() => _chromeVisible = true),
              child: const SizedBox.expand(),
            ),
          ),

        // Top Bar Minimalis
        AnimatedPositioned(
          duration: OTMotion.resolve(context, OTMotion.normal),
          curve: Curves.easeOutCubic,
          top: _chromeVisible ? 0 : -112,
          left: 0,
          right: 0,
          child: _buildTopBar(paperStyle, chapterTitle, isWide),
        ),

        // Bottom Scrubber + Inline Audio Mini-Player
        AnimatedPositioned(
          duration: OTMotion.resolve(context, OTMotion.normal),
          curve: Curves.easeOutCubic,
          bottom: (_chromeVisible || _activeAudioTrack != null) ? 0 : -180,
          left: 0,
          right: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_activeAudioTrack != null)
                ReaderAudioMiniPlayer(
                  tracks: widget.book.audioTracks,
                  initialTrack: _activeAudioTrack!,
                  onClose: () => setState(() => _activeAudioTrack = null),
                  onOpenExternal: _openExternalAudioUrl,
                ),
              if (_chromeVisible)
                _buildBottomScrubber(
                  paperStyle: paperStyle,
                  shownPdfPage: shownPdfPage,
                  printedPage: printedPage,
                  totalPages: totalPages,
                  chapterTitle: chapterTitle,
                  chapterProg: chapterProg,
                ),
            ],
          ),
        ),
        if (isWide && _activeFootnote != null)
          Positioned(
            right: OTSpacing.xl,
            bottom: OTSpacing.massive,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 320),
              child: Material(
                color: _activeFootnote!.paperStyle.background,
                elevation: 8,
                shape: RoundedRectangleBorder(
                  borderRadius: OTRadius.cardBorder,
                  side: BorderSide(
                    color: _activeFootnote!.paperStyle.secondaryInk
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(OTSpacing.base),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            'حاشية ${_activeFootnote!.id}',
                            style: OTTypography.cardTitle(
                              color: _activeFootnote!.paperStyle.accentRed,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Tutup hasyiyah',
                            onPressed: () =>
                                setState(() => _activeFootnote = null),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: _activeFootnote!.paperStyle.ink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: OTSpacing.xs),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Directionality(
                            textDirection: TextDirection.rtl,
                            child: SelectableText(
                              _formatReflowDisplayText(_activeFootnote!.text),
                              style: ReaderPaperTheme.reflowStyle(
                                font: _prefs.reflowFont,
                                color: _activeFootnote!.paperStyle.ink,
                                scale:
                                    (_prefs.reflowScale * 0.92).clamp(0.85, 1.5),
                                bold: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: paperStyle.background,
        body: isWide
            ? Row(
                children: [
                  Expanded(child: readerCanvas),
                  if (_inspectorOpen) _buildDesktopInspector(),
                ],
              )
            : readerCanvas,
      ),
    );
  }

  Widget _buildTopBar(
    ReaderPaperStyle paperStyle,
    String chapterTitle,
    bool isWide,
  ) {
    final hasReflow = !widget.isSampleOnly && _reflowDoc != null;
    final barBg = paperStyle.background.withValues(alpha: 0.86);
    final ink = paperStyle.ink;
    final muted = paperStyle.secondaryInk;

    final inner = ClipRRect(
      borderRadius: isWide ? OTRadius.cardBorder : BorderRadius.zero,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          decoration: BoxDecoration(
            color: barBg,
            borderRadius: isWide ? OTRadius.cardBorder : null,
            border: isWide
                ? Border.all(color: muted.withValues(alpha: 0.20))
                : Border(
                    bottom: BorderSide(color: muted.withValues(alpha: 0.18)),
                  ),
          ),
          child: SafeArea(
            top: !isWide,
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.sm,
                vertical: OTSpacing.xs,
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: ink),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.book.titleId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OTTypography.captionMedium(color: ink),
                        ),
                        Directionality(
                          textDirection: TextDirection.rtl,
                          child: Text(
                            chapterTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.caption(color: muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isWide && _engineMode == ReaderEngineMode.printedPdf) ...[
                    IconButton(
                      tooltip: 'Perkecil (-)',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _adjustZoom(-0.25),
                      icon: Icon(Icons.remove_rounded, size: 18, color: ink),
                    ),
                    InkWell(
                      onTap: _resetZoom,
                      borderRadius: OTRadius.xsBorder,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.xs,
                          vertical: OTSpacing.xs,
                        ),
                        child: Text(
                          '${(_zoomScale * 100).round()}%',
                          style: OTTypography.captionMedium(color: ink),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Perbesar (+)',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _adjustZoom(0.25),
                      icon: Icon(Icons.add_rounded, size: 18, color: ink),
                    ),
                    IconButton(
                      tooltip: _fitWidth ? 'Pas Halaman' : 'Pas Lebar',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _fitWidth = !_fitWidth),
                      icon: Icon(
                        _fitWidth
                            ? Icons.fit_screen_outlined
                            : Icons.width_wide_outlined,
                        size: 18,
                        color: ink,
                      ),
                    ),
                  ],
                  if (hasReflow)
                    IconButton(
                      tooltip: _engineMode == ReaderEngineMode.printedPdf
                          ? 'Beralih ke Teks Reflow'
                          : 'Beralih ke Halaman Cetak',
                      onPressed: () => _switchEngineMode(
                        _engineMode == ReaderEngineMode.printedPdf
                            ? ReaderEngineMode.reflowText
                            : ReaderEngineMode.printedPdf,
                      ),
                      icon: Icon(
                        _engineMode == ReaderEngineMode.printedPdf
                            ? Icons.text_fields_rounded
                            : Icons.menu_book_outlined,
                        size: 20,
                        color: ink,
                      ),
                    ),
                  if (widget.book.audioTracks.isNotEmpty)
                    IconButton(
                      tooltip: 'Audio Dars',
                      onPressed: _toggleAudioPlayer,
                      icon: Icon(
                        _activeAudioTrack != null
                            ? Icons.headphones_rounded
                            : Icons.headphones_outlined,
                        size: 20,
                        color: _activeAudioTrack != null
                            ? paperStyle.accentRed
                            : ink,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Ikhtisar Halaman',
                    onPressed: _openThumbnailsSheet,
                    icon: Icon(Icons.grid_view_rounded, size: 20, color: ink),
                  ),
                  IconButton(
                    tooltip: 'Daftar Isi (T)',
                    onPressed: () => _openInspectorOrSheet(_InspectorTab.toc),
                    icon: Icon(
                      Icons.format_list_bulleted_rounded,
                      size: 20,
                      color: ink,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cari (F)',
                    onPressed: () =>
                        _openInspectorOrSheet(_InspectorTab.search),
                    icon: Icon(Icons.search_rounded, size: 20, color: ink),
                  ),
                  IconButton(
                    tooltip: _isBookmarked ? 'Hapus Markah (B)' : 'Markah (B)',
                    onPressed: _toggleBookmark,
                    icon: Icon(
                      _isBookmarked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 20,
                      color: _isBookmarked ? paperStyle.accentRed : ink,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Markah & Catatan',
                    onPressed: () =>
                        _openInspectorOrSheet(_InspectorTab.annotations),
                    icon: Icon(Icons.edit_note_rounded, size: 20, color: ink),
                  ),
                  IconButton(
                    tooltip: 'Tampilan & Kertas',
                    onPressed: () =>
                        _openInspectorOrSheet(_InspectorTab.settings),
                    icon: Icon(Icons.tune_rounded, size: 20, color: ink),
                  ),
                  if (isWide)
                    IconButton(
                      tooltip: 'Mode Fokus Zen (Z)',
                      onPressed: () => setState(() {
                        _chromeVisible = false;
                        _inspectorOpen = false;
                      }),
                      icon: Icon(
                        Icons.fullscreen_rounded,
                        size: 20,
                        color: muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!isWide) return inner;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          OTSpacing.base,
          OTSpacing.md,
          OTSpacing.base,
          0,
        ),
        child: inner,
      ),
    );
  }

  Widget _buildBottomScrubber({
    required ReaderPaperStyle paperStyle,
    required int shownPdfPage,
    required int printedPage,
    required int totalPages,
    required String chapterTitle,
    required ({int current, int total})? chapterProg,
  }) {
    final isWide = _isWideDesktop;
    final barBg = paperStyle.background.withValues(alpha: 0.88);
    final ink = paperStyle.ink;
    final muted = paperStyle.secondaryInk;
    final pct = totalPages > 0
        ? ((shownPdfPage / totalPages) * 100).round()
        : 0;

    final inner = ClipRRect(
      borderRadius: isWide ? OTRadius.cardBorder : BorderRadius.zero,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          decoration: BoxDecoration(
            color: barBg,
            borderRadius: isWide ? OTRadius.cardBorder : null,
            border: isWide
                ? Border.all(color: muted.withValues(alpha: 0.20))
                : Border(
                    top: BorderSide(color: muted.withValues(alpha: 0.18)),
                  ),
          ),
          child: SafeArea(
            top: false,
            bottom: !isWide,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                OTSpacing.base,
                OTSpacing.sm,
                OTSpacing.base,
                OTSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      InkWell(
                        onTap: _openJumpPageDialog,
                        borderRadius: OTRadius.xsBorder,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OTSpacing.sm,
                            vertical: OTSpacing.xs,
                          ),
                          child: Text(
                            'ص ${toArabicIndicDigits(printedPage)} · $shownPdfPage / $totalPages ($pct%)',
                            style: OTTypography.captionMedium(color: ink),
                          ),
                        ),
                      ),
                      if (chapterProg != null) ...[
                        const SizedBox(width: OTSpacing.sm),
                        Text(
                          'Bab ${chapterProg.current}/${chapterProg.total}',
                          style: OTTypography.caption(color: muted),
                        ),
                      ],
                      const Spacer(),
                      if (_jumpBackPdfPage != null)
                        TextButton.icon(
                          onPressed: () {
                            final back = _jumpBackPdfPage!;
                            setState(() => _jumpBackPdfPage = null);
                            _jumpToPdfPage(back);
                          },
                          icon: const Icon(Icons.undo_rounded, size: 16),
                          label: Text('Kembali Hal. $_jumpBackPdfPage'),
                        ),
                    ],
                  ),
                  if (totalPages > 1)
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Slider(
                        value: shownPdfPage
                            .toDouble()
                            .clamp(1, totalPages.toDouble()),
                        min: 1,
                        max: totalPages.toDouble(),
                        onChanged: (v) =>
                            setState(() => _scrubPage = v.round()),
                        onChangeEnd: (v) {
                          final target = v.round();
                          setState(() => _scrubPage = null);
                          _jumpToPdfPage(target);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!isWide) return inner;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OTSpacing.base,
        0,
        OTSpacing.base,
        OTSpacing.md,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: inner,
      ),
    );
  }

  /// Panel Side Inspector tersemat untuk Desktop (`320px`) — ala Apple Books / Readwise.
  Widget _buildDesktopInspector() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 336,
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        border: BorderDirectional(
          start: BorderSide(color: OTColors.borderSubtle(dark)),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OTSpacing.md,
              OTSpacing.md,
              OTSpacing.sm,
              OTSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: BookstoreSegmentedTabs<_InspectorTab>(
                    selected: _inspectorTab,
                    onSelected: (tab) => _openInspectorOrSheet(tab),
                    items: const [
                      (value: _InspectorTab.toc, label: 'Isi'),
                      (value: _InspectorTab.search, label: 'Cari'),
                      (value: _InspectorTab.annotations, label: 'Catatan'),
                      (value: _InspectorTab.settings, label: 'Tampilan'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup panel',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _inspectorOpen = false),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
          Expanded(
            child: switch (_inspectorTab) {
              _InspectorTab.toc => ReaderTocSheet(
                  entries: _toc,
                  currentPdfPage: _currentPdfPage,
                  embedded: true,
                  onSelectEntry: (e) =>
                      _jumpToPdfPage(e.pdfPage, recordJumpBack: true),
                ),
              _InspectorTab.search => ReaderSearchSheet(
                  searchService: _searchService,
                  embedded: true,
                  onSelectHit: (h) =>
                      _jumpToPdfPage(h.pdfPage, recordJumpBack: true),
                ),
              _InspectorTab.annotations => ReaderAnnotationsPanel(
                  bookmarks: _bookBookmarks,
                  notes: _bookNotes,
                  highlights: _bookHighlights,
                  embedded: true,
                  onJumpToPage: (p) => _jumpToPdfPage(p, recordJumpBack: true),
                  onAddNote: () => unawaited(_openNoteDialog()),
                  onEditNote: (note) =>
                      unawaited(_openNoteDialog(existing: note)),
                  onDeleteNote: (note) async {
                    await _progressService.deleteNote(note.id);
                    await _reloadAnnotations();
                  },
                  onDeleteBookmark: (bm) async {
                    await _progressService.deleteBookmarkById(bm.id);
                    await _reloadAnnotations();
                  },
                  onDeleteHighlight: (h) async {
                    await _progressService.deleteHighlight(h.id);
                    await _reloadAnnotations();
                  },
                  onExportMarkdown: _exportBookMarkdown,
                ),
              _InspectorTab.settings => ReaderSettingsSheet(
                  prefs: _prefs,
                  engineMode: _engineMode,
                  hasReflow: !widget.isSampleOnly && _reflowDoc != null,
                  embedded: true,
                  onPrefsChanged: (next) => unawaited(_updatePrefs(next)),
                  onEngineChanged: _switchEngineMode,
                ),
            },
          ),
        ],
      ),
    );
  }

  /// Filter visual kertas + perapatan margin samping aman (perbaikan BUG #9:
  /// hanya sumbu X 1.07x agar header atas & catatan kaki bawah tidak terpotong!).
  Widget _wrapPdfVisualFilters(Widget child, List<double>? matrix) {
    Widget current = child;
    if (_prefs.autoCropMargin) {
      current = ClipRect(
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(1.07, 1.0, 1.0),
          child: current,
        ),
      );
    }
    if (matrix != null) {
      current = ColorFiltered(
        colorFilter: ColorFilter.matrix(matrix),
        child: current,
      );
    }
    return current;
  }

  double _realAspectRatio(PdfDocument doc, int index) {
    if (index < 0 || index >= doc.pages.length) return 17.0 / 24.0;
    final p = doc.pages[index];
    if (p.width > 0 && p.height > 0) {
      return p.width / p.height;
    }
    return 17.0 / 24.0;
  }

  Widget _buildPdfCanvas(ReaderPaperStyle paperStyle, List<double>? matrix) {
    final doc = _pdfDoc!;
    final total = doc.pages.length;
    final zoomLocked = _zoomScale > 1.03;

    switch (_prefs.layoutMode) {
      case ReaderLayoutMode.verticalScroll:
        return InteractiveViewer(
          transformationController: _zoomController,
          minScale: 1.0,
          maxScale: 4.0,
          panEnabled: zoomLocked,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.maxScrollExtent > 0) {
                final ratio = (n.metrics.pixels / n.metrics.maxScrollExtent)
                    .clamp(0.0, 1.0);
                final estPage = (1 + ratio * (total - 1)).round();
                if (estPage != _currentPdfPage) {
                  unawaited(_onPageChanged(estPage));
                }
              }
              return false;
            },
            child: ListView.builder(
              controller: _verticalController,
              padding: const EdgeInsets.symmetric(vertical: OTSpacing.xl),
              itemCount: total,
              itemBuilder: (ctx, idx) => Center(
                child: ConstrainedBox(
                  // Perbaikan BUG #8: batas lebar halaman & rasio asli PDF
                  constraints: BoxConstraints(
                    maxWidth: _fitWidth ? 1040 : 760,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.md,
                      vertical: OTSpacing.xs,
                    ),
                    child: AspectRatio(
                      aspectRatio: _realAspectRatio(doc, idx),
                      child: _wrapPdfVisualFilters(
                        PdfPageView(
                          document: doc,
                          pageNumber: idx + 1,
                          maximumDpi: 260,
                          decoration: const BoxDecoration(),
                          backgroundColor: Colors.transparent,
                        ),
                        matrix,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

      case ReaderLayoutMode.rtlTwoPageSpread:
        final spreadCount = (total + 1) ~/ 2;
        return InteractiveViewer(
          transformationController: _zoomController,
          minScale: 1.0,
          maxScale: 4.0,
          panEnabled: zoomLocked,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: PageView.builder(
              controller: _spreadPageController,
              // Perbaikan BUG #8: kunci swipe halaman saat sedang zoom-in
              physics: zoomLocked
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
              itemCount: spreadCount,
              onPageChanged: (spreadIdx) =>
                  unawaited(_onPageChanged(spreadIdx * 2 + 1)),
              itemBuilder: (ctx, spreadIdx) {
                final firstPage = spreadIdx * 2 + 1;
                final secondPage = firstPage + 1;
                return Padding(
                  padding: const EdgeInsets.all(OTSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: _wrapPdfVisualFilters(
                          PdfPageView(
                            document: doc,
                            pageNumber: firstPage,
                            maximumDpi: 260,
                            decoration: const BoxDecoration(),
                            backgroundColor: Colors.transparent,
                          ),
                          matrix,
                        ),
                      ),
                      const SizedBox(width: OTSpacing.sm),
                      Expanded(
                        child: secondPage <= total
                            ? _wrapPdfVisualFilters(
                                PdfPageView(
                                  document: doc,
                                  pageNumber: secondPage,
                                  maximumDpi: 260,
                                  decoration: const BoxDecoration(),
                                  backgroundColor: Colors.transparent,
                                ),
                                matrix,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );

      case ReaderLayoutMode.rtlSinglePage:
        return InteractiveViewer(
          transformationController: _zoomController,
          minScale: 1.0,
          maxScale: 4.0,
          panEnabled: zoomLocked,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: PageView.builder(
              controller: _singlePageController,
              physics: zoomLocked
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
              itemCount: total,
              onPageChanged: (idx) => unawaited(_onPageChanged(idx + 1)),
              itemBuilder: (ctx, idx) => Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: _fitWidth ? 1200 : 880,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.sm,
                      vertical: OTSpacing.lg,
                    ),
                    child: _wrapPdfVisualFilters(
                      PdfPageView(
                        document: doc,
                        pageNumber: idx + 1,
                        maximumDpi: 300,
                        decoration: const BoxDecoration(),
                        backgroundColor: Colors.transparent,
                      ),
                      matrix,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    }
  }

  String _formatReflowDisplayText(String raw) {
    var out = raw.replaceAll('**', '').replaceAll('*', '');
    if (!_prefs.reflowShowHarakat) {
      out = out.replaceAll(_harakatStripRe, '');
    }
    return out;
  }

  Uint8List? _cachedImageBytes(ReflowDocument doc, String key) {
    if (_decodedImageCache.containsKey(key)) {
      return _decodedImageCache[key];
    }
    final b64 = doc.imagesBase64[key];
    if (b64 == null || b64.isEmpty) return null;
    try {
      final bytes = base64Decode(b64);
      _decodedImageCache[key] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  void _copyPassageWithCitation(String rawArabic, int printedPage) {
    final clean = _formatReflowDisplayText(
      rawArabic.replaceAll(_footnoteRefRe, ''),
    ).trim();
    final citation =
        '«$clean»\n(${widget.book.titleAr}، ص ${toArabicIndicDigits(printedPage)})';
    Clipboard.setData(ClipboardData(text: citation));
    AppSnackBar.show(context, message: 'Kutipan beserta rujukan halaman disalin.');
  }

  void _showFootnoteSheet(String fnId, ReaderPaperStyle paperStyle) {
    final text = _reflowDoc?.footnotes[fnId] ?? 'Catatan kaki tidak ditemukan.';
    if (MediaQuery.sizeOf(context).width >= 900) {
      setState(() {
        _activeFootnote = (id: fnId, text: text, paperStyle: paperStyle);
      });
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: paperStyle.background,
      shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(OTSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'حاشية $fnId',
                    style: OTTypography.sectionTitle(color: paperStyle.ink),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Tutup hasyiyah',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: Icon(Icons.close_rounded, color: paperStyle.ink),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.md),
              Directionality(
                textDirection: TextDirection.rtl,
                child: SelectableText(
                  _formatReflowDisplayText(text),
                  style: ReaderPaperTheme.reflowStyle(
                    font: _prefs.reflowFont,
                    color: paperStyle.ink,
                    scale: _prefs.reflowScale,
                    bold: false,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Membangun paragraf Arab dengan angka superskrip hasyiyah inline yang bisa
  /// diketuk (menggantikan tumpukan ActionChip yang mengganggu alur baca).
  Widget _buildReflowParagraph({
    required ReflowBlock blk,
    required int blockIndex,
    required int pdfPage,
    required ReaderPaperStyle paperStyle,
    required int printedPage,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeHighlight = _bookHighlights
        .where((h) => h.blockIndex == blockIndex)
        .firstOrNull;
    final Color? highlightBg = activeHighlight == null
        ? null
        : switch (activeHighlight.colorKey) {
            'manuscript' => OTColors.goldSurface(dark),
            'marja' => OTColors.marja(dark).withValues(alpha: 0.14),
            _ => OTColors.accent(dark).withValues(alpha: 0.12),
          };
    final Color? highlightStripe = activeHighlight == null
        ? null
        : switch (activeHighlight.colorKey) {
            'manuscript' => OTColors.goldText(dark),
            'marja' => OTColors.marja(dark),
            _ => OTColors.accent(dark),
          };
    final baseStyle = ReaderPaperTheme.reflowStyle(
      font: _prefs.reflowFont,
      color: blk.type == 'heading' && blk.level <= 2
          ? paperStyle.accentRed
          : paperStyle.ink,
      scale: _prefs.reflowScale,
      bold: _prefs.reflowBold,
      headingLevel: blk.type == 'heading' ? blk.level : 0,
    );

    final spans = <InlineSpan>[];
    final matches = _footnoteRefRe.allMatches(blk.text).toList();
    int cursor = 0;

    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(
          text: _formatReflowDisplayText(blk.text.substring(cursor, m.start)),
          style: baseStyle,
        ));
      }
      final fnId = m.group(1) ?? '';
      spans.add(_footnoteInlineSpan(fnId, paperStyle));
      cursor = m.end;
    }
    if (cursor < blk.text.length) {
      spans.add(TextSpan(
        text: _formatReflowDisplayText(blk.text.substring(cursor)),
        style: baseStyle,
      ));
    }

    // Jika ada fnRefs yang tidak muncul sebagai token inline [^n], sisipkan rapi di akhir kalimat
    final inlineIds = matches.map((m) => m.group(1)).toSet();
    for (final fnId in blk.fnRefs) {
      if (!inlineIds.contains(fnId)) {
        spans.add(_footnoteInlineSpan(fnId, paperStyle));
      }
    }

    final textWidget = SelectableText.rich(
      TextSpan(children: spans),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.justify,
    );

    return Padding(
      padding: EdgeInsets.only(
        top: blk.type == 'heading' ? OTSpacing.lg : OTSpacing.xs,
        bottom: OTSpacing.sm,
      ),
      child: GestureDetector(
        onLongPress: () => _showPassageActionSheet(
          rawText: blk.text,
          blockIndex: blockIndex,
          pdfPage: pdfPage,
          printedPage: printedPage,
          paperStyle: paperStyle,
          existingHighlight: activeHighlight,
        ),
        child: activeHighlight == null
            ? textWidget
            : Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.md,
                  vertical: OTSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: highlightBg,
                  borderRadius: OTRadius.xsBorder,
                  border: BorderDirectional(
                    start: BorderSide(color: highlightStripe!, width: 3),
                  ),
                ),
                child: textWidget,
              ),
      ),
    );
  }

  WidgetSpan _footnoteInlineSpan(String fnId, ReaderPaperStyle paperStyle) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.top,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: OTSpacing.xs),
        child: InkWell(
          onTap: () => _showFootnoteSheet(fnId, paperStyle),
          borderRadius: OTRadius.xsBorder,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: OTSpacing.xs,
              vertical: OTSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: paperStyle.accentRed.withValues(alpha: 0.14),
              borderRadius: OTRadius.xsBorder,
            ),
            child: Text(
              fnId,
              style: OTTypography.captionMedium(color: paperStyle.accentRed),
            ),
          ),
        ),
      ),
    );
  }

  void _showPassageActionSheet({
    required String rawText,
    required int blockIndex,
    required int pdfPage,
    required int printedPage,
    required ReaderPaperStyle paperStyle,
    ReflowHighlight? existingHighlight,
  }) {
    final clean = _formatReflowDisplayText(
      rawText.replaceAll(_footnoteRefRe, ''),
    ).trim();

    Future<void> saveColor(String colorKey) async {
      await _progressService.saveHighlight(
        ReflowHighlight(
          id: '${widget.book.bookId}_hl_$blockIndex',
          bookId: widget.book.bookId,
          bookTitle: widget.book.titleAr,
          blockIndex: blockIndex,
          pdfPage: pdfPage,
          printedPage: printedPage,
          excerpt: clean,
          colorKey: colorKey,
          createdAt: DateTime.now(),
        ),
      );
      await _reloadAnnotations();
      if (mounted) {
        AppSnackBar.show(context, message: 'Sorotan paragraf disimpan.');
      }
    }

    showModalBottomSheet<void>(
      context: context,
      shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(OTSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Aksi Kutipan · ص ${toArabicIndicDigits(printedPage)}',
                style: OTTypography.cardTitle(color: paperStyle.ink),
              ),
              const SizedBox(height: OTSpacing.md),
              Wrap(
                spacing: OTSpacing.sm,
                runSpacing: OTSpacing.sm,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      unawaited(saveColor('archive'));
                    },
                    child: const Text('Sorot Biru Arsip'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      unawaited(saveColor('manuscript'));
                    },
                    child: const Text('Sorot Manuskrip'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      unawaited(saveColor('marja'));
                    },
                    child: const Text('Sorot Marja'),
                  ),
                  if (existingHighlight != null)
                    TextButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await _progressService
                            .deleteHighlight(existingHighlight.id);
                        await _reloadAnnotations();
                      },
                      child: const Text('Hapus Sorotan'),
                    ),
                ],
              ),
              const SizedBox(height: OTSpacing.md),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _copyPassageWithCitation(rawText, printedPage);
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Salin dengan Rujukan Halaman'),
              ),
              const SizedBox(height: OTSpacing.sm),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  QuoteCardDialog.show(
                    context,
                    quoteText: clean,
                    sourceTitle: widget.book.titleAr,
                    authorName: widget.book.authorAr.isNotEmpty
                        ? widget.book.authorAr
                        : widget.book.authorId,
                    subtitle: 'ص ${toArabicIndicDigits(printedPage)}',
                  );
                },
                icon: const Icon(Icons.format_quote_rounded, size: 18),
                label: const Text('Buat Kartu Kutipan (PNG)'),
              ),
              const SizedBox(height: OTSpacing.sm),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  unawaited(_openNoteDialog(initialBody: '«$clean»\n\n'));
                },
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: const Text('Simpan ke Catatan Kajian'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tabel RTL sejati untuk mode Reflow (perbaikan BUG #10).
  Widget _buildReflowTable(ReflowBlock blk, ReaderPaperStyle paperStyle) {
    final maxCols = blk.rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    if (maxCols == 0) return const SizedBox.shrink();
    final borderColor = paperStyle.secondaryInk.withValues(alpha: 0.30);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 320, maxWidth: 680),
          child: Table(
            border: TableBorder.all(color: borderColor, width: 1),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              for (int rIdx = 0; rIdx < blk.rows.length; rIdx++)
                TableRow(
                  decoration: rIdx == 0
                      ? BoxDecoration(
                          color: paperStyle.secondaryInk.withValues(alpha: 0.08),
                        )
                      : null,
                  children: [
                    for (int cIdx = 0; cIdx < maxCols; cIdx++)
                      Padding(
                        padding: const EdgeInsets.all(OTSpacing.sm),
                        child: Text(
                          cIdx < blk.rows[rIdx].length
                              ? _formatReflowDisplayText(blk.rows[rIdx][cIdx])
                              : '',
                          textDirection: TextDirection.rtl,
                          style: ReaderPaperTheme.reflowStyle(
                            font: _prefs.reflowFont,
                            color: paperStyle.ink,
                            scale: (_prefs.reflowScale * 0.9).clamp(0.8, 1.6),
                            bold: rIdx == 0 || _prefs.reflowBold,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReflowCanvas(ReaderPaperStyle paperStyle) {
    final doc = _reflowDoc!;
    final pages = _reflowPages;
    if (pages.isEmpty) {
      return Center(
        child: Text(
          'Teks reflow belum tersedia untuk kitab ini.',
          style: OTTypography.body(color: paperStyle.secondaryInk),
        ),
      );
    }

    _reflowPageController ??= PageController(
      initialPage: _reflowIndexForPdfPage(_currentPdfPage),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PageView.builder(
        controller: _reflowPageController,
        itemCount: pages.length,
        onPageChanged: (idx) {
          if (_reflowScrollController.hasClients) {
            _reflowScrollController.jumpTo(0);
          }
          final targetPdf = pages[idx].pdfPage;
          if (targetPdf != _currentPdfPage) {
            unawaited(_onPageChanged(targetPdf));
          }
        },
        itemBuilder: (ctx, pageIdx) {
          final pageGroup = pages[pageIdx];
          final topPad = MediaQuery.of(context).padding.top + OTSpacing.massive;
          return SingleChildScrollView(
            controller: pageIdx == _reflowIndexForPdfPage(_currentPdfPage)
                ? _reflowScrollController
                : null,
            padding: EdgeInsets.only(
              top: topPad,
              bottom: OTSpacing.jumbo,
              left: OTSpacing.lg,
              right: OTSpacing.lg,
            ),
            child: Center(
              // Perbaikan BUG #10: batas lebar optimal 680px agar nyaman dibaca
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(bottom: OTSpacing.lg),
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.md,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: paperStyle.secondaryInk.withValues(alpha: 0.3),
                          ),
                          borderRadius: OTRadius.xsBorder,
                        ),
                        child: Text(
                          'ص ${toArabicIndicDigits(pageGroup.printedPage)}',
                          style: OTTypography.captionMedium(
                            color: paperStyle.secondaryInk,
                          ),
                        ),
                      ),
                    ),
                    for (var bIdx = 0; bIdx < pageGroup.blocks.length; bIdx++)
                      if (pageGroup.blocks[bIdx].type == 'image') ...[
                        if (_cachedImageBytes(
                              doc,
                              pageGroup.blocks[bIdx].imageSrc,
                            ) !=
                            null)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: OTSpacing.md,
                            ),
                            child: ClipRRect(
                              borderRadius: OTRadius.cardBorder,
                              child: Image.memory(
                                _cachedImageBytes(
                                  doc,
                                  pageGroup.blocks[bIdx].imageSrc,
                                )!,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                      ] else if (pageGroup.blocks[bIdx].type == 'table' &&
                          pageGroup.blocks[bIdx].rows.isNotEmpty)
                        _buildReflowTable(pageGroup.blocks[bIdx], paperStyle)
                      else
                        _buildReflowParagraph(
                          blk: pageGroup.blocks[bIdx],
                          blockIndex: pageGroup.pdfPage * 10000 + bIdx,
                          pdfPage: pageGroup.pdfPage,
                          paperStyle: paperStyle,
                          printedPage: pageGroup.printedPage,
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
