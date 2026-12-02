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
import '../services/otbook_vault_service.dart';
import '../services/payment_service.dart';
import '../widgets/book_cover_thumb.dart';
import '../widgets/payment_checkout_sheet.dart';
import '../widgets/payment_success_dialog.dart';
import '../widgets/promo_price.dart';
import '../widgets/redeem_code_sheet.dart';
import 'secure_book_reader_screen.dart';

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
  bool _isVip = false;
  bool _isDownloaded = false;
  bool _downloading = false;
  bool _downloadingSample = false;
  double _downloadProgress = 0.0;
  bool _purchasing = false;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    final catalog = await MaktabahApiService.instance.fetchCatalog();
    final updated = catalog.books.firstWhere(
      (b) => b.bookId == _book.bookId,
      orElse: () => _book,
    );
    final hasFile =
        await _vault.hasLocalOtbook(updated.bookId, updated.bookVersion);
    if (!mounted) return;
    setState(() {
      _book = updated;
      _isVip = user?.isVip == true;
      _isDownloaded = hasFile;
    });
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
        title: const Text('Daftar Minat Versi Cetak (PO)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Jika kuota cetak offset tercapai, kami akan menghubungi Anda melalui WhatsApp.',
                style: OTTypography.caption(
                    color: OTColors.textSecondary(
                        Theme.of(ctx).brightness == Brightness.dark)),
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
            child: const Text('Kirim Minat'),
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

  Widget _buildCoverShowcase(bool dark, {double width = 188, double height = 266}) {
    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      alignment: Alignment.center,
      child: BookCoverThumb(book: _book, width: width, height: height),
    );
  }

  Widget _buildActionPanel(bool dark, Color primary, Color secondary) {
    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.border(dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_hasAccess) ...[
            PromoPrice(
              amount: _book.priceIdr,
              regularAmount: _book.regularPriceIdr,
              display: true,
              inlineSaving: true,
              period: 'Akses selamanya · Offline',
            ),
            const SizedBox(height: OTSpacing.base),
            FilledButton(
              onPressed: _purchasing ? null : _buyBook,
              child: Text(_purchasing
                  ? 'Menyiapkan Checkout…'
                  : 'Beli Kitab (${ProductPricing.formatLocalPrice(_book.priceIdr)})'),
            ),
            const SizedBox(height: OTSpacing.sm),
            OutlinedButton.icon(
              onPressed: () =>
                  RedeemCodeSheet.show(context, onSuccess: _refreshStatus),
              icon: const Icon(Icons.key_outlined, size: 18),
              label: const Text('Punya Kode Akses? Aktifkan'),
            ),
          ] else ...[
            if (_downloading) ...[
              LinearProgressIndicator(
                value: _downloadProgress > 0 ? _downloadProgress : null,
                minHeight: 6,
                borderRadius: BorderRadius.circular(OTRadius.xs),
              ),
              const SizedBox(height: OTSpacing.sm),
              Text(
                'Mengunduh & memverifikasi brankas terenkripsi (${(_downloadProgress * 100).round()}%)…',
                style: OTTypography.caption(color: secondary),
              ),
              const SizedBox(height: OTSpacing.md),
            ],
            FilledButton.icon(
              onPressed: _downloading ? null : _downloadAndRead,
              icon: Icon(_isDownloaded
                  ? Icons.menu_book_rounded
                  : Icons.download_for_offline_outlined),
              label: Text(_isDownloaded
                  ? 'Baca Sekarang (Offline)'
                  : 'Unduh Offline & Baca'),
            ),
          ],
          if (_book.samplePages > 0) ...[
            const SizedBox(height: OTSpacing.sm),
            OutlinedButton.icon(
              onPressed: _downloadingSample ? null : _readSample,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: Text(_downloadingSample
                  ? 'Memuat Sampel…'
                  : 'Baca Sampel Gratis (${_book.samplePages} Hal.)'),
            ),
          ],
          const SizedBox(height: OTSpacing.sm),
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
          const SizedBox(height: OTSpacing.xs),
          TextButton.icon(
            onPressed: _openPreorderDialog,
            icon: const Icon(Icons.local_shipping_outlined, size: 18),
            label: const Text('Minat Versi Cetak Fisik? Daftar Pre-Order'),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecGrid(bool dark, Color primary, Color secondary) {
    final specs = <String>[
      '${_book.pageCount} halaman',
      if (_book.dimensionsCm.isNotEmpty) _book.dimensionsCm,
      if (_book.lessonsCount > 0) '${_book.lessonsCount} pelajaran',
      if (_book.footnotesCount > 0) '${_book.footnotesCount} catatan kaki',
      if (_book.tocCount > 0) '${_book.tocCount} daftar isi',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OTSpacing.base,
        vertical: OTSpacing.md,
      ),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Wrap(
        spacing: OTSpacing.lg,
        runSpacing: OTSpacing.sm,
        children: [
          for (final item in specs)
            Text(
              item,
              style: OTTypography.captionMedium(color: primary),
            ),
        ],
      ),
    );
  }

  Widget _buildEditorialDetails(bool dark, Color primary, Color secondary) {
    final authorLatin = _book.authorId.isNotEmpty ? _book.authorId : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_book.seriesTitleId.isNotEmpty) ...[
          Text(
            _book.seriesTitleId.toUpperCase(),
            style: OTTypography.metadataTag(color: secondary),
          ),
          const SizedBox(height: OTSpacing.sm),
        ],
        Directionality(
          textDirection: TextDirection.rtl,
          child: Text(
            _book.titleAr,
            textAlign: Loc.isArabic ? TextAlign.right : TextAlign.left,
            style: OTTypography.arabicDisplay(color: primary),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        Text(
          _book.titleId,
          style: OTTypography.pageTitle(color: primary),
        ),
        const SizedBox(height: OTSpacing.sm),
        if (authorLatin.isNotEmpty)
          Text(authorLatin, style: OTTypography.body(color: secondary)),
        if (_book.authorAr.isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xxs),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              _book.editorAr.isNotEmpty
                  ? '${_book.authorAr} · اعتنى به: ${_book.editorAr}'
                  : _book.authorAr,
              textAlign: Loc.isArabic ? TextAlign.right : TextAlign.left,
              style: OTTypography.arabicQuote(color: secondary),
            ),
          ),
        ],
        const SizedBox(height: OTSpacing.base),
        _buildSpecGrid(dark, primary, secondary),
        const SizedBox(height: OTSpacing.lg),
        if (_book.synopsisId.isNotEmpty) ...[
          Text('Ringkasan Kitab',
              style: OTTypography.sectionTitle(color: primary)),
          const SizedBox(height: OTSpacing.xs),
          Text(_book.synopsisId, style: OTTypography.body(color: secondary)),
          const SizedBox(height: OTSpacing.lg),
        ],
        if (_book.synopsisAr.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(OTSpacing.lg),
            decoration: BoxDecoration(
              color: OTColors.surfaceSubtle(dark),
              borderRadius: OTRadius.cardBorder,
              border: Border.all(color: OTColors.borderSubtle(dark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'نبذة عن الكتاب',
                  textDirection: TextDirection.rtl,
                  style: OTTypography.arabicReading(color: primary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: OTSpacing.xs),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    _book.synopsisAr,
                    style: OTTypography.arabicReading(color: primary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(title: Text(_book.titleId)),
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 820;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(OTSpacing.lg),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 320,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildCoverShowcase(dark),
                                const SizedBox(height: OTSpacing.base),
                                _buildActionPanel(dark, primary, secondary),
                              ],
                            ),
                          ),
                          const SizedBox(width: OTSpacing.xl),
                          Expanded(
                            child: _buildEditorialDetails(
                                dark, primary, secondary),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCoverShowcase(dark, width: 150, height: 214),
                          const SizedBox(height: OTSpacing.lg),
                          _buildEditorialDetails(dark, primary, secondary),
                          const SizedBox(height: OTSpacing.lg),
                          _buildActionPanel(dark, primary, secondary),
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
