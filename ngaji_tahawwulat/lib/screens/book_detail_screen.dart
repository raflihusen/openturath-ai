import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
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
import '../widgets/book_cover_frame.dart';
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

  late MaktabahBook _book = widget.book;
  _SynopsisLang _lang = _SynopsisLang.id;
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
    _refreshStatus();
    _loadToc();
  }

  Future<void> _loadToc() async {
    try {
      List<TocEntry> entries = const [];
      // 1. Baca TOC offline jika kontainer .otbook sudah ada dan terlisensi
      try {
        final hasLocal =
            await _vault.hasLocalOtbook(_book.bookId, _book.bookVersion);
        if (hasLocal) {
          final lic = await OfflineLicenseService().verifyAndUnwrapLicense(
            bookId: _book.bookId,
          );
          if (lic.isValid && lic.cekBytes != null) {
            final otb = await _vault.getOtbookFile(_book.bookId, _book.bookVersion);
            entries = await _vault.readToc(otbookFile: otb, cekBytes: lic.cekBytes!);
            lic.cekBytes!.fillRange(0, lic.cekBytes!.length, 0);
          }
        }
      } catch (_) {}

      // 2. Fallback ke TOC terverifikasi dari server bila belum diunduh
      if (entries.isEmpty) {
        entries = await MaktabahApiService.instance.fetchBookToc(_book.bookId);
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
    try {
      MaktabahSessionUser? user;
      try {
        user = await MaktabahApiService.instance.restoreCachedUser();
      } catch (_) {}
      final catalog = await MaktabahApiService.instance.fetchCatalog();
      final updated = catalog.books.firstWhere(
        (b) => b.bookId == _book.bookId,
        orElse: () => _book,
      );
      var hasFile = false;
      try {
        hasFile =
            await _vault.hasLocalOtbook(updated.bookId, updated.bookVersion);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _book = updated;
        _isVip = user?.isVip == true;
        _isDownloaded = hasFile;
        _refreshing = false;
        _syncError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _refreshing = false;
        _syncError = 'Status lisensi belum tersinkronisasi.';
      });
    }
  }

  bool get _hasAccess => _book.isOwned || _book.isFree || _isVip;

  Future<void> _readSample() async {
    if (_book.sampleUrl.isEmpty) {
      AppSnackBar.show(context,
          message: 'Sampel PDF belum tersedia untuk kitab ini.');
      return;
    }
    setState(() => _downloadingSample = true);
    try {
      final sampleFile = await _vault.downloadSamplePdf(
        url: _book.sampleUrl,
        bookId: _book.bookId,
        bookVersion: _book.bookVersion,
      );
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
        AppSnackBar.show(context, message: 'Gagal mengunduh sampel gratis.');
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
        message: e is MaktabahApiException
            ? e.message
            : 'Unduhan atau aktivasi lisensi belum berhasil.',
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
        planTitle: _book.titleId,
        amount: _book.priceIdr,
        regularAmount: _book.regularPriceIdr,
      );
      if (paid == true && mounted) {
        await _refreshStatus();
        if (!mounted) return;
        await PaymentSuccessDialog.show(
          context,
          title: 'Kitab Berhasil Diaktifkan',
          subtitle: _book.titleId,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context,
            message: 'Belum dapat memulai pembayaran saat ini.');
      }
    } finally {
      if (mounted) setState(() => _purchasing = false);
    }
  }

  Future<void> _openRedeemCode() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const RedeemCodeSheet(),
    );
    if (ok == true) {
      await _refreshStatus();
    }
  }

  Future<void> _openPreorderDialog() async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (!mounted) return;
    final nameCtrl = TextEditingController(text: user?.name ?? '');
    final waCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');

    final submit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Minat Versi Cetak'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Kami akan menghubungi Anda via WhatsApp saat kuota cetak offset dibuka.',
                style: OTTypography.caption(
                  color: OTColors.textSecondary(
                    Theme.of(ctx).brightness == Brightness.dark,
                  ),
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Lengkap'),
              ),
              const SizedBox(height: OTSpacing.sm),
              TextField(
                controller: waCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Nomor WhatsApp'),
              ),
              const SizedBox(height: OTSpacing.sm),
              TextField(
                controller: cityCtrl,
                decoration: const InputDecoration(labelText: 'Kota / Pesantren'),
              ),
              const SizedBox(height: OTSpacing.sm),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Jumlah Eksemplar'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Kirim'),
          ),
        ],
      ),
    );

    if (submit == true) {
      final messengerContext = context;
      try {
        await MaktabahApiService.instance.registerPreorder(
          bookId: _book.bookId,
          fullName: nameCtrl.text,
          whatsapp: waCtrl.text,
          city: cityCtrl.text,
          quantity: int.tryParse(qtyCtrl.text) ?? 1,
        );
        if (mounted && messengerContext.mounted) {
          AppSnackBar.show(messengerContext,
              message: 'Minat cetak fisik Anda telah dicatat.');
        }
      } catch (_) {
        if (mounted && messengerContext.mounted) {
          AppSnackBar.show(messengerContext,
              message: 'Silakan masuk terlebih dahulu untuk mendaftar PO.');
        }
      }
    }
    nameCtrl.dispose();
    waCtrl.dispose();
    cityCtrl.dispose();
    qtyCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(
        backgroundColor: OTColors.canvas(dark),
        title: Text(
          _book.titleId,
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
                              child: const Text('Coba Lagi'),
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

  Widget _buildCoverColumn(bool dark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BookCoverFrame(
          book: _book,
          width: 204,
          height: 288,
          interactive: true,
          heroTag: 'cover_${_book.bookId}',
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
                    ? 'Mengunduh…'
                    : 'Sampel (${_book.samplePages} Hal.)',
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
    final hasDiscount =
        !_hasAccess && _book.regularPriceIdr > _book.priceIdr;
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
          if (!_hasAccess) ...[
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
                    'Hemat $savingPct%',
                    style: OTTypography.numeric(
                      OTTypography.captionMedium(color: OTColors.rubric(dark)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: OTSpacing.xs),
            Text(
              'Akses offline terenkripsi selamanya di hingga 2 perangkat.',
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
                          'Beli · ${ProductPricing.formatLocalPrice(_book.priceIdr)}',
                        ),
                ),
                OutlinedButton(
                  onPressed: _openRedeemCode,
                  child: const Text('Punya Kode Akses? Aktifkan'),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.md),
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
            const SizedBox(height: OTSpacing.sm),
            InkWell(
              onTap: _openPreorderDialog,
              borderRadius: OTRadius.xsBorder,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: OTSpacing.xs),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.local_shipping_outlined,
                        size: 16, color: secondary),
                    const SizedBox(width: OTSpacing.sm),
                    Text(
                      'Minat Versi Cetak Fisik? Daftar Pre-Order',
                      style: OTTypography.captionMedium(
                        color: OTColors.accent(dark),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            if (_downloading) ...[
              Text(
                'Mengunduh ${(_downloadProgress * 100).round()}%',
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
            Wrap(
              spacing: OTSpacing.sm,
              runSpacing: OTSpacing.sm,
              alignment: centered ? WrapAlignment.center : WrapAlignment.start,
              children: [
                FilledButton(
                  onPressed: _downloading ? null : _downloadAndRead,
                  child: Text(_isDownloaded ? 'Baca Kitab' : 'Unduh & Baca'),
                ),
                TextButton(
                  onPressed: _openPreorderDialog,
                  child: const Text('Minat Versi Cetak Fisik? Daftar Pre-Order'),
                ),
              ],
            ),
          ],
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
    return Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (_book.seriesTitleId.isNotEmpty) ...[
          Text(
            _book.seriesTitleId,
            style: OTTypography.captionMedium(color: OTColors.accent(dark)),
          ),
          const SizedBox(height: OTSpacing.xs),
        ],
        Directionality(
          textDirection: TextDirection.rtl,
          child: Text(
            _book.titleAr,
            textAlign: centered
                ? TextAlign.center
                : (Loc.isArabic ? TextAlign.right : TextAlign.left),
            style: OTTypography.arabicDisplay(color: primary),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        Text(
          _book.titleId,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: OTTypography.editorialHero(color: primary),
        ),
        if (_book.authorId.isNotEmpty) ...[
          const SizedBox(height: OTSpacing.sm),
          Text(
            _book.authorId,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: OTTypography.body(color: secondary),
          ),
        ],
        if (_book.authorAr.isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xs),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              _book.editorAr.isNotEmpty
                  ? '${_book.authorAr} · اعتنى به: ${_book.editorAr}'
                  : _book.authorAr,
              textAlign: centered ? TextAlign.center : TextAlign.right,
              style: OTTypography.caption(color: secondary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSynopsis(bool dark, Color primary, Color secondary) {
    final hasAr = _book.synopsisAr.trim().isNotEmpty;
    final specItems = <({String label, String value})>[
      (label: 'Tebal Kitab', value: '${_book.pageCount} halaman'),
      if (_book.lessonsCount > 0)
        (label: 'Struktur Kajian', value: '${_book.lessonsCount} pelajaran'),
      if (_book.footnotesCount > 0)
        (label: 'Catatan Kaki', value: '${_book.footnotesCount} hasyiyah'),
      if (_book.dimensionsCm.isNotEmpty)
        (label: 'Format Cetak', value: _book.dimensionsCm),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditorialSpecStrip(items: specItems),
        const SizedBox(height: OTSpacing.lg),
        if (hasAr) ...[
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: OTColors.borderSubtle(dark)),
              ),
            ),
            child: EditorialUnderlineTabs<_SynopsisLang>(
              selected: _lang,
              onSelected: (v) => setState(() => _lang = v),
              items: const [
                (value: _SynopsisLang.id, label: 'Ringkasan'),
                (value: _SynopsisLang.ar, label: 'نبذة بالعربية'),
              ],
            ),
          ),
          const SizedBox(height: OTSpacing.base),
        ],
        if (_lang == _SynopsisLang.ar && hasAr)
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              _book.synopsisAr,
              style: OTTypography.arabicReading(color: primary),
            ),
          )
        else
          Text(
            _book.synopsisId.isNotEmpty
                ? _book.synopsisId
                : 'Naskah kitab edisi digital resmi.',
            style: OTTypography.body(color: primary),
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
                'Daftar Isi (${_tocEntries.isNotEmpty ? _tocEntries.length : _book.tocCount})',
                style: OTTypography.sectionTitle(color: primary),
              ),
            ),
            if (filtered.length > 18 && normQ.isEmpty)
              TextButton(
                onPressed: () => setState(() => _showAllToc = !_showAllToc),
                child: Text(
                  _showAllToc ? 'Ringkas' : 'Lihat Semua (${filtered.length})',
                ),
              ),
          ],
        ),
        const SizedBox(height: OTSpacing.sm),
        if (_loadingToc)
          Text(
            'Memuat daftar isi kitab...',
            style: OTTypography.caption(color: secondary),
          )
        else if (_tocEntries.isEmpty)
          Text(
            'Daftar isi lengkap terbuka otomatis saat kitab diunduh.',
            style: OTTypography.caption(color: secondary),
          )
        else ...[
          TextField(
            textDirection: TextDirection.rtl,
            onChanged: (v) => setState(() => _tocFilter = v),
            decoration: const InputDecoration(
              hintText: 'Saring bab di daftar isi...',
              prefixIcon: Icon(Icons.toc_rounded, size: 18),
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
