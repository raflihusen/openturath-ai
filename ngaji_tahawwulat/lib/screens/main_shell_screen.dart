import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/openturath_brand.dart';
import 'book_catalog_screen.dart';
import 'bookmark_screen.dart';
import 'dashboard_screen.dart';
import 'profile_screen.dart';

class MainShellController extends InheritedWidget {
  final void Function(int index) switchTab;
  static void Function(int index)? _activeSwitchTab;

  const MainShellController({
    super.key,
    required this.switchTab,
    required super.child,
  });

  static MainShellController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MainShellController>();

  static bool switchActiveTab(int index) {
    final handler = _activeSwitchTab;
    if (handler == null) return false;
    handler(index);
    return true;
  }

  @override
  bool updateShouldNotify(MainShellController oldWidget) => false;
}

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  final FocusNode _searchFocus = FocusNode();
  late int _currentIndex;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    _pageController = PageController(initialPage: _currentIndex);
    MainShellController._activeSwitchTab = _onTabSelected;
  }

  @override
  void dispose() {
    if (identical(MainShellController._activeSwitchTab, _onTabSelected)) {
      MainShellController._activeSwitchTab = null;
    }
    _searchFocus.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onTabSelected(int index) {
    if (!mounted) return;
    AppSnackBar.clear(context);
    if (_pageController.hasClients && _currentIndex != index) {
      _pageController.jumpToPage(index);
    }
    setState(() => _currentIndex = index);
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 640;
    final isExtendedSidebar = width >= 1040;

    final pages = [
      DashboardScreen(searchFocusNode: _searchFocus),
      const BookCatalogScreen(),
      const BookmarkScreen(),
      const ProfileScreen(),
    ];

    final navItems = [
      (icon: Icons.home_outlined, active: Icons.home_rounded, label: 'Beranda'),
      (
        icon: Icons.auto_stories_outlined,
        active: Icons.auto_stories_rounded,
        label: 'Katalog'
      ),
      (
        icon: Icons.bookmarks_outlined,
        active: Icons.bookmarks_rounded,
        label: 'Penanda'
      ),
      (
        icon: Icons.person_outline_rounded,
        active: Icons.person_rounded,
        label: 'Profil'
      ),
    ];

    final body = PageView(
      controller: _pageController,
      physics: const NeverScrollableScrollPhysics(),
      children: pages,
    );

    if (isMobile) {
      return MainShellController(
        switchTab: _onTabSelected,
        child: Scaffold(
          backgroundColor: OTColors.canvas(dark),
          body: body,
          bottomNavigationBar: BookstoreCurvedBottomBar(
            items: navItems,
            currentIndex: _currentIndex,
            onTap: _onTabSelected,
          ),
        ),
      );
    }

    // Desktop: Sidebar Zamrud Hadramaut dengan aksen emas antik + bingkai kanvas
    return MainShellController(
      switchTab: _onTabSelected,
      child: Scaffold(
        backgroundColor: OTColors.brandHero,
        body: Row(
          children: [
            SizedBox(
              width: isExtendedSidebar ? 236 : 84,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.md,
                    vertical: OTSpacing.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: isExtendedSidebar
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.sm,
                        ),
                        child: Row(
                          mainAxisAlignment: isExtendedSidebar
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.center,
                          children: [
                            const OpenTurathMark(
                              size: 32,
                              color: OTColors.brandGoldBright,
                            ),
                            if (isExtendedSidebar) ...[
                              const SizedBox(width: OTSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppCopy.appName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.cardTitle(
                                        color: OTColors.onHero,
                                      ),
                                    ),
                                    Text(
                                      'Maktabah Digital',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.metadataTag(
                                        color: OTColors.brandGoldBright,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: OTSpacing.xl),
                      for (var i = 0; i < navItems.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: OTSpacing.xs),
                          child: _EmeraldSidebarItem(
                            icon: i == _currentIndex
                                ? navItems[i].active
                                : navItems[i].icon,
                            label: navItems[i].label,
                            selected: i == _currentIndex,
                            extended: isExtendedSidebar,
                            onTap: () => _onTabSelected(i),
                          ),
                        ),
                      const Spacer(),
                      if (isExtendedSidebar)
                        Container(
                          padding: const EdgeInsets.all(OTSpacing.md),
                          decoration: BoxDecoration(
                            color: OTColors.brandHeroElevated,
                            borderRadius: OTRadius.cardBorder,
                            border: Border.all(
                              color: OTColors.brandGold.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'BRANKAS OFFLINE',
                                style: OTTypography.metadataTag(
                                  color: OTColors.brandGoldBright,
                                ),
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              Text(
                                'Kitab terenkripsi AES-256 & siap dibaca tanpa internet.',
                                style: OTTypography.caption(
                                  color: OTColors.onHeroMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(
                  top: OTSpacing.sm,
                  right: OTSpacing.sm,
                  bottom: OTSpacing.sm,
                ),
                child: ClipRRect(
                  borderRadius: OTRadius.cardBorder,
                  child: Container(
                    color: OTColors.canvas(dark),
                    child: body,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmeraldSidebarItem extends StatelessWidget {
  const _EmeraldSidebarItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.chipBorder,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: extended ? OTSpacing.base : OTSpacing.md,
          vertical: OTSpacing.md,
        ),
        decoration: BoxDecoration(
          color: selected
              ? OTColors.brandGold.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: OTRadius.chipBorder,
          border: Border.all(
            color: selected
                ? OTColors.brandGold.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisAlignment:
              extended ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? OTColors.brandGoldBright : OTColors.onHeroMuted,
            ),
            if (extended) ...[
              const SizedBox(width: OTSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: selected
                      ? OTTypography.captionMedium(color: OTColors.onHero)
                      : OTTypography.body(color: OTColors.onHeroMuted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
