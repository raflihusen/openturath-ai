import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

/// Beranda Resmi Ngaji Tahawwulat:
/// - Sambutan personal & pintasan pencarian Syamilah
/// - Kartu "Lanjut Baca" instan tanpa pop-in terlambat (dibaca sinkron dari cache)
/// - Kalender ganda Hijriah & Miladiah berdesain editorial monokrom
/// - Spanduk korsel geser-otomatis 5 detik ("Sorotan Maktabah") bergaya etalase kurasi
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _bannerCtrl = PageController();
  final OtbookVaultService _vault = OtbookVaultService();
  Timer? _bannerTimer;

  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  List<MaktabahBanner> _banners = MaktabahBanner.curatedFallbacks;
  BookReadingProgress? _lastRead = ReadingProgressService.lastReadSync;
  String _displayName = '';
  int _offlineCount = 0;
  int _bannerIndex = 0;
  bool _bannerHovered = false;
  bool _carouselPaused = false;

  bool get _underTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    ReadingProgressService.progressRevision.addListener(_onProgressChanged);
    _hydrate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAutoCarouselTimer();
  }

  void _syncAutoCarouselTimer() {
    _bannerTimer?.cancel();
    final disableAnim =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
            _underTest ||
            _carouselPaused;
    if (disableAnim || _banners.length <= 1) return;
    _bannerTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted ||
          _bannerHovered ||
          _carouselPaused ||
          _banners.length <= 1) {
        return;
      }
      final next = (_bannerIndex + 1) % _banners.length;
      if (_bannerCtrl.hasClients) {
        _bannerCtrl.animateToPage(
          next,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
        );
      }
    });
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
      _syncAutoCarouselTimer();
    } catch (_) {}
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerCtrl.dispose();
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
        final target = _books.firstWhere(
          (b) => b.bookId == banner.actionTarget,
          orElse: () => _books.first,
        );
        Navigator.of(context).pushNamed(
          AppRoutes.bookDetail,
          arguments: target,
        );
        break;
      case 'open_search':
        MainShellController.switchTo(ShellTab.search);
        break;
      case 'open_bundle':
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
    final secondary = OTColors.textSecondary(dark);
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
                    // ── Bar Sambutan Editorial + Pencarian Cepat ──
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                                textDirection: TextDirection.rtl,
                                style: OTTypography.arabicQuote(color: secondary),
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              Text(
                                greeting,
                                style: OTTypography.displayLarge(color: primary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: OTSpacing.base),
                        OutlinedButton.icon(
                          onPressed: () =>
                              MainShellController.switchTo(ShellTab.search),
                          icon: const Icon(Icons.search_rounded, size: 18),
                          label: Text(
                            Loc.pick('Cari Kitab', 'Search', 'بحث'),
                          ),
                        ),
                      ],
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
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: OTColors.surface(dark),
                                  borderRadius: OTRadius.cardBorder,
                                  border: Border.all(
                                    color: OTColors.border(dark),
                                  ),
                                ),
                                child: const DualCalendar(),
                              ),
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
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: OTRadius.cardBorder,
                          border: Border.all(color: OTColors.border(dark)),
                        ),
                        child: const DualCalendar(),
                      ),
                    ],
                    const SizedBox(height: OTSpacing.xl),

                    // ── Sorotan & Kabar Maktabah (Korsel Geser Otomatis 5 Detik) ──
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
                            if (_banners.length > 1)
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
                            for (var i = 0; i < _banners.length; i++)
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
                            height: wide ? 176 : 204,
                            child: PageView.builder(
                              controller: _bannerCtrl,
                              itemCount: _banners.length,
                              onPageChanged: (idx) =>
                                  setState(() => _bannerIndex = idx),
                              itemBuilder: (context, idx) {
                                final b = _banners[idx];
                                return _BannerEditorialSlide(
                                  banner: b,
                                  dark: dark,
                                  onTapCta: () => _handleBannerAction(b),
                                );
                              },
                            ),
                          ),
                          if (wide && _bannerHovered && _banners.length > 1) ...[
                            Positioned(
                              left: OTSpacing.sm,
                              child: IconButton.filledTonal(
                                onPressed: () {
                                  final prev = (_bannerIndex - 1 + _banners.length) %
                                      _banners.length;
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
                                  final next = (_bannerIndex + 1) % _banners.length;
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
                    const SizedBox(height: OTSpacing.xl),

                    // ── Statistik Pustaka & Kepingan Adab Mutalaah ──
                    Container(
                      padding: const EdgeInsets.all(OTSpacing.xl),
                      decoration: BoxDecoration(
                        color: OTColors.surfaceSubtle(dark),
                        borderRadius: OTRadius.cardBorder,
                        border: Border.all(color: OTColors.border(dark)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: OTSpacing.sm,
                            runSpacing: OTSpacing.sm,
                            children: [
                              _StatChip(
                                icon: Icons.menu_book_outlined,
                                label: '${_books.length} ${Loc.pick('Kitab Kurasi', 'Curated Books', 'كتابًا')}',
                                dark: dark,
                                onTap: () =>
                                    MainShellController.switchTo(ShellTab.library),
                              ),
                              _StatChip(
                                icon: Icons.offline_pin_outlined,
                                label: Loc.pick(
                                  '$_offlineCount Kitab Offline',
                                  '$_offlineCount Offline Ready',
                                  '$_offlineCount كتابًا أوفلاين',
                                ),
                                dark: dark,
                                onTap: () =>
                                    MainShellController.switchTo(ShellTab.library),
                              ),
                              _StatChip(
                                icon: Icons.manage_search_rounded,
                                label: Loc.pick(
                                  'Cari Ala Syamilah',
                                  'Syamilah Search',
                                  'البحث الشامل',
                                ),
                                dark: dark,
                                onTap: () =>
                                    MainShellController.switchTo(ShellTab.search),
                              ),
                            ],
                          ),
                          const SizedBox(height: OTSpacing.base),
                          Divider(height: 1, color: OTColors.borderSubtle(dark)),
                          const SizedBox(height: OTSpacing.base),
                          Text(
                            Loc.pick(
                              'Adab Mutalaah · Fikih Tahawwulat',
                              'Etiquette of Study · Fiqh al-Tahawwulat',
                              'آداب المطالعة في فقه التحولات',
                            ),
                            style: OTTypography.sectionHeading(color: primary),
                          ),
                          const SizedBox(height: OTSpacing.xs),
                          Text(
                            Loc.pick(
                              '“Ilmu tanda-tanda zaman adalah pengaman hati di masa fitnah, dibaca dengan sanad ilmu, ketenangan adab, dan tidak tergesa-gesa menetapkan hukum.”',
                              '“Studying the signs of the era preserves serenity amid trials, read with scholarly chain, humility, and patience.”',
                              '«العلم بعلامات الساعة أمانٌ للقلب في أزمنة الفتن؛ يُقرأ بسند العلم وهدوء الأدب بعيدًا عن التسرع».',
                            ),
                            style: OTTypography.body(color: secondary),
                          ),
                        ],
                      ),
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
                    'Hal. ${progress!.pdfPage} / ${book.pageCount} ($pct%)',
                    style: OTTypography.caption(color: secondary),
                  ),
                ] else
                  Text(
                    '${book.pageCount} halaman · Siap dibuka seketika',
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
    required this.onTapCta,
  });

  final MaktabahBanner banner;
  final bool dark;
  final VoidCallback onTapCta;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return GestureDetector(
      onTap: onTapCta,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: OTSpacing.xxs),
        padding: const EdgeInsets.all(OTSpacing.xl),
        decoration: BoxDecoration(
          color: OTColors.primaryContainer(dark),
          borderRadius: OTRadius.heroBorder,
          border: Border.all(color: OTColors.borderStrong(dark)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (banner.badgeId.isNotEmpty || banner.badgeAr.isNotEmpty)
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
                        Loc.isArabic && banner.badgeAr.isNotEmpty
                            ? banner.badgeAr
                            : banner.badgeId,
                        style: OTTypography.metadataTag(
                          color: OTColors.onAccent(dark),
                        ),
                      ),
                    ),
                  const SizedBox(height: OTSpacing.sm),
                  if (banner.titleAr.isNotEmpty)
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(
                        banner.titleAr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.arabicCardTitle(color: primary),
                      ),
                    ),
                  Text(
                    banner.titleId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.sectionTitle(color: primary),
                  ),
                  if (banner.subtitleId.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.xs),
                    Text(
                      banner.subtitleId,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: OTSpacing.base),
            FilledButton(
              onPressed: onTapCta,
              child: Text(
                banner.ctaLabelId.isNotEmpty
                    ? banner.ctaLabelId
                    : Loc.pick('Buka', 'Open', 'فتح'),
              ),
            ),
          ],
        ),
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
