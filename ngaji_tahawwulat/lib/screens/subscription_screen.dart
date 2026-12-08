import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
import '../core/channel_policy.dart';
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
import '../services/play_billing_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/payment_checkout_sheet.dart';
import '../widgets/payment_success_dialog.dart';
import '../widgets/promo_price.dart';
import '../widgets/redeem_code_sheet.dart';

/// Etalase Langganan Maktabah Pro & Kitab Induk Eksklusif (`Syarh al-Usus`).
/// Menghormati isolasi kanal `direct` (Midtrans + Wakaf/Redeem) vs `playstore` (Play Billing).
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final PaymentService _paymentService = PaymentService();
  final PlayBillingService _playBillingService = PlayBillingService();
  List<MaktabahBook> _books = const [MaktabahBook.syarhAlUsusFallback];
  List<MaktabahProPlan> _plans = MaktabahProPlan.defaultCatalog;
  MaktabahSessionUser? _user;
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
      final cachedUser = await MaktabahApiService.instance.restoreCachedUser();
      final instant = await MaktabahApiService.instance.loadCachedCatalog() ??
          await MaktabahApiService.instance.loadBundledCatalog();
      if (instant != null && instant.books.isNotEmpty && mounted) {
        setState(() {
          _user = cachedUser;
          _books = instant.books;
          if (instant.proPlans.isNotEmpty) _plans = instant.proPlans;
          _loading = false;
          _loadError = null;
        });
      }
      final snap = await MaktabahApiService.instance.fetchCatalog();
      final plans = snap.proPlans.isNotEmpty
          ? snap.proPlans
          : await MaktabahApiService.instance.fetchPlans();
      final refreshedUser = MaktabahApiService.instance.currentUserNotifier.value ??
          await MaktabahApiService.instance.restoreCachedUser();
      if (!mounted) return;
      setState(() {
        _user = refreshedUser;
        _books = snap.books.isNotEmpty
            ? snap.books
            : [MaktabahBook.syarhAlUsusFallback];
        _plans = plans;
        _loading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_books.isEmpty) {
          _loadError = Loc.pick(
            'Gagal memuat informasi langganan & edisi eksklusif.',
            'Failed to load subscription and exclusive edition details.',
            'تعذّر تحميل تفاصيل الاشتراك والإصدار الخاص.',
          );
        }
      });
    }
  }

  Future<void> _checkoutPlan(MaktabahProPlan plan) async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (user == null || user.email.isEmpty) {
      if (mounted) Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    setState(() => _processing = true);
    try {
      bool paid = false;
      if (AppChannelPolicy.usePlayBilling) {
        await _playBillingService.purchaseAndVerify(
          productId: plan.playProductId,
          isSubscription: true,
        );
        paid = true;
      } else {
        final session = await _paymentService.createCheckoutSession(
          itemType: 'subscription',
          itemId: plan.planId,
          name: user.name,
        );
        if (!mounted) return;
        paid = (await PaymentCheckoutSheet.show(
              context,
              paymentUrl: session['paymentUrl'].toString(),
              invoiceNumber: session['invoiceNumber'].toString(),
              trxId: session['trxId']?.toString(),
              planTitle: plan.titleId,
              amount: plan.priceIdr,
              regularAmount: plan.regularPriceIdr > 0
                  ? plan.regularPriceIdr
                  : plan.priceIdr,
            )) ==
            true;
      }
      if (paid && mounted) {
        await MaktabahApiService.instance.refreshMe().catchError((_) => user);
        await _load();
        if (!mounted) return;
        await PaymentSuccessDialog.show(
          context,
          title: Loc.pick(
            'Maktabah Pro Aktif',
            'Maktabah Pro Activated',
            'تم تفعيل مكتبة برو',
          ),
          subtitle: plan.titleId,
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: MaktabahApiService.formatError(
            e,
            fallback: Loc.pick(
              'Pembayaran langganan belum dapat diproses saat ini.',
              'Subscription payment could not be processed right now.',
              'تعذّرت معالجة اشتراك برو حاليًا.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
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
      bool paid = false;
      if (AppChannelPolicy.usePlayBilling) {
        await _playBillingService.purchaseAndVerify(
          productId: book.bookId == 'syarh_al_usus'
              ? 'syarh_al_usus_permanent'
              : book.bookId,
          isSubscription: false,
        );
        paid = true;
      } else {
        final session = await _paymentService.createCheckoutSession(
          itemType: 'book',
          itemId: book.bookId,
          name: user.name,
        );
        if (!mounted) return;
        paid = (await PaymentCheckoutSheet.show(
              context,
              paymentUrl: session['paymentUrl'].toString(),
              invoiceNumber: session['invoiceNumber'].toString(),
              trxId: session['trxId']?.toString(),
              planTitle: book.titleId,
              amount: book.priceIdr,
              regularAmount: book.regularPriceIdr > 0
                  ? book.regularPriceIdr
                  : book.priceIdr,
            )) ==
            true;
      }
      if (paid && mounted) {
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
    final eligibleIntro = _user?.eligibleForIntro ?? true;
    final visiblePlans = _plans
        .where((p) => !p.isIntro || eligibleIntro)
        .toList(growable: false);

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
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.all(OTSpacing.xl),
              children: [
                Text(
                  Loc.pick(
                    'Maktabah Pro & Edisi Tahqiq',
                    'Maktabah Pro & Tahqiq Editions',
                    'مكتبة برو والطبعة المحقّقة',
                  ),
                  style: OTTypography.editorialHero(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  Loc.pick(
                    '43 kitab matan dasar tetap gratis offline. Tingkatkan ke Pro untuk edisi Thab\'ah Maktabah (Tahqiq), terjemahan Indonesia, Tautan Matan–Syarh, Lembar Majelis, dan Syarh al-Usus.',
                    '43 foundational volumes stay free offline. Upgrade to Pro for verified Tahqiq editions, Indonesian translations, Matan–Syarh linking, study dossiers, and Syarh al-Usus.',
                    'تبقى ٤٣ كتابًا من المتون مجانية أوفلاين. اشترك في برو للوصول إلى الطبعة المحقّقة والترجمة وربط المتن بالشرح وأدوات الباحث وشرح الأسس.',
                  ),
                  style: OTTypography.body(color: secondary),
                ),
                const SizedBox(height: OTSpacing.xl),
                if (_user?.hasProAccess == true) ...[
                  _ActiveProBanner(user: _user!, dark: dark),
                  const SizedBox(height: OTSpacing.lg),
                ],
                if (_loading && _books.isEmpty)
                  QuietStateView.loading(
                    message: Loc.pick(
                      'Memuat paket Pro & detail kitab…',
                      'Loading Pro plans and edition details…',
                      'جارٍ تحميل خطط برو وتفاصيل الكتاب…',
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
                  Text(
                    Loc.pick(
                      'Pilih Paket Maktabah Pro',
                      'Choose Maktabah Pro Plan',
                      'اختر باقة مكتبة برو',
                    ),
                    style: OTTypography.sectionTitle(color: primary),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    AppChannelPolicy.isPlayStore
                        ? Loc.pick(
                            'Pembayaran dikelola aman melalui Google Play Billing. Berlangganan 24 bulan berturut-turut membuka hak milik permanen katalog.',
                            'Managed securely via Google Play Billing. 24 consecutive Pro months unlock permanent legacy ownership.',
                            'تُدار المدفوعات عبر Google Play. الاشتراك ٢٤ شهرًا متتاليًا يمنح التمليك الدائم.',
                          )
                        : Loc.pick(
                            'Paket bulanan Direct khusus QRIS & dompet digital (non-VA). Langganan 24 bulan berturut-turut otomatis menjadi milik permanen (Legacy).',
                            'Direct monthly plans use QRIS & e-wallets only (no VA fee leakage). 24 consecutive Pro months grant permanent Legacy ownership.',
                            'الباقة الشهرية المباشرة عبر QRIS والمحافظ الرقمية. ٢٤ شهرًا متتاليًا تمنح التمليك الدائم.',
                          ),
                    style: OTTypography.caption(color: secondary),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  LayoutBuilder(
                    builder: (context, box) {
                      final cols = box.maxWidth >= 740 ? 2 : 1;
                      final width = cols == 2
                          ? (box.maxWidth - OTSpacing.md) / 2
                          : box.maxWidth;
                      return Wrap(
                        spacing: OTSpacing.md,
                        runSpacing: OTSpacing.md,
                        children: [
                          for (final plan in visiblePlans)
                            SizedBox(
                              width: width,
                              child: _ProPlanCard(
                                plan: plan,
                                dark: dark,
                                processing: _processing,
                                usePlayPricing: AppChannelPolicy.isPlayStore,
                                onSelect: () => _checkoutPlan(plan),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: OTSpacing.xl),
                  _TierComparisonMatrix(dark: dark),
                  const SizedBox(height: OTSpacing.xl),
                  Text(
                    Loc.pick(
                      'Atau Miliki Satuan Secara Permanen',
                      'Or Acquire Permanently One-Time',
                      'أو اقتنِ الكتاب المفرد بشكل دائم',
                    ),
                    style: OTTypography.sectionTitle(color: primary),
                  ),
                  const SizedBox(height: OTSpacing.md),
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
                  if (AppChannelPolicy.allowRedeemAccessCodeUi) ...[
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
                                    'Punya Kode Akses atau Wakaf Santri?',
                                    'Have an Access or Waqf Code?',
                                    'هل لديك رمز تفعيل أو وقف؟',
                                  ),
                                  style: OTTypography.cardTitle(color: primary),
                                ),
                                const SizedBox(height: OTSpacing.xxs),
                                Text(
                                  Loc.pick(
                                    'Tukarkan kode akses Pro Wakaf, beasiswa santri, atau pembelian majelis.',
                                    'Redeem a Waqf Pro, student grant, or study circle access code.',
                                    'فعّل رمز الوقف أو رمز تفعيل المجلس العلمي.',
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

class _ActiveProBanner extends StatelessWidget {
  const _ActiveProBanner({required this.user, required this.dark});
  final MaktabahSessionUser user;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final months = user.proMonthsAccumulated.clamp(0, 24);
    return Container(
      padding: const EdgeInsets.all(OTSpacing.base),
      decoration: BoxDecoration(
        color: OTColors.primaryContainer(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.accent(dark), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_rounded, size: 20, color: primary),
              const SizedBox(width: OTSpacing.sm),
              Expanded(
                child: Text(
                  user.hasLegacy24m
                      ? Loc.pick(
                          'Status: Milik Permanen 24 Bulan (Legacy)',
                          'Status: 24-Month Legacy Permanent Ownership',
                          'الحالة: تمليك دائم بعد ٢٤ شهرًا',
                        )
                      : Loc.pick(
                          'Status: Maktabah Pro Aktif (${user.proPlanId.isNotEmpty ? user.proPlanId : "pro"})',
                          'Status: Maktabah Pro Active',
                          'الحالة: اشتراك برو مفعّل',
                        ),
                  style: OTTypography.cardTitle(color: primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            user.hasLegacy24m
                ? Loc.pick(
                    'Akses permanen Anda tidak akan hilang meski langganan dihentikan.',
                    'Your permanent legacy unlock remains intact even after unsubscribing.',
                    'يظل التمليك الدائم محفوظًا حتى بعد إنهاء الاشتراك.',
                  )
                : Loc.pick(
                    'Progres Milik Permanen 24 Bulan: $months / 24 bulan tercatat (${user.proExpiresAt ?? "aktif"}).',
                    '24-Month Legacy progress: $months / 24 months accumulated.',
                    'تقدّم التمليك الدائم: $months / ٢٤ شهرًا.',
                  ),
            style: OTTypography.caption(color: secondary),
          ),
        ],
      ),
    );
  }
}

class _ProPlanCard extends StatelessWidget {
  const _ProPlanCard({
    required this.plan,
    required this.dark,
    required this.processing,
    required this.usePlayPricing,
    required this.onSelect,
  });

  final MaktabahProPlan plan;
  final bool dark;
  final bool processing;
  final bool usePlayPricing;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final price = usePlayPricing ? plan.playPriceIdr : plan.priceIdr;
    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: plan.isFeatured
            ? OTColors.primaryContainer(dark)
            : OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(
          color: plan.isFeatured
              ? OTColors.accent(dark)
              : OTColors.border(dark),
          width: plan.isFeatured ? 1.8 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (plan.isFeatured || plan.isIntro) ...[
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
                plan.isFeatured
                    ? Loc.pick('PILIHAN UTAMA', 'BEST VALUE', 'الأفضل قيمة')
                    : Loc.pick('PROMO BULAN KE-1', 'FIRST-MONTH INTRO', 'عرض الشهر الأول'),
                style: OTTypography.metadataTag(color: OTColors.onAccent(dark)),
              ),
            ),
            const SizedBox(height: OTSpacing.sm),
          ],
          Text(plan.titleId, style: OTTypography.cardTitle(color: primary)),
          const SizedBox(height: OTSpacing.xxs),
          Text(plan.subtitleId, style: OTTypography.caption(color: secondary)),
          const SizedBox(height: OTSpacing.base),
          PromoPrice(
            amount: price,
            regularAmount:
                plan.regularPriceIdr > price ? plan.regularPriceIdr : price,
          ),
          const SizedBox(height: OTSpacing.base),
          SizedBox(
            width: double.infinity,
            child: plan.isFeatured
                ? FilledButton(
                    onPressed: processing ? null : onSelect,
                    child: Text(
                      Loc.pick(
                        'Aktifkan Pro Tahunan',
                        'Start Yearly Pro',
                        'تفعيل باقة السنة',
                      ),
                    ),
                  )
                : OutlinedButton(
                    onPressed: processing ? null : onSelect,
                    child: Text(
                      Loc.pick(
                        'Pilih Paket Ini',
                        'Choose Plan',
                        'اختر هذه الباقة',
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TierComparisonMatrix extends StatelessWidget {
  const _TierComparisonMatrix({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final rows = <(String, String, String, String)>[
      (
        Loc.pick('43 Kitab Dasar & Frasa Persis', '43 Base Books & Exact Search', '٤٣ كتابًا والبحث الدقيق'),
        Loc.pick('Gratis penuh', 'Free offline', 'مجاني بالكامل'),
        Loc.pick('Penuh + filter bab', 'Full + chapter filter', 'كامل + تصفية الأبواب'),
        Loc.pick('Gratis penuh', 'Free offline', 'مجاني بالكامل'),
      ),
      (
        Loc.pick('Thab\'ah Maktabah (Tahqiq)', 'Tahqiq Editions', 'الطبعة المحقّقة'),
        Loc.pick('Sampel awal', 'Sample only', 'عينة فقط'),
        Loc.pick('Semua kitab tahqiq', 'All verified editions', 'كافة الكتب المحقّقة'),
        Loc.pick('Sesuai kitab dibeli', 'Per acquired book', 'حسب الكتاب المقتنى'),
      ),
      (
        Loc.pick('Terjemahan Indonesia & Dwibahasa', 'Indonesian Bilingual Mode', 'الترجمة والوضع الثنائي'),
        Loc.pick('Sampel awal', 'Sample only', 'عينة فقط'),
        Loc.pick('Penuh semua judul', 'All translated books', 'كافة الترجمات'),
        Loc.pick('Sesuai kitab dibeli', 'Per acquired book', 'حسب الكتاب المقتنى'),
      ),
      (
        Loc.pick('Alat Riset (Matan–Syarh, Majelis, Muraja\'ah)', 'Research Tools (Matan–Syarh, Dossier)', 'أدوات البحث والمجالس'),
        Loc.pick('Markah & Wird dasar', 'Basic bookmarks', 'علامات وورد أساسي'),
        Loc.pick('Penuh + Sitasi otomatis', 'Full + Auto citations', 'كاملة + توثيق آلي'),
        Loc.pick('Baca offline penuh', 'Offline reading', 'قراءة أوفلاين كاملة'),
      ),
      (
        Loc.pick('Tetap milik Anda setelah berhenti?', 'Keep ownership after canceling?', 'هل يبقى ملكك بعد التوقف؟'),
        Loc.pick('Ya (43 kitab gratis)', 'Yes (43 free books)', 'نعم (٤٣ كتابًا مجانيًا)'),
        Loc.pick('Ya setelah 24 bulan berturut-turut', 'Yes after 24 consecutive months', 'نعم بعد ٢٤ شهرًا متتاليًا'),
        Loc.pick('Ya, selamanya', 'Yes, forever', 'نعم، مدى الحياة'),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            Loc.pick(
              'Perbandingan Hak Akses',
              'Access & Ownership Matrix',
              'مقارنة الصلاحيات والتملّك',
            ),
            style: OTTypography.cardTitle(color: primary),
          ),
          const SizedBox(height: OTSpacing.md),
          for (final row in rows) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: OTSpacing.sm),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: OTColors.borderSubtle(dark)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.$1, style: OTTypography.bodyMedium(color: primary)),
                  const SizedBox(height: OTSpacing.xs),
                  Wrap(
                    spacing: OTSpacing.lg,
                    runSpacing: OTSpacing.xs,
                    children: [
                      Text(
                        '${Loc.pick('Gratis', 'Free', 'مجاني')}: ${row.$2}',
                        style: OTTypography.caption(color: secondary),
                      ),
                      Text(
                        'Pro: ${row.$3}',
                        style: OTTypography.captionMedium(color: primary),
                      ),
                      Text(
                        '${Loc.pick('Satuan', 'Single', 'مفرد')}: ${row.$4}',
                        style: OTTypography.caption(color: secondary),
                      ),
                    ],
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
