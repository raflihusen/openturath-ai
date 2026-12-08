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
import '../services/scholar_workspace_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/dual_calendar.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/reading_achievement_bar.dart';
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
  WirdStatus _wird = const WirdStatus();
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
    ScholarWorkspaceService.instance.addListener(_refreshWird);
    MaktabahApiService.instance.currentUserNotifier
        .addListener(_onUserChanged);
    _hydrate();
    _refreshWird();
  }

  Future<void> _refreshWird() async {
    final st = await ScholarWorkspaceService.instance.loadWirdStatus();
    if (!mounted) return;
    setState(() => _wird = st);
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
    ScholarWorkspaceService.instance.removeListener(_refreshWird);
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

                    // ── Sorotan & Kabar Maktabah (Korsel Terisolasi 5 Detik) ──
                    _HomeHighlightsCarousel(
                      banners: _banners,
                      dark: dark,
                      wide: wide,
                      onBannerAction: _handleBannerAction,
                    ),
                    const SizedBox(height: OTSpacing.xl),

                    // ── Pencapaian Mutalaah (Apple Books Style) ──
                    if (_books.isNotEmpty) ...[
                      ReadingAchievementBar(
                        summary: ReadingAchievementSummary.compute(
                          _books,
                          ReadingProgressService.allProgressSync,
                        ),
                        onOpenLibrary: () =>
                            MainShellController.switchTo(ShellTab.library),
                      ),
                      const SizedBox(height: OTSpacing.base),
                    ],
                    _PrivateWirdCard(
                      wird: _wird,
                      dark: dark,
                      onCycleGoal: () {
                        final next = switch (_wird.dailyGoalPages) {
                          < 10 => 10,
                          < 20 => 20,
                          _ => 5,
                        };
                        unawaited(ScholarWorkspaceService.instance
                            .setDailyGoal(next));
                      },
                      onUseFreeze: () async {
                        await ScholarWorkspaceService.instance
                            .useStreakFreezeToday();
                      },
                    ),
                    const SizedBox(height: OTSpacing.xl),

                    // ── Footer Kolofon Editorial & Adab Mutalaah ──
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
                for (var i = 0; i < banners.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.xxs,
                    ),
                    width: _bannerIndex == i ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _bannerIndex == i
                          ? OTColors.accent(dark)
                          : OTColors.borderStrong(dark),
                      borderRadius: OTRadius.chipBorder,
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
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                height: wide ? 288 : 272,
                child: PageView.builder(
                  clipBehavior: Clip.none,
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
              if (wide && _bannerHovered && banners.length > 1) ...[
                Positioned(
                  left: OTSpacing.sm,
                  child: IconButton.filledTonal(
                    onPressed: () {
                      final prev =
                          (_bannerIndex - 1 + banners.length) % banners.length;
                      _bannerCtrl.animateToPage(
                        prev,
                        duration: const Duration(milliseconds: 360),
                        curve: Curves.easeOutCubic,
                      );
                    },
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ),
                Positioned(
                  right: OTSpacing.sm,
                  child: IconButton.filledTonal(
                    onPressed: () {
                      final next = (_bannerIndex + 1) % banners.length;
                      _bannerCtrl.animateToPage(
                        next,
                        duration: const Duration(milliseconds: 360),
                        curve: Curves.easeOutCubic,
                      );
                    },
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ),
              ],
            ],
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

  @override
  Widget build(BuildContext context) {
    final banner = this.banner;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final palette = OTColors.bannerPalette(
      index: slideIndex,
      visualPreset: banner.visualPreset,
    );
    final stageBgStart = palette.start;
    final stageBgEnd = palette.end;
    final accent = palette.accent;
    final ink = palette.ink;
    final mutedInk = palette.mutedInk;
    final hairline = accent.withValues(alpha: 0.24);
    final badgeBg = palette.badgeBg;
    final badgeFg = palette.badgeFg;
    final ctaBg = palette.ctaBg;
    final ctaFg = palette.ctaFg;

    final scrollShift = reduceMotion ? 0.0 : parallaxDelta;

    return GestureDetector(
      onTap: onTapCta,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Kartu Latar Belakang Editorial Terukur (kaya warna ilmiah & kontras tinggi)
          Positioned.fill(
            top: wide ? OTSpacing.base : OTSpacing.sm,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: OTSpacing.xxs),
              decoration: BoxDecoration(
                borderRadius: OTRadius.heroBorder,
                border: Border.all(color: accent.withValues(alpha: 0.34)),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [stageBgStart, stageBgEnd],
                ),
                boxShadow: [
                  BoxShadow(
                    color: OTColors.shadow.withValues(alpha: dark ? 0.42 : 0.20),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: OTRadius.heroBorder,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Transform.translate(
                        offset: Offset(scrollShift * -14.0, 0),
                        child: CustomPaint(
                          painter: _BannerBackdropPainter(
                            lineColor: hairline,
                            glowColor: accent.withValues(alpha: 0.14),
                          ),
                        ),
                      ),
                    ),
                    if (banner.imageUrl.trim().isNotEmpty)
                      Positioned.fill(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              banner.imageUrl.trim(),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    stageBgStart.withValues(alpha: 0.96),
                                    stageBgStart.withValues(alpha: 0.78),
                                    stageBgStart.withValues(alpha: 0.24),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        wide ? OTSpacing.xxl : OTSpacing.base,
                        wide ? OTSpacing.lg : OTSpacing.base,
                        wide ? OTSpacing.base : OTSpacing.sm,
                        wide ? OTSpacing.lg : OTSpacing.base,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: wide ? 11 : 12,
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
                                            horizontal: OTSpacing.md,
                                            vertical: OTSpacing.xs,
                                          ),
                                          decoration: BoxDecoration(
                                            color: badgeBg,
                                            borderRadius: OTRadius.pillBorder,
                                            border: Border.all(
                                              color: accent.withValues(alpha: 0.48),
                                            ),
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
                                    if (wide && slideCount > 1) ...[
                                      const SizedBox(width: OTSpacing.md),
                                      Text(
                                        Loc.isArabic
                                            ? '${toArabicIndicDigits(slideIndex + 1)} / ${toArabicIndicDigits(slideCount)}'
                                            : '0${slideIndex + 1} / 0$slideCount',
                                        style: OTTypography.numeric(
                                          OTTypography.captionMedium(
                                            color: mutedInk,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: OTSpacing.sm),
                                if (banner.titleAr.isNotEmpty && !Loc.isArabic)
                                  Directionality(
                                    textDirection: TextDirection.rtl,
                                    child: Text(
                                      banner.titleAr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.arabicCardTitle(
                                        color: badgeFg,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: OTSpacing.xxs),
                                Text(
                                  banner.localizedTitle(Loc.language),
                                  maxLines: wide ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Loc.isArabic
                                      ? OTTypography.arabicDisplay(color: ink)
                                      : (wide
                                          ? OTTypography.editorialHero(color: ink)
                                          : OTTypography.bookTitle(color: ink)),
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
                                const SizedBox(height: OTSpacing.base),
                                InkWell(
                                  onTap: onTapCta,
                                  borderRadius: OTRadius.pillBorder,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: OTSpacing.lg,
                                      vertical: OTSpacing.sm,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ctaBg,
                                      borderRadius: OTRadius.pillBorder,
                                      boxShadow: [
                                        BoxShadow(
                                          color: OTColors.shadow
                                              .withValues(alpha: 0.25),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            banner.localizedCta(Loc.language),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: OTTypography.button(
                                              color: ctaFg,
                                            ),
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
                                ),
                              ],
                            ),
                          ),
                          if (banner.imageUrl.trim().isEmpty)
                            SizedBox(width: wide ? 260 : 116),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 2. Komposisi Sampul Editorial Statis (melayang elegan di kanan panggung)
          if (banner.imageUrl.trim().isEmpty)
            Positioned(
              right: wide ? OTSpacing.xl : OTSpacing.sm,
              top: 0,
              bottom: OTSpacing.xs,
              width: wide ? 252 : 114,
              child: IgnorePointer(
                child: Transform.translate(
                  offset: Offset(scrollShift * 20.0, 0),
                  child: _BannerArtworkStage(
                    banner: banner,
                    ink: ink,
                    hairline: hairline,
                    wide: wide,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BannerArtworkStage extends StatelessWidget {
  const _BannerArtworkStage({
    required this.banner,
    required this.ink,
    required this.hairline,
    required this.wide,
  });

  final MaktabahBanner banner;
  final Color ink;
  final Color hairline;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    switch (banner.visualPreset) {
      case 'marsad_fan':
        return _buildMarsadFan();
      case 'syamilah_quote':
        return _buildSyamilahPreview();
      case 'book_spotlight':
      default:
        return _buildBookSpotlight();
    }
  }

  Widget _coverCard(String bookId, double w, double h) {
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        borderRadius: OTRadius.xsBorder,
        border: Border.all(color: ink.withValues(alpha: 0.24)),
        boxShadow: [
          BoxShadow(
            color: OTColors.shadow.withValues(alpha: 0.42),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: OTRadius.xsBorder,
        child: Image.asset(
          'assets/covers/$bookId.webp',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => ColoredBox(
            color: ink.withValues(alpha: 0.10),
            child: Icon(Icons.menu_book_rounded, color: ink.withValues(alpha: 0.5)),
          ),
        ),
      ),
    );
  }

  Widget _buildBookSpotlight() {
    final targetId = banner.accentBookIds.isNotEmpty
        ? banner.accentBookIds.first
        : (banner.actionTarget.isNotEmpty
            ? banner.actionTarget
            : 'syarh_al_usus');
    final coverW = wide ? 148.0 : 94.0;
    final coverH = wide ? 210.0 : 136.0;

    return Center(
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Bayangan lantai lembut di dasar buku agar kesan 3D melayang nyata
          Transform.translate(
            offset: Offset(6, coverH * 0.48),
            child: Container(
              width: coverW * 0.92,
              height: 18,
              decoration: BoxDecoration(
                borderRadius: OTRadius.chipBorder,
                boxShadow: [
                  BoxShadow(
                    color: OTColors.shadow.withValues(alpha: 0.55),
                    blurRadius: 22,
                    spreadRadius: 4,
                  ),
                ],
              ),
            ),
          ),
          // Efek tulang sampul miring tipis
          Transform.translate(
            offset: const Offset(-6, -4),
            child: Transform.rotate(
              angle: -0.075,
              child: _coverCard(targetId, coverW, coverH),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarsadFan() {
    final ids = banner.accentBookIds.length >= 3
        ? banner.accentBookIds.take(3).toList()
        : const [
            'al_marsad_an_nabawi_1',
            'al_marsad_an_nabawi_2',
            'al_marsad_an_nabawi_3',
          ];
    final w = wide ? 104.0 : 72.0;
    final h = wide ? 150.0 : 104.0;
    final dx = wide ? 56.0 : 22.0;

    return Center(
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Transform.translate(
            offset: Offset(-dx, 8),
            child: Transform.rotate(
              angle: -0.14,
              child: Opacity(
                opacity: 0.86,
                child: _coverCard(ids[0], w * 0.92, h * 0.92),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(dx, 8),
            child: Transform.rotate(
              angle: 0.14,
              child: Opacity(
                opacity: 0.86,
                child: _coverCard(ids[2], w * 0.92, h * 0.92),
              ),
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -4),
            child: _coverCard(ids[1], w, h),
          ),
        ],
      ),
    );
  }

  Widget _buildSyamilahPreview() {
    return Center(
      child: Transform.rotate(
        angle: 0.03,
        child: Container(
          width: wide ? 204 : 98,
          padding: EdgeInsets.all(wide ? OTSpacing.md : OTSpacing.sm),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.08),
            borderRadius: OTRadius.cardBorder,
            border: Border.all(color: ink.withValues(alpha: 0.22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Bar pencarian mini Syamilah
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.sm,
                  vertical: OTSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.12),
                  borderRadius: OTRadius.chipBorder,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(Icons.search_rounded, size: 13, color: ink),
                    if (wide)
                      Expanded(
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: Text(
                            'فقه التحولات',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.arabicQuote(color: ink),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
              // Cuplikan baris Arab
              Directionality(
                textDirection: TextDirection.rtl,
                child: Text(
                  wide
                      ? 'الركن الرابع · علم الساعة وعلاماتها'
                      : '٤٤ كتابًا',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: OTTypography.arabicQuote(
                    color: ink.withValues(alpha: 0.88),
                  ),
                ),
              ),
              const SizedBox(height: OTSpacing.xs),
              Container(height: 1, color: hairline),
              const SizedBox(height: OTSpacing.xs),
              Text(
                wide
                    ? Loc.pick(
                        '44 Kitab · Indeks Instan',
                        '44 Volumes · Instant Index',
                        '٤٤ كتابًا · فهرسة فورية',
                      )
                    : Loc.pick('Indeks Instan', 'Instant Index', 'فهرسة فورية'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OTTypography.caption(color: ink.withValues(alpha: 0.65)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BannerBackdropPainter extends CustomPainter {
  const _BannerBackdropPainter({
    required this.lineColor,
    required this.glowColor,
  });

  final Color lineColor;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.84, size.height * 0.50);
    // Sorotan emas lembut di belakang panggung buku
    canvas.drawCircle(
      center,
      size.height * 0.62,
      Paint()
        ..color = glowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 42),
    );

    final paint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Lengkung kubah tipis di sisi kanan sebagai jangkar komposisi editorial
    for (final r in [size.height * 0.42, size.height * 0.68, size.height * 0.96]) {
      canvas.drawCircle(center, r, paint);
    }

    // Ornamen oktagonal (Rub' al-Hizb) minimal di sisi kanan atas
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final sqSize = size.height * 0.62;
    canvas.drawRect(
      Rect.fromCenter(center: Offset.zero, width: sqSize, height: sqSize),
      paint,
    );
    canvas.rotate(0.785398); // 45 deg
    canvas.drawRect(
      Rect.fromCenter(center: Offset.zero, width: sqSize, height: sqSize),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BannerBackdropPainter old) =>
      old.lineColor != lineColor || old.glowColor != glowColor;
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
                      'مكتبة فقه التحوّلات · الحبيب أبو بكر العدني',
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
            'Khazanah naskah induk, syarah, risalah, dan Al-Marsad an-Nabawi tersimpan aman dalam brankas terenkripsi serta indeks pencarian teks presisi.',
            'Authentic repository of Usul, Shuruh, Treatises, and Al-Marsad an-Nabawi secured offline with exact text search.',
            'خزانةٌ رقمية موثقة لمتون وشروح ورسائل فقه التحوّلات، محفوظةٌ بتشفيرٍ آمن وبحثٍ نصيّ دقيق.',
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
                  '$totalBooks ${Loc.pick('Kitab Kurasi', 'Volumes', 'كتابًا')}',
              dark: dark,
              onTap: onOpenLibrary,
            ),
            _StatChip(
              icon: Icons.offline_pin_outlined,
              label: Loc.pick(
                '$offlineCount Siap Offline',
                '$offlineCount Offline Ready',
                '$offlineCount أوفلاين',
              ),
              dark: dark,
              onTap: onOpenLibrary,
            ),
            _StatChip(
              icon: Icons.manage_search_rounded,
              label: Loc.pick(
                'Pencarian Frasa Syamilah',
                'Exact Syamilah Search',
                'بحث الشاملة الدقيق',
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
              'KEUNGGULAN UTAMA',
              'CORE CAPABILITIES',
              'أبرز مزايا المكتبة',
            ),
            style: OTTypography.metadataTag(color: secondary),
          ),
          const SizedBox(height: OTSpacing.md),
          _FooterFeatureRow(
            icon: Icons.manage_search_rounded,
            title: Loc.pick(
              'Pencarian Frasa Syamilah',
              'Syamilah Exact Search',
              'بحثٌ نصّيّ على نمط الشاملة',
            ),
            subtitle: Loc.pick(
              'Telusuri kata & frasa Arab presis lengkap dengan sorotan konteks halaman.',
              'Locate exact Arabic words and phrases with highlighted sentence context.',
              'ابحث عن الكلمة أو العبارة المطابقة مع تظليل السياق المحيط.',
            ),
            dark: dark,
          ),
          const SizedBox(height: OTSpacing.md),
          _FooterFeatureRow(
            icon: Icons.verified_user_outlined,
            title: Loc.pick(
              'Brankas Terenkripsi AES-256 & 3 Perangkat',
              'AES-256 Encrypted Vault · 3 Devices',
              'خزنة مشفّرة ومزامنة ٣ أجهزة',
            ),
            subtitle: Loc.pick(
              'Simpan kitab offline, catatan mutalaah, & progres khatam antar perangkat.',
              'Keep encrypted offline volumes, study notes & completion synced cleanly.',
              'احفظ الكتب أوفلاين والملاحظات ونسبة الإنجاز عبر أجهزتك.',
            ),
            dark: dark,
          ),
          const SizedBox(height: OTSpacing.md),
          _FooterFeatureRow(
            icon: Icons.sync_rounded,
            title: Loc.pick(
              'Pembaruan Konten Otomatis (OTA)',
              'Automatic Over-the-Air Catalog',
              'تحديث تلقائي للكتب والفهارس',
            ),
            subtitle: Loc.pick(
              'Kitab, daftar isi, dan revisi edisi baru masuk otomatis tanpa instal ulang.',
              'Receive new volumes, verified TOCs and revisions seamlessly over the air.',
              'تصل الكتب والإصدارات المحدّثة تلقائيًا دون إعادة تثبيت.',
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
                  'OpenTurath · Sanad Digital Resmi Maktabah Fikih Tahawwulat',
                  'OpenTurath · Official Maktabah Fikih Tahawwulat Edition',
                  'أوبن تراث · الإصدار الرسمي لمكتبة فقه التحوّلات',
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

class _PrivateWirdCard extends StatelessWidget {
  const _PrivateWirdCard({
    required this.wird,
    required this.dark,
    required this.onCycleGoal,
    required this.onUseFreeze,
  });

  final WirdStatus wird;
  final bool dark;
  final VoidCallback onCycleGoal;
  final VoidCallback onUseFreeze;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    return Container(
      padding: const EdgeInsets.all(OTSpacing.base),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 16, color: secondary),
                  const SizedBox(width: OTSpacing.xs),
                  Text(
                    Loc.pick(
                      'Wird Mutalaah Privat',
                      'Private Daily Reading Wird',
                      'ورد المطالعة الخاص',
                    ),
                    style: OTTypography.cardTitle(color: primary),
                  ),
                ],
              ),
              Text(
                Loc.pick(
                  '${wird.todayPages}/${wird.dailyGoalPages} hal. · Jeda pekan ini: ${wird.freezesRemainingThisWeek}/2',
                  '${wird.todayPages}/${wird.dailyGoalPages} p. · Freezes left: ${wird.freezesRemainingThisWeek}/2',
                  '${toArabicIndicDigits(wird.todayPages)}/${toArabicIndicDigits(wird.dailyGoalPages)} ص · أيام الراحة المتبقية: ${toArabicIndicDigits(wird.freezesRemainingThisWeek)}/٢',
                ),
                style: OTTypography.captionMedium(color: primary),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            Loc.pick(
              'Hanya tampil untuk Anda (tanpa papan peringkat publik agar mutalaah tetap ikhlas).',
              'Visible only to you — zero public leaderboards.',
              'يظهر لك وحدك دون لوحة صدارة عامة.',
            ),
            style: OTTypography.caption(color: secondary),
          ),
          const SizedBox(height: OTSpacing.sm),
          ClipRRect(
            borderRadius: OTRadius.pillBorder,
            child: LinearProgressIndicator(
              value: wird.fraction,
              minHeight: 5,
              backgroundColor: OTColors.borderSubtle(dark),
              color: OTColors.accent(dark),
            ),
          ),
          const SizedBox(height: OTSpacing.sm),
          Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.xs,
            children: [
              OutlinedButton(
                onPressed: onCycleGoal,
                child: Text(
                  Loc.pick(
                    'Target: ${wird.dailyGoalPages} hal/hari',
                    'Goal: ${wird.dailyGoalPages} p/day',
                    'الهدف: ${toArabicIndicDigits(wird.dailyGoalPages)} ص/يوم',
                  ),
                ),
              ),
              if (!wird.goalMetToday && wird.freezesRemainingThisWeek > 0)
                TextButton.icon(
                  onPressed: onUseFreeze,
                  icon: const Icon(Icons.pause_circle_outline_rounded, size: 16),
                  label: Text(
                    Loc.pick(
                      'Pakai Jeda Hari Ini',
                      'Use Today Freeze',
                      'استخدام يوم راحة اليوم',
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
