import 'dart:async';
import 'dart:io';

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
import '../widgets/reader_overlays.dart';

enum _InspectorTab { toc, search, annotations, settings }

class SecureBookReaderScreen extends StatefulWidget {
  const SecureBookReaderScreen({
    super.key,
    required this.book,
    this.isSampleOnly = false,
    this.sampleFile,
    this.initialPdfPage,
    this.restoreSavedPosition = false,
    this.vaultService,
    this.licenseService,
  });

  final MaktabahBook book;
  final bool isSampleOnly;
  final File? sampleFile;
  final int? initialPdfPage;
  final bool restoreSavedPosition;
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
  String _watermarkLabel = '';

  ReaderPreferences _prefs = const ReaderPreferences();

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

  // Desktop docked side inspector
  bool _inspectorOpen = false;
  _InspectorTab _inspectorTab = _InspectorTab.toc;

  // Zoom, fit & exact scroll resume state
  double _zoomScale = 1.0;
  bool _fitWidth = false;
  double _lastScrollRatio = 0.0;
  double _pendingInitialScrollRatio = 0.0;
  Timer? _scrollSaveDebounce;
  bool _flushedExit = false;

  // Inline Audio Dars player state
  BookAudioTrack? _activeAudioTrack;

  PageController? _singlePageController;
  PageController? _spreadPageController;
  final ScrollController _verticalController = ScrollController();
  final TransformationController _zoomController = TransformationController();
  final FocusNode _keyboardFocus = FocusNode();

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
      _scheduleScrollSave();
    }
  }

  ReaderLayoutMode? _parseLayoutMode(String name) => switch (name) {
        'rtlSinglePage' => ReaderLayoutMode.rtlSinglePage,
        'verticalScroll' => ReaderLayoutMode.verticalScroll,
        'rtlTwoPageSpread' => ReaderLayoutMode.rtlTwoPageSpread,
        _ => null,
      };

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
    var loadedPrefs = await _progressService.loadPreferences();
    if (loadedPrefs.keepScreenOn) {
      unawaited(WakelockPlus.enable().catchError((_) {}));
    }

    int startPage = widget.initialPdfPage ?? 1;
    if (!widget.isSampleOnly) {
      final allProg = await _progressService.loadAllProgress();
      final saved = allProg[widget.book.bookId] ??
          ReadingProgressService.progressForSync(widget.book.bookId);
      if (saved != null) {
        final savedLayout = _parseLayoutMode(saved.layoutModeName);
        if (savedLayout != null) {
          loadedPrefs = loadedPrefs.copyWith(layoutMode: savedLayout);
        }
        if ((widget.initialPdfPage == null || widget.restoreSavedPosition) &&
            saved.pdfPage >= 1) {
          startPage = widget.initialPdfPage ?? saved.pdfPage;
          _lastScrollRatio = saved.lastScrollRatio;
          _pendingInitialScrollRatio = saved.lastScrollRatio;
        }
        _fitWidth = saved.fitWidth;
        if (saved.zoomScale > 1.01) {
          _zoomScale = saved.zoomScale;
          _zoomController.value =
              Matrix4.diagonal3Values(_zoomScale, _zoomScale, 1.0);
        }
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
        _watermarkLabel = 'Sampel Gratis · Maktabah Fikih Tahawwulat';
      } else {
        final check = await _licenseService.resolveBookLicense(
          book: widget.book,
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
        _watermarkLabel =
            check.license?.watermarkLabel ?? 'Maktabah Fikih Tahawwulat';

        var otbFile = await _vault.ensureBookAvailable(widget.book);
        if (!await otbFile.exists()) {
          throw StateError(
            'Berkas kitab terenkripsi belum diunduh ke ruang simpan lokal.',
          );
        }

        PdfDocument doc;
        List<TocEntry> toc;
        try {
          doc = await _vault.openEncryptedPdfDocument(
            otbookFile: otbFile,
            cekBytes: cek,
          );
          toc = await _vault.readToc(otbookFile: otbFile, cekBytes: cek);
        } catch (openErr) {
          // Auto-heal berkas lama/korup di brankas lokal untuk kitab gratis bundel
          if (_vault.isBundledFreeBookAvailable(widget.book)) {
            otbFile = await _vault.repairLocalBook(widget.book);
            doc = await _vault.openEncryptedPdfDocument(
              otbookFile: otbFile,
              cekBytes: cek,
            );
            toc = await _vault.readToc(otbookFile: otbFile, cekBytes: cek);
          } else {
            rethrow;
          }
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
            (_pendingInitialScrollRatio > 0.0 || clampedStart > 1)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _restoreVerticalScrollPosition(clampedStart, retriesLeft: 2);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        final raw = e.toString().replaceFirst('Bad state: ', '');
        final friendly = (raw.contains('SecretBox') ||
                raw.contains('InvalidTag') ||
                raw.contains('FormatException'))
            ? 'Berkas terenkripsi di brankas lokal tidak cocok atau korup. Tekan tombol di bawah untuk memperbaiki salinan kitab.'
            : raw;
        setState(() {
          _prefs = loadedPrefs;
          _errorMessage = friendly;
          _loading = false;
        });
      }
    }
  }

  Future<void> _repairAndRetryOpen() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await _vault.repairLocalBook(widget.book);
    } catch (_) {}
    await _initReader();
  }

  void _restoreVerticalScrollPosition(int clampedStart, {int retriesLeft = 0}) {
    if (!mounted || _pdfDoc == null) return;
    if (_verticalController.hasClients &&
        _verticalController.position.maxScrollExtent > 0) {
      final maxExtent = _verticalController.position.maxScrollExtent;
      final total = _pdfDoc!.pages.length;
      final ratio = _pendingInitialScrollRatio > 0.0
          ? _pendingInitialScrollRatio.clamp(0.0, 1.0)
          : (total <= 1 ? 0.0 : (clampedStart - 1) / (total - 1));
      _verticalController.jumpTo(maxExtent * ratio);
      _pendingInitialScrollRatio = 0.0;
    } else if (retriesLeft > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _restoreVerticalScrollPosition(clampedStart,
            retriesLeft: retriesLeft - 1);
      });
    } else {
      _syncActiveControllerToPage(clampedStart);
    }
  }

  BookReadingProgress _buildCurrentProgressSnapshot() {
    final total = _pdfDoc?.pages.length ?? widget.book.pageCount;
    double ratio = _lastScrollRatio;
    if (_prefs.layoutMode == ReaderLayoutMode.verticalScroll &&
        _verticalController.hasClients &&
        _verticalController.position.maxScrollExtent > 0) {
      ratio = (_verticalController.offset /
              _verticalController.position.maxScrollExtent)
          .clamp(0.0, 1.0);
    } else if (total > 1) {
      ratio = ((_currentPdfPage - 1) / (total - 1)).clamp(0.0, 1.0);
    }
    return BookReadingProgress(
      bookId: widget.book.bookId,
      bookTitle: widget.book.titleAr,
      pdfPage: _currentPdfPage,
      printedPage: widget.book.toPrintedPage(_currentPdfPage),
      totalPages: total,
      chapterTitle: _chapterForPage(_currentPdfPage),
      lastScrollRatio: ratio,
      layoutModeName: _prefs.layoutMode.name,
      zoomScale: _zoomScale,
      fitWidth: _fitWidth,
      updatedAt: DateTime.now(),
    );
  }

  void _scheduleScrollSave() {
    if (widget.isSampleOnly || _pdfDoc == null) return;
    _scrollSaveDebounce?.cancel();
    _scrollSaveDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(_progressService.saveProgress(_buildCurrentProgressSnapshot()));
    });
  }

  void _flushOnExit() {
    _scrollSaveDebounce?.cancel();
    if (_flushedExit || widget.isSampleOnly || _pdfDoc == null) return;
    _flushedExit = true;
    final snap = _buildCurrentProgressSnapshot();
    unawaited(
      _progressService
          .saveProgress(snap)
          .then((_) => _progressService.flushBookStateToServer(snap.bookId))
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    _flushOnExit();
    _scrollSaveDebounce?.cancel();
    _zoomController.removeListener(_onZoomChanged);
    _singlePageController?.dispose();
    _spreadPageController?.dispose();
    _verticalController.dispose();
    _zoomController.dispose();
    _keyboardFocus.dispose();
    _searchService.dispose();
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
      _lastScrollRatio = (_prefs.layoutMode == ReaderLayoutMode.verticalScroll &&
              _verticalController.hasClients &&
              _verticalController.position.maxScrollExtent > 0)
          ? (_verticalController.offset /
                  _verticalController.position.maxScrollExtent)
              .clamp(0.0, 1.0)
          : (total > 1 ? ((clamped - 1) / (total - 1)).clamp(0.0, 1.0) : 0.0);
      unawaited(_progressService.saveProgress(_buildCurrentProgressSnapshot()));
    }
  }

  /// Menyelaraskan controller halaman aktif persis ke [targetPage] saat ganti
  /// mode layout (perbaikan BUG #6).
  void _syncActiveControllerToPage(int targetPage) {
    final total = _pdfDoc?.pages.length ?? 1;
    final clamped = targetPage.clamp(1, total);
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
    if (!widget.isSampleOnly && _pdfDoc != null) {
      unawaited(_progressService.saveProgress(_buildCurrentProgressSnapshot()));
    }
    if (next.keepScreenOn) {
      unawaited(WakelockPlus.enable().catchError((_) {}));
    } else {
      unawaited(WakelockPlus.disable().catchError((_) {}));
    }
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

  Future<void>? _searchLoadFuture;

  Future<void> _ensureSearchIndexLoaded() async {
    if (_searchService.isReady || _cekBytes == null) {
      return;
    }
    final pending = _searchLoadFuture ??= _searchService.loadBookIndex(
      vault: _vault,
      book: widget.book,
      cekBytes: _cekBytes!,
      tocEntries: _toc,
    );
    try {
      await pending;
    } catch (_) {
      _searchLoadFuture = null;
      if (mounted) {
        AppSnackBar.show(
          context,
          message:
              'Indeks pencarian kitab gagal dimuat. Coba perbaiki kitab dari menu detail.',
        );
      }
    }
  }

  Future<void> _openInspectorOrSheet(_InspectorTab tab) async {
    if (tab == _InspectorTab.search && widget.isSampleOnly) {
      AppSnackBar.show(
        context,
        message: 'Pencarian penuh tersedia pada edisi kitab lengkap.',
      );
      return;
    }
    if (tab == _InspectorTab.search && !_searchService.isReady) {
      await _ensureSearchIndexLoaded();
      if (!mounted) return;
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
              bookId: widget.book.bookId,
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
              engineMode: ReaderEngineMode.printedPdf,
              hasReflow: false,
              onPrefsChanged: (next) {
                setSheetState(() {});
                unawaited(_updatePrefs(next));
              },
              onEngineChanged: (_) {},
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

  bool _isEditingText() {
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return true;
    final primaryFocus = FocusManager.instance.primaryFocus;
    final ctx = primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_isEditingText()) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final metaOrCtrl = HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    final total = _pdfDoc?.pages.length ?? 1;

    if (metaOrCtrl && key == LogicalKeyboardKey.keyF) {
      unawaited(_openInspectorOrSheet(_InspectorTab.search));
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.keyT) {
      unawaited(_openInspectorOrSheet(_InspectorTab.toc));
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.keyB) {
      unawaited(_toggleBookmark());
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.keyG) {
      unawaited(_openJumpPageDialog());
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.keyZ) {
      setState(() {
        final enteringZen = _chromeVisible || _inspectorOpen;
        _chromeVisible = !enteringZen;
        if (enteringZen) _inspectorOpen = false;
      });
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.keyN) {
      unawaited(_openNoteDialog());
      return KeyEventResult.handled;
    }
    if (metaOrCtrl &&
        (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.add)) {
      _adjustZoom(0.25);
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.minus) {
      _adjustZoom(-0.25);
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.digit0) {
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
    if (key == LogicalKeyboardKey.pageDown) {
      _jumpToPdfPage(_currentPdfPage + 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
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
        body: AppLoader.fullscreen(
          backgroundColor: paperStyle.background,
          color: paperStyle.ink,
          title: widget.book.displayShortTitleId,
          stages: const [
            'Membuka brankas terenkripsi…',
            'Menyiapkan halaman kitab…',
            'Memuat daftar isi & penanda…',
          ],
        ),
      );
    }

    if (_errorMessage != null || _pdfDoc == null) {
      return Scaffold(
        backgroundColor: paperStyle.background,
        appBar: AppBar(
          backgroundColor: paperStyle.background,
          foregroundColor: paperStyle.ink,
          title: Text(widget.book.displayShortTitleId),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(OTSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  QuietStateView.error(
                    title: 'Kitab belum dapat dibuka',
                    message:
                        _errorMessage ?? 'Terjadi gangguan memuat dokumen.',
                    actionLabel: _vault.isBundledFreeBookAvailable(widget.book)
                        ? 'Perbaiki & Muat Ulang'
                        : 'Kembali',
                    onAction: _vault.isBundledFreeBookAvailable(widget.book)
                        ? _repairAndRetryOpen
                        : () => Navigator.of(context).pop(),
                  ),
                  if (_vault.isBundledFreeBookAvailable(widget.book)) ...[
                    const SizedBox(height: OTSpacing.sm),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Kembali'),
                    ),
                  ],
                ],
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
            onDoubleTap: _toggleDoubleTapZoom,
            child: _buildPdfCanvas(paperStyle, colorMatrix),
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
      ],
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _flushOnExit();
      },
      child: Focus(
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
      ),
    );
  }

  Widget _buildTopBar(
    ReaderPaperStyle paperStyle,
    String chapterTitle,
    bool isWide,
  ) {
    final barBg = paperStyle.background.withValues(alpha: 0.96);
    final ink = paperStyle.ink;
    final muted = paperStyle.secondaryInk;

    final inner = ClipRRect(
      borderRadius: isWide ? OTRadius.cardBorder : BorderRadius.zero,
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
                  if (isWide) ...[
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
                      onPressed: () {
                        setState(() => _fitWidth = !_fitWidth);
                        _scheduleScrollSave();
                      },
                      icon: Icon(
                        _fitWidth
                            ? Icons.fit_screen_outlined
                            : Icons.width_wide_outlined,
                        size: 18,
                        color: ink,
                      ),
                    ),
                  ],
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
                      tooltip: 'Mode Fokus Zen (⌘Z)',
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
    final barBg = paperStyle.background.withValues(alpha: 0.96);
    final ink = paperStyle.ink;
    final muted = paperStyle.secondaryInk;
    final pct = totalPages > 0
        ? ((shownPdfPage / totalPages) * 100).round()
        : 0;

    final inner = ClipRRect(
      borderRadius: isWide ? OTRadius.cardBorder : BorderRadius.zero,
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
                  child: SegmentedButton<_InspectorTab>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: _InspectorTab.toc,
                        tooltip: 'Daftar Isi',
                        icon: Icon(
                          Icons.format_list_bulleted_rounded,
                          size: 18,
                        ),
                      ),
                      ButtonSegment(
                        value: _InspectorTab.search,
                        tooltip: 'Cari Isi',
                        icon: Icon(Icons.search_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: _InspectorTab.annotations,
                        tooltip: 'Catatan & Markah',
                        icon: Icon(Icons.edit_note_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: _InspectorTab.settings,
                        tooltip: 'Tampilan',
                        icon: Icon(Icons.tune_rounded, size: 18),
                      ),
                    ],
                    selected: {_inspectorTab},
                    onSelectionChanged: (s) => _openInspectorOrSheet(s.first),
                  ),
                ),
                const SizedBox(width: OTSpacing.xs),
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
                  bookId: widget.book.bookId,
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
                  engineMode: ReaderEngineMode.printedPdf,
                  hasReflow: false,
                  embedded: true,
                  onPrefsChanged: (next) => unawaited(_updatePrefs(next)),
                  onEngineChanged: (_) {},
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
                _lastScrollRatio = ratio;
                _scheduleScrollSave();
                final estPage = (1 + ratio * (total - 1)).round();
                if (estPage != _currentPdfPage) {
                  unawaited(_onPageChanged(estPage));
                }
              }
              return false;
            },
            child: ListView.builder(
              controller: _verticalController,
              cacheExtent: 600,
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
                          maximumDpi: 360,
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
                            maximumDpi: 360,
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
                                  maximumDpi: 360,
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
                        maximumDpi: 360,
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
}
