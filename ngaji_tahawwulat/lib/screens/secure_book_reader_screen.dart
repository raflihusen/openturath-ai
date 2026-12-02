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
import '../widgets/reader_overlays.dart';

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
  String _watermarkLabel = '';

  ReaderPreferences _prefs = const ReaderPreferences();
  ReaderEngineMode _engineMode = ReaderEngineMode.printedPdf;

  bool _loading = true;
  String? _errorMessage;
  bool _chromeVisible = true;
  int _currentPdfPage = 1;
  int? _jumpBackPdfPage;
  bool _isBookmarked = false;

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
    _initReader();
  }

  Future<void> _openAudioUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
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
                widget.book.bookId, widget.book.bookVersion);
        if (!await sample.exists()) {
          throw StateError('Berkas sampel gratis belum tersedia di perangkat.');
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
              'Berkas kitab terenkripsi belum diunduh ke ruang simpan lokal.');
        }

        final doc = await _vault.openEncryptedPdfDocument(
          otbookFile: otbFile,
          cekBytes: cek,
        );
        final toc = await _vault.readToc(otbookFile: otbFile, cekBytes: cek);
        // Muat indeks pencarian ke :memory: SQLite FTS5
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
      if (mounted) {
        setState(() {
          _prefs = loadedPrefs;
          _currentPdfPage = clampedStart;
          _isBookmarked = bmList.any((b) => b.pdfPage == clampedStart);
          _loading = false;
        });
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
    _singlePageController?.dispose();
    _spreadPageController?.dispose();
    _reflowPageController?.dispose();
    _verticalController.dispose();
    _reflowScrollController.dispose();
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

  Future<void> _onPageChanged(int pdfPage) async {
    final total = _pdfDoc?.pages.length ?? 1;
    final clamped = pdfPage.clamp(1, total);
    final bmList =
        await _progressService.loadBookmarks(bookId: widget.book.bookId);
    if (!mounted) return;
    setState(() {
      _currentPdfPage = clamped;
      _isBookmarked = bmList.any((b) => b.pdfPage == clamped);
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

  void _jumpToPdfPage(int targetPdfPage, {bool recordJumpBack = false}) {
    final total = _pdfDoc?.pages.length ?? 1;
    final clamped = targetPdfPage.clamp(1, total);
    if (recordJumpBack && clamped != _currentPdfPage) {
      _jumpBackPdfPage = _currentPdfPage;
    }
    _zoomController.value = Matrix4.identity();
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
    }
    unawaited(_onPageChanged(clamped));
  }

  Future<void> _updatePrefs(ReaderPreferences next) async {
    setState(() => _prefs = next);
    await _progressService.savePreferences(next);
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
    final nowBookmarked = !_isBookmarked;
    if (mounted) {
      setState(() => _isBookmarked = nowBookmarked);
      AppSnackBar.show(
        context,
        message: nowBookmarked
            ? 'Penanda halaman ${toArabicIndicDigits(bm.printedPage)} disimpan.'
            : 'Penanda halaman dihapus.',
      );
    }
  }

  Future<void> _openNoteDialog() async {
    final titleCtrl = TextEditingController(
      text: 'Hal. ${toArabicIndicDigits(widget.book.toPrintedPage(_currentPdfPage))} — ${_chapterForPage(_currentPdfPage)}',
    );
    final bodyCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Catat Faidah Halaman'),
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
              maxLines: 4,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Isi Faidah / Catatan Belajar',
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
        id: '${widget.book.bookId}_n_${DateTime.now().millisecondsSinceEpoch}',
        bookId: widget.book.bookId,
        bookTitle: widget.book.titleAr,
        pdfPage: _currentPdfPage,
        printedPage: widget.book.toPrintedPage(_currentPdfPage),
        chapterTitle: _chapterForPage(_currentPdfPage),
        title: titleCtrl.text.trim(),
        body: bodyCtrl.text.trim(),
        updatedAt: DateTime.now(),
      ));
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
            hintText: 'Contoh: 120 atau ١٢٠ (maks. ${widget.book.toPrintedPage(_pdfDoc?.pages.length ?? 1)})',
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

  void _openTocSheet() {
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
  }

  void _openSearchSheet() {
    if (widget.isSampleOnly || !_searchService.isReady) {
      AppSnackBar.show(
        context,
        message: widget.isSampleOnly
            ? 'Pencarian penuh tersedia pada edisi kitab lengkap.'
            : 'Indeks pencarian sedang disiapkan…',
      );
      return;
    }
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
  }

  void _openSettingsSheet() {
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
            if (mode == ReaderEngineMode.reflowText && _reflowPages.isNotEmpty) {
              _reflowPageController?.dispose();
              _reflowPageController = PageController(
                initialPage: _reflowIndexForPdfPage(_currentPdfPage),
              );
            } else if (mode == ReaderEngineMode.printedPdf) {
              _singlePageController?.dispose();
              _singlePageController =
                  PageController(initialPage: (_currentPdfPage - 1).clamp(0, 99999));
              _spreadPageController?.dispose();
              _spreadPageController = PageController(
                  initialPage: ((_currentPdfPage - 1) ~/ 2).clamp(0, 99999));
            }
            setState(() => _engineMode = mode);
          },
        ),
      ),
    );
  }

  void _toggleDoubleTapZoom() {
    final currentScale = _zoomController.value.getMaxScaleOnAxis();
    if (currentScale > 1.15) {
      _zoomController.value = Matrix4.identity();
    } else {
      _zoomController.value = Matrix4.identity()..scaleByDouble(1.85, 1.85, 1.0, 1.0);
    }
  }

  void _adjustZoom(double delta) {
    final current = _zoomController.value.getMaxScaleOnAxis();
    final next = (current + delta).clamp(1.0, 4.5);
    _zoomController.value = Matrix4.identity()..scaleByDouble(next, next, 1.0, 1.0);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final metaOrCtrl = HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    if (metaOrCtrl && key == LogicalKeyboardKey.keyF) {
      _openSearchSheet();
      return KeyEventResult.handled;
    }
    if (metaOrCtrl &&
        (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.add)) {
      _adjustZoom(0.35);
      return KeyEventResult.handled;
    }
    if (metaOrCtrl && key == LogicalKeyboardKey.minus) {
      _adjustZoom(-0.35);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      // Buku Arab RTL: panah kiri maju ke halaman berikutnya
      _jumpToPdfPage(_currentPdfPage + 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _jumpToPdfPage(_currentPdfPage - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (!_chromeVisible) {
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
        backgroundColor: OTColors.canvas(paperStyle.isDark),
        appBar: AppBar(title: Text(widget.book.titleId)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(OTSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 48,
                  color: OTColors.textSecondary(paperStyle.isDark),
                ),
                const SizedBox(height: OTSpacing.base),
                Text(
                  _errorMessage ?? 'Kitab belum dapat dibuka.',
                  textAlign: TextAlign.center,
                  style: OTTypography.body(
                    color: OTColors.textPrimary(paperStyle.isDark),
                  ),
                ),
                const SizedBox(height: OTSpacing.lg),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Kembali'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final totalPages = _pdfDoc!.pages.length;
    final printedPage = widget.book.toPrintedPage(_currentPdfPage);
    final totalPrinted = widget.book.toPrintedPage(totalPages);
    final matrix = ReaderPaperTheme.composePdfMatrix(
      paperStyle,
      _prefs.inkBoldness,
      highContrast: _prefs.highContrastInk,
    );

    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: paperStyle.background,
        body: ValueListenableBuilder<bool>(
          valueListenable: ScreenSecurityService.instance.isScreenCaptured,
          builder: (context, captured, _) {
            return Stack(
              children: [
                // ── 1. Kanvas Pembaca Utama (PDF Random-Access atau Teks Reflow) ──
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () =>
                        setState(() => _chromeVisible = !_chromeVisible),
                    onDoubleTap: _engineMode == ReaderEngineMode.printedPdf
                        ? _toggleDoubleTapZoom
                        : null,
                    child: _engineMode == ReaderEngineMode.reflowText &&
                            _reflowDoc != null
                        ? _buildReflowCanvas(paperStyle)
                        : _buildPdfCanvas(paperStyle, matrix),
                  ),
                ),

                // ── 2. Watermark Forensik 2 Lapis (Anti-Crop & Pelacakan Kamera) ──
                Positioned.fill(
                  child: ForensicWatermarkOverlay(
                    label: _watermarkLabel,
                    pageNumber: _currentPdfPage,
                    inkColor: paperStyle.ink,
                  ),
                ),

                // ── 3. Lapisan Redup Kecerahan Independen ──
                if (_prefs.brightnessOverlay > 0.01)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Container(
                        color: OTColors.shadow
                            .withValues(alpha: _prefs.brightnessOverlay),
                      ),
                    ),
                  ),

                // ── 4. Top Toolbar Chrome ──
                if (_chromeVisible)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      color: paperStyle.background.withValues(alpha: 0.94),
                      padding: EdgeInsets.only(
                        top: MediaQuery.of(context).padding.top + OTSpacing.xs,
                        left: OTSpacing.sm,
                        right: OTSpacing.sm,
                        bottom: OTSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Kembali',
                            color: paperStyle.ink,
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.book.titleAr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OTTypography.cardTitle(
                                      color: paperStyle.ink),
                                ),
                                Text(
                                  _chapterForPage(_currentPdfPage),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OTTypography.caption(
                                      color: paperStyle.secondaryInk),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Daftar Isi',
                            color: paperStyle.ink,
                            onPressed: _openTocSheet,
                            icon: const Icon(Icons.format_list_bulleted_rounded),
                          ),
                          if (widget.book.audioTracks.isNotEmpty)
                            IconButton(
                              tooltip: 'Audio Dars Kajian',
                              color: paperStyle.ink,
                              onPressed: _openAudioSheet,
                              icon: const Icon(Icons.headphones_rounded),
                            ),
                          IconButton(
                            tooltip: 'Cari Teks',
                            color: paperStyle.ink,
                            onPressed: _openSearchSheet,
                            icon: const Icon(Icons.search_rounded),
                          ),
                          IconButton(
                            tooltip: 'Penanda Halaman',
                            color: _isBookmarked
                                ? paperStyle.accentRed
                                : paperStyle.ink,
                            onPressed: _toggleBookmark,
                            icon: Icon(_isBookmarked
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_outline_rounded),
                          ),
                          IconButton(
                            tooltip: 'Catatan Halaman',
                            color: paperStyle.ink,
                            onPressed: _openNoteDialog,
                            icon: const Icon(Icons.edit_note_rounded),
                          ),
                          IconButton(
                            tooltip: 'Pengaturan Tampilan & Mode Malam',
                            color: paperStyle.ink,
                            onPressed: _openSettingsSheet,
                            icon: const Icon(Icons.tune_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),

                // ── 5. Pil Riwayat Lompatan ("Kembali ke hal. X") ──
                if (_chromeVisible && _jumpBackPdfPage != null)
                  Positioned(
                    bottom: 108,
                    left: OTSpacing.base,
                    child: ActionChip(
                      avatar: const Icon(Icons.undo_rounded, size: 16),
                      label: Text(
                        'Kembali ke hal. ${toArabicIndicDigits(widget.book.toPrintedPage(_jumpBackPdfPage!))}',
                      ),
                      onPressed: () {
                        final back = _jumpBackPdfPage!;
                        _jumpBackPdfPage = null;
                        _jumpToPdfPage(back);
                      },
                    ),
                  ),

                // ── 6. Bottom Scrubber RTL + Lompat Halaman ──
                if (_chromeVisible)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      color: paperStyle.background.withValues(alpha: 0.94),
                      padding: EdgeInsets.only(
                        left: OTSpacing.base,
                        right: OTSpacing.base,
                        top: OTSpacing.xs,
                        bottom:
                            MediaQuery.of(context).padding.bottom + OTSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(OTRadius.xs),
                            onTap: _openJumpPageDialog,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: OTSpacing.md,
                                  vertical: OTSpacing.xs),
                              decoration: BoxDecoration(
                                border: Border.all(
                                    color: paperStyle.secondaryInk
                                        .withValues(alpha: 0.35)),
                                borderRadius:
                                    BorderRadius.circular(OTRadius.xs),
                              ),
                              child: Text(
                                '${toArabicIndicDigits(printedPage)} / ${toArabicIndicDigits(totalPrinted)}',
                                style: OTTypography.captionMedium(
                                    color: paperStyle.ink),
                              ),
                            ),
                          ),
                          const SizedBox(width: OTSpacing.sm),
                          Expanded(
                            child: Directionality(
                              textDirection: TextDirection.rtl,
                              child: Slider(
                                value: _currentPdfPage
                                    .toDouble()
                                    .clamp(1, totalPages.toDouble()),
                                min: 1,
                                max: totalPages.toDouble().clamp(1, 99999),
                                onChanged: (v) => _jumpToPdfPage(v.round()),
                              ),
                            ),
                          ),
                          if (_engineMode == ReaderEngineMode.printedPdf) ...[
                            IconButton(
                              tooltip: 'Perkecil',
                              color: paperStyle.ink,
                              onPressed: () => _adjustZoom(-0.35),
                              icon: const Icon(Icons.zoom_out_rounded),
                            ),
                            IconButton(
                              tooltip: 'Perbesar',
                              color: paperStyle.ink,
                              onPressed: () => _adjustZoom(0.35),
                              icon: const Icon(Icons.zoom_in_rounded),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                // ── 7. Tirai Blur Monokrom jika Tangkap Layar iOS Aktif ──
                if (captured)
                  Positioned.fill(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: Container(
                        color: paperStyle.background.withValues(alpha: 0.92),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(OTSpacing.xl),
                        child: Text(
                          'Rekam layar terdeteksi. Konten kitab dilindungi.',
                          textAlign: TextAlign.center,
                          style: OTTypography.sectionTitle(
                              color: paperStyle.ink),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _wrapPdfVisualFilters(Widget child, List<double>? matrix) {
    Widget current = child;
    if (_prefs.autoCropMargin) {
      current = ClipRect(
        child: Transform.scale(
          scale: 1.18,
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

  Widget _buildPdfCanvas(ReaderPaperStyle paperStyle, List<double>? matrix) {
    final doc = _pdfDoc!;
    final total = doc.pages.length;

    switch (_prefs.layoutMode) {
      case ReaderLayoutMode.verticalScroll:
        return InteractiveViewer(
          transformationController: _zoomController,
          minScale: 1.0,
          maxScale: 5.0,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.maxScrollExtent > 0) {
                final ratio =
                    (n.metrics.pixels / n.metrics.maxScrollExtent).clamp(0.0, 1.0);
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
              itemBuilder: (ctx, idx) => Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.sm, vertical: OTSpacing.xs),
                child: AspectRatio(
                  aspectRatio: 17.0 / 24.0,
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
        );

      case ReaderLayoutMode.rtlTwoPageSpread:
        final spreadCount = (total + 1) ~/ 2;
        return InteractiveViewer(
          transformationController: _zoomController,
          minScale: 1.0,
          maxScale: 5.0,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: PageView.builder(
              controller: _spreadPageController,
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
          maxScale: 5.0,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: PageView.builder(
              controller: _singlePageController,
              itemCount: total,
              onPageChanged: (idx) => unawaited(_onPageChanged(idx + 1)),
              itemBuilder: (ctx, idx) => Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.xs, vertical: OTSpacing.lg),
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

  void _showFootnoteSheet(String fnId, ReaderPaperStyle paperStyle) {
    final text = _reflowDoc?.footnotes[fnId] ?? 'Catatan kaki tidak ditemukan.';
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
                'الحاشية ($fnId)',
                textDirection: TextDirection.rtl,
                style: OTTypography.sectionTitle(
                    color: OTColors.textPrimary(
                        Theme.of(ctx).brightness == Brightness.dark)),
              ),
              const SizedBox(height: OTSpacing.md),
              Directionality(
                textDirection: TextDirection.rtl,
                child: Text(
                  _formatReflowDisplayText(text),
                  style: ReaderPaperTheme.reflowStyle(
                    font: _prefs.reflowFont,
                    color: OTColors.textPrimary(
                        Theme.of(ctx).brightness == Brightness.dark),
                    scale: _prefs.reflowScale,
                    bold: _prefs.reflowBold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAudioSheet() {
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
                'Audio Kajian / Dars (${widget.book.audioTracks.length})',
                style: OTTypography.screenTitle(
                  color: OTColors.textPrimary(
                      Theme.of(ctx).brightness == Brightness.dark),
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.book.audioTracks.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final track = widget.book.audioTracks[i];
                    return ListTile(
                      leading: const Icon(Icons.play_circle_outline_rounded),
                      title: Text(track.title),
                      subtitle: Text(
                        track.speaker.isNotEmpty
                            ? track.speaker
                            : 'Hal. ${toArabicIndicDigits(widget.book.toPrintedPage(track.chapterPdfPage))}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (track.audioUrl.isNotEmpty)
                            IconButton(
                              tooltip: 'Putar Audio',
                              onPressed: () => _openAudioUrl(track.audioUrl),
                              icon: const Icon(Icons.volume_up_rounded),
                            ),
                          TextButton(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _jumpToPdfPage(track.chapterPdfPage,
                                  recordJumpBack: true);
                            },
                            child: const Text('Buka Bab'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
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
          final targetPdf = pages[idx].pdfPage;
          if (targetPdf != _currentPdfPage) {
            unawaited(_onPageChanged(targetPdf));
          }
        },
        itemBuilder: (ctx, pageIdx) {
          final pageGroup = pages[pageIdx];
          return SingleChildScrollView(
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + OTSpacing.xxl,
              bottom: OTSpacing.xxl,
              left: OTSpacing.lg,
              right: OTSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: OTSpacing.md),
                    padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.md, vertical: OTSpacing.xs),
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: paperStyle.secondaryInk.withValues(alpha: 0.3)),
                      borderRadius: BorderRadius.circular(OTRadius.xs),
                    ),
                    child: Text(
                      '— ص ${toArabicIndicDigits(pageGroup.printedPage)} —',
                      style: OTTypography.captionMedium(
                          color: paperStyle.secondaryInk),
                    ),
                  ),
                ),
                for (final blk in pageGroup.blocks)
                  if (blk.type == 'image') ...[
                    if (doc.imagesBase64[blk.imageSrc] != null)
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(vertical: OTSpacing.md),
                        child: ClipRRect(
                          borderRadius: OTRadius.cardBorder,
                          child: Image.memory(
                            base64Decode(doc.imagesBase64[blk.imageSrc]!),
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                  ] else if (blk.type == 'table' && blk.rows.isNotEmpty) ...[
                    Container(
                      margin:
                          const EdgeInsets.symmetric(vertical: OTSpacing.md),
                      padding: const EdgeInsets.all(OTSpacing.sm),
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: paperStyle.secondaryInk
                                .withValues(alpha: 0.3)),
                        borderRadius: BorderRadius.circular(OTRadius.xs),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final row in blk.rows)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: OTSpacing.xs),
                              child: Text(
                                _formatReflowDisplayText(row.join('  |  ')),
                                style: ReaderPaperTheme.reflowStyle(
                                  font: _prefs.reflowFont,
                                  color: paperStyle.ink,
                                  scale: _prefs.reflowScale,
                                  bold: _prefs.reflowBold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Padding(
                      padding: EdgeInsets.only(
                        top: blk.type == 'heading' ? OTSpacing.lg : OTSpacing.xs,
                        bottom: OTSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _formatReflowDisplayText(
                              blk.text.replaceAll(_footnoteRefRe, ''),
                            ),
                            style: ReaderPaperTheme.reflowStyle(
                              font: _prefs.reflowFont,
                              color: blk.type == 'heading' && blk.level <= 2
                                  ? paperStyle.accentRed
                                  : paperStyle.ink,
                              scale: _prefs.reflowScale,
                              bold: _prefs.reflowBold,
                              headingLevel:
                                  blk.type == 'heading' ? blk.level : 0,
                            ),
                          ),
                          if (blk.fnRefs.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: OTSpacing.xs),
                              child: Wrap(
                                spacing: OTSpacing.xs,
                                children: [
                                  for (final fnId in blk.fnRefs)
                                    ActionChip(
                                      label: Text('حاشية $fnId'),
                                      onPressed: () =>
                                          _showFootnoteSheet(fnId, paperStyle),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}
