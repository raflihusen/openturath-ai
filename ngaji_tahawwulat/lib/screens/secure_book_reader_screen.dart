import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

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
import '../core/localization.dart';
import '../core/reader_paper_theme.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/bundled_free_book_keys.dart';
import '../services/device_key_service.dart';
import '../services/maktabah_api_service.dart';
import '../services/offline_license_service.dart';
import '../services/otbook_crypto.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../services/scholar_workspace_service.dart';
import '../services/screen_security_service.dart';
import '../widgets/app_loader.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/reader_overlays.dart';

enum _InspectorTab { toc, thumbnails, search, annotations, settings }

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

class _SecureBookReaderScreenState extends State<SecureBookReaderScreen>
    with WidgetsBindingObserver {
  late final OtbookVaultService _vault =
      widget.vaultService ?? OtbookVaultService();
  late final OfflineLicenseService _licenseService =
      widget.licenseService ?? OfflineLicenseService();
  final ReadingProgressService _progressService = ReadingProgressService();
  final OtbookSearchService _searchService = OtbookSearchService();

  PdfDocument? _pdfDoc;
  List<TocEntry> _toc = const [];
  String _watermarkLabel = '';

  ReaderPreferences _prefs = const ReaderPreferences();

  bool _loading = true;
  bool _showLoaderCurtain = true;
  String? _errorMessage;
  bool _errorIsLicense = false;
  DateTime? _lastCanvasTapAt;
  bool _chromeBeforeFirstTap = true;
  bool _chromeVisible = true;
  int _currentPdfPage = 1;
  int? _scrubPage;
  int? _jumpBackPdfPage;
  bool _isBookmarked = false;

  bool get _isExclusiveProtected => BookSecurityPolicy.shouldBlockCapture(
        widget.book,
        isSampleOnly: widget.isSampleOnly,
      );
  bool get _shouldShowWatermark => BookSecurityPolicy.shouldShowWatermark(
        widget.book,
        isSampleOnly: widget.isSampleOnly,
      );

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
  final Set<int> _sessionReadPages = <int>{};

  PageController? _singlePageController;
  PageController? _spreadPageController;
  final GlobalKey _readerCanvasKey = GlobalKey();
  final ScrollController _verticalController = ScrollController();
  final TransformationController _zoomController = TransformationController();
  final FocusNode _keyboardFocus = FocusNode();
  Size? _lastScreenSize;
  DateTime? _suppressResizeEventsUntil;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _zoomController.addListener(_onZoomChanged);
    _initReader();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lastScreenSize ??= MediaQuery.maybeSizeOf(context);
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!mounted || _pdfDoc == null) return;
    final view = View.maybeOf(context);
    final nextSize = view != null ? view.physicalSize / view.devicePixelRatio : null;
    if (nextSize != null && _lastScreenSize != null && nextSize != _lastScreenSize) {
      final keepPage = _currentPdfPage;
      final keepRatio = _lastScrollRatio;
      _suppressResizeEventsUntil =
          DateTime.now().add(const Duration(milliseconds: 360));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pdfDoc == null) return;
        _syncActiveControllerToPage(
          keepPage,
          preferredVerticalRatio: keepRatio,
        );
      });
    }
    _lastScreenSize = nextSize;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isExclusiveProtected) {
      unawaited(_verifyRuntimeOnResume());
    }
  }

  Future<void> _verifyRuntimeOnResume() async {
    final ok = await ScreenSecurityService.instance.checkRuntimeIntegrity();
    if (!ok && mounted) {
      unawaited(_pdfDoc?.dispose());
      setState(() {
        _pdfDoc = null;
        _errorMessage = Loc.pick(
          'Lingkungan runtime tidak aman terdeteksi. Akses kitab eksklusif dikunci.',
          'Unsafe runtime environment detected. Exclusive book access is locked.',
          'تم رصد بيئة تشغيل غير آمنة. تم قفل الوصول إلى الكتاب الحصري.',
        );
      });
    }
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
      message: Loc.pick(
        'Catatan, markah, dan sorotan kitab disalin dalam format Markdown.',
        'Notes, bookmarks, and highlights copied as Markdown.',
        'تم نسخ الملاحظات والفواصل والتظليلات بصيغة Markdown.',
      ),
    );
  }

  Future<void> _initReader() async {
    if (_isExclusiveProtected) {
      final integrityOk =
          await ScreenSecurityService.instance.checkRuntimeIntegrity();
      if (!integrityOk) {
        if (mounted) {
          setState(() {
            _errorMessage = Loc.pick(
              'Lingkungan runtime tidak aman terdeteksi (debugger aktif).',
              'Unsafe runtime environment detected (active debugger).',
              'تم رصد بيئة تشغيل غير آمنة (منقّح أخطاء نشط).',
            );
            _loading = false;
            _showLoaderCurtain = false;
          });
        }
        return;
      }
      await ScreenSecurityService.instance.enableProtection();
    } else {
      await ScreenSecurityService.instance.disableProtection();
    }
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
            Loc.pick(
              'Berkas sampel gratis belum tersedia di perangkat.',
              'Free sample file is not available on this device yet.',
              'ملف العينة المجانية غير متوفر على هذا الجهاز بعد.',
            ),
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
        _watermarkLabel = _shouldShowWatermark
            ? Loc.pick(
                'Sampel Gratis · Maktabah Fikih Tahawwulat',
                'Free Sample · Maktabah Fikih Tahawwulat',
                'عينة مجانية · مكتبة فقه التحولات',
              )
            : '';
      } else {
        final check = await _licenseService.resolveBookLicense(
          book: widget.book,
          activeUserEmail:
              MaktabahApiService.instance.currentUserNotifier.value?.email,
        );
        if (!check.isValid) {
          _errorIsLicense = true;
          throw StateError(switch (check.status) {
            LicenseValidationStatus.missing => Loc.pick(
                'Lisensi offline belum diaktifkan untuk kitab ini.',
                'Offline license is not yet activated for this book.',
                'لم يتم تفعيل الترخيص المحلي لهذا الكتاب بعد.',
              ),
            LicenseValidationStatus.expired => Loc.pick(
                'Masa verifikasi offline habis. Hubungkan ke internet sebentar untuk memperbarui.',
                'Offline verification period expired. Reconnect briefly to renew.',
                'انتهت مدة التحقق المحلي؛ يُرجى الاتصال بالإنترنت للتجديد.',
              ),
            LicenseValidationStatus.clockRollback => Loc.pick(
                'Jam perangkat terdeteksi mundur. Periksa pengaturan waktu perangkat Anda.',
                'Device clock rollback detected. Check your system date and time.',
                'تم رصد تأخير في ساعة الجهاز؛ يرجى ضبط الوقت.',
              ),
            LicenseValidationStatus.deviceMismatch => Loc.pick(
                'Lisensi terikat ke perangkat lain.',
                'This license is bound to another device.',
                'الترخيص مرتبط بجهاز آخر.',
              ),
            _ => Loc.pick(
                'Lisensi kitab tidak valid atau rusak.',
                'Book license is invalid or corrupted.',
                'ترخيص الكتاب غير صالح.',
              ),
          });
        }
        _errorIsLicense = false;
        final cek = check.cekBytes!;
        // Watermark dimatikan bagi pembeli sah & kitab gratis
        _watermarkLabel = '';

        var otbFile = await _vault.ensureBookAvailable(widget.book);
        if (!await otbFile.exists()) {
          OtbookCrypto.zeroFill(cek);
          throw StateError(
            Loc.pick(
              'Berkas kitab belum tersimpan di perangkat ini.',
              'Book file has not been saved on this device yet.',
              'لم يتم تنزيل ملف الكتاب المشفر إلى التخزين المحلي بعد.',
            ),
          );
        }

        PdfDocument doc;
        List<TocEntry> toc;
        try {
          doc = await _vault.openEncryptedPdfDocument(
            otbookFile: otbFile,
            cekBytes: cek,
            isExclusive: _isExclusiveProtected,
          );
          toc = await _vault.readToc(otbookFile: otbFile, cekBytes: cek);
        } catch (openErr) {
          // Auto-heal berkas lama/korup di brankas lokal untuk kitab gratis bundel
          if (_vault.isBundledFreeBookAvailable(widget.book)) {
            await _licenseService.deleteLicense(
              widget.book.bookId,
              activeUserEmail:
                  MaktabahApiService.instance.currentUserNotifier.value?.email,
            );
            final fallbackCek = BundledFreeBookKeys.unwrapFreeBookCek(
              widget.book.bookId,
              bookVersion: widget.book.bookVersion,
            );
            otbFile = await _vault.repairLocalBook(widget.book);
            final retryCek = fallbackCek ?? cek;
            try {
              doc = await _vault.openEncryptedPdfDocument(
                otbookFile: otbFile,
                cekBytes: retryCek,
                isExclusive: _isExclusiveProtected,
              );
              toc = await _vault.readToc(otbookFile: otbFile, cekBytes: retryCek);
            } finally {
              if (fallbackCek != null) OtbookCrypto.zeroFill(fallbackCek);
            }
          } else {
            OtbookCrypto.zeroFill(cek);
            rethrow;
          }
        } finally {
          // Hapus CEK mentah dari RAM seketika setelah pdfKey dan TOC selesai dibaca
          OtbookCrypto.zeroFill(cek);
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
          _errorMessage = null;
          _loading = false;
        });
        if (loadedPrefs.layoutMode == ReaderLayoutMode.verticalScroll &&
            (_pendingInitialScrollRatio > 0.0 || clampedStart > 1)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _restoreVerticalScrollPosition(clampedStart, retriesLeft: 2);
          });
        }
      }
    } on DeviceKeyUnavailableException catch (e) {
      if (mounted) {
        setState(() {
          _prefs = loadedPrefs;
          _errorIsLicense = true;
          _errorMessage = e.message;
          _loading = false;
          _showLoaderCurtain = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final raw = MaktabahApiService.formatError(e);
        final isLicenseErr = _errorIsLicense ||
            raw.contains('Lisensi') ||
            raw.contains('license') ||
            raw.contains('الترخيص');
        final friendly = (raw.contains('SecretBox') ||
                raw.contains('InvalidTag') ||
                raw.contains('FormatException'))
            ? Loc.pick(
                'Salinan kitab di perangkat ini tidak utuh atau perlu diperbarui. Tekan tombol di bawah untuk mengunduh ulang.',
                'The local copy of this book appears incomplete. Tap below to re-download it.',
                'الملف المشفّر في الخزنة تالف أو غير متطابق؛ اضغط أدناه للإصلاح.',
              )
            : raw;
        setState(() {
          _prefs = loadedPrefs;
          _errorIsLicense = isLicenseErr;
          _errorMessage = friendly;
          _loading = false;
          _showLoaderCurtain = false;
        });
      }
    }
  }

  Future<void> _repairAndRetryOpen() async {
    setState(() {
      _loading = true;
      _errorIsLicense = false;
      _errorMessage = null;
    });
    try {
      await _vault.repairLocalBook(widget.book);
    } catch (_) {}
    await _initReader();
  }

  Future<void> _reactivateLicenseAndOpen() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await MaktabahApiService.instance.requestBookLicense(widget.book.bookId);
      _errorIsLicense = false;
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = MaktabahApiService.formatError(e);
          _loading = false;
        });
        return;
      }
    }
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
    final prev = ReadingProgressService.progressForSync(widget.book.bookId);
    final reachedEnd = total > 1 && (_currentPdfPage >= total || (_currentPdfPage / total) >= 0.98);
    final nowCompleted = (prev?.isCompleted == true) || reachedEnd;
    final completedAt = nowCompleted
        ? (prev?.completedAt ?? DateTime.now())
        : null;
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
      isCompleted: nowCompleted,
      completedAt: completedAt,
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
    WidgetsBinding.instance.removeObserver(this);
    _flushOnExit();
    _scrollSaveDebounce?.cancel();
    _zoomController.removeListener(_onZoomChanged);
    _singlePageController?.dispose();
    _spreadPageController?.dispose();
    _verticalController.dispose();
    _zoomController.dispose();
    _keyboardFocus.dispose();
    _searchService.dispose();
    unawaited(_pdfDoc?.dispose());
    _pdfDoc = null;
    unawaited(WakelockPlus.disable().catchError((_) {}));
    unawaited(ScreenSecurityService.instance.disableProtection());
    super.dispose();
  }

  String _chapterForPage(int pdfPage) {
    String chap = widget.book.titleAr;
    int? matchedPage;
    for (final e in _toc) {
      if (e.pdfPage <= pdfPage) {
        if (e.pdfPage == pdfPage && matchedPage == pdfPage) {
          // Saat beberapa subbab dimulai di halaman yang sama, pertahankan tajuk utama pertama
          continue;
        }
        chap = e.title;
        matchedPage = e.pdfPage;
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
    final suppressUntil = _suppressResizeEventsUntil;
    if (suppressUntil != null && DateTime.now().isBefore(suppressUntil)) {
      return;
    }
    final total = _pdfDoc?.pages.length ?? 1;
    final clamped = pdfPage.clamp(1, total);
    if (!mounted) return;
    setState(() {
      _currentPdfPage = clamped;
      _isBookmarked = _bookBookmarks.any((b) => b.pdfPage == clamped);
    });
    if (_sessionReadPages.add(clamped) && _sessionReadPages.length > 1) {
      unawaited(ScholarWorkspaceService.instance.recordPageRead(delta: 1));
    }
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
  /// mode layout atau saat jendela di-resize (perbaikan BUG #6).
  void _syncActiveControllerToPage(
    int targetPage, {
    double? preferredVerticalRatio,
  }) {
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
      final ratio = (preferredVerticalRatio != null &&
              preferredVerticalRatio > 0.0 &&
              preferredVerticalRatio <= 1.0)
          ? preferredVerticalRatio
          : (total <= 1 ? 0.0 : (clamped - 1) / (total - 1));
      if (maxExtent > 0) {
        _verticalController.jumpTo(maxExtent * ratio);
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
    PageController? oldSingle;
    PageController? oldSpread;
    if (layoutChanged) {
      _zoomController.value = Matrix4.identity();
      oldSingle = _singlePageController;
      oldSpread = _spreadPageController;
      _singlePageController = PageController(initialPage: pageToKeep - 1);
      _spreadPageController =
          PageController(initialPage: (pageToKeep - 1) ~/ 2);
    }
    setState(() => _prefs = next);
    if (layoutChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldSingle?.dispose();
        oldSpread?.dispose();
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
            ? Loc.pick(
                'Markah halaman ${bm.printedPage} disimpan.',
                'Bookmark for page ${bm.printedPage} saved.',
                'تم حفظ فاصل الصفحة ${toArabicIndicDigits(bm.printedPage)}.',
              )
            : Loc.pick(
                'Markah halaman dihapus.',
                'Bookmark removed.',
                'تمت إزالة الفاصل.',
              ),
      );
    }
  }

  Future<void> _openNoteDialog({BookPageNote? existing, String? initialBody}) async {
    final printed = widget.book.toPrintedPage(_currentPdfPage);
    final pagePrefix = Loc.isArabic
        ? 'ص ${toArabicIndicDigits(printed)}'
        : '${Loc.pick('Hal.', 'P.', 'ص')} $printed';
    final titleCtrl = TextEditingController(
      text: existing?.title ?? '$pagePrefix · ${_chapterForPage(_currentPdfPage)}',
    );
    final bodyCtrl = TextEditingController(
      text: existing?.body ?? initialBody ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null
              ? Loc.pick('Catat Faedah Halaman', 'Add Page Note', 'إضافة ملاحظة')
              : Loc.pick('Ubah Catatan', 'Edit Note', 'تعديل الملاحظة'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                labelText: Loc.pick(
                  'Judul Catatan',
                  'Note Title',
                  'عنوان الملاحظة',
                ),
              ),
            ),
            const SizedBox(height: OTSpacing.md),
            TextField(
              controller: bodyCtrl,
              maxLines: 5,
              autofocus: true,
              decoration: InputDecoration(
                labelText: Loc.pick(
                  'Isi Faedah / Catatan',
                  'Note Content',
                  'نص الملاحظة',
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(Loc.pick('Batal', 'Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(Loc.pick('Simpan', 'Save', 'حفظ')),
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
        AppSnackBar.show(
          context,
          message: Loc.pick('Catatan disimpan.', 'Note saved.', 'تم حفظ الملاحظة.'),
        );
      }
    }
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _openJumpPageDialog() async {
    final ctrl = TextEditingController();
    final maxPr = widget.book.toPrintedPage(_pdfDoc?.pages.length ?? 1);
    final target = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          Loc.pick(
            'Lompat ke Halaman Cetak',
            'Jump to Printed Page',
            'الانتقال إلى الصفحة',
          ),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: Loc.pick(
              'Contoh: 120 (maks. $maxPr)',
              'Example: 120 (max $maxPr)',
              'مثال: ١٢٠ (الحد ${toArabicIndicDigits(maxPr)})',
            ),
          ),
          onSubmitted: (v) =>
              Navigator.of(ctx).pop(parseFlexiblePageNumber(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(Loc.pick('Batal', 'Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop(parseFlexiblePageNumber(ctrl.text)),
            child: Text(Loc.pick('Buka', 'Go', 'انتقال')),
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
  bool get _isTabletWidth {
    final w = MediaQuery.of(context).size.width;
    return w >= 600 && w < 960;
  }

  Future<void>? _searchLoadFuture;

  Future<void> _ensureSearchIndexLoaded() async {
    if (_searchService.isReady) return;
    Future<void> loadTask() async {
      final check = await _licenseService.resolveBookLicense(
        book: widget.book,
        activeUserEmail:
            MaktabahApiService.instance.currentUserNotifier.value?.email,
      );
      if (!check.isValid || check.cekBytes == null) {
        throw StateError('Lisensi kitab belum tersedia.');
      }
      final cek = check.cekBytes!;
      try {
        await _searchService.loadBookIndex(
          vault: _vault,
          book: widget.book,
          cekBytes: cek,
          tocEntries: _toc,
        );
      } finally {
        OtbookCrypto.zeroFill(cek);
      }
    }

    final pending = _searchLoadFuture ??= loadTask();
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
        message: Loc.pick(
          'Pencarian penuh tersedia pada edisi kitab lengkap.',
          'Full search is available in the complete book edition.',
          'البحث الكامل متاح في النسخة الكاملة من الكتاب.',
        ),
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

    if (tab == _InspectorTab.settings && _isTabletWidth) {
      _openTabletSettingsPopover();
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
      case _InspectorTab.thumbnails:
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
          barrierColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
          builder: (ctx) => SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.56,
            child: StatefulBuilder(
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
          ),
        );
    }
  }

  void _openTabletSettingsPopover() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (ctx) => Align(
        alignment: AlignmentDirectional.topEnd,
        child: Padding(
          padding: const EdgeInsets.only(
            top: OTSpacing.massive,
            right: OTSpacing.base,
            left: OTSpacing.base,
          ),
          child: Material(
            color: OTColors.surface(dark),
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: OTRadius.dialogBorder,
              side: BorderSide(color: OTColors.border(dark)),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 360,
                maxHeight: MediaQuery.of(ctx).size.height * 0.68,
              ),
              child: StatefulBuilder(
                builder: (ctx, setPopoverState) => ReaderSettingsSheet(
                  prefs: _prefs,
                  engineMode: ReaderEngineMode.printedPdf,
                  hasReflow: false,
                  onPrefsChanged: (next) {
                    setPopoverState(() {});
                    unawaited(_updatePrefs(next));
                  },
                  onEngineChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openThumbnailsSheet() {
    unawaited(_openInspectorOrSheet(_InspectorTab.thumbnails));
  }

  Future<void> _openMatanSyarhLinkSheet() async {
    final link = MatanSyarhLinker.resolvePair(widget.book.bookId, _currentPdfPage);
    if (link == null || !mounted) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final snap = await MaktabahApiService.instance.loadCachedCatalog() ??
        await MaktabahApiService.instance.loadBundledCatalog();
    final targetBook = snap?.books
            .where((b) => b.bookId == link.targetBookId)
            .firstOrNull ??
        (link.targetBookId == MatanSyarhLinker.syarhId
            ? MaktabahBook.syarhAlUsusFallback
            : null);

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(OTSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Loc.pick(
                'Tautan Matan–Syarh',
                'Matan–Syarh Companion Link',
                'ربط المتن بالشرح',
              ),
              style: OTTypography.sectionTitle(color: primary),
            ),
            const SizedBox(height: OTSpacing.xs),
            Text(
              link.anchorLabel,
              style: OTTypography.bodyMedium(color: secondary),
            ),
            const SizedBox(height: OTSpacing.base),
            QuietSurfaceCard(
              padding: const EdgeInsets.all(OTSpacing.base),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      link.targetTitleAr,
                      style: OTTypography.arabicCardTitle(color: primary),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xxs),
                  Text(
                    '${link.targetTitleId} · ${Loc.pick('Perkiraan Hal.', 'Est. Page', 'صفحة تقريبية')} ${link.targetPdfPage}',
                    style: OTTypography.caption(color: secondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: OTSpacing.base),
            Wrap(
              spacing: OTSpacing.sm,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    if (targetBook == null) return;
                    final isVip = MaktabahApiService
                            .instance.currentUserNotifier.value?.isVip ==
                        true;
                    final canOpenDirectly =
                        targetBook.isFree || targetBook.isOwned || isVip;
                    if (canOpenDirectly) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SecureBookReaderScreen(
                            book: targetBook,
                            initialPdfPage: link.targetPdfPage,
                          ),
                        ),
                      );
                    } else {
                      Navigator.of(context).pushNamed(AppRoutes.subscription);
                    }
                  },
                  icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                  label: Text(
                    Loc.pick(
                      'Buka Pasangan Kitab',
                      'Open Companion Book',
                      'افتح الكتاب المقابل',
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(Loc.pick('Tutup', 'Close', 'إغلاق')),
                ),
              ],
            ),
          ],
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
    if ((HardwareKeyboard.instance.isMetaPressed &&
            HardwareKeyboard.instance.isControlPressed &&
            key == LogicalKeyboardKey.keyF) ||
        key == LogicalKeyboardKey.f11) {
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

    if (!_loading && (_errorMessage != null || _pdfDoc == null)) {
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
                    title: Loc.pick(
                      _errorIsLicense
                          ? 'Verifikasi lisensi diperlukan'
                          : 'Kitab belum dapat dibuka',
                      _errorIsLicense
                          ? 'License verification needed'
                          : 'Unable to open book',
                      _errorIsLicense
                          ? 'يلزم التحقق من الترخيص'
                          : 'تعذر فتح الكتاب',
                    ),
                    message: _errorMessage ??
                        Loc.pick(
                          'Terjadi gangguan memuat dokumen.',
                          'An error occurred loading the document.',
                          'حدث خطأ أثناء تحميل المستند.',
                        ),
                    actionLabel: _vault.isBundledFreeBookAvailable(widget.book)
                        ? Loc.pick(
                            'Perbaiki & Muat Ulang',
                            'Repair & Reload',
                            'إصلاح وإعادة التحميل',
                          )
                        : _errorIsLicense
                            ? Loc.pick(
                                'Aktifkan Ulang Lisensi',
                                'Reactivate License',
                                'إعادة تفعيل الترخيص',
                              )
                            : Loc.pick('Kembali', 'Back', 'رجوع'),
                    onAction: _vault.isBundledFreeBookAvailable(widget.book)
                        ? _repairAndRetryOpen
                        : _errorIsLicense
                            ? _reactivateLicenseAndOpen
                            : () => Navigator.of(context).pop(),
                  ),
                  if (_vault.isBundledFreeBookAvailable(widget.book) ||
                      _errorIsLicense) ...[
                    const SizedBox(height: OTSpacing.sm),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(Loc.pick('Kembali', 'Back', 'رجوع')),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final isWide = _isWideDesktop;
    final isPhone = MediaQuery.of(context).size.width < 600;
    final doc = _pdfDoc;

    Widget readerContent = const SizedBox.shrink();
    if (doc != null) {
      final totalPages = doc.pages.length;
      final shownPdfPage = _scrubPage ?? _currentPdfPage;
      final printedPage = widget.book.toPrintedPage(shownPdfPage);
      final chapterTitle = _chapterForPage(shownPdfPage);
      final chapterProg = _chapterProgressForPage(shownPdfPage);
      final colorMatrix = ReaderPaperTheme.composePdfMatrix(
        paperStyle,
        _prefs.inkBoldness,
        highContrast: _prefs.highContrastInk,
      );

      final readerCanvas = LayoutBuilder(
        builder: (canvasCtx, canvasBox) {
          final canvasWide = canvasBox.maxWidth >= 960;
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    final now = DateTime.now();
                    final prev = _lastCanvasTapAt;
                    _lastCanvasTapAt = now;
                    if (prev != null && now.difference(prev).inMilliseconds < 280) {
                      _lastCanvasTapAt = null;
                      _toggleDoubleTapZoom();
                      setState(() => _chromeVisible = _chromeBeforeFirstTap);
                      return;
                    }
                    _chromeBeforeFirstTap = _chromeVisible;
                    setState(() => _chromeVisible = !_chromeVisible);
                  },
                  child: _buildPdfCanvas(paperStyle, colorMatrix),
                ),
              ),

              if (_shouldShowWatermark && _watermarkLabel.isNotEmpty)
                Positioned.fill(
                  child: ForensicWatermarkOverlay(
                    label: _watermarkLabel,
                    pageNumber: _currentPdfPage,
                    inkColor: paperStyle.ink,
                  ),
                ),

              if (_prefs.brightnessOverlay > 0.01)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: OTColors.shadow
                          .withValues(alpha: _prefs.brightnessOverlay),
                    ),
                  ),
                ),

              if (canvasWide && !_chromeVisible)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 28,
                  child: MouseRegion(
                    opaque: false,
                    onEnter: (_) => setState(() => _chromeVisible = true),
                    child: const IgnorePointer(child: SizedBox.expand()),
                  ),
                ),

              if (canvasWide && !_chromeVisible)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: 28,
                  child: MouseRegion(
                    opaque: false,
                    onEnter: (_) => setState(() => _chromeVisible = true),
                    child: const IgnorePointer(child: SizedBox.expand()),
                  ),
                ),

              AnimatedPositioned(
                duration: OTMotion.resolve(context, OTMotion.normal),
                curve: Curves.easeOutCubic,
                top: _chromeVisible ? 0 : -116,
                left: 0,
                right: 0,
                child: _buildTopBar(paperStyle, chapterTitle, canvasWide, isPhone),
              ),

              AnimatedPositioned(
                duration: OTMotion.resolve(context, OTMotion.normal),
                curve: Curves.easeOutCubic,
                bottom: (_chromeVisible || _activeAudioTrack != null) ? 0 : -220,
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
                    if (_chromeVisible || _activeAudioTrack == null)
                      IgnorePointer(
                        ignoring: !_chromeVisible,
                        child: _buildBottomScrubber(
                          paperStyle: paperStyle,
                          shownPdfPage: shownPdfPage,
                          printedPage: printedPage,
                          totalPages: totalPages,
                          chapterTitle: chapterTitle,
                          chapterProg: chapterProg,
                          isPhone: isPhone,
                          isWideCanvas: canvasWide,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      );

      readerContent = Row(
        children: [
          Expanded(
            child: KeyedSubtree(
              key: _readerCanvasKey,
              child: readerCanvas,
            ),
          ),
          if (isWide && _inspectorOpen) _buildDesktopInspector(paperStyle),
        ],
      );
    }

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
          body: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedOpacity(
                opacity: _loading ? 0.0 : 1.0,
                duration: OTMotion.resolve(
                  context,
                  const Duration(milliseconds: 360),
                ),
                curve: Curves.easeOutCubic,
                child: readerContent,
              ),
              if (_isExclusiveProtected)
                ValueListenableBuilder<bool>(
                  valueListenable:
                      ScreenSecurityService.instance.isScreenCaptured,
                  builder: (context, captured, _) {
                    if (!captured) return const SizedBox.shrink();
                    final shieldDark =
                        Theme.of(context).brightness == Brightness.dark;
                    final shieldBg = OTColors.canvas(shieldDark);
                    final shieldInk = OTColors.textPrimary(shieldDark);
                    final shieldMuted = OTColors.textSecondary(shieldDark);
                    return Positioned.fill(
                      child: ColoredBox(
                        color: shieldBg,
                        child: SafeArea(
                          child: Stack(
                            children: [
                              PositionedDirectional(
                                top: OTSpacing.sm,
                                start: OTSpacing.sm,
                                child: TextButton.icon(
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: Icon(
                                    Icons.arrow_back_rounded,
                                    color: shieldInk,
                                    size: 20,
                                  ),
                                  label: Text(
                                    Loc.pick('Kembali', 'Back', 'رجوع'),
                                    style: OTTypography.bodyMedium(
                                      color: shieldInk,
                                    ),
                                  ),
                                ),
                              ),
                              Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 420),
                                  child: Padding(
                                    padding: const EdgeInsets.all(OTSpacing.xl),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.visibility_off_outlined,
                                          size: 42,
                                          color: shieldInk,
                                        ),
                                        const SizedBox(height: OTSpacing.base),
                                        Text(
                                          Loc.pick(
                                            'Konten Eksklusif Dilindungi',
                                            'Exclusive Content Protected',
                                            'المحتوى الخاص محميّ',
                                          ),
                                          textAlign: TextAlign.center,
                                          style: OTTypography.sectionTitle(
                                            color: shieldInk,
                                          ),
                                        ),
                                        const SizedBox(height: OTSpacing.xs),
                                        Text(
                                          Loc.pick(
                                            'Layar disembunyikan sementara saat tangkapan atau rekaman layar terdeteksi untuk menjaga amanah naskah edisi eksklusif.',
                                            'The page is temporarily hidden while screen capture or recording is detected to protect exclusive editions.',
                                            'تُخفى الصفحة مؤقتًا عند رصد التقاط أو تسجيل الشاشة حفظًا لأمانة الإصدار الخاص.',
                                          ),
                                          textAlign: TextAlign.center,
                                          style: OTTypography.body(
                                            color: shieldMuted,
                                          ),
                                        ),
                                        const SizedBox(height: OTSpacing.xl),
                                        Wrap(
                                          alignment: WrapAlignment.center,
                                          spacing: OTSpacing.sm,
                                          runSpacing: OTSpacing.sm,
                                          children: [
                                            FilledButton(
                                              onPressed: () =>
                                                  ScreenSecurityService.instance
                                                      .recheckCaptureState(),
                                              child: Text(
                                                Loc.pick(
                                                  'Lanjutkan Membaca',
                                                  'Resume Reading',
                                                  'متابعة القراءة',
                                                ),
                                              ),
                                            ),
                                            OutlinedButton(
                                              onPressed: () =>
                                                  Navigator.of(context).pop(),
                                              child: Text(
                                                Loc.pick(
                                                  'Kembali ke Maktabah',
                                                  'Back to Library',
                                                  'العودة للمكتبة',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              if (_showLoaderCurtain)
                IgnorePointer(
                  ignoring: !_loading,
                  child: AnimatedOpacity(
                    opacity: _loading ? 1.0 : 0.0,
                    duration: OTMotion.resolve(
                      context,
                      const Duration(milliseconds: 360),
                    ),
                    curve: Curves.easeOutCubic,
                    onEnd: () {
                      if (!_loading && mounted && _showLoaderCurtain) {
                        setState(() => _showLoaderCurtain = false);
                      }
                    },
                    child: AnimatedScale(
                      scale: _loading ? 1.0 : 1.025,
                      duration: OTMotion.resolve(
                        context,
                        const Duration(milliseconds: 380),
                      ),
                      curve: Curves.easeOutCubic,
                      child: AppLoader.fullscreen(
                        isComplete: !_loading && _pdfDoc != null,
                        title: widget.book.displayShortTitleId,
                        stages: [
                          Loc.pick(
                            'Membuka halaman kitab…',
                            'Opening book pages…',
                            'جارٍ فتح صفحات الكتاب…',
                          ),
                          Loc.pick(
                            'Menyiapkan halaman kitab…',
                            'Preparing book pages…',
                            'جارٍ تهيئة صفحات الكتاب…',
                          ),
                          Loc.pick(
                            'Memuat daftar isi & penanda…',
                            'Loading contents & bookmarks…',
                            'جارٍ تحميل الفهرس والعلامات…',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaperSwatchDot(
    ReaderPaperPreset preset,
    Color swatchBg,
    Color activeRingColor,
    String tooltip,
  ) {
    final active = _prefs.paperPreset == preset;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => unawaited(
          _updatePrefs(_prefs.copyWith(paperPreset: preset)),
        ),
        borderRadius: OTRadius.pillBorder,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: active
                  ? activeRingColor
                  : activeRingColor.withValues(alpha: 0.28),
              width: active ? 2.0 : 1.0,
            ),
          ),
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: swatchBg,
              shape: BoxShape.circle,
              border: Border.all(
                color: activeRingColor.withValues(alpha: 0.30),
                width: 0.8,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    ReaderPaperStyle paperStyle,
    String chapterTitle,
    bool isWide,
    bool isPhone,
  ) {
    final barBg = Color.alphaBlend(
      paperStyle.ink.withValues(alpha: paperStyle.isDark ? 0.05 : 0.02),
      paperStyle.background,
    ).withValues(alpha: 0.96);
    final barBorder = paperStyle.secondaryInk.withValues(alpha: 0.24);
    final ink = paperStyle.ink;
    final muted = paperStyle.secondaryInk;

    final nextLayout = switch (_prefs.layoutMode) {
      ReaderLayoutMode.rtlSinglePage => ReaderLayoutMode.verticalScroll,
      ReaderLayoutMode.verticalScroll => ReaderLayoutMode.rtlTwoPageSpread,
      ReaderLayoutMode.rtlTwoPageSpread => ReaderLayoutMode.rtlSinglePage,
    };
    final layoutIcon = switch (_prefs.layoutMode) {
      ReaderLayoutMode.rtlSinglePage => Icons.chrome_reader_mode_outlined,
      ReaderLayoutMode.verticalScroll => Icons.view_day_outlined,
      ReaderLayoutMode.rtlTwoPageSpread => Icons.auto_stories_outlined,
    };
    final layoutTip = switch (_prefs.layoutMode) {
      ReaderLayoutMode.rtlSinglePage => Loc.pick(
          'Mode: Halaman Tunggal (klik ganti)',
          'Mode: Single Page (tap to switch)',
          'الوضع: صفحة واحدة (انقر للتبديل)',
        ),
      ReaderLayoutMode.verticalScroll => Loc.pick(
          'Mode: Gulir Vertikal (klik ganti)',
          'Mode: Vertical Scroll (tap to switch)',
          'الوضع: تمرير عمودي (انقر للتبديل)',
        ),
      ReaderLayoutMode.rtlTwoPageSpread => Loc.pick(
          'Mode: 2 Halaman (klik ganti)',
          'Mode: 2-Page Spread (tap to switch)',
          'الوضع: صفحتان (انقر للتبديل)',
        ),
    };

    final inner = ClipRRect(
      borderRadius: isWide ? OTRadius.cardBorder : BorderRadius.zero,
      child: Container(
        decoration: BoxDecoration(
          color: barBg,
          borderRadius: isWide ? OTRadius.cardBorder : null,
          border: isWide
              ? Border.all(color: barBorder)
              : Border(
                  bottom: BorderSide(color: barBorder),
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
                  tooltip: Loc.pick('Kembali', 'Back', 'رجوع'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.arrow_back_rounded, color: ink),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => _openInspectorOrSheet(_InspectorTab.toc),
                    borderRadius: OTRadius.xsBorder,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.xs,
                        vertical: OTSpacing.xs,
                      ),
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: Text(
                          chapterTitle.isNotEmpty
                              ? chapterTitle
                              : widget.book.titleAr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: OTTypography.arabicCardTitle(color: ink)
                              .copyWith(fontSize: OTFontSize.s18, height: 1.35),
                        ),
                      ),
                    ),
                  ),
                ),
                if (isWide) ...[
                  const SizedBox(width: OTSpacing.xs),
                  _buildPaperSwatchDot(
                    ReaderPaperPreset.pureWhite,
                    ReaderPaperTheme.pureWhite.background,
                    ink,
                    Loc.pick('Halaman Putih', 'White Page', 'صفحة بيضاء'),
                  ),
                  const SizedBox(width: OTSpacing.xs),
                  _buildPaperSwatchDot(
                    ReaderPaperPreset.shamwaCream,
                    ReaderPaperTheme.shamwaCream.background,
                    ink,
                    Loc.pick('Halaman Krem', 'Cream Page', 'صفحة دافئة'),
                  ),
                  const SizedBox(width: OTSpacing.xs),
                  _buildPaperSwatchDot(
                    ReaderPaperPreset.smartDark,
                    ReaderPaperTheme.smartDark.background,
                    ink,
                    Loc.pick('Mode Malam', 'Night Mode', 'الوضع الليلي'),
                  ),
                  const SizedBox(width: OTSpacing.xs),
                  IconButton(
                    tooltip: layoutTip,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(
                      _updatePrefs(_prefs.copyWith(layoutMode: nextLayout)),
                    ),
                    icon: Icon(layoutIcon, size: 19, color: ink),
                  ),
                  Container(
                    width: 1,
                    height: 18,
                    margin:
                        const EdgeInsets.symmetric(horizontal: OTSpacing.xs),
                    color: muted.withValues(alpha: 0.28),
                  ),
                  IconButton(
                    tooltip: Loc.pick('Perkecil (-)', 'Zoom out (-)', 'تصغير (-)'),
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
                    tooltip: Loc.pick('Perbesar (+)', 'Zoom in (+)', 'تكبير (+)'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _adjustZoom(0.25),
                    icon: Icon(Icons.add_rounded, size: 18, color: ink),
                  ),
                  IconButton(
                    tooltip: _fitWidth
                        ? Loc.pick('Pas Halaman', 'Fit Page', 'ملاءمة الصفحة')
                        : Loc.pick('Pas Lebar', 'Fit Width', 'ملاءمة العرض'),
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
                    tooltip: Loc.pick('Audio Dars', 'Lesson Audio', 'الصوتيات'),
                    onPressed: _toggleAudioPlayer,
                    icon: Icon(
                      _activeAudioTrack != null
                          ? Icons.headphones_rounded
                          : Icons.headphones_outlined,
                      size: 20,
                      color:
                          _activeAudioTrack != null ? paperStyle.accentRed : ink,
                    ),
                  ),
                if (!isPhone) ...[
                  IconButton(
                    tooltip: Loc.pick(
                      'Ikhtisar Halaman',
                      'Page Thumbnails',
                      'استعراض الصفحات',
                    ),
                    onPressed: _openThumbnailsSheet,
                    icon: Icon(Icons.grid_view_rounded, size: 20, color: ink),
                  ),
                  IconButton(
                    tooltip: Loc.pick(
                      'Daftar Isi (T)',
                      'Table of Contents (T)',
                      'الفهرس (T)',
                    ),
                    onPressed: () => _openInspectorOrSheet(_InspectorTab.toc),
                    icon: Icon(
                      Icons.format_list_bulleted_rounded,
                      size: 20,
                      color: ink,
                    ),
                  ),
                ],
                IconButton(
                  tooltip: Loc.pick('Cari (F)', 'Search (F)', 'بحث (F)'),
                  onPressed: () => _openInspectorOrSheet(_InspectorTab.search),
                  icon: Icon(Icons.search_rounded, size: 20, color: ink),
                ),
                if (MatanSyarhLinker.isPairedBook(widget.book.bookId))
                  IconButton(
                    tooltip: Loc.pick(
                      'Tautan Matan–Syarh',
                      'Matan–Syarh Link',
                      'ربط المتن بالشرح',
                    ),
                    onPressed: _openMatanSyarhLinkSheet,
                    icon: Icon(Icons.compare_arrows_rounded, size: 20, color: ink),
                  ),
                IconButton(
                  tooltip: _isBookmarked
                      ? Loc.pick(
                          'Hapus Markah (B)',
                          'Remove Bookmark (B)',
                          'إزالة الفاصل (B)',
                        )
                      : Loc.pick('Markah (B)', 'Bookmark (B)', 'إضافة فاصل (B)'),
                  onPressed: _toggleBookmark,
                  icon: Icon(
                    _isBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 20,
                    color: _isBookmarked ? paperStyle.accentRed : ink,
                  ),
                ),
                if (!isPhone) ...[
                  IconButton(
                    tooltip: Loc.pick(
                      'Markah & Catatan',
                      'Bookmarks & Notes',
                      'الفواصل والملاحظات',
                    ),
                    onPressed: () =>
                        _openInspectorOrSheet(_InspectorTab.annotations),
                    icon: Icon(Icons.edit_note_rounded, size: 20, color: ink),
                  ),
                  IconButton(
                    tooltip: Loc.pick(
                      'Tampilan & Kertas',
                      'Display & Paper',
                      'العرض والورق',
                    ),
                    onPressed: () =>
                        _openInspectorOrSheet(_InspectorTab.settings),
                    icon: Icon(Icons.tune_rounded, size: 20, color: ink),
                  ),
                ],
                if (isWide)
                  IconButton(
                    tooltip: Loc.pick(
                      'Mode Fokus Zen (⌃⌘F)',
                      'Zen Focus Mode (⌃⌘F)',
                      'وضع القراءة المركّزة',
                    ),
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

  Widget _buildPhoneDockAction({
    required IconData icon,
    required String label,
    required Color ink,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.xsBorder,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.sm,
          vertical: OTSpacing.xs,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: ink),
            const SizedBox(height: OTSpacing.xxs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OTTypography.caption(color: ink),
            ),
          ],
        ),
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
    required bool isPhone,
    bool? isWideCanvas,
  }) {
    final isWide = isWideCanvas ?? _isWideDesktop;
    final uiDark = paperStyle.isDark;
    final barBg = Color.alphaBlend(
      paperStyle.ink.withValues(alpha: paperStyle.isDark ? 0.06 : 0.025),
      paperStyle.background,
    ).withValues(alpha: 0.97);
    final barBorder = paperStyle.secondaryInk.withValues(alpha: 0.24);
    final pillBg = Color.alphaBlend(
      paperStyle.ink.withValues(alpha: paperStyle.isDark ? 0.10 : 0.055),
      paperStyle.background,
    );
    final ink = paperStyle.ink;
    final muted = paperStyle.secondaryInk;
    final pct = totalPages > 0
        ? ((shownPdfPage / totalPages) * 100).round().clamp(1, 100)
        : 0;

    final hasPrintedOffset = printedPage != shownPdfPage;
    final primaryPageLabel = Loc.isArabic
        ? 'ص ${toArabicIndicDigits(printedPage)} / ${toArabicIndicDigits(totalPages)}'
        : '${Loc.pick('Hal.', 'P.', 'ص')} $printedPage / $totalPages';
    final pdfSubLabel = hasPrintedOffset
        ? (Loc.isArabic
            ? 'ملف ${toArabicIndicDigits(shownPdfPage)}'
            : 'PDF $shownPdfPage')
        : null;
    final pctLabel =
        Loc.isArabic ? '${toArabicIndicDigits(pct)}٪' : '$pct%';
    final startCap = Loc.isArabic ? toArabicIndicDigits(1) : '1';
    final endCap =
        Loc.isArabic ? toArabicIndicDigits(totalPages) : '$totalPages';
    final pillRadius = OTRadius.heroBorder;
    final isScrubbing = _scrubPage != null;

    final dockCard = Container(
      decoration: BoxDecoration(
        color: barBg,
        borderRadius: isWide ? pillRadius : null,
        border: isWide
            ? Border.all(color: barBorder)
            : Border(top: BorderSide(color: barBorder)),
        boxShadow: isWide
            ? [
                BoxShadow(
                  color: OTColors.shadow.withValues(alpha: uiDark ? 0.38 : 0.09),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: isWide ? pillRadius : BorderRadius.zero,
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
                // Baris informasi ringkas: lencana halaman (ketuk untuk lompat),
                // nama bab aktif yang selalu terlihat, dan persentase bacaan.
                Row(
                  children: [
                    Tooltip(
                      message: Loc.pick(
                        'Ketuk untuk lompat ke halaman',
                        'Tap to jump to page',
                        'اضغط للانتقال إلى صفحة',
                      ),
                      child: InkWell(
                        onTap: _openJumpPageDialog,
                        borderRadius: OTRadius.pillBorder,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OTSpacing.sm,
                            vertical: OTSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: pillBg,
                            borderRadius: OTRadius.pillBorder,
                            border: Border.all(
                              color: OTColors.borderSubtle(uiDark),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                primaryPageLabel,
                                style: OTTypography.numeric(
                                  OTTypography.captionMedium(color: ink),
                                ),
                              ),
                              if (pdfSubLabel != null) ...[
                                const SizedBox(width: OTSpacing.xs),
                                Text(
                                  '· $pdfSubLabel',
                                  style: OTTypography.numeric(
                                    OTTypography.caption(color: muted),
                                  ),
                                ),
                              ],
                              const SizedBox(width: OTSpacing.xs),
                              Icon(
                                Icons.unfold_more_rounded,
                                size: 14,
                                color: muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OTSpacing.sm),
                    Expanded(
                      child: chapterTitle.isNotEmpty
                          ? Directionality(
                              textDirection: TextDirection.rtl,
                              child: Text(
                                chapterTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.start,
                                style: OTTypography.captionMedium(color: muted),
                              ),
                            )
                          : (chapterProg != null
                              ? Text(
                                  Loc.pick(
                                    'Bab ${chapterProg.current} dari ${chapterProg.total}',
                                    'Ch. ${chapterProg.current} of ${chapterProg.total}',
                                    'الباب ${toArabicIndicDigits(chapterProg.current)} من ${toArabicIndicDigits(chapterProg.total)}',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OTTypography.caption(color: muted),
                                )
                              : const SizedBox.shrink()),
                    ),
                    if (_jumpBackPdfPage != null) ...[
                      const SizedBox(width: OTSpacing.xs),
                      TextButton.icon(
                        onPressed: () {
                          final back = _jumpBackPdfPage!;
                          setState(() => _jumpBackPdfPage = null);
                          _jumpToPdfPage(back);
                        },
                        icon: const Icon(Icons.undo_rounded, size: 14),
                        label: Text(
                          Loc.isArabic
                              ? 'ص ${toArabicIndicDigits(_jumpBackPdfPage!)}'
                              : '${Loc.pick('Hal.', 'P.', 'ص')} $_jumpBackPdfPage',
                          style: OTTypography.captionMedium(color: ink),
                        ),
                      ),
                    ],
                    const SizedBox(width: OTSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: OTColors.accent(uiDark),
                        borderRadius: OTRadius.pillBorder,
                      ),
                      child: Text(
                        pctLabel,
                        style: OTTypography.numeric(
                          OTTypography.captionMedium(
                            color: OTColors.onAccent(uiDark),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // Bilah geser RTL kitab Arab: kanan = awal (1) & mundur,
                // kiri = akhir (N) & maju. Ikon panah selaras arah baca.
                if (totalPages > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: OTSpacing.xs),
                    child: Directionality(
                      textDirection: TextDirection.rtl,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: Loc.pick(
                              'Halaman Sebelumnya',
                              'Previous Page',
                              'الصفحة السابقة',
                            ),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            iconSize: 20,
                            color: shownPdfPage > 1
                                ? ink
                                : muted.withValues(alpha: 0.32),
                            onPressed: shownPdfPage > 1
                                ? () => _jumpToPdfPage(shownPdfPage - 1)
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              end: OTSpacing.xs,
                            ),
                            child: Text(
                              startCap,
                              style: OTTypography.numeric(
                                OTTypography.caption(color: muted),
                              ),
                            ),
                          ),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: OTColors.accent(uiDark),
                                inactiveTrackColor: OTColors.border(uiDark)
                                    .withValues(alpha: 0.65),
                                thumbColor: OTColors.accent(uiDark),
                                overlayColor: OTColors.accent(uiDark)
                                    .withValues(alpha: 0.14),
                                trackHeight: 5.0,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 7.5,
                                  elevation: 2.0,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 15.0,
                                ),
                                trackShape: const RoundedRectSliderTrackShape(),
                              ),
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
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: OTSpacing.xs,
                            ),
                            child: Text(
                              endCap,
                              style: OTTypography.numeric(
                                OTTypography.caption(color: muted),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: Loc.pick(
                              'Halaman Berikutnya',
                              'Next Page',
                              'الصفحة التالية',
                            ),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            iconSize: 20,
                            color: shownPdfPage < totalPages
                                ? ink
                                : muted.withValues(alpha: 0.32),
                            onPressed: shownPdfPage < totalPages
                                ? () => _jumpToPdfPage(shownPdfPage + 1)
                                : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (isPhone) ...[
                  Divider(height: 1, color: muted.withValues(alpha: 0.16)),
                  const SizedBox(height: OTSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildPhoneDockAction(
                        icon: Icons.format_list_bulleted_rounded,
                        label: Loc.pick('Daftar Isi', 'Contents', 'الفهرس'),
                        ink: ink,
                        onTap: () => _openInspectorOrSheet(_InspectorTab.toc),
                      ),
                      _buildPhoneDockAction(
                        icon: Icons.grid_view_rounded,
                        label: Loc.pick('Ikhtisar', 'Pages', 'الصفحات'),
                        ink: ink,
                        onTap: _openThumbnailsSheet,
                      ),
                      _buildPhoneDockAction(
                        icon: Icons.edit_note_rounded,
                        label: Loc.pick('Catatan', 'Notes', 'ملاحظات'),
                        ink: ink,
                        onTap: () =>
                            _openInspectorOrSheet(_InspectorTab.annotations),
                      ),
                      _buildPhoneDockAction(
                        icon: Icons.tune_rounded,
                        label: Loc.pick('Tampilan', 'Display', 'العرض'),
                        ink: ink,
                        onTap: () =>
                            _openInspectorOrSheet(_InspectorTab.settings),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    final wrapped = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Gelembung pratinjau langsung saat pengguna menggeser bilah halaman
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          child: isScrubbing
              ? Padding(
                  key: const ValueKey('scrub-preview'),
                  padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.base,
                      vertical: OTSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: OTColors.accent(uiDark),
                      borderRadius: OTRadius.cardBorder,
                      boxShadow: [
                        BoxShadow(
                          color: OTColors.shadow
                              .withValues(alpha: uiDark ? 0.45 : 0.18),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              primaryPageLabel,
                              style: OTTypography.numeric(
                                OTTypography.cardTitle(
                                  color: OTColors.onAccent(uiDark),
                                ),
                              ),
                            ),
                            const SizedBox(width: OTSpacing.sm),
                            Text(
                              '· $pctLabel',
                              style: OTTypography.numeric(
                                OTTypography.captionMedium(
                                  color: OTColors.onAccent(uiDark)
                                      .withValues(alpha: 0.78),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (chapterTitle.isNotEmpty) ...[
                          const SizedBox(height: OTSpacing.xxs),
                          Directionality(
                            textDirection: TextDirection.rtl,
                            child: Text(
                              chapterTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: OTTypography.caption(
                                color: OTColors.onAccent(uiDark)
                                    .withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('scrub-idle')),
        ),
        dockCard,
      ],
    );

    if (!isWide) return wrapped;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OTSpacing.base,
        0,
        OTSpacing.base,
        OTSpacing.md,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: wrapped,
      ),
    );
  }

  /// Panel Side Inspector tersemat untuk Desktop (`348px`) — 5 tab termasuk Ikhtisar Halaman.
  Widget _buildDesktopInspector(ReaderPaperStyle paperStyle) {
    final dark = paperStyle.isDark;
    final doc = _pdfDoc;
    final panelBg = Color.alphaBlend(
      paperStyle.ink.withValues(alpha: 0.025),
      paperStyle.background,
    );
    return Container(
      width: 348,
      decoration: BoxDecoration(
        color: panelBg,
        border: BorderDirectional(
          start: BorderSide(
            color: paperStyle.secondaryInk.withValues(alpha: 0.22),
          ),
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
                    segments: [
                      ButtonSegment(
                        value: _InspectorTab.toc,
                        tooltip: Loc.pick('Daftar Isi', 'Contents', 'الفهرس'),
                        icon: const Icon(
                          Icons.format_list_bulleted_rounded,
                          size: 18,
                        ),
                      ),
                      ButtonSegment(
                        value: _InspectorTab.thumbnails,
                        tooltip: Loc.pick('Ikhtisar Halaman', 'Thumbnails', 'المصغّرات'),
                        icon: const Icon(Icons.grid_view_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: _InspectorTab.search,
                        tooltip: Loc.pick('Cari Isi', 'Search Book', 'بحث في الكتاب'),
                        icon: const Icon(Icons.search_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: _InspectorTab.annotations,
                        tooltip: Loc.pick('Catatan & Markah', 'Notes & Marks', 'الملاحظات'),
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: _InspectorTab.settings,
                        tooltip: Loc.pick('Tampilan', 'Appearance', 'المظهر'),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                      ),
                    ],
                    selected: {_inspectorTab},
                    onSelectionChanged: (s) => _openInspectorOrSheet(s.first),
                  ),
                ),
                const SizedBox(width: OTSpacing.xs),
                IconButton(
                  tooltip: Loc.pick('Tutup panel', 'Close panel', 'إغلاق اللوحة'),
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
              _InspectorTab.thumbnails => doc != null
                  ? ReaderThumbnailGridSheet(
                      document: doc,
                      book: widget.book,
                      currentPdfPage: _currentPdfPage,
                      embedded: true,
                      onSelectPage: (p) =>
                          _jumpToPdfPage(p, recordJumpBack: true),
                    )
                  : const SizedBox.shrink(),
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

  Widget _buildHighResPdfPage(
    PdfDocument doc,
    int pageNumber,
    List<double>? matrix,
  ) {
    final zoomTier =
        _zoomScale <= 1.25 ? 1.5 : (_zoomScale <= 2.25 ? 2.6 : 4.0);
    return _wrapPdfVisualFilters(
      PdfPageView(
        document: doc,
        pageNumber: pageNumber,
        maximumDpi: 600,
        pageSizeCallback: (size, page) {
          final baseScale =
              math.min(size.width / page.width, size.height / page.height);
          final targetScale = math.min(600.0 / 72.0, baseScale * zoomTier);
          return Size(page.width * targetScale, page.height * targetScale);
        },
        decoration: const BoxDecoration(),
        backgroundColor: Colors.transparent,
      ),
      matrix,
    );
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
              final suppressUntil = _suppressResizeEventsUntil;
              if (suppressUntil != null &&
                  DateTime.now().isBefore(suppressUntil)) {
                return false;
              }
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
              key: PageStorageKey('vertical_${widget.book.bookId}'),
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
                      child: _buildHighResPdfPage(doc, idx + 1, matrix),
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
              key: PageStorageKey('spread_${widget.book.bookId}'),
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
                        child: _buildHighResPdfPage(doc, firstPage, matrix),
                      ),
                      const SizedBox(width: OTSpacing.sm),
                      Expanded(
                        child: secondPage <= total
                            ? _buildHighResPdfPage(doc, secondPage, matrix)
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
              key: PageStorageKey('single_${widget.book.bookId}'),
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
                    child: _buildHighResPdfPage(doc, idx + 1, matrix),
                  ),
                ),
              ),
            ),
          ),
        );
    }
  }
}
