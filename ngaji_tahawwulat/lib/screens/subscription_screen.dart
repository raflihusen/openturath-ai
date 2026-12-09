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
import '../services/payment_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/payment_checkout_sheet.dart';
import '../widgets/payment_success_dialog.dart';
import '../widgets/promo_price.dart';
import '../widgets/redeem_code_sheet.dart';

/// Etalase Edisi Eksklusif Maktabah Fikih Tahawwulat:
/// Fokus tunggal pada kitab induk berbayar (Syarh al-Usus wa al-Munthalaqat)
/// tanpa duplikasi kartu bundel yang membingungkan, ditambah aktivasi Kode Akses.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final PaymentService _paymentService = PaymentService();
  List<MaktabahBook> _books = const [];
  bool _loading = true;
  String? _loadError;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final instant = await MaktabahApiService.instance.loadCachedCatalog() ??
          await MaktabahApiService.instance.loadBundledCatalog();
      if (instant != null && instant.books.isNotEmpty && mounted) {
        setState(() {
          _books = instant.books;
          _loading = false;
          _loadError = null;
        });
      }
      final snap = await MaktabahApiService.instance.fetchCatalog();
      if (!mounted) return;
      setState(() {
        _books = snap.books.isNotEmpty
            ? snap.books
            : [MaktabahBook.syarhAlUsusFallback];
        _loading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_books.isEmpty) {
          _loadError = Loc.pick(
            'Gagal memuat informasi kitab edisi eksklusif.',
            'Failed to load exclusive edition details.',
            'تعذّر تحميل تفاصيل الإصدار الخاص.',
          );
        }
      });
    }
  }

  Future<void> _checkoutBook(MaktabahBook book) async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (user == null || user.email.isEmpty) {
      if (mounted) Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    setState(() => _processing = true);
    try {
      final session = await _paymentService.createCheckoutSession(
        itemType: 'book',
        itemId: book.bookId,
        name: user.name,
      );
      if (!mounted) return;
      final paid = await PaymentCheckoutSheet.show(
        context,
        paymentUrl: session['paymentUrl'].toString(),
        invoiceNumber: session['invoiceNumber'].toString(),
        trxId: session['trxId']?.toString(),
        planTitle: book.titleId,
        amount: book.priceIdr,
        regularAmount: book.regularPriceIdr > 0
            ? book.regularPriceIdr
            : book.priceIdr,
      );
      if (paid == true && mounted) {
        await _load();
        if (!mounted) return;
        await PaymentSuccessDialog.show(
          context,
          title: Loc.pick(
            'Aktivasi Kitab Berhasil',
            'Edition Unlocked',
            'تم تفعيل الكتاب بنجاح',
          ),
          subtitle: book.titleId,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: Loc.pick(
            'Pembayaran belum dapat diproses saat ini. Coba beberapa saat lagi.',
            'Payment could not be processed right now. Please try again shortly.',
            'تعذّرت معالجة الدفع حاليًا. يرجى المحاولة بعد قليل.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final exclusiveBooks = _books.where((b) => !b.isFree).toList();
    final freeCount = _books.where((b) => b.isFree).length;
    final targetBooks = exclusiveBooks.isNotEmpty
        ? exclusiveBooks
        : const [MaktabahBook.syarhAlUsusFallback];

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(
        title: Text(
          Loc.pick('Kitab Eksklusif', 'Exclusive Book', 'الكتاب الخاص'),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ListView(
              padding: const EdgeInsets.all(OTSpacing.xl),
              children: [
                Text(
                  Loc.pick(
                    'Perolehan Kitab Induk',
                    'Exclusive Scholarly Edition',
                    'اقتناء الإصدار العلمي الخاص',
                  ),
                  style: OTTypography.editorialHero(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  Loc.pick(
                    'Sekali perolehan untuk akses offline terenkripsi selamanya, termasuk pembaruan cetakan dan dukungan lintas 3 perangkat.',
                    'One-time acquisition for lifetime encrypted offline reading across up to 3 devices.',
                    'اقتناء لمرة واحدة لقراءة أوفلاين مشفّرة مدى الحياة على ٣ أجهزة.',
                  ),
                  style: OTTypography.body(color: secondary),
                ),
                const SizedBox(height: OTSpacing.xl),
                if (_loading && _books.isEmpty)
                  QuietStateView.loading(
                    message: Loc.pick(
                      'Memuat detail edisi eksklusif…',
                      'Loading exclusive edition…',
                      'جارٍ تحميل تفاصيل الإصدار…',
                    ),
                  )
                else if (_loadError != null && _books.isEmpty)
                  QuietStateView.error(
                    title: Loc.pick(
                      'Gagal memuat informasi',
                      'Failed to load',
                      'تعذّر التحميل',
                    ),
                    message: _loadError,
                    onAction: _load,
                  )
                else ...[
                  for (final book in targetBooks) ...[
                    _ExclusiveEditionShowcaseCard(
                      book: book,
                      dark: dark,
                      processing: _processing,
                      onBuy: () => _checkoutBook(book),
                      onOpenDetail: () => Navigator.of(context).pushNamed(
                        AppRoutes.bookDetail,
                        arguments: book,
                      ),
                    ),
                    const SizedBox(height: OTSpacing.lg),
                  ],
                  if (freeCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.base,
                        vertical: OTSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: OTColors.surfaceSubtle(dark),
                        borderRadius: OTRadius.cardBorder,
                        border: Border.all(color: OTColors.borderSubtle(dark)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.offline_pin_outlined,
                            size: 18,
                            color: secondary,
                          ),
                          const SizedBox(width: OTSpacing.sm),
                          Expanded(
                            child: Text(
                              Loc.pick(
                                '$freeCount kitab matan, risalah, dan marsad lainnya tersedia gratis penuh dan siap dibaca offline.',
                                '$freeCount foundational treatises and Marsad volumes are included free offline.',
                                'يتوفر $freeCount كتابًا من المتون والرسائل والمرصد مجانًا بالكامل دون إنترنت.',
                              ),
                              style: OTTypography.caption(color: secondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: OTSpacing.lg),
                  Container(
                    padding: const EdgeInsets.all(OTSpacing.lg),
                    decoration: BoxDecoration(
                      color: OTColors.surface(dark),
                      borderRadius: OTRadius.cardBorder,
                      border: Border.all(color: OTColors.border(dark)),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: OTSpacing.base,
                      runSpacing: OTSpacing.md,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                Loc.pick(
                                  'Punya Kode Akses?',
                                  'Have an Access Code?',
                                  'هل لديك رمز تفعيل؟',
                                ),
                                style: OTTypography.cardTitle(color: primary),
                              ),
                              const SizedBox(height: OTSpacing.xxs),
                              Text(
                                Loc.pick(
                                  'Aktifkan kode perolehan dari majelis taklim atau admin Maktabah.',
                                  'Redeem a code issued by your study circle or Maktabah admin.',
                                  'فعّل رمز الوصول الصادر عن المجلس العلمي أو إدارة المكتبة.',
                                ),
                                style: OTTypography.caption(color: secondary),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final user = await MaktabahApiService.instance
                                .restoreCachedUser();
                            if (!context.mounted) return;
                            if (user == null || user.email.isEmpty) {
                              AppSnackBar.show(
                                context,
                                message: Loc.tr('redeemSignInFirst'),
                              );
                              await Navigator.of(context)
                                  .pushNamed(AppRoutes.login);
                              return;
                            }
                            await RedeemCodeSheet.show(
                              context,
                              onSuccess: _load,
                            );
                          },
                          icon: const Icon(Icons.key_outlined, size: 17),
                          label: Text(
                            Loc.pick(
                              'Aktifkan Kode',
                              'Redeem Code',
                              'تفعيل الرمز',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: OTSpacing.xxl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExclusiveEditionShowcaseCard extends StatelessWidget {
  const _ExclusiveEditionShowcaseCard({
    required this.book,
    required this.dark,
    required this.processing,
    required this.onBuy,
    required this.onOpenDetail,
  });

  final MaktabahBook book;
  final bool dark;
  final bool processing;
  final VoidCallback onBuy;
  final VoidCallback onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final highlights = <String>[
      Loc.pick(
        '${book.pageCount} halaman cetak penuh (${book.dimensionsCm})',
        '${book.pageCount} full print pages (${book.dimensionsCm})',
        '${book.pageCount} صفحة مطبوعة كاملة (${book.dimensionsCm})',
      ),
      if (book.footnotesCount > 0)
        Loc.pick(
          '${book.footnotesCount} hasyiyah tahkik dan catatan kaki ilmiah',
          '${book.footnotesCount} verified scholarly footnotes',
          '${book.footnotesCount} حاشية علمية محقّقة',
        ),
      Loc.pick(
        'Pencarian lintas bab & kalimat instan di brankas offline terenkripsi',
        'Instant full-text chapter & phrase search in encrypted offline vault',
        'بحث فوري شامل في الفصول والعبارات داخل الخزنة المشفّرة أوفلاين',
      ),
      Loc.pick(
        'Sekali perolehan selamanya · aktif hingga 3 perangkat bersamaan',
        'Lifetime access · active across up to 3 devices simultaneously',
        'امتلاك مدى الحياة · يعمل على ٣ أجهزة في وقت واحد',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(OTSpacing.xs),
      decoration: BoxDecoration(
        color: OTColors.primaryContainer(dark),
        borderRadius: OTRadius.heroBorder,
        border: Border.all(
          color: OTColors.accent(dark),
          width: 1.6,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(OTSpacing.xl),
        decoration: BoxDecoration(
          color: OTColors.surface(dark),
          borderRadius: OTRadius.cardBorder,
          border: Border.all(color: OTColors.borderSubtle(dark)),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 620;
            final cover = Center(
              child: BookCoverFrame(
                book: book,
                width: wide ? 186 : 164,
                height: wide ? 262 : 232,
                interactive: true,
              ),
            );
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Segel Edisi Eksklusif monokrom bergaris ganda
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.md,
                    vertical: OTSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: OTColors.accent(dark),
                    borderRadius: OTRadius.chipBorder,
                  ),
                  child: Text(
                    Loc.pick(
                      '◆  KITAB EKSKLUSIF',
                      '◆  EXCLUSIVE BOOK',
                      '◆  الكتاب الخاص',
                    ),
                    style: OTTypography.metadataTag(
                      color: OTColors.onAccent(dark),
                    ),
                  ),
                ),
                const SizedBox(height: OTSpacing.md),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      book.titleAr,
                      textAlign: TextAlign.right,
                      style: OTTypography.arabicCardTitle(color: primary),
                    ),
                  ),
                ),
                const SizedBox(height: OTSpacing.xxs),
                Text(
                  book.titleId,
                  style: OTTypography.displayLarge(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  book.authorId,
                  style: OTTypography.captionMedium(color: secondary),
                ),
                const SizedBox(height: OTSpacing.base),
                Divider(height: 1, color: OTColors.borderSubtle(dark)),
                const SizedBox(height: OTSpacing.base),
                for (final item in highlights)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: OTSpacing.xxs),
                          child: Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: primary,
                          ),
                        ),
                        const SizedBox(width: OTSpacing.sm),
                        Expanded(
                          child: Text(
                            item,
                            style: OTTypography.body(color: primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: OTSpacing.base),
                if (book.isOwned)
                  Row(
                    children: [
                      Icon(Icons.verified_rounded, size: 20, color: primary),
                      const SizedBox(width: OTSpacing.sm),
                      Expanded(
                        child: Text(
                          Loc.pick(
                            'Sudah menjadi milik Anda · Siap dibuka di Maktabah',
                            'Owned · Ready to read in Maktabah',
                            'مملوك بالفعل · جاهز للمطالعة في المكتبة',
                          ),
                          style: OTTypography.bodyMedium(color: primary),
                        ),
                      ),
                      const SizedBox(width: OTSpacing.sm),
                      FilledButton(
                        onPressed: onOpenDetail,
                        child: Text(
                          Loc.pick('Buka Kitab', 'Open Book', 'افتح الكتاب'),
                        ),
                      ),
                    ],
                  )
                else ...[
                  PromoPrice(
                    amount: book.priceIdr,
                    regularAmount: book.regularPriceIdr > 0
                        ? book.regularPriceIdr
                        : book.priceIdr,
                  ),
                  const SizedBox(height: OTSpacing.md),
                  Wrap(
                    spacing: OTSpacing.sm,
                    runSpacing: OTSpacing.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: processing ? null : onBuy,
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: Text(
                          Loc.pick(
                            'Miliki Kitab · ${ProductPricing.formatLocalPrice(book.priceIdr)}',
                            'Acquire Book · ${ProductPricing.formatLocalPrice(book.priceIdr)}',
                            'اقتناء الكتاب · ${ProductPricing.formatLocalPrice(book.priceIdr)}',
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: onOpenDetail,
                        icon: const Icon(Icons.menu_book_outlined, size: 18),
                        label: Text(
                          Loc.pick(
                            'Lihat Detail & Sampel',
                            'Details & Sample',
                            'التفاصيل والعينة',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );

            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cover,
                  const SizedBox(width: OTSpacing.xl),
                  Expanded(child: details),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                cover,
                const SizedBox(height: OTSpacing.lg),
                details,
              ],
            );
          },
        ),
      ),
    );
  }
}
