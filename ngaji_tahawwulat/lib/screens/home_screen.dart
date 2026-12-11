import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_copy.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/dual_calendar.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/update_ready_banner.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

/// Beranda Resmi Maktabah Fikih Tahawwulat:
/// - Sambutan personal & pintasan pencarian Syamilah
/// - Kartu "Lanjut Baca" instan & Kalender ganda Hijriah/Masehi bersudut mulus
/// - Spanduk korsel 3D pop-out parallax "Sorotan Maktabah"
/// - Kolofon editorial & adab mutalaah berdesain matang
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final OtbookVaultService _vault = OtbookVaultService();

  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  List<MaktabahBanner> _banners = MaktabahBanner.curatedFallbacks;
  BookReadingProgress? _lastRead = ReadingProgressService.lastReadSync;
  String _displayName = _extractUserName(
    MaktabahApiService.instance.currentUserNotifier.value,
  );
  int _offlineCount = 0;

  static String _extractUserName(MaktabahSessionUser? u) {
    if (u == null) return '';
    final n = u.name.trim();
    if (n.isNotEmpty) return n;
    return u.email.split('@').first;
  }

  @override
  void initState() {
    super.initState();
    ReadingProgressService.progressRevision.addListener(_onProgressChanged);
    MaktabahApiService.instance.currentUserNotifier
        .addListener(_onUserChanged);
    _hydrate();
  }

  void _onUserChanged() {
    if (!mounted) return;
    final name =
        _extractUserName(MaktabahApiService.instance.currentUserNotifier.value);
    if (name != _displayName) {
      setState(() => _displayName = name);
    }
  }

  void _onProgressChanged() {
    if (!mounted) return;
    setState(() {
      _lastRead = ReadingProgressService.lastReadSync;
    });
  }

  Future<int> _countOfflineReady(List<MaktabahBook> books) async {
    var count = 0;
    for (final b in books) {
      if (await _vault.hasBookReadyOffline(b)) count++;
    }
    return count;
  }

  Future<void> _hydrate() async {
    try {
      await ReadingProgressService.warmMemoryCache();
      final instantSnap =
          await MaktabahApiService.instance.loadCachedCatalog() ??
              await MaktabahApiService.instance.loadBundledCatalog();
      final cachedUser = await MaktabahApiService.instance.restoreCachedUser();
      if (instantSnap != null && instantSnap.books.isNotEmpty && mounted) {
        final instantOffline = await _countOfflineReady(instantSnap.books);
        if (mounted) {
          setState(() {
            _lastRead = ReadingProgressService.lastReadSync;
            _displayName = cachedUser?.name.trim().isNotEmpty == true
                ? cachedUser!.name.trim()
                : (cachedUser?.email.split('@').first ?? '');
            _books = instantSnap.books;
            _offlineCount = instantOffline;
          });
        }
      }

      final catalog = await MaktabahApiService.instance.fetchCatalog();
      final banners = await MaktabahApiService.instance.fetchBanners();
      final offlineCount = await _countOfflineReady(catalog.books);
      if (!mounted) return;
      setState(() {
        _lastRead = ReadingProgressService.lastReadSync;
        _displayName = cachedUser?.name.trim().isNotEmpty == true
            ? cachedUser!.name.trim()
            : (cachedUser?.email.split('@').first ?? '');
        if (catalog.books.isNotEmpty) {
          _books = catalog.books;
          _offlineCount = offlineCount;
        }
        if (banners.isNotEmpty) {
          _banners = banners;
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    MaktabahApiService.instance.currentUserNotifier
        .removeListener(_onUserChanged);
    ReadingProgressService.progressRevision.removeListener(_onProgressChanged);
    super.dispose();
  }

  MaktabahBook _resolveFeaturedBook() {
    if (_lastRead != null) {
      for (final b in _books) {
        if (b.bookId == _lastRead!.bookId) return b;
      }
    }
    for (final b in _books) {
      if (b.bookId == 'al_usus_wal_munthalaqat') return b;
    }
    return _books.first;
  }

  void _openBookReader(MaktabahBook book, {int? page}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SecureBookReaderScreen(
          book: book,
          initialPdfPage: page,
          restoreSavedPosition: true,
        ),
      ),
    );
  }

  void _handleBannerAction(MaktabahBanner banner) {
    switch (banner.actionType) {
      case 'open_book':
        final target = _books
            .where((b) => b.bookId == banner.actionTarget)
            .firstOrNull;
        if (target == null) {
          MainShellController.switchTo(ShellTab.library);
          return;
        }
        Navigator.of(context).pushNamed(
          AppRoutes.bookDetail,
          arguments: target,
        );
        break;
      case 'open_search':
        MainShellController.switchTo(ShellTab.search);
        break;
      case 'open_bundle':
      case 'open_exclusive':
        Navigator.of(context).pushNamed(AppRoutes.subscription);
        break;
      default:
        MainShellController.switchTo(ShellTab.library);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final wide = MediaQuery.sizeOf(context).width >= 820;

    final featuredBook = _resolveFeaturedBook();
    final progress = _lastRead;
    final hasHistory = progress != null && progress.bookId == featuredBook.bookId;

    final greeting = _displayName.isEmpty
        ? Loc.pick(
            "Assalamu'alaikum, Penuntut Ilmu",
            'Peace be upon you, Seeker of Knowledge',
            'السلام عليكم يا طالب العلم',
          )
        : Loc.pick(
            "Assalamu'alaikum, $_displayName",
            'Peace be upon you, $_displayName',
            'السلام عليكم، $_displayName',
          );

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  OTSpacing.xl,
                  OTSpacing.xl,
                  OTSpacing.xl,
                  OTSpacing.xxl,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    const UpdateReadyBanner(),
                    // ── Bar Sambutan Editorial ──
                    Text(
                      greeting,
                      style: OTTypography.displayLarge(color: primary),
                    ),
                    const SizedBox(height: OTSpacing.xl),

                    // ── Split Bento: Lanjut Baca Instan + Kalender Hijriah/Masehi ──
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 188),
                              child: _ContinueReadingCard(
                                dark: dark,
                                book: featuredBook,
                                progress: hasHistory ? progress : null,
                                onContinue: () {
                                  if (featuredBook.isOwned ||
                                      featuredBook.isFree) {
                                    _openBookReader(
                                      featuredBook,
                                      page: hasHistory ? progress.pdfPage : null,
                                    );
                                  } else {
                                    Navigator.of(context).pushNamed(
                                      AppRoutes.bookDetail,
                                      arguments: featuredBook,
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: OTSpacing.base),
                          Expanded(
                            flex: 5,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 188),
                              child: const DualCalendar(),
                            ),
                          ),
                        ],
                      )
                    else ...[
                      _ContinueReadingCard(
                        dark: dark,
                        book: featuredBook,
                        progress: hasHistory ? progress : null,
                        onContinue: () {
                          if (featuredBook.isOwned || featuredBook.isFree) {
                            _openBookReader(
                              featuredBook,
                              page: hasHistory ? progress.pdfPage : null,
                            );
                          } else {
                            Navigator.of(context).pushNamed(
                              AppRoutes.bookDetail,
                              arguments: featuredBook,
                            );
                          }
                        },
                      ),
                      const SizedBox(height: OTSpacing.base),
                      const DualCalendar(),
                    ],
                    const SizedBox(height: OTSpacing.xl),

                    // ── Sorotan Maktabah (Desain Editorial Split-Stage) ──
                    _HomeHighlightsCarousel(
                      banners: _banners,
                      dark: dark,
                      wide: wide,
                      onBannerAction: _handleBannerAction,
                    ),
                    const SizedBox(height: OTSpacing.xl),

                    // ── Footer Kolofon Editorial & Penjelasan Alami ──
                    _HomeEditorialFooter(
                      dark: dark,
                      wide: wide,
                      totalBooks: _books.length,
                      offlineCount: _offlineCount,
                      onOpenLibrary: () =>
                          MainShellController.switchTo(ShellTab.library),
                      onOpenSearch: () =>
                          MainShellController.switchTo(ShellTab.search),
                      onOpenExclusive: () =>
                          Navigator.of(context).pushNamed(AppRoutes.subscription),
                      onOpenNotes: () =>
                          MainShellController.switchTo(ShellTab.notes),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeHighlightsCarousel extends StatefulWidget {
  const _HomeHighlightsCarousel({
    required this.banners,
    required this.dark,
    required this.wide,
    required this.onBannerAction,
  });

  final List<MaktabahBanner> banners;
  final bool dark;
  final bool wide;
  final ValueChanged<MaktabahBanner> onBannerAction;

  @override
  State<_HomeHighlightsCarousel> createState() =>
      _HomeHighlightsCarouselState();
}

class _HomeHighlightsCarouselState extends State<_HomeHighlightsCarousel> {
  final PageController _bannerCtrl = PageController();
  Timer? _bannerTimer;
  int _bannerIndex = 0;
  double _bannerScrollPos = 0.0;
  bool _bannerHovered = false;
  bool _carouselPaused = false;

  bool get _underTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    _bannerCtrl.addListener(_onBannerScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAutoCarouselTimer();
  }

  @override
  void didUpdateWidget(covariant _HomeHighlightsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banners.length != widget.banners.length) {
      if (_bannerIndex >= widget.banners.length) {
        _bannerIndex = 0;
      }
      _syncAutoCarouselTimer();
    }
  }

  void _onBannerScroll() {
    if (!_bannerCtrl.hasClients || !mounted) return;
    final p = _bannerCtrl.page ?? _bannerIndex.toDouble();
    if ((p - _bannerScrollPos).abs() > 0.004) {
      setState(() => _bannerScrollPos = p);
    }
  }

  void _syncAutoCarouselTimer() {
    _bannerTimer?.cancel();
    final disableAnim =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
            _underTest ||
            _carouselPaused;
    if (disableAnim || widget.banners.length <= 1) return;
    _bannerTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted ||
          !TickerMode.of(context) ||
          _bannerHovered ||
          _carouselPaused ||
          widget.banners.length <= 1) {
        return;
      }
      final next = (_bannerIndex + 1) % widget.banners.length;
      if (_bannerCtrl.hasClients) {
        _bannerCtrl.animateToPage(
          next,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerCtrl.removeListener(_onBannerScroll);
    _bannerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final wide = widget.wide;
    final banners = widget.banners;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                Loc.pick(
                  'Sorotan Maktabah',
                  'Library Highlights',
                  'إشراقات المكتبة',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OTTypography.sectionTitle(color: primary),
              ),
            ),
            const SizedBox(width: OTSpacing.sm),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (wide && banners.length > 1) ...[
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: Loc.pick('Sebelumnya', 'Previous', 'السابق'),
                    onPressed: () {
                      final prev =
                          (_bannerIndex - 1 + banners.length) % banners.length;
                      _bannerCtrl.animateToPage(
                        prev,
                        duration: const Duration(milliseconds: 360),
                        curve: Curves.easeOutCubic,
                      );
                    },
                    icon: Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_right_rounded
                          : Icons.chevron_left_rounded,
                      size: 20,
                      color: primary,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: Loc.pick('Berikutnya', 'Next', 'التالي'),
                    onPressed: () {
                      final next = (_bannerIndex + 1) % banners.length;
                      _bannerCtrl.animateToPage(
                        next,
                        duration: const Duration(milliseconds: 360),
                        curve: Curves.easeOutCubic,
                      );
                    },
                    icon: Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                      size: 20,
                      color: primary,
                    ),
                  ),
                ],
                if (banners.length > 1)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: _carouselPaused
                        ? Loc.pick('Putar sorotan', 'Play highlights', 'تشغيل')
                        : Loc.pick('Jeda sorotan', 'Pause highlights', 'إيقاف مؤقت'),
                    onPressed: () {
                      setState(() => _carouselPaused = !_carouselPaused);
                      _syncAutoCarouselTimer();
                    },
                    icon: Icon(
                      _carouselPaused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      size: 18,
                      color: secondary,
                    ),
                  ),
                const SizedBox(width: OTSpacing.xs),
                for (var i = 0; i < banners.length; i++)
                  GestureDetector(
                    onTap: () => _bannerCtrl.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 360),
                      curve: Curves.easeOutCubic,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      margin: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.xxs,
                      ),
                      width: _bannerIndex == i ? 24 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _bannerIndex == i
                            ? OTColors.accent(dark)
                            : OTColors.borderStrong(dark),
                        borderRadius: OTRadius.pillBorder,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.md),
        MouseRegion(
          onEnter: (_) => setState(() => _bannerHovered = true),
          onExit: (_) => setState(() => _bannerHovered = false),
          child: SizedBox(
            height: wide ? 290 : 264,
            child: PageView.builder(
              controller: _bannerCtrl,
              itemCount: banners.length,
              onPageChanged: (idx) => setState(() => _bannerIndex = idx),
              itemBuilder: (context, idx) {
                final b = banners[idx];
                final delta = (idx - _bannerScrollPos).clamp(-1.0, 1.0);
                return _BannerEditorialSlide(
                  banner: b,
                  dark: dark,
                  wide: wide,
                  slideIndex: idx,
                  slideCount: banners.length,
                  parallaxDelta: delta,
                  onTapCta: () => widget.onBannerAction(b),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ContinueReadingCard extends StatelessWidget {
  const _ContinueReadingCard({
    required this.dark,
    required this.book,
    required this.progress,
    required this.onContinue,
  });

  final bool dark;
  final MaktabahBook book;
  final BookReadingProgress? progress;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final pct = progress != null ? (progress!.fraction * 100).round() : 0;

    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.border(dark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          BookCoverFrame(
            book: book,
            width: 104,
            height: 148,
            interactive: false,
            showPageBlock: false,
          ),
          const SizedBox(width: OTSpacing.base),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  progress != null
                      ? Loc.pick('LANJUT BACA', 'CONTINUE READING', 'متابعة القراءة')
                      : Loc.pick('KITAB PILIHAN', 'FEATURED VOLUME', 'كتاب مختار'),
                  style: OTTypography.metadataTag(color: secondary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    book.displayShortTitleAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.arabicCardTitle(color: primary),
                  ),
                ),
                Text(
                  book.displayShortTitleId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.cardTitle(color: primary),
                ),
                const SizedBox(height: OTSpacing.sm),
                if (progress != null) ...[
                  ClipRRect(
                    borderRadius: OTRadius.chipBorder,
                    child: LinearProgressIndicator(
                      value: progress!.fraction,
                      minHeight: 4,
                      backgroundColor: OTColors.borderSubtle(dark),
                      color: OTColors.accent(dark),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    Loc.isArabic
                        ? 'ص ${toArabicIndicDigits(progress!.pdfPage)} / ${toArabicIndicDigits(book.pageCount)} (${toArabicIndicDigits(pct)}٪)'
                        : '${Loc.pick('Hal.', 'P.', 'ص')} ${progress!.pdfPage} / ${book.pageCount} ($pct%)',
                    style: OTTypography.caption(color: secondary),
                  ),
                ] else
                  Text(
                    Loc.isArabic
                        ? '${toArabicIndicDigits(book.pageCount)} صفحة · جاهز للقراءة فورًا'
                        : Loc.pick(
                            '${book.pageCount} halaman · Siap dibuka seketika',
                            '${book.pageCount} pages · Ready to read',
                            '${toArabicIndicDigits(book.pageCount)} صفحة',
                          ),
                    style: OTTypography.caption(color: secondary),
                  ),
                const SizedBox(height: OTSpacing.md),
                FilledButton(
                  onPressed: onContinue,
                  child: Text(
                    progress != null
                        ? Loc.pick('Lanjutkan', 'Resume', 'متابعة')
                        : Loc.pick('Buka Kitab', 'Open Book', 'افتح الكتاب'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerEditorialSlide extends StatelessWidget {
  const _BannerEditorialSlide({
    required this.banner,
    required this.dark,
    required this.wide,
    required this.slideIndex,
    required this.slideCount,
    required this.parallaxDelta,
    required this.onTapCta,
  });

  final MaktabahBanner banner;
  final bool dark;
  final bool wide;
  final int slideIndex;
  final int slideCount;
  final double parallaxDelta;
  final VoidCallback onTapCta;

  bool get _usesPhotographicBackdrop =>
      banner.visualPreset == 'syamilah_quote' ||
      banner.bannerKey == 'syamilah_search_44';

  String _localBackdropAsset() {
    if (_usesPhotographicBackdrop) {
      return 'assets/images/banner_syamilah_search.jpg';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final banner = this.banner;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final palette = OTColors.bannerPalette(
      index: slideIndex,
      visualPreset: banner.visualPreset,
      isDark: dark,
    );
    final stageBgStart = palette.start;
    final stageBgEnd = palette.end;
    final ink = palette.ink;
    final mutedInk = palette.mutedInk;
    final hairline = OTColors.borderSubtle(dark);
    final badgeBg = palette.badgeBg;
    final badgeFg = palette.badgeFg;
    final ctaBg = palette.ctaBg;
    final ctaFg = palette.ctaFg;

    final dirSign = isRtl ? -1.0 : 1.0;
    final scrollShift = reduceMotion ? 0.0 : parallaxDelta * dirSign;
    final hasRemoteImage = banner.imageUrl.trim().isNotEmpty;
    final localBackdrop = _localBackdropAsset();
    final showBookStage = !hasRemoteImage && !_usesPhotographicBackdrop;

    return GestureDetector(
      onTap: onTapCta,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: OTSpacing.xxs),
        decoration: BoxDecoration(
          borderRadius: OTRadius.cardBorder,
          border: Border.all(
            color: OTColors.border(dark),
            width: 1.0,
          ),
          gradient: LinearGradient(
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
            colors: [stageBgStart, stageBgEnd],
          ),
          boxShadow: [
            BoxShadow(
              color: OTColors.shadow.withValues(alpha: dark ? 0.28 : 0.06),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: OTRadius.cardBorder,
          child: Stack(
            children: [
              // Panggung visual belakang: foto studio untuk pencarian (simetris RTL)
              // atau panggung arsitektural bersih untuk pameran kitab asli.
              if (hasRemoteImage)
                Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(scrollShift * -10.0, 0),
                    child: Transform.flip(
                      flipX: isRtl,
                      child: Image.network(
                        banner.imageUrl.trim(),
                        fit: BoxFit.cover,
                        alignment: Alignment.centerRight,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                )
              else if (localBackdrop.isNotEmpty)
                Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(scrollShift * -10.0, 0),
                    child: Transform.flip(
                      flipX: isRtl,
                      child: Image.asset(
                        localBackdrop,
                        fit: BoxFit.cover,
                        alignment: Alignment.centerRight,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                )
              else
                Positioned.fill(
                  child: CustomPaint(
                    painter: _EditorialStagePainter(
                      ink: ink,
                      hairline: hairline,
                      isRtl: isRtl,
                      dark: dark,
                    ),
                  ),
                ),
              // Scrim directional: sisi teks selalu bersih kontras tinggi di LTR maupun RTL
              if (hasRemoteImage || localBackdrop.isNotEmpty)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.centerStart,
                        end: AlignmentDirectional.centerEnd,
                        stops: const [0.0, 0.44, 0.66, 1.0],
                        colors: dark
                            ? [
                                stageBgStart.withValues(alpha: 0.96),
                                stageBgStart.withValues(alpha: 0.90),
                                stageBgStart.withValues(alpha: 0.50),
                                stageBgStart.withValues(alpha: 0.28),
                              ]
                            : [
                                stageBgStart.withValues(alpha: 0.97),
                                stageBgStart.withValues(alpha: 0.90),
                                stageBgStart.withValues(alpha: 0.36),
                                stageBgStart.withValues(alpha: 0.0),
                              ],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: wide ? OTSpacing.xxl : OTSpacing.lg,
                  vertical: wide ? OTSpacing.lg : OTSpacing.base,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: wide ? 6 : 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              if (banner.badgeId.isNotEmpty ||
                                  banner.badgeAr.isNotEmpty)
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: OTSpacing.sm,
                                      vertical: OTSpacing.xxs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeBg,
                                      borderRadius: OTRadius.chipBorder,
                                      border: Border.all(color: hairline),
                                    ),
                                    child: Text(
                                      banner.localizedBadge(Loc.language),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.metadataTag(
                                        color: badgeFg,
                                      ),
                                    ),
                                  ),
                                ),
                              if (slideCount > 1) ...[
                                const SizedBox(width: OTSpacing.sm),
                                Text(
                                  Loc.isArabic
                                      ? '${toArabicIndicDigits(slideIndex + 1)} / ${toArabicIndicDigits(slideCount)}'
                                      : '0${slideIndex + 1} / 0$slideCount',
                                  style: OTTypography.numeric(
                                    OTTypography.captionMedium(color: mutedInk),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: OTSpacing.sm),
                          if (banner.titleAr.isNotEmpty && !Loc.isArabic) ...[
                            Directionality(
                              textDirection: TextDirection.rtl,
                              child: Text(
                                banner.titleAr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: OTTypography.arabicCardTitle(
                                  color: mutedInk,
                                ),
                              ),
                            ),
                            const SizedBox(height: OTSpacing.xxs),
                          ],
                          Text(
                            banner.localizedTitle(Loc.language),
                            maxLines: wide ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: Loc.isArabic
                                ? OTTypography.arabicDisplay(color: ink)
                                : (wide
                                    ? OTTypography.editorialHero(color: ink)
                                    : OTTypography.sectionTitle(color: ink)),
                          ),
                          if (banner.localizedSubtitle(Loc.language).isNotEmpty) ...[
                            const SizedBox(height: OTSpacing.xs),
                            Text(
                              banner.localizedSubtitle(Loc.language),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: OTTypography.body(color: mutedInk),
                            ),
                          ],
                          SizedBox(height: wide ? OTSpacing.base : OTSpacing.md),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OTSpacing.base,
                              vertical: OTSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: ctaBg,
                              borderRadius: OTRadius.buttonBorder,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    banner.localizedCta(Loc.language),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OTTypography.button(color: ctaFg),
                                  ),
                                ),
                                const SizedBox(width: OTSpacing.xs),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 16,
                                  color: ctaFg,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (showBookStage) ...[
                      SizedBox(width: wide ? OTSpacing.xl : OTSpacing.md),
                      SizedBox(
                        width: wide ? 330 : 124,
                        height: wide ? 242 : 186,
                        child: Transform.translate(
                          offset: Offset(scrollShift * 10.0, 0),
                          child: _BannerArtworkStage(
                            banner: banner,
                            ink: ink,
                            hairline: hairline,
                            wide: wide,
                            dark: dark,
                            isRtl: isRtl,
                          ),
                        ),
                      ),
                    ] else if (!hasRemoteImage && wide) ...[
                      const SizedBox(width: OTSpacing.xl),
                      const SizedBox(width: 280),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorialStagePainter extends CustomPainter {
  const _EditorialStagePainter({
    required this.ink,
    required this.hairline,
    required this.isRtl,
    required this.dark,
  });

  final Color ink;
  final Color hairline;
  final bool isRtl;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final stageCenterX = isRtl ? size.width * 0.22 : size.width * 0.78;
    final stageCenter = Offset(stageCenterX, size.height * 0.52);

    // Sorotan panggung lembut di sisi pameran kitab
    final glowRadius = size.height * 1.15;
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          ink.withValues(alpha: dark ? 0.08 : 0.045),
          ink.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: stageCenter, radius: glowRadius));
    canvas.drawCircle(stageCenter, glowRadius, glowPaint);

    // Bingkai lengkung arsitektural sangat halus di belakang kitab
    final archPaint = Paint()
      ..color = hairline.withValues(alpha: dark ? 0.45 : 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final archW = size.height * 0.82;
    final archH = size.height * 0.94;
    final archRect = Rect.fromCenter(
      center: Offset(stageCenterX, size.height * 0.58),
      width: archW,
      height: archH,
    );
    final archPath = Path()
      ..moveTo(archRect.left, size.height)
      ..lineTo(archRect.left, archRect.top + archW * 0.46)
      ..arcToPoint(
        Offset(archRect.right, archRect.top + archW * 0.46),
        radius: Radius.circular(archW * 0.5),
      )
      ..lineTo(archRect.right, size.height);
    canvas.drawPath(archPath, archPaint);

    // Garis rak dasar tipis tempat kitab bertumpu
    final shelfY = size.height * 0.87;
    final shelfPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          hairline.withValues(alpha: 0.0),
          hairline.withValues(alpha: dark ? 0.6 : 0.85),
          hairline.withValues(alpha: 0.0),
        ],
      ).createShader(
        Rect.fromLTWH(stageCenterX - archW * 0.65, shelfY, archW * 1.3, 1),
      )
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(stageCenterX - archW * 0.65, shelfY),
      Offset(stageCenterX + archW * 0.65, shelfY),
      shelfPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _EditorialStagePainter oldDelegate) {
    return oldDelegate.ink != ink ||
        oldDelegate.hairline != hairline ||
        oldDelegate.isRtl != isRtl ||
        oldDelegate.dark != dark;
  }
}

class _BannerArtworkStage extends StatelessWidget {
  const _BannerArtworkStage({
    required this.banner,
    required this.ink,
    required this.hairline,
    required this.wide,
    required this.dark,
    required this.isRtl,
  });

  final MaktabahBanner banner;
  final Color ink;
  final Color hairline;
  final bool wide;
  final bool dark;
  final bool isRtl;

  @override
  Widget build(BuildContext context) {
    switch (banner.visualPreset) {
      case 'marsad_fan':
        return _buildMarsadTrio();
      case 'book_spotlight':
      default:
        return _buildBookSpotlight();
    }
  }

  Widget _groundedBook(
    String bookId,
    double w,
    double h, {
    bool isHero = false,
  }) {
    final surface = OTColors.surface(dark);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: OTRadius.xsBorder,
            border: Border.all(
              color: isHero
                  ? OTColors.borderStrong(dark).withValues(alpha: 0.55)
                  : OTColors.border(dark).withValues(alpha: 0.85),
              width: 1.0,
            ),
            boxShadow: [
              // Bayangan kontak rapat di tepi bawah kitab
              BoxShadow(
                color: OTColors.shadow.withValues(alpha: dark ? 0.42 : 0.14),
                blurRadius: isHero ? 8 : 5,
                offset: const Offset(0, 4),
              ),
              // Bayangan studio lembut berdimensi
              BoxShadow(
                color: OTColors.shadow.withValues(alpha: dark ? 0.36 : 0.14),
                blurRadius: isHero ? 26 : 18,
                offset: Offset(0, isHero ? 14 : 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: OTRadius.xsBorder,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/covers/$bookId.webp',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(
                    color: ink.withValues(alpha: 0.08),
                    child: Icon(
                      Icons.menu_book_rounded,
                      color: ink.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                // Garis punggung jilid halus di tepi kanan (kitab Arab)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Colors.transparent,
                          OTColors.shadow.withValues(alpha: 0.16),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Bayangan alas datar di permukaan rak agar kitab tidak tampak melayang
        Container(
          width: w * 0.86,
          height: isHero ? 7 : 5,
          margin: const EdgeInsets.only(top: OTSpacing.xxs),
          decoration: BoxDecoration(
            borderRadius: OTRadius.pillBorder,
            gradient: RadialGradient(
              colors: [
                OTColors.shadow.withValues(alpha: dark ? 0.45 : 0.18),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBookSpotlight() {
    final targetId = banner.accentBookIds.isNotEmpty
        ? banner.accentBookIds.first
        : (banner.actionTarget.isNotEmpty
            ? banner.actionTarget
            : 'syarh_al_usus');
    final heroW = wide ? 146.0 : 94.0;
    final heroH = wide ? 208.0 : 134.0;
    final sideOffset = isRtl ? -84.0 : 84.0;
    final heroShift = isRtl ? 28.0 : -28.0;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: OTSpacing.xs),
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            if (wide && targetId == 'syarh_al_usus')
              Transform.translate(
                offset: Offset(sideOffset, -6),
                child: Transform.rotate(
                  angle: isRtl ? -0.045 : 0.045,
                  child: Opacity(
                    opacity: 0.92,
                    child: _groundedBook(
                      'al_usus_wal_munthalaqat',
                      heroW * 0.78,
                      heroH * 0.78,
                    ),
                  ),
                ),
              ),
            Transform.translate(
              offset: Offset(wide ? heroShift : 0, 0),
              child: _groundedBook(targetId, heroW, heroH, isHero: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMarsadTrio() {
    final ids = banner.accentBookIds.length >= 3
        ? banner.accentBookIds.take(3).toList()
        : const [
            'al_marsad_an_nabawi_1',
            'al_marsad_an_nabawi_2',
            'al_marsad_an_nabawi_3',
          ];
    final w = wide ? 112.0 : 68.0;
    final h = wide ? 160.0 : 98.0;
    final dx = wide ? 86.0 : 24.0;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: OTSpacing.xs),
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Transform.translate(
              offset: Offset(-dx, -8),
              child: Transform.rotate(
                angle: -0.055,
                child: Opacity(
                  opacity: 0.92,
                  child: _groundedBook(ids[0], w * 0.86, h * 0.86),
                ),
              ),
            ),
            Transform.translate(
              offset: Offset(dx, -8),
              child: Transform.rotate(
                angle: 0.055,
                child: Opacity(
                  opacity: 0.92,
                  child: _groundedBook(ids[2], w * 0.86, h * 0.86),
                ),
              ),
            ),
            _groundedBook(ids[1], w, h, isHero: true),
          ],
        ),
      ),
    );
  }
}

class _HomeEditorialFooter extends StatelessWidget {
  const _HomeEditorialFooter({
    required this.dark,
    required this.wide,
    required this.totalBooks,
    required this.offlineCount,
    required this.onOpenLibrary,
    required this.onOpenSearch,
    required this.onOpenExclusive,
    required this.onOpenNotes,
  });

  final bool dark;
  final bool wide;
  final int totalBooks;
  final int offlineCount;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenExclusive;
  final VoidCallback onOpenNotes;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final brandAndStats = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            OpenTurathMark(size: 38, color: primary),
            const SizedBox(width: OTSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppCopy.appName,
                    style: OTTypography.sectionTitle(color: primary),
                  ),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      'مكتبة فقه التحوّلات',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.arabicQuote(color: secondary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.md),
        Text(
          Loc.pick(
            'Kumpulan kitab matan, syarah, risalah, dan Al-Marsad an-Nabawi yang nyaman dibaca kapan saja lengkap dengan pencarian kata yang akurat.',
            'Complete collection of core texts, commentaries, treatises, and Al-Marsad an-Nabawi for comfortable offline reading and accurate search.',
            'مجموعة كاملة من المتون والشروح والرسائل والمرصد النبوي لمطالعة مريحة في كل وقت مع بحث نصي دقيق.',
          ),
          style: OTTypography.body(color: secondary),
        ),
        const SizedBox(height: OTSpacing.base),
        Wrap(
          spacing: OTSpacing.sm,
          runSpacing: OTSpacing.sm,
          children: [
            _StatChip(
              icon: Icons.menu_book_outlined,
              label:
                  '$totalBooks ${Loc.pick('Kitab Lengkap', 'Books', 'كتابًا')}',
              dark: dark,
              onTap: onOpenLibrary,
            ),
            _StatChip(
              icon: Icons.offline_pin_outlined,
              label: Loc.pick(
                '$offlineCount Tersimpan Offline',
                '$offlineCount Saved Offline',
                '$offlineCount محفوظة أوفلاين',
              ),
              dark: dark,
              onTap: onOpenLibrary,
            ),
            _StatChip(
              icon: Icons.manage_search_rounded,
              label: Loc.pick(
                'Cari di Semua Kitab',
                'Search All Books',
                'البحث في جميع الكتب',
              ),
              dark: dark,
              onTap: onOpenSearch,
            ),
          ],
        ),
      ],
    );

    final featuresGrid = Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.inputBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            Loc.pick(
              'KEMUDAHAN MEMBACA',
              'READING COMFORT',
              'تسهيلات المطالعة',
            ),
            style: OTTypography.metadataTag(color: secondary),
          ),
          const SizedBox(height: OTSpacing.md),
          _FooterFeatureRow(
            icon: Icons.manage_search_rounded,
            title: Loc.pick(
              'Pencarian Kata yang Tepat',
              'Accurate Word & Phrase Search',
              'بحث نصّي دقيق',
            ),
            subtitle: Loc.pick(
              'Temukan kata dan kalimat Arab secara langsung lengkap dengan cuplikan halamannya.',
              'Locate Arabic words and phrases accurately along with page context.',
              'ابحث عن الكلمة أو العبارة المطابقة مع موضعها في الصفحة.',
            ),
            dark: dark,
          ),
          const SizedBox(height: OTSpacing.md),
          _FooterFeatureRow(
            icon: Icons.bookmark_border_rounded,
            title: Loc.pick(
              'Nyaman Dibaca Kapan Saja',
              'Comfortable Offline Reading',
              'قراءة مريحة في كل وقت',
            ),
            subtitle: Loc.pick(
              'Simpan kitab untuk dibaca tanpa internet beserta markah halaman dan catatan kajian pribadi.',
              'Keep books ready offline with page bookmarks and personal study notes.',
              'احتفظ بالكتب أوفلاين مع العلامات المرجعية وملاحظات المطالعة.',
            ),
            dark: dark,
          ),
          const SizedBox(height: OTSpacing.md),
          _FooterFeatureRow(
            icon: Icons.auto_stories_outlined,
            title: Loc.pick(
              'Daftar Isi & Edisi Terkini',
              'Verified Table of Contents & Editions',
              'فهارس دقيقة وإصدارات محدّثة',
            ),
            subtitle: Loc.pick(
              'Penyempurnaan teks, susunan daftar isi, dan tambahan kitab baru hadir otomatis saat terhubung.',
              'Text refinements, clean chapter indexes, and new volumes arrive seamlessly.',
              'تصل التنقيحات والفهارس الدقيقة والكتب الجديدة تلقائيًا عند الاتصال.',
            ),
            dark: dark,
          ),
        ],
      ),
    );

    final footerLinks = [
      (Loc.pick('Maktabah', 'Library', 'المكتبة'), onOpenLibrary),
      (Loc.pick('Edisi Khusus', 'Special Edition', 'الإصدار الخاص'), onOpenExclusive),
      (Loc.pick('Pencarian', 'Search', 'البحث'), onOpenSearch),
      (Loc.pick('Catatan', 'Notes', 'الملاحظات'), onOpenNotes),
    ];

    return Container(
      padding: EdgeInsets.all(wide ? OTSpacing.xxl : OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.border(dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: brandAndStats),
                const SizedBox(width: OTSpacing.xl),
                Expanded(flex: 6, child: featuresGrid),
              ],
            )
          else ...[
            brandAndStats,
            const SizedBox(height: OTSpacing.lg),
            featuresGrid,
          ],
          const SizedBox(height: OTSpacing.lg),
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
          const SizedBox(height: OTSpacing.md),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: OTSpacing.base,
            runSpacing: OTSpacing.sm,
            children: [
              Text(
                Loc.pick(
                  'OpenTurath · Maktabah Fikih Tahawwulat',
                  'OpenTurath · Maktabah Fikih Tahawwulat',
                  'أوبن تراث · مكتبة فقه التحوّلات',
                ),
                style: OTTypography.caption(color: secondary),
              ),
              Wrap(
                spacing: OTSpacing.md,
                runSpacing: OTSpacing.xs,
                children: [
                  for (final link in footerLinks)
                    InkWell(
                      onTap: link.$2,
                      borderRadius: OTRadius.xsBorder,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.xs,
                          vertical: OTSpacing.xxs,
                        ),
                        child: Text(
                          link.$1,
                          style: OTTypography.captionMedium(color: primary),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    required this.dark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = OTColors.textPrimary(dark);
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.chipBorder,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.md,
          vertical: OTSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: OTColors.surface(dark),
          borderRadius: OTRadius.chipBorder,
          border: Border.all(color: OTColors.border(dark)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: ink),
            const SizedBox(width: OTSpacing.xs),
            Text(label, style: OTTypography.captionMedium(color: ink)),
          ],
        ),
      ),
    );
  }
}

class _FooterFeatureRow extends StatelessWidget {
  const _FooterFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.dark,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: OTColors.surfaceSubtle(dark),
            borderRadius: OTRadius.xsBorder,
            border: Border.all(color: OTColors.borderSubtle(dark)),
          ),
          child: Icon(icon, size: 17, color: primary),
        ),
        const SizedBox(width: OTSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: OTTypography.cardTitle(color: primary)),
              const SizedBox(height: OTSpacing.xxs),
              Text(subtitle, style: OTTypography.caption(color: secondary)),
            ],
          ),
        ),
      ],
    );
  }
}
