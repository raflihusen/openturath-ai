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

enum _StoreSection { offlineBooks, proComingSoon }

/// Maktabah Pro disembunyikan sementara (12 Desember 2026) — tab, kartu
/// pratinjau, dan seksi Segera Hadir tidak ditampilkan. Aktifkan lagi dengan
/// `--dart-define=SHOW_MAKTABAH_PRO=true` bila sudah siap diluncurkan.
const bool _showMaktabahPro = bool.fromEnvironment('SHOW_MAKTABAH_PRO');

/// Etalase Maktabah Fikih Tahawwulat — memisahkan secara tegas antara:
/// 1) Pembelian Kitab Offline Permanen (tersedia sekarang via Midtrans / Kode Akses)
/// 2) Langganan Maktabah Pro (Segera Hadir / Coming Soon) dengan sorotan Edisi Tahqiq.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final PaymentService _paymentService = PaymentService();
  List<MaktabahBook> _books = const [];
  bool _isVip =
      MaktabahApiService.instance.currentUserNotifier.value?.isVip == true;
  bool _loading = true;
  String? _loadError;
  bool _processing = false;
  _StoreSection _section = _StoreSection.offlineBooks;

  @override
  void initState() {
    super.initState();
    MaktabahApiService.instance.currentUserNotifier
        .addListener(_onSessionChanged);
    _load();
  }

  @override
  void dispose() {
    MaktabahApiService.instance.currentUserNotifier
        .removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final vip =
        MaktabahApiService.instance.currentUserNotifier.value?.isVip == true;
    if (vip != _isVip) {
      setState(() => _isVip = vip);
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final instant = await MaktabahApiService.instance.loadCachedCatalog() ??
          await MaktabahApiService.instance.loadBundledCatalog();
      if (instant != null && instant.books.isNotEmpty && mounted) {
        setState(() {
          _isVip = user?.isVip == true;
          _books = instant.books;
          _loading = false;
          _loadError = null;
        });
      }
      final snap = await MaktabahApiService.instance.fetchCatalog();
      if (!mounted) return;
      setState(() {
        _isVip =
            MaktabahApiService.instance.currentUserNotifier.value?.isVip ==
                    true ||
                user?.isVip == true;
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
          Loc.pick(
            'Kitab & Langganan',
            'Books & Membership',
            'الكتب والاشتراك',
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.all(OTSpacing.xl),
              children: [
                // ── Pemisah Tegas: Beli Kitab Offline vs Langganan Pro (Segera Hadir) ──
                if (_showMaktabahPro) ...[
                Center(
                  child: BookstoreSegmentedTabs<_StoreSection>(
                    selected: _section,
                    onSelected: (next) => setState(() => _section = next),
                    items: [
                      (
                        value: _StoreSection.offlineBooks,
                        label: Loc.pick(
                          'Beli Kitab Offline',
                          'Buy Offline Books',
                          'شراء الكتب أوفلاين',
                        ),
                      ),
                      (
                        value: _StoreSection.proComingSoon,
                        label: Loc.pick(
                          'Maktabah Pro · Segera',
                          'Maktabah Pro · Soon',
                          'مكتبة برو · قريبًا',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: OTSpacing.xl),
                ],
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: _section == _StoreSection.proComingSoon
                      ? KeyedSubtree(
                          key: const ValueKey('pro_coming_soon'),
                          child: _MaktabahProComingSoonSection(
                            dark: dark,
                            onBackToOffline: () => setState(
                              () => _section = _StoreSection.offlineBooks,
                            ),
                          ),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('offline_books'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                Loc.pick(
                                  'Edisi Khusus Maktabah',
                                  'Special Library Edition',
                                  'الإصدار الخاص للمكتبة',
                                ),
                                style: OTTypography.editorialHero(color: primary),
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              Text(
                                Loc.pick(
                                  'Sekali bayar untuk selamanya tanpa biaya bulanan. Bisa dibaca tanpa internet hingga di 3 perangkat.',
                                  'One-time purchase with lifetime access and offline reading on up to 3 devices.',
                                  'شراء لمرة واحدة مدى الحياة دون اشتراك شهري، مع قراءة دون إنترنت على ٣ أجهزة.',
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
                                    isVip: _isVip,
                                    processing: _processing,
                                    onBuy: () => _checkoutBook(book),
                                    onOpenDetail: () =>
                                        Navigator.of(context).pushNamed(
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
                                      border: Border.all(
                                        color: OTColors.borderSubtle(dark),
                                      ),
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
                                              'يتوفر ${toArabicIndicDigits(freeCount)} كتابًا من المتون والرسائل والمرصد مجانًا بالكامل دون إنترنت.',
                                            ),
                                            style: OTTypography.caption(
                                              color: secondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: OTSpacing.lg),
                                // Pratinjau singkat menuju tab Maktabah Pro (Segera Hadir)
                                if (_showMaktabahPro) ...[
                                  _ProTeaserBannerCard(
                                    dark: dark,
                                    onExplorePro: () => setState(
                                      () => _section = _StoreSection.proComingSoon,
                                    ),
                                  ),
                                  const SizedBox(height: OTSpacing.lg),
                                ],
                                Container(
                                  padding: const EdgeInsets.all(OTSpacing.lg),
                                  decoration: BoxDecoration(
                                    color: OTColors.surface(dark),
                                    borderRadius: OTRadius.cardBorder,
                                    border:
                                        Border.all(color: OTColors.border(dark)),
                                  ),
                                  child: Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: OTSpacing.base,
                                    runSpacing: OTSpacing.md,
                                    children: [
                                      ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 460),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              Loc.pick(
                                                'Punya Kode Akses?',
                                                'Have an Access Code?',
                                                'هل لديك رمز تفعيل؟',
                                              ),
                                              style: OTTypography.cardTitle(
                                                color: primary,
                                              ),
                                            ),
                                            const SizedBox(
                                              height: OTSpacing.xxs,
                                            ),
                                            Text(
                                              Loc.pick(
                                                'Aktifkan kode perolehan dari majelis taklim atau admin Maktabah.',
                                                'Redeem a code issued by your study circle or Maktabah admin.',
                                                'فعّل رمز الوصول الصادر عن المجلس العلمي أو إدارة المكتبة.',
                                              ),
                                              style: OTTypography.caption(
                                                color: secondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          final user = await MaktabahApiService
                                              .instance
                                              .restoreCachedUser();
                                          if (!context.mounted) return;
                                          if (user == null ||
                                              user.email.isEmpty) {
                                            AppSnackBar.show(
                                              context,
                                              message:
                                                  Loc.tr('redeemSignInFirst'),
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
                                        icon: const Icon(
                                          Icons.key_outlined,
                                          size: 17,
                                        ),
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
                            ],
                          ),
                        ),
                ),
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
    required this.isVip,
    required this.processing,
    required this.onBuy,
    required this.onOpenDetail,
  });

  final MaktabahBook book;
  final bool dark;
  final bool isVip;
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
        '${toArabicIndicDigits(book.pageCount)} صفحة مطبوعة كاملة (${book.dimensionsCm})',
      ),
      if (book.footnotesCount > 0)
        Loc.pick(
          '${book.footnotesCount} hasyiyah tahkik dan catatan kaki ilmiah',
          '${book.footnotesCount} verified scholarly footnotes',
          '${toArabicIndicDigits(book.footnotesCount)} حاشية علمية محقّقة',
        ),
      Loc.pick(
        'Pencarian lintas bab & kalimat instan langsung di dalam kitab',
        'Instant full-text chapter & phrase search across the book',
        'بحث فوري شامل في الفصول والعبارات داخل الكتاب',
      ),
      Loc.pick(
        'Sekali beli tanpa langganan · aktif hingga 3 perangkat (offline hingga 45 hari per sinkronisasi)',
        'One-time purchase · up to 3 devices (offline up to 45 days per sync)',
        'شراء لمرة واحدة دون اشتراك · يعمل على ٣ أجهزة (أوفلاين حتى ٤٥ يومًا لكل مزامنة)',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(OTSpacing.xl),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.heroBorder,
        border: Border.all(
          color: OTColors.accent(dark),
          width: 1.6,
        ),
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
                      textAlign: TextAlign.start,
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
                if (book.isOwned || isVip)
                  Wrap(
                    spacing: OTSpacing.md,
                    runSpacing: OTSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.md,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: OTColors.surfaceSubtle(dark),
                          borderRadius: OTRadius.pillBorder,
                          border: Border.all(
                            color: OTColors.borderStrong(dark),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 16,
                              color: primary,
                            ),
                            const SizedBox(width: OTSpacing.xs),
                            Text(
                              book.isOwned
                                  ? Loc.pick(
                                      'Sudah Dibeli · Akses Permanen',
                                      'Purchased · Lifetime Access',
                                      'تم الشراء · وصول دائم',
                                    )
                                  : Loc.pick(
                                      'Akses VIP Aktif',
                                      'VIP Access Active',
                                      'وصول خاص مفعّل',
                                    ),
                              style: OTTypography.captionMedium(color: primary),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: onOpenDetail,
                        icon: const Icon(Icons.menu_book_outlined, size: 17),
                        label: Text(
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
    );
  }
}

class _ProTeaserBannerCard extends StatelessWidget {
  const _ProTeaserBannerCard({
    required this.dark,
    required this.onExplorePro,
  });

  final bool dark;
  final VoidCallback onExplorePro;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.primaryContainer(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderStrong(dark)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: OTSpacing.base,
        runSpacing: OTSpacing.md,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.sm,
                    vertical: OTSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: OTColors.accent(dark),
                    borderRadius: OTRadius.chipBorder,
                  ),
                  child: Text(
                    Loc.pick(
                      'MAKTABAH PRO · SEGERA HADIR',
                      'MAKTABAH PRO · COMING SOON',
                      'مكتبة برو · قريبًا',
                    ),
                    style: OTTypography.metadataTag(
                      color: OTColors.onAccent(dark),
                    ),
                  ),
                ),
                const SizedBox(height: OTSpacing.sm),
                Text(
                  Loc.pick(
                    'Edisi Tahqiq Mendalam, Takhrij Hadis & Terjemahan',
                    'Deep Tahqiq Editions, Hadith Takhrij & Translations',
                    'الطبعة المحقّقة، تخريج الأحاديث، والترجمات',
                  ),
                  style: OTTypography.cardTitle(color: primary),
                ),
                const SizedBox(height: OTSpacing.xxs),
                Text(
                  Loc.pick(
                    'Setiap kitab dilengkapi pilihan Versi Asli Penulis & Edisi Tahqiq Maktabah Fikih Tahawwulat yang merevisi salah cetak dan memperdalam catatan kaki.',
                    'Every volume will include both the Author Original Edition and the Maktabah Deep Tahqiq Edition with verified revisions and footnotes.',
                    'يتضمّن كل كتاب النسخة الأصلية للمؤلف إلى جانب طبعة مكتبة فقه التحولات المحقّقة مع تصويب الأخطاء وتخريج الأحاديث.',
                  ),
                  style: OTTypography.caption(color: secondary),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: onExplorePro,
            icon: const Icon(Icons.auto_awesome_outlined, size: 17),
            label: Text(
              Loc.pick('Lihat Rencana Fitur', 'Preview Features', 'استعراض المزايا'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MaktabahProComingSoonSection extends StatelessWidget {
  const _MaktabahProComingSoonSection({
    required this.dark,
    required this.onBackToOffline,
  });

  final bool dark;
  final VoidCallback onBackToOffline;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final features = <({IconData icon, String title, String desc})>[
      (
        icon: Icons.auto_stories_outlined,
        title: Loc.pick(
          'Dua Versi Setiap Kitab (Asli & Tahqiq)',
          'Two Editions Per Book (Original & Tahqiq)',
          'طبعتان لكل كتاب (الأصلية والمحقّقة)',
        ),
        desc: Loc.pick(
          'Bandingkan naskah cetakan asli penulis dengan Edisi Tahqiq Maktabah Fikih Tahawwulat yang ditahqiq mendalam per ibarah, memperbaiki salah cetak edisi lama, merapikan harakat & rasm ayat, serta dilengkapi takhrij hadis.',
          'Compare the author original print with the Maktabah Deep Tahqiq Edition—carefully verified phrase by phrase with print corrections, standardized vocalization, Quranic script checks, and hadith takhrij.',
          'قارن بين الطبعة الأصلية للمؤلف وطبعة مكتبة فقه التحولات المحقّقة عبارةً بعبارة، مع تصويب أخطاء الطبعات السابقة وضبط الآيات وتخريج الأحاديث.',
        ),
      ),
      (
        icon: Icons.translate_rounded,
        title: Loc.pick(
          'Edisi Terjemahan Indonesia & Dwibahasa',
          'Indonesian Translations & Bilingual View',
          'الترجمات الإندونيسية والعرض ثنائي اللغة',
        ),
        desc: Loc.pick(
          'Akses seluruh kitab terjemahan resmi beserta mode tampilan berdampingan Arab–Indonesia untuk memudahkan pemahaman di majelis maupun bacaan mandiri.',
          'Access official translations alongside side-by-side Arabic–Indonesian reading mode for study circles and independent learners.',
          'وصول كامل للترجمات المعتمدة مع عرض متقابل للعربية والإندونيسية لتيسير الفهم والمذاكرة.',
        ),
      ),
      (
        icon: Icons.menu_book_outlined,
        title: Loc.pick(
          'Indeks Istilah & Takhrij Hadis Interaktif',
          'Terminology Index & Interactive Takhrij',
          'معجم المصطلحات وتخريج الأحاديث',
        ),
        desc: Loc.pick(
          'Telusuri definisi istilah kunci Fikih Tahawwulat beserta sumber ayat, derajat hadis, dan rujukan halaman di seluruh kitab.',
          'Explore key Fiqh al-Tahawwulat terms alongside Quranic references, hadith takhrij notes, and page citations across books.',
          'استعرض مصطلحات فقه التحوّلات مع تخريج الأحاديث وعزو الآيات ومواضعها في سائر الكتب.',
        ),
      ),
      (
        icon: Icons.library_books_outlined,
        title: Loc.pick(
          'Lembar Majelis & Sitasi Otomatis',
          'Study Dossiers & Automatic Citations',
          'ملفات المجالس والتوثيق التلقائي',
        ),
        desc: Loc.pick(
          'Kumpulkan kutipan bertahqiq, terjemah, dan catatan pribadi dalam folder kajian lalu ekspor menjadi ringkasan rapi lengkap dengan nama kitab, bab, dan nomor halaman.',
          'Organize verified excerpts, translations, and study notes into thematic dossiers ready to export with full book, chapter, and page citations.',
          'اجمع النصوص المحقّقة وملاحظاتك في ملفات علمية مرتّبة وقابلة للتصدير مع توثيق الكتاب والباب والصفحة.',
        ),
      ),
      (
        icon: Icons.history_edu_outlined,
        title: Loc.pick(
          'Muraja\'ah Harian Pintar',
          'Smart Daily Review (Muraja\'ah)',
          'المراجعة اليومية الذكية',
        ),
        desc: Loc.pick(
          'Pengingat berkala yang tenang untuk mengulang kutipan dan faedah penting yang Anda tandai agar ilmu tetap melekat.',
          'Gentle spaced-repetition reminders that resurface your saved quotes and takeaways so knowledge stays fresh.',
          'تذكير هادئ ومتدرّج لاستعادة الفوائد والاقتباسات التي حفظتها لترسيخ العلم.',
        ),
      ),
      (
        icon: Icons.devices_outlined,
        title: Loc.pick(
          'Pembaruan Edisi Otomatis & Sinkron 3 Perangkat',
          'Automatic Edition Updates & 3-Device Sync',
          'تحديثات تلقائية ومزامنة عبر ٣ أجهزة',
        ),
        desc: Loc.pick(
          'Setiap kitab tahqiq, terjemahan baru, dan perbaikan naskah hadir langsung di aplikasi tanpa perlu instal ulang, tersinkron di HP dan laptop.',
          'Every new tahqiq release, translation, and revision arrives directly in the app without reinstalling, synced across phone and desktop.',
          'تصل الطبعات المحقّقة والترجمات الجديدة مباشرة دون إعادة تثبيت التطبيق مع مزامنة سلسة.',
        ),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Hero Monokrom Editorial Maktabah Pro ──
        Container(
          padding: const EdgeInsets.all(OTSpacing.xl),
          decoration: BoxDecoration(
            color: OTColors.brandHero,
            borderRadius: OTRadius.heroBorder,
            border: Border.all(
              color: dark ? OTColors.borderDark : OTColors.brandHero,
            ),
            boxShadow: [
              BoxShadow(
                color: OTColors.shadow.withValues(alpha: dark ? 0.36 : 0.14),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.md,
                  vertical: OTSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: OTColors.onHero.withValues(alpha: 0.14),
                  borderRadius: OTRadius.pillBorder,
                  border: Border.all(
                    color: OTColors.onHero.withValues(alpha: 0.24),
                  ),
                ),
                child: Text(
                  Loc.pick(
                    'SEGERA HADIR · COMING SOON',
                    'COMING SOON',
                    'قريبًا · قيد الإعداد',
                  ),
                  style: OTTypography.metadataTag(color: OTColors.onHero),
                ),
              ),
              const SizedBox(height: OTSpacing.base),
              Text(
                Loc.pick(
                  'Maktabah Pro — Edisi Tahqiq & Ruang Riset',
                  'Maktabah Pro — Deep Tahqiq & Research Suite',
                  'مكتبة برو — الطبعة المحقّقة وأدوات البحث',
                ),
                style: OTTypography.editorialHero(color: OTColors.onHero),
              ),
              const SizedBox(height: OTSpacing.sm),
              Text(
                Loc.pick(
                  'Dirancang khusus bagi penuntut ilmu, pengajar, dan peneliti Fikih Tahawwulat. Seluruh kitab asli gratis tetap dapat diakses selamanya tanpa hambatan.',
                  'Crafted for dedicated students, teachers, and researchers of Fiqh al-Tahawwulat. All free original texts remain open forever.',
                  'صُمِّمت لطلبة العلم والباحثين في فقه التحوّلات، مع بقاء جميع الكتب الأصلية المجانية متاحة دائمًا دون قيود.',
                ),
                style: OTTypography.body(
                  color: OTColors.onHero.withValues(alpha: 0.78),
                ),
              ),
              const SizedBox(height: OTSpacing.xl),
              // ── Kartu Perbandingan Sorotan Utama: Versi Asli vs Edisi Tahqiq Maktabah ──
              LayoutBuilder(
                builder: (context, c) {
                  final sideBySide = c.maxWidth >= 560;
                  final originalBox = _EditionCompareCard(
                    badge: Loc.pick('VERSI ASLI', 'ORIGINAL', 'الأصلية'),
                    title: Loc.pick(
                      'Cetakan Asli Penulis',
                      'Author Original Edition',
                      'الطبعة الأصلية للمؤلف',
                    ),
                    points: [
                      Loc.pick(
                        'Naskah lengkap sesuai cetakan asli yang beredar',
                        'Full text matching the original published print',
                        'النص الكامل وفق الطبعة الأصلية المتداولة',
                      ),
                      Loc.pick(
                        'Tetap tersedia gratis & bisa dibaca offline',
                        'Always free and ready for offline reading',
                        'متاحة مجانًا دائمًا وللقراءة دون اتصال',
                      ),
                    ],
                    highlighted: false,
                  );
                  final tahqiqBox = _EditionCompareCard(
                    badge: Loc.pick(
                      'EDISI TAHQIQ MAKTABAH',
                      'MAKTABAH TAHQIQ EDITION',
                      'طبعة المكتبة المحقّقة',
                    ),
                    title: Loc.pick(
                      'Tahqiq Mendalam per Ibarah',
                      'Deep Phrase-by-Phrase Tahqiq',
                      'تحقيق معمّق عبارةً بعبارة',
                    ),
                    points: [
                      Loc.pick(
                        'Revisi & ralat kesalahan cetak dari edisi asli',
                        'Verified corrections of misprints from earlier editions',
                        'تصويب الأخطاء المطبعية ومراجعة المواضع المنقّحة',
                      ),
                      Loc.pick(
                        'Takhrij hadis, verifikasi rasm ayat & catatan kaki ilmiah',
                        'Hadith takhrij, Quranic script verification & scholarly notes',
                        'تخريج الأحاديث وضبط الآيات وحواشٍ علمية دقيقة',
                      ),
                    ],
                    highlighted: true,
                  );
                  if (sideBySide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: originalBox),
                        const SizedBox(width: OTSpacing.md),
                        Expanded(child: tahqiqBox),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      originalBox,
                      const SizedBox(height: OTSpacing.md),
                      tahqiqBox,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: OTSpacing.xl),
        Text(
          Loc.pick(
            'Fitur Utama Maktabah Pro',
            'What Comes With Maktabah Pro',
            'أبرز مزايا مكتبة برو',
          ),
          style: OTTypography.sectionTitle(color: primary),
        ),
        const SizedBox(height: OTSpacing.md),
        LayoutBuilder(
          builder: (context, c) {
            final twoCols = c.maxWidth >= 620;
            if (!twoCols) {
              return Column(
                children: [
                  for (var i = 0; i < features.length; i++) ...[
                    if (i > 0) const SizedBox(height: OTSpacing.md),
                    _ProFeatureCard(
                      dark: dark,
                      icon: features[i].icon,
                      title: features[i].title,
                      description: features[i].desc,
                    ),
                  ],
                ],
              );
            }
            return Column(
              children: [
                for (var i = 0; i < features.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: OTSpacing.md),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _ProFeatureCard(
                            dark: dark,
                            icon: features[i].icon,
                            title: features[i].title,
                            description: features[i].desc,
                          ),
                        ),
                        const SizedBox(width: OTSpacing.md),
                        Expanded(
                          child: i + 1 < features.length
                              ? _ProFeatureCard(
                                  dark: dark,
                                  icon: features[i + 1].icon,
                                  title: features[i + 1].title,
                                  description: features[i + 1].desc,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: OTSpacing.xl),
        Container(
          padding: const EdgeInsets.all(OTSpacing.lg),
          decoration: BoxDecoration(
            color: OTColors.surfaceSubtle(dark),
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
                constraints: const BoxConstraints(maxWidth: 500),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Loc.pick(
                        'Sedang Disiapkan Bersama Tim Tahqiq',
                        'Currently in Preparation with Our Tahqiq Team',
                        'قيد الإعداد مع فريق التحقيق العلمي',
                      ),
                      style: OTTypography.cardTitle(color: primary),
                    ),
                    const SizedBox(height: OTSpacing.xxs),
                    Text(
                      Loc.pick(
                        'Langganan Maktabah Pro belum dibuka untuk umum. Sementara itu, Anda sudah dapat memiliki Edisi Khusus Syarh al-Usus secara permanen.',
                        'Maktabah Pro subscriptions are not open yet. In the meantime, you can already purchase the lifetime offline edition of Syarh al-Usus.',
                        'لم يُفتح الاشتراك في مكتبة برو بعد. يمكنك حاليًا اقتناء الإصدار الخاص من شرح الأسس والمنطلقات مدى الحياة.',
                      ),
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: onBackToOffline,
                child: Text(
                  Loc.pick(
                    'Lihat Kitab Offline',
                    'View Offline Books',
                    'عرض الكتب أوفلاين',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditionCompareCard extends StatelessWidget {
  const _EditionCompareCard({
    required this.badge,
    required this.title,
    required this.points,
    required this.highlighted,
  });

  final String badge;
  final String title;
  final List<String> points;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(OTSpacing.base),
      decoration: BoxDecoration(
        color: OTColors.onHero.withValues(alpha: highlighted ? 0.13 : 0.06),
        borderRadius: OTRadius.inputBorder,
        border: Border.all(
          color: OTColors.onHero.withValues(alpha: highlighted ? 0.42 : 0.16),
          width: highlighted ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            badge,
            style: OTTypography.metadataTag(
              color: OTColors.onHero.withValues(alpha: highlighted ? 1.0 : 0.7),
            ),
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            title,
            style: OTTypography.cardTitle(color: OTColors.onHero),
          ),
          const SizedBox(height: OTSpacing.sm),
          for (final pt in points) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: OTSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: OTSpacing.xxs),
                    child: Icon(
                      highlighted
                          ? Icons.verified_outlined
                          : Icons.check_rounded,
                      size: 15,
                      color: OTColors.onHero.withValues(alpha: 0.88),
                    ),
                  ),
                  const SizedBox(width: OTSpacing.xs),
                  Expanded(
                    child: Text(
                      pt,
                      style: OTTypography.caption(
                        color: OTColors.onHero.withValues(alpha: 0.84),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProFeatureCard extends StatelessWidget {
  const _ProFeatureCard({
    required this.dark,
    required this.icon,
    required this.title,
    required this.description,
  });

  final bool dark;
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.border(dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: OTColors.surfaceSubtle(dark),
              borderRadius: OTRadius.inputBorder,
              border: Border.all(color: OTColors.borderSubtle(dark)),
            ),
            child: Icon(icon, size: 19, color: primary),
          ),
          const SizedBox(height: OTSpacing.md),
          Text(title, style: OTTypography.cardTitle(color: primary)),
          const SizedBox(height: OTSpacing.xs),
          Text(description, style: OTTypography.caption(color: secondary)),
        ],
      ),
    );
  }
}
