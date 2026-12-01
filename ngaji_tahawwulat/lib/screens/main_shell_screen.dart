import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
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
    final isMobile = width < 600;
    final isExtendedSidebar = width >= 1100;

    final pages = [
      DashboardScreen(searchFocusNode: _searchFocus),
      const BookCatalogScreen(),
      const BookmarkScreen(),
      const ProfileScreen(),
    ];

    final navItems = [
      (icon: Icons.home_outlined, active: Icons.home_rounded, label: 'Beranda'),
      (icon: Icons.menu_book_outlined, active: Icons.menu_book_rounded, label: 'Katalog Kitab'),
      (icon: Icons.bookmarks_outlined, active: Icons.bookmarks_rounded, label: 'Penanda'),
      (icon: Icons.person_outline_rounded, active: Icons.person_rounded, label: 'Profil'),
    ];

    final body = PageView(
      controller: _pageController,
      physics: const NeverScrollableScrollPhysics(),
      children: pages,
    );

    return MainShellController(
      switchTab: _onTabSelected,
      child: Scaffold(
        backgroundColor: OTColors.canvas(dark),
        bottomNavigationBar: isMobile
            ? NavigationBar(
                selectedIndex: _currentIndex,
                onDestinationSelected: _onTabSelected,
                destinations: [
                  for (final n in navItems)
                    NavigationDestination(
                      icon: Icon(n.icon),
                      selectedIcon: Icon(n.active),
                      label: n.label,
                    ),
                ],
              )
            : null,
        body: isMobile
            ? body
            : Row(
                children: [
                  NavigationRail(
                    selectedIndex: _currentIndex,
                    extended: isExtendedSidebar,
                    onDestinationSelected: _onTabSelected,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const OpenTurathMark(size: 32),
                          if (isExtendedSidebar) ...[
                            const SizedBox(width: OTSpacing.sm),
                            Text(
                              AppCopy.appName,
                              style: OTTypography.cardTitle(
                                  color: OTColors.textPrimary(dark)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    destinations: [
                      for (final n in navItems)
                        NavigationRailDestination(
                          icon: Icon(n.icon),
                          selectedIcon: Icon(n.active),
                          label: Text(n.label),
                        ),
                    ],
                  ),
                  VerticalDivider(width: 1, color: OTColors.borderSubtle(dark)),
                  Expanded(child: body),
                ],
              ),
      ),
    );
  }
}
