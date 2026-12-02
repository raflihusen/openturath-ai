import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/product_pricing.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/payment_service.dart';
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
  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  List<MaktabahBundle> _bundles = const [];
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final snap = await MaktabahApiService.instance.fetchCatalog();
    if (!mounted) return;
    setState(() {
      if (snap.books.isNotEmpty) _books = snap.books;
      _bundles = snap.bundles;
    });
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
        AppSnackBar.show(context,
            message: 'Pembayaran belum dapat diproses saat ini.');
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
      appBar: AppBar(title: const Text('Beli Kitab & Bundel')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(OTSpacing.lg),
              children: [
            Container(
              padding: const EdgeInsets.all(OTSpacing.lg),
              decoration: BoxDecoration(
                color: OTColors.surface(dark),
                borderRadius: OTRadius.cardBorder,
                border: Border.all(color: OTColors.borderSubtle(dark)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Punya Kode Akses / Lisensi Pesantren?',
                      style: OTTypography.cardTitle(color: primary)),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    'Pembelian via WhatsApp, agen Tarim, atau majelis taklim diaktifkan di sini.',
                    style: OTTypography.caption(color: secondary),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  OutlinedButton.icon(
                    onPressed: () =>
                        RedeemCodeSheet.show(context, onSuccess: _load),
                    icon: const Icon(Icons.key_outlined, size: 18),
                    label: const Text('Masukkan kode akses'),
                  ),
                ],
              ),
            ),
            if (_bundles.isNotEmpty) ...[
              const SizedBox(height: OTSpacing.lg),
              Text('Paket Bundel Seri Fikih Tahawwulat',
                  style: OTTypography.sectionTitle(color: primary)),
              const SizedBox(height: OTSpacing.sm),
              for (final bundle in _bundles)
                Container(
                  margin: const EdgeInsets.only(bottom: OTSpacing.md),
                  padding: const EdgeInsets.all(OTSpacing.lg),
                  decoration: BoxDecoration(
                    color: OTColors.surface(dark),
                    borderRadius: OTRadius.cardBorder,
                    border: Border.all(color: OTColors.accent(dark), width: 1.8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(bundle.titleId,
                          style: OTTypography.sectionTitle(color: primary)),
                      const SizedBox(height: OTSpacing.xs),
                      Text(bundle.descriptionId,
                          style: OTTypography.body(color: secondary)),
                      const SizedBox(height: OTSpacing.md),
                      if (!bundle.isFullyOwned) ...[
                        PromoPrice(
                          amount: bundle.priceIdr,
                          regularAmount: bundle.regularPriceIdr,
                          display: true,
                          inlineSaving: true,
                        ),
                        const SizedBox(height: OTSpacing.md),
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
                              'Beli Bundel (${ProductPricing.formatLocalPrice(bundle.priceIdr)})'),
                        ),
                      ] else
                        Text('Semua kitab di bundel ini sudah Anda miliki.',
                            style: OTTypography.captionMedium(color: primary)),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: OTSpacing.lg),
            Text('Kitab Satuan (Akses Selamanya)',
                style: OTTypography.sectionTitle(color: primary)),
            const SizedBox(height: OTSpacing.sm),
            for (final book in _books.where((b) => !b.isFree))
              Container(
                margin: const EdgeInsets.only(bottom: OTSpacing.md),
                padding: const EdgeInsets.all(OTSpacing.lg),
                decoration: BoxDecoration(
                  color: OTColors.surface(dark),
                  borderRadius: OTRadius.cardBorder,
                  border: Border.all(color: OTColors.borderSubtle(dark)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(book.titleAr,
                          textAlign: TextAlign.left,
                          style: OTTypography.arabicDisplay(color: primary)),
                    ),
                    const SizedBox(height: OTSpacing.xs),
                    Text(book.titleId,
                        style: OTTypography.cardTitle(color: primary)),
                    const SizedBox(height: OTSpacing.md),
                    if (book.isOwned)
                      Text('Sudah aktif di akun Anda.',
                          style: OTTypography.captionMedium(color: primary))
                    else ...[
                      PromoPrice(
                        amount: book.priceIdr,
                        regularAmount: book.regularPriceIdr,
                        inlineSaving: true,
                      ),
                      const SizedBox(height: OTSpacing.md),
                      OutlinedButton(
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
                            'Beli (${ProductPricing.formatLocalPrice(book.priceIdr)})'),
                      ),
                    ],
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
}
