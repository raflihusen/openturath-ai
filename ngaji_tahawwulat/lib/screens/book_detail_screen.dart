import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/offline_license_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/payment_service.dart';
import '../services/reading_progress_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/book_detail_parts.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/payment_checkout_sheet.dart';
import '../widgets/payment_success_dialog.dart';
import '../widgets/redeem_code_sheet.dart';
import 'secure_book_reader_screen.dart';

enum _SynopsisLang { id, ar }

class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({super.key, required this.book});
  final MaktabahBook book;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  final OtbookVaultService _vault = OtbookVaultService();
  final PaymentService _paymentService = PaymentService();
  final ReadingProgressService _progressService = ReadingProgressService();

  late MaktabahBook _book = widget.book;
  BookReadingProgress? _bookProgress;
  late _SynopsisLang _lang =
      Loc.isArabic && widget.book.synopsisAr.trim().isNotEmpty
          ? _SynopsisLang.ar
          : _SynopsisLang.id;
  bool _isVip = false;
  bool _isDownloaded = false;
  bool _refreshing = false;
  bool _downloading = false;
  bool _downloadingSample = false;
  double _downloadProgress = 0.0;
  bool _purchasing = false;
  String? _syncError;
  List<TocEntry> _tocEntries = const [];
  bool _loadingToc = false;
  String _tocFilter = '';
  bool _showAllToc = false;

  @override
  void initState() {
    super.initState();
    MaktabahApiService.instance.currentUserNotifier
        .addListener(_onSessionChanged);
    _refreshStatus();
    _loadToc();
  }

  @override
  void dispose() {
    MaktabahApiService.instance.currentUserNotifier
        .removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final latest = MaktabahApiService.instance.currentUserNotifier.value;
    if (latest == null) {
      setState(() {
        _isVip = false;
        if (!_book.isFree) {
          _book = _book.copyWith(isOwned: false);
        }
      });
    }
    unawaited(_refreshStatus());
  }

  Future<void> _loadToc() async {
    try {
      List<TocEntry> entries = const [];
      // 1. Baca TOC offline jika kitab sudah tersedia (termasuk 43 kitab gratis bawaan)
      try {
        final hasReady = await _vault.hasBookReadyOffline(_book);
        if (hasReady) {
          final lic = await OfflineLicenseService().resolveBookLicense(
            book: _book,
            activeUserEmail:
                MaktabahApiService.instance.currentUserNotifier.value?.email,
          );
          if (lic.isValid && lic.cekBytes != null) {
            final otb = await _vault.ensureBookAvailable(_book);
            if (await otb.exists()) {
              entries = await _vault.readToc(otbookFile: otb, cekBytes: lic.cekBytes!);
            }
            lic.cekBytes!.fillRange(0, lic.cekBytes!.length, 0);
          }
        }
      } catch (_) {}

      // 2. Fallback ke TOC terverifikasi OTA dari server bila belum diunduh
      if (entries.isEmpty) {
        entries = await MaktabahApiService.instance.fetchBookToc(
          _book.bookId,
          bookVersion: _book.bookVersion,
          vault: _vault,
        );
      }

      if (!mounted) return;
      setState(() {
        _tocEntries = entries;
        _loadingToc = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingToc = false);
    }
  }

  Future<void> _refreshStatus({bool showSpinner = false}) async {
    if (showSpinner) {
      setState(() {
        _refreshing = true;
        _syncError = null;
      });
    }
    if (_vault.isBundledFreeBookAvailable(_book)) {
      _isDownloaded = true;
    }
    try {
      MaktabahSessionUser? user;
      try {
        user = await MaktabahApiService.instance.restoreCachedUser();
      } catch (_) {}
      final licSvc = OfflineLicenseService();
      StoredBookLicense? preLic;
      if (!_book.isFree) {
        try {
          preLic = await licSvc.getStoredLicense(
            _book.bookId,
            activeUserEmail: user?.email,
          );
        } catch (_) {}
      }
      if (mounted &&
          await _vault.hasVerifiedLocalBook(
            _book,
            expectedSha256: preLic?.otbookSha256,
          )) {
        setState(() {
          _isVip = user?.isVip == true;
          _isDownloaded = true;
        });
      }
      final catalog = await MaktabahApiService.instance.fetchCatalog();
      final updated = catalog.books.firstWhere(
        (b) => b.bookId == _book.bookId,
        orElse: () => _book,
      );
      var hasFile = false;
      try {
        StoredBookLicense? updatedLic = preLic;
        if (!updated.isFree && updatedLic == null) {
          updatedLic = await licSvc.getStoredLicense(
            updated.bookId,
            activeUserEmail: user?.email,
          );
        }
        hasFile = await _vault.hasVerifiedLocalBook(
          updated,
          expectedSha256: updatedLic?.otbookSha256,
        );
      } catch (_) {}
      BookReadingProgress? prog =
          ReadingProgressService.progressForSync(updated.bookId);
      try {
        final allProg = await _progressService.loadAllProgress();
        prog = allProg[updated.bookId] ?? prog;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _book = updated;
        _isVip = user?.isVip == true;
        _isDownloaded = hasFile;
        _bookProgress = prog;
        _refreshing = false;
        _syncError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _refreshing = false;
        _syncError = Loc.pick(
          'Status lisensi belum tersinkronisasi.',
          'License status not yet synchronized.',
          'لم تتم مزامنة حالة الترخيص بعد.',
        );
      });
    }
  }

  bool get _hasAccess => _book.isOwned || _book.isFree || _isVip;

  Future<void> _readSample() async {
    if (_book.sampleUrl.isEmpty) {
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Sampel PDF belum tersedia untuk kitab ini.',
          'Sample PDF is not available yet for this book.',
          'نموذج القراءة غير متاح حاليًا لهذا الكتاب.',
        ),
      );
      return;
    }
    setState(() => _downloadingSample = true);
    try {
      final sampleFile = await _vault.ensureSamplePdfAvailable(_book);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SecureBookReaderScreen(
            book: _book,
            isSampleOnly: true,
            sampleFile: sampleFile,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: Loc.pick(
            'Gagal mengunduh sampel gratis.',
            'Failed to download free sample.',
            'فشل تنزيل العينة المجانية.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingSample = false);
    }
  }

  Future<void> _downloadAndRead() async {
    if (_isDownloaded) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SecureBookReaderScreen(book: _book)),
      );
      unawaited(_refreshStatus());
      return;
    }

    setState(() {
      _downloading = true;
      _downloadProgress = 0.0;
    });
    try {
      await MaktabahApiService.instance.downloadAndActivateBook(
        book: _book,
        vault: _vault,
        onProgress: (received, total) {
          if (mounted && total > 0) {
            setState(() => _downloadProgress = received / total);
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _isDownloaded = true;
        _downloading = false;
      });
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SecureBookReaderScreen(book: _book)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _downloading = false);
      AppSnackBar.show(
        context,
        message: MaktabahApiService.formatError(
          e,
          fallback: Loc.pick(
            'Unduhan atau aktivasi lisensi belum berhasil.',
            'Download or license activation was not successful.',
            'تعذّر تنزيل الكتاب أو تفعيل الترخيص.',
          ),
        ),
      );
    }
  }

  Future<void> _buyBook() async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (user == null || user.email.isEmpty) {
      if (mounted) Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    setState(() => _purchasing = true);
    try {
      final session = await _paymentService.createCheckoutSession(
        itemType: 'book',
        itemId: _book.bookId,
        name: user.name,
      );
      if (!mounted) return;
      final paid = await PaymentCheckoutSheet.show(
        context,
        paymentUrl: session['paymentUrl'].toString(),
        invoiceNumber: session['invoiceNumber'].toString(),
        trxId: session['trxId']?.toString(),
        planTitle: Loc.isArabic ? _book.titleAr : _book.titleId,
        amount: _book.priceIdr,
        regularAmount: _book.regularPriceIdr,
      );
      if (paid == true && mounted) {
        await _refreshStatus();
        if (!mounted) return;
        await PaymentSuccessDialog.show(
          context,
          title: Loc.pick(
            'Kitab Berhasil Diaktifkan',
            'Book Activated Successfully',
            'تم تفعيل الكتاب بنجاح',
          ),
          subtitle: Loc.isArabic ? _book.titleAr : _book.titleId,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: Loc.pick(
            'Belum dapat memulai pembayaran saat ini.',
            'Unable to start checkout right now.',
            'تعذر بدء الدفع حاليًا.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _purchasing = false);
    }
  }

  Future<void> _openRedeemCode() async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (!mounted) return;
    if (user == null || user.email.isEmpty) {
      AppSnackBar.show(
        context,
        message: Loc.tr('redeemSignInFirst'),
      );
      await Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    await RedeemCodeSheet.show(
      context,
      onSuccess: _refreshStatus,
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(
        backgroundColor: OTColors.canvas(dark),
        title: Text(
          Loc.isArabic
              ? _book.titleAr
              : (Loc.language == 'en' && _book.titleEn.isNotEmpty
                  ? _book.titleEn
                  : _book.titleId),
          style: OTTypography.cardTitle(color: primary),
        ),
        actions: [
          if (_refreshing)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: OTSpacing.base),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: OTColors.accent(dark),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 840;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(wide ? OTSpacing.xxl : OTSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_syncError != null) ...[
                      QuietSurfaceCard(
                        subtle: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.base,
                          vertical: OTSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _syncError!,
                                style: OTTypography.caption(color: secondary),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _refreshStatus(showSpinner: true),
                              child: Text(
                                Loc.pick(
                                  'Coba Lagi',
                                  'Retry',
                                  'إعادة المحاولة',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OTSpacing.lg),
                    ],
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 224,
                            child: _buildCoverColumn(dark),
                          ),
                          const SizedBox(width: OTSpacing.xxl),
                          Expanded(
                            child: _buildEditorialDetails(
                                dark, primary, secondary),
                          ),
                        ],
                      )
                    else ...[
                      Center(child: _buildCoverColumn(dark)),
                      const SizedBox(height: OTSpacing.xl),
                      _buildTitleAndMeta(dark, primary, secondary, centered: true),
                      const SizedBox(height: OTSpacing.lg),
                      _buildActionBlock(dark, primary, secondary, centered: true),
                      const SizedBox(height: OTSpacing.xl),
                      _buildSynopsis(dark, primary, secondary),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openCoverLightbox() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierDismissible: true,
        barrierColor: OTColors.shadow.withValues(alpha: 0.84),
        transitionDuration: OTMotion.transition,
        reverseTransitionDuration: OTMotion.fast,
        pageBuilder: (ctx, animation, _) => _CoverLightboxScreen(
          book: _book,
          heroTag: 'cover_${_book.bookId}',
          animation: animation,
        ),
      ),
    );
  }

  Widget _buildCoverColumn(bool dark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: _openCoverLightbox,
            child: Semantics(
              button: true,
              label: Loc.pick(
                'Perbesar sampul kitab',
                'Enlarge book cover',
                'تكبير غلاف الكتاب',
              ),
              child: BookCoverFrame(
                book: _book,
                width: 204,
                height: 288,
                interactive: true,
                heroTag: 'cover_${_book.bookId}',
              ),
            ),
          ),
        ),
        if (!_hasAccess && _book.samplePages > 0) ...[
          const SizedBox(height: OTSpacing.base),
          SizedBox(
            width: 204,
            child: OutlinedButton.icon(
              onPressed: _downloadingSample ? null : _readSample,
              icon: const Icon(Icons.menu_book_outlined, size: 16),
              label: Text(
                _downloadingSample
                    ? Loc.pick('Mengunduh…', 'Downloading…', 'جارٍ التنزيل…')
                    : Loc.pick(
                        'Sampel (${_book.samplePages} Hal.)',
                        'Sample (${_book.samplePages} pp)',
                        'عينة (${toArabicIndicDigits(_book.samplePages)} ص)',
                      ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActionBlock(
    bool dark,
    Color primary,
    Color secondary, {
    bool centered = false,
  }) {
    if (_hasAccess) {
      final isCompleted = _bookProgress?.isCompleted == true ||
          (_bookProgress != null &&
              _book.pageCount > 1 &&
              _bookProgress!.pdfPage >= _book.pageCount);
      final readPct = isCompleted
          ? 100
          : ((_bookProgress?.fraction ?? 0.0) * 100).round();
      return Column(
        crossAxisAlignment:
            centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          if (_downloading) ...[
            Text(
              Loc.pick(
                'Mengunduh ${(_downloadProgress * 100).round()}%',
                'Downloading ${(_downloadProgress * 100).round()}%',
                'جارٍ التنزيل ${toArabicIndicDigits((_downloadProgress * 100).round())}٪',
              ),
              style: OTTypography.numeric(
                OTTypography.captionMedium(color: primary),
              ),
            ),
            const SizedBox(height: OTSpacing.xs),
            ClipRRect(
              borderRadius: OTRadius.xsBorder,
              child: LinearProgressIndicator(
                value: _downloadProgress > 0 ? _downloadProgress : null,
                minHeight: 4,
                backgroundColor: OTColors.borderSubtle(dark),
                color: OTColors.accent(dark),
              ),
            ),
            const SizedBox(height: OTSpacing.md),
          ],
          if (_bookProgress != null && !_downloading) ...[
            Wrap(
              spacing: OTSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: centered ? WrapAlignment.center : WrapAlignment.start,
              children: [
                Text(
                  isCompleted
                      ? Loc.pick(
                          'Khatam · 100%',
                          'Finished · 100%',
                          'مكتمل · ١٠٠٪',
                        )
                      : (Loc.isArabic
                          ? 'التقدم ${toArabicIndicDigits(readPct)}٪ · ص ${toArabicIndicDigits(_bookProgress!.printedPage)}'
                          : '${Loc.pick('Progres', 'Progress', 'التقدم')} $readPct% · ${Loc.pick('Hal.', 'P.', 'ص')} ${_bookProgress!.printedPage}'),
                  style: OTTypography.numeric(
                    OTTypography.captionMedium(color: secondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: ClipRRect(
                borderRadius: OTRadius.pillBorder,
                child: LinearProgressIndicator(
                  value: isCompleted ? 1.0 : _bookProgress!.fraction,
                  minHeight: 4,
                  backgroundColor: OTColors.borderSubtle(dark),
                  color: OTColors.accent(dark),
                ),
              ),
            ),
            const SizedBox(height: OTSpacing.md),
          ],
          Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.sm,
            alignment: centered ? WrapAlignment.center : WrapAlignment.start,
            children: [
              FilledButton(
                onPressed: _downloading ? null : _downloadAndRead,
                child: Text(
                  _isDownloaded
                      ? Loc.pick('Baca Kitab', 'Read Book', 'قراءة الكتاب')
                      : Loc.pick('Unduh & Baca', 'Download & Read', 'تنزيل وقراءة'),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final hasDiscount = _book.regularPriceIdr > _book.priceIdr;
    final savingPct = hasDiscount
        ? (((_book.regularPriceIdr - _book.priceIdr) * 100) /
                _book.regularPriceIdr)
            .round()
        : 0;

    return QuietSurfaceCard(
      padding: const EdgeInsets.all(OTSpacing.lg),
      child: Column(
        crossAxisAlignment:
            centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: OTSpacing.md,
            runSpacing: OTSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: centered ? WrapAlignment.center : WrapAlignment.start,
            children: [
              Text(
                ProductPricing.formatLocalPrice(_book.priceIdr),
                style: OTTypography.price(color: primary),
              ),
              if (hasDiscount) ...[
                Text(
                  ProductPricing.formatLocalPrice(_book.regularPriceIdr),
                  style: OTTypography.numeric(
                    OTTypography.body(color: secondary),
                  ).copyWith(decoration: TextDecoration.lineThrough),
                ),
                Text(
                  Loc.pick(
                    'Hemat $savingPct%',
                    'Save $savingPct%',
                    'وفر ${toArabicIndicDigits(savingPct)}٪',
                  ),
                  style: OTTypography.numeric(
                    OTTypography.captionMedium(color: OTColors.rubric(dark)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            Loc.pick(
              'Sekali bayar untuk selamanya, bisa dibaca offline di hingga 3 perangkat.',
              'One-time purchase with lifetime offline access on up to 3 devices.',
              'شراء لمرة واحدة مدى الحياة، مع قراءة دون إنترنت عبر ٣ أجهزة.',
            ),
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: OTTypography.caption(color: secondary),
          ),
          const SizedBox(height: OTSpacing.base),
          Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.sm,
            alignment: centered ? WrapAlignment.center : WrapAlignment.start,
            children: [
              FilledButton(
                onPressed: _purchasing ? null : _buyBook,
                child: _purchasing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: OTColors.onAccent(dark),
                        ),
                      )
                    : Text(
                        '${Loc.pick('Beli', 'Acquire', 'اقتناء')} · ${ProductPricing.formatLocalPrice(_book.priceIdr)}',
                      ),
              ),
              OutlinedButton(
                onPressed: _openRedeemCode,
                child: Text(
                  Loc.pick(
                    'Punya Kode Akses?',
                    'Redeem Code',
                    'تفعيل رمز وصول',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEditorialDetails(bool dark, Color primary, Color secondary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTitleAndMeta(dark, primary, secondary),
        const SizedBox(height: OTSpacing.lg),
        _buildActionBlock(dark, primary, secondary),
        const SizedBox(height: OTSpacing.xl),
        _buildSynopsis(dark, primary, secondary),
      ],
    );
  }

  Widget _buildTitleAndMeta(
    bool dark,
    Color primary,
    Color secondary, {
    bool centered = false,
  }) {
    final authorPrimary = Loc.isArabic && _book.authorAr.isNotEmpty
        ? (_book.editorAr.isNotEmpty
            ? '${_book.authorAr} · اعتنى به: ${_book.editorAr}'
            : _book.authorAr)
        : (_book.authorId.isNotEmpty ? _book.authorId : _book.authorAr);
    final authorSecondary = Loc.isArabic ? '' : _book.authorAr;
    final align = centered ? TextAlign.center : TextAlign.start;
    final arAlign = centered
        ? TextAlign.center
        : (Loc.isArabic ? TextAlign.start : TextAlign.left);

    return Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.stretch,
      children: [
        Directionality(
          textDirection: TextDirection.rtl,
          child: Text(
            _book.titleAr,
            textAlign: arAlign,
            style: OTTypography.arabicDisplay(color: primary),
          ),
        ),
        if (!Loc.isArabic && _book.titleId.trim().isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xs),
          Text(
            _book.titleId,
            textAlign: align,
            style: OTTypography.editorialHero(color: primary),
          ),
        ],
        if (authorPrimary.trim().isNotEmpty) ...[
          const SizedBox(height: OTSpacing.sm),
          Text(
            authorPrimary,
            textAlign: align,
            style: Loc.isArabic
                ? OTTypography.arabicCardTitle(color: secondary)
                : OTTypography.bodyMedium(color: secondary),
          ),
        ],
        if (!Loc.isArabic &&
            authorSecondary.trim().isNotEmpty &&
            authorSecondary.trim() != authorPrimary.trim()) ...[
          const SizedBox(height: OTSpacing.xxs),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              _book.editorAr.isNotEmpty
                  ? '${_book.authorAr} · اعتنى به: ${_book.editorAr}'
                  : _book.authorAr,
              textAlign: arAlign,
              style: OTTypography.arabicQuote(color: secondary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSynopsis(bool dark, Color primary, Color secondary) {
    final hasAr = _book.synopsisAr.trim().isNotEmpty;
    final stats = <BookStat>[
      BookStat(
        Icons.description_outlined,
        Loc.pick('Halaman', 'Pages', 'الصفحات'),
        Loc.isArabic
            ? toArabicIndicDigits(_book.pageCount)
            : '${_book.pageCount}',
      ),
      if (_book.lessonsCount > 0)
        BookStat(
          Icons.auto_stories_outlined,
          Loc.pick('Pelajaran', 'Lessons', 'الدروس'),
          Loc.isArabic
              ? toArabicIndicDigits(_book.lessonsCount)
              : '${_book.lessonsCount}',
        )
      else
        BookStat(
          Icons.format_list_bulleted_rounded,
          Loc.pick('Daftar Isi', 'Contents', 'الفهرس'),
          Loc.isArabic
              ? toArabicIndicDigits(_tocEntries.isNotEmpty ? _tocEntries.length : _book.tocCount)
              : '${_tocEntries.isNotEmpty ? _tocEntries.length : _book.tocCount}',
        ),
      if (_book.footnotesCount > 0)
        BookStat(
          Icons.history_edu_outlined,
          Loc.pick('Catatan Kaki', 'Footnotes', 'الحواشي'),
          Loc.isArabic
              ? toArabicIndicDigits(_book.footnotesCount)
              : '${_book.footnotesCount}',
        ),
    ];

    final pubInfo = _book.publicationDetails;
    final facts = <BookFact>[
      if (_book.authorAr.isNotEmpty)
        BookFact(
          Icons.person_outline_rounded,
          Loc.pick('Penulis', 'Author', 'المؤلف'),
          _book.authorAr,
          isArabic: true,
        ),
      if (_book.editorAr.isNotEmpty)
        BookFact(
          Icons.edit_note_rounded,
          Loc.pick('Pentahqiq', 'Editor', 'المحقق'),
          _book.editorAr,
          isArabic: true,
        ),
      if (pubInfo.publisher.isNotEmpty)
        BookFact(
          Icons.apartment_rounded,
          Loc.pick('Penerbit', 'Publisher', 'الناشر'),
          pubInfo.publisher,
          isArabic: true,
        ),
      if (pubInfo.edition.isNotEmpty)
        BookFact(
          Icons.history_edu_outlined,
          Loc.pick('Cetakan', 'Edition', 'الطبعة'),
          pubInfo.edition,
          isArabic: true,
        ),
      if (pubInfo.releaseNote.isNotEmpty)
        BookFact(
          Icons.auto_stories_outlined,
          Loc.pick('Keterangan Terbitan', 'Edition Note', 'صفة الإصدار'),
          pubInfo.releaseNote,
          isArabic: true,
        ),
      if (_book.dimensionsCm.isNotEmpty)
        BookFact(
          Icons.straighten_rounded,
          Loc.pick('Format Cetak', 'Dimensions', 'المقاس'),
          Loc.isArabic
              ? '${_book.dimensionsCm.replaceAll(RegExp(r'\s*cm', caseSensitive: false), '').trim().replaceAllMapped(RegExp(r'[0-9]'), (m) => const ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'][int.parse(m[0]!)] )} سم'
              : _book.dimensionsCm,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookStatStrip(items: stats),
        BookFactsCard(
          title: Loc.pick(
            'Data Kitab & Cetakan',
            'Book & Edition Details',
            'بيانات الطبعة والكتاب',
          ),
          rows: facts,
        ),
        const SizedBox(height: OTSpacing.lg),
        if (!Loc.isArabic && hasAr) ...[
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: OTColors.borderSubtle(dark)),
              ),
            ),
            child: EditorialUnderlineTabs<_SynopsisLang>(
              selected: _lang,
              onSelected: (v) => setState(() => _lang = v),
              items: [
                (
                  value: _SynopsisLang.id,
                  label: Loc.pick('Ringkasan', 'Summary', 'نبذة'),
                ),
                (value: _SynopsisLang.ar, label: 'نبذة بالعربية'),
              ],
            ),
          ),
          const SizedBox(height: OTSpacing.base),
        ],
        if ((Loc.isArabic || _lang == _SynopsisLang.ar) && hasAr)
          SizedBox(
            width: double.infinity,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Text(
                _book.synopsisAr,
                textAlign: TextAlign.start,
                style: OTTypography.arabicReading(color: primary),
              ),
            ),
          )
        else
          Text(
            _book.synopsisId.isNotEmpty
                ? _book.synopsisId
                : Loc.pick(
                    'Naskah kitab edisi digital resmi.',
                    'Official digital edition.',
                    'النسخة الرقمية المعتمدة للكتاب.',
                  ),
            style: OTTypography.body(color: primary),
          ),
        const SizedBox(height: OTSpacing.md),
        Text(
          Loc.pick(
            'Data kitab diambil dari katalog resmi Maktabah Tahawwulat dan naskah sumber tercetaknya.',
            'Catalog details follow the official Maktabah Tahawwulat edition.',
            'بيانات الطبعة منقولة من بطاقة الكتاب المعتمدة في مكتبة التحوّلات.',
          ),
          style: OTTypography.caption(color: secondary),
        ),
        const SizedBox(height: OTSpacing.xl),
        _buildTocPreviewSection(dark, primary, secondary),
      ],
    );
  }

  Widget _buildTocPreviewSection(bool dark, Color primary, Color secondary) {
    final normQ = OtbookSearchService.normalizeArabicSearch(_tocFilter);
    final filtered = normQ.isEmpty
        ? _tocEntries
        : _tocEntries
            .where(
              (e) => OtbookSearchService.normalizeArabicSearch(e.title)
                  .contains(normQ),
            )
            .toList();
    final displayed =
        _showAllToc || normQ.isNotEmpty ? filtered : filtered.take(18).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                Loc.pick(
                  'Daftar Isi (${_tocEntries.isNotEmpty ? _tocEntries.length : _book.tocCount})',
                  'Table of Contents (${_tocEntries.isNotEmpty ? _tocEntries.length : _book.tocCount})',
                  'الفهرس (${toArabicIndicDigits(_tocEntries.isNotEmpty ? _tocEntries.length : _book.tocCount)})',
                ),
                style: OTTypography.sectionTitle(color: primary),
              ),
            ),
            if (filtered.length > 18 && normQ.isEmpty)
              TextButton(
                onPressed: () => setState(() => _showAllToc = !_showAllToc),
                child: Text(
                  _showAllToc
                      ? Loc.pick('Ringkas', 'Collapse', 'إخفاء')
                      : Loc.pick(
                          'Lihat Semua (${filtered.length})',
                          'Show All (${filtered.length})',
                          'عرض الكل (${toArabicIndicDigits(filtered.length)})',
                        ),
                ),
              ),
          ],
        ),
        const SizedBox(height: OTSpacing.sm),
        if (_loadingToc)
          Text(
            Loc.pick(
              'Memuat daftar isi kitab...',
              'Loading table of contents...',
              'جارٍ تحميل الفهرس...',
            ),
            style: OTTypography.caption(color: secondary),
          )
        else if (_tocEntries.isEmpty)
          Text(
            Loc.pick(
              'Daftar isi lengkap terbuka otomatis saat kitab diunduh.',
              'Full contents load automatically once downloaded.',
              'يُفتح الفهرس الكامل تلقائيًا عند تنزيل الكتاب.',
            ),
            style: OTTypography.caption(color: secondary),
          )
        else ...[
          TextField(
            textDirection: TextDirection.rtl,
            onChanged: (v) => setState(() => _tocFilter = v),
            decoration: InputDecoration(
              hintText: Loc.pick(
                'Saring bab di daftar isi...',
                'Filter table of contents...',
                'ابحث في الفهرس...',
              ),
              prefixIcon: const Icon(Icons.toc_rounded, size: 18),
            ),
          ),
          const SizedBox(height: OTSpacing.md),
          QuietSurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < displayed.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  InkWell(
                    onTap: _hasAccess
                        ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SecureBookReaderScreen(
                                  book: _book,
                                  initialPdfPage: displayed[i].pdfPage,
                                ),
                              ),
                            )
                        : (displayed[i].pdfPage <= _book.samplePages
                            ? _readSample
                            : null),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.base,
                        vertical: OTSpacing.md,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: (displayed[i].level - 1) * 12.0,
                          ),
                          Expanded(
                            child: Directionality(
                              textDirection: TextDirection.rtl,
                              child: Text(
                                displayed[i].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: displayed[i].level <= 1
                                    ? OTTypography.bodyMedium(color: primary)
                                    : OTTypography.body(color: secondary),
                              ),
                            ),
                          ),
                          const SizedBox(width: OTSpacing.md),
                          Text(
                            'ص ${displayed[i].printedPage}',
                            style: OTTypography.numeric(
                              OTTypography.captionMedium(color: secondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CoverLightboxScreen extends StatelessWidget {
  const _CoverLightboxScreen({
    required this.book,
    required this.heroTag,
    required this.animation,
  });

  final MaktabahBook book;
  final String heroTag;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: animation, curve: OTMotion.curve);
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              Navigator.of(context).maybePop();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: FadeTransition(
                    opacity: fade,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: ColoredBox(
                        color: OTColors.shadow.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(OTSpacing.xl),
                      child: InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 4.0,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final maxH = constraints.maxHeight * 0.82;
                            final maxW = constraints.maxWidth * 0.82;
                            final coverH = maxH.clamp(280.0, 620.0);
                            final coverW = (coverH * 0.708).clamp(200.0, maxW);
                            final adjH = coverW / 0.708;
                            return BookCoverFrame(
                              book: book,
                              width: coverW,
                              height: adjH,
                              elevated: true,
                              heroTag: heroTag,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: OTSpacing.base,
                  end: OTSpacing.base,
                  child: SafeArea(
                    child: FadeTransition(
                      opacity: fade,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: OTColors.brandHeroElevated,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                          color: OTColors.onHero,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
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
    );
  }
}
