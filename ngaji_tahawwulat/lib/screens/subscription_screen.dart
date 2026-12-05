import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_buttons.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/product_pricing.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/payment_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/payment_checkout_sheet.dart';
import '../widgets/payment_success_dialog.dart';
import '../widgets/promo_price.dart';
import '../widgets/redeem_code_sheet.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final PaymentService _paymentService = PaymentService();
  List<MaktabahBook> _books = const [];
  List<MaktabahBundle> _bundles = const [];
  bool _loading = true;
  String? _loadError;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final snap = await MaktabahApiService.instance.fetchCatalog();
      if (!mounted) return;
      setState(() {
        _books = snap.books.isNotEmpty
            ? snap.books
            : [MaktabahBook.syarhAlUsusFallback];
        _bundles = snap.bundles;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Gagal memuat penawaran kitab dan bundel.';
      });
    }
  }

  Future<void> _checkout({
    required String itemType,
    required String itemId,
    required String title,
    required int amount,
    required int regularAmount,
  }) async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (user == null || user.email.isEmpty) {
      if (mounted) Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    setState(() => _processing = true);
    try {
      final session = await _paymentService.createCheckoutSession(
        itemType: itemType,
        itemId: itemId,
        name: user.name,
      );
      if (!mounted) return;
      final paid = await PaymentCheckoutSheet.show(
        context,
        paymentUrl: session['paymentUrl'].toString(),
        invoiceNumber: session['invoiceNumber'].toString(),
        trxId: session['trxId']?.toString(),
        planTitle: title,
        amount: amount,
        regularAmount: regularAmount,
      );
      if (paid == true && mounted) {
        await _load();
        if (!mounted) return;
        await PaymentSuccessDialog.show(
          context,
          title: 'Aktivasi Kitab Berhasil',
          subtitle: title,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: 'Pembayaran belum dapat diproses saat ini.',
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(title: const Text('Kitab & Bundel')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: ListView(
              padding: const EdgeInsets.all(OTSpacing.xl),
              children: [
                Text(
                  'Koleksi & Penawaran Maktabah',
                  style: OTTypography.editorialHero(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  'Beli kitab satuan atau paket koleksi lengkap untuk akses offline terenkripsi selamanya.',
                  style: OTTypography.body(color: secondary),
                ),
                const SizedBox(height: OTSpacing.xl),
                if (_loading)
                  const QuietStateView.loading(message: 'Memuat daftar kitab…')
                else if (_loadError != null && _books.isEmpty)
                  QuietStateView.error(
                    title: 'Gagal memuat penawaran',
                    message: _loadError,
                    onAction: _load,
                  )
                else ...[
                  if (_bundles.isNotEmpty) ...[
                    const BookstoreSectionHeader(
                      title: 'Bundel Seri Koleksi',
                      subtitle:
                          'Hemat lebih banyak dengan melengkapi seluruh jilid dalam satu paket.',
                    ),
                    const SizedBox(height: OTSpacing.md),
                    for (final bundle in _bundles)
                      Padding(
                        padding: const EdgeInsets.only(bottom: OTSpacing.base),
                        child: _buildBundleCard(
                          bundle,
                          dark: dark,
                          primary: primary,
                          secondary: secondary,
                        ),
                      ),
                    const SizedBox(height: OTSpacing.xl),
                  ],
                  const BookstoreSectionHeader(
                    title: 'Kitab Induk Berbayar',
                    subtitle:
                        '43 kitab matan, risalah, dan marsad Fikih Tahawwulat tersedia gratis penuh; Syarh al-Usus mendukung perawatan maktabah.',
                  ),
                  const SizedBox(height: OTSpacing.md),
                  for (final book in _books.where((b) => !b.isFree).isNotEmpty
                      ? _books.where((b) => !b.isFree)
                      : _books.take(1))
                    Padding(
                      padding: const EdgeInsets.only(bottom: OTSpacing.md),
                      child: _buildBookOfferRow(
                        book,
                        dark: dark,
                        primary: primary,
                        secondary: secondary,
                      ),
                    ),
                  const SizedBox(height: OTSpacing.xl),
                ],
                QuietSurfaceCard(
                  subtle: true,
                  padding: const EdgeInsets.all(OTSpacing.lg),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Punya Kode Akses?',
                              style: OTTypography.cardTitle(color: primary),
                            ),
                            const SizedBox(height: OTSpacing.xs),
                            Text(
                              'Aktifkan kode dari pembelian WhatsApp atau majelis.',
                              style: OTTypography.caption(color: secondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: OTSpacing.md),
                      OutlinedButton.icon(
                        onPressed: () =>
                            RedeemCodeSheet.show(context, onSuccess: _load),
                        icon: const Icon(Icons.key_outlined, size: 16),
                        label: const Text('Aktifkan Kode'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBundleCard(
    MaktabahBundle bundle, {
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    final previewBooks = _books
        .where((b) => bundle.remainingBookIds.contains(b.bookId))
        .take(3)
        .toList();
    final covers =
        previewBooks.isNotEmpty ? previewBooks : _books.take(2).toList();

    if (!bundle.isFullyOwned) {
      return Container(
        padding: const EdgeInsets.all(OTSpacing.xl),
        decoration: BoxDecoration(
          color: OTColors.surface(dark),
          borderRadius: OTRadius.cardBorder,
          border: Border.all(
            color: OTColors.accent(dark),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (covers.isNotEmpty) ...[
              Wrap(
                spacing: OTSpacing.sm,
                runSpacing: OTSpacing.sm,
                children: [
                  for (final b in covers)
                    BookCoverFrame(
                      book: b,
                      width: 60,
                      height: 84,
                      showPageBlock: false,
                    ),
                ],
              ),
              const SizedBox(height: OTSpacing.base),
            ],
            Text(
              'Paket Koleksi · ${bundle.remainingBookIds.length} kitab tersisa',
              style: OTTypography.numeric(
                OTTypography.captionMedium(color: OTColors.accent(dark)),
              ),
            ),
            const SizedBox(height: OTSpacing.xs),
            Text(
              bundle.titleId,
              style: OTTypography.editorialHero(color: primary),
            ),
            if (bundle.descriptionId.isNotEmpty) ...[
              const SizedBox(height: OTSpacing.xs),
              Text(
                bundle.descriptionId,
                style: OTTypography.body(color: secondary),
              ),
            ],
            const SizedBox(height: OTSpacing.lg),
            Wrap(
              spacing: OTSpacing.lg,
              runSpacing: OTSpacing.md,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                PromoPrice(
                  amount: bundle.priceIdr,
                  regularAmount: bundle.regularPriceIdr,
                  display: true,
                  inlineSaving: true,
                ),
                FilledButton(
                  onPressed: _processing
                      ? null
                      : () => _checkout(
                            itemType: 'bundle',
                            itemId: bundle.bundleId,
                            title: bundle.titleId,
                            amount: bundle.priceIdr,
                            regularAmount: bundle.regularPriceIdr,
                          ),
                  child: Text(
                    'Beli Bundel · ${ProductPricing.formatLocalPrice(bundle.priceIdr)}',
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return QuietSurfaceCard(
      padding: const EdgeInsets.all(OTSpacing.lg),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bundle.titleId,
                  style: OTTypography.sectionTitle(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  'Seluruh kitab dalam bundel ini sudah aktif di akun Anda.',
                  style: OTTypography.captionMedium(
                    color: OTColors.marja(dark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookOfferRow(
    MaktabahBook book, {
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    final owned = book.isOwned || book.isFree;
    final hasDiscount = !owned && book.regularPriceIdr > book.priceIdr;

    return QuietSurfaceCard(
      padding: const EdgeInsets.all(OTSpacing.base),
      child: InkWell(
        onTap: () => Navigator.of(context)
            .pushNamed(AppRoutes.bookDetail, arguments: book)
            .then((_) => _load()),
        borderRadius: OTRadius.cardBorder,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            BookCoverFrame(
              book: book,
              width: 68,
              height: 96,
              showPageBlock: false,
            ),
            const SizedBox(width: OTSpacing.base),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      book.titleAr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.arabicQuote(color: primary)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    book.titleId,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.bookTitle(color: primary),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    '${book.pageCount} halaman${book.authorId.isNotEmpty ? ' · ${book.authorId}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.numeric(
                      OTTypography.caption(color: secondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OTSpacing.md),
            if (owned)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    book.isOwned ? 'Dimiliki' : 'Gratis',
                    style: OTTypography.captionMedium(
                      color: OTColors.marja(dark),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  OutlinedButton(
                    style: OTButtons.compactOutlined(dark),
                    onPressed: () => Navigator.of(context)
                        .pushNamed(AppRoutes.bookDetail, arguments: book)
                        .then((_) => _load()),
                    child: const Text('Buka'),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (hasDiscount)
                    Text(
                      ProductPricing.formatLocalPrice(book.regularPriceIdr),
                      style: OTTypography.numeric(
                        OTTypography.caption(color: OTColors.textTertiary(dark)),
                      ).copyWith(decoration: TextDecoration.lineThrough),
                    ),
                  const SizedBox(height: OTSpacing.xs),
                  FilledButton(
                    onPressed: _processing
                        ? null
                        : () => _checkout(
                              itemType: 'book',
                              itemId: book.bookId,
                              title: book.titleId,
                              amount: book.priceIdr,
                              regularAmount: book.regularPriceIdr,
                            ),
                    child: Text(
                      ProductPricing.formatLocalPrice(book.priceIdr),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
