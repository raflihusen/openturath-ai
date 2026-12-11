import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/openturath_brand.dart';
import 'bookmark_screen.dart';
import 'dashboard_screen.dart';
import 'global_search_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

enum ShellTab {
  home,
  library,
  search,
  notes,
  settings,
}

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

  static bool switchTo(ShellTab tab) => switchActiveTab(tab.index);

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
  final GlobalKey _shellBodyKey = GlobalKey();
  late int _currentIndex;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab.clamp(0, ShellTab.values.length - 1);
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
    final clamped = index.clamp(0, ShellTab.values.length - 1);
    if (!mounted) return;
    AppSnackBar.clear(context);
    if (_pageController.hasClients && _currentIndex != clamped) {
      _pageController.jumpToPage(clamped);
    }
    setState(() => _currentIndex = clamped);
    HapticFeedback.selectionClick();
  }

  void _openShortcutsHelp() {
    if (!mounted) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final items = [
      ('⌘K / Ctrl+K', Loc.pick('Buka tab Pencarian Lintas Kitab', 'Open Cross-Book Search', 'فتح البحث الشامل')),
      ('⌘1 - ⌘5', Loc.pick('Pindah tab (Beranda, Maktabah, Cari, Catatan, Pengaturan)', 'Switch tabs (Home, Maktabah, Search, Notes, Settings)', 'التبديل بين التبويبات')),
      ('⌘F / ⌘G / ⌘B', Loc.pick('Cari isi, lompat halaman, markah di Reader', 'Search, jump page, bookmark in Reader', 'البحث والانتقال والعلامة')),
      ('⌃⌘F', Loc.pick('Mode baca fokus (Zen) di Reader', 'Zen reading mode in Reader', 'وضع القراءة المركّزة')),
      ('<- / ->', Loc.pick('Halaman sebelumnya / berikutnya', 'Previous / next page', 'الصفحة السابقة / التالية')),
      ('⌘+ / ⌘- / ⌘0', Loc.pick('Perbesar / perkecil / reset zoom', 'Zoom in / out / reset', 'تكبير / تصغير / إعادة')),
      ('⌘/ / Ctrl+/', Loc.pick('Tampilkan daftar pintasan ini', 'Show shortcuts guide', 'عرض دليل الاختصارات')),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          Loc.pick('Pintasan Keyboard', 'Keyboard Shortcuts', 'اختصارات لوحة المفاتيح'),
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) Divider(height: 1, color: OTColors.borderSubtle(dark)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: OTSpacing.sm),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          items[i].$2,
                          style: OTTypography.body(color: primary),
                        ),
                      ),
                      const SizedBox(width: OTSpacing.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.sm,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: OTColors.surfaceSubtle(dark),
                          borderRadius: OTRadius.xsBorder,
                          border: Border.all(color: OTColors.border(dark)),
                        ),
                        child: Text(
                          items[i].$1,
                          style: OTTypography.numeric(
                            OTTypography.captionMedium(color: secondary),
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
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(Loc.pick('Tutup', 'Close', 'إغلاق')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 640;

    final pages = [
      const HomeScreen(),
      DashboardScreen(searchFocusNode: _searchFocus),
      const GlobalSearchScreen(),
      const BookmarkScreen(),
      const ProfileScreen(),
    ];

    final navItems = [
      (
        icon: Icons.home_outlined,
        active: Icons.home_rounded,
        label: Loc.pick('Beranda', 'Home', 'الرئيسية'),
      ),
      (
        icon: Icons.auto_stories_outlined,
        active: Icons.auto_stories_rounded,
        label: Loc.pick('Maktabah', 'Maktabah', 'المكتبة'),
      ),
      (
        icon: Icons.search_outlined,
        active: Icons.search_rounded,
        label: Loc.pick('Cari', 'Search', 'بحث'),
      ),
      (
        icon: Icons.bookmarks_outlined,
        active: Icons.bookmarks_rounded,
        label: Loc.pick('Catatan', 'Notes', 'الملاحظات'),
      ),
      (
        icon: Icons.settings_outlined,
        active: Icons.settings_rounded,
        label: Loc.pick('Pengaturan', 'Settings', 'الإعدادات'),
      ),
    ];

    final body = KeyedSubtree(
      key: _shellBodyKey,
      child: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: pages,
      ),
    );

    Widget wrapShortcuts(Widget child) {
      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
              _onTabSelected(ShellTab.search.index),
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              _onTabSelected(ShellTab.search.index),
          const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () =>
              _onTabSelected(ShellTab.home.index),
          const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () =>
              _onTabSelected(ShellTab.library.index),
          const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () =>
              _onTabSelected(ShellTab.search.index),
          const SingleActivator(LogicalKeyboardKey.digit4, meta: true): () =>
              _onTabSelected(ShellTab.notes.index),
          const SingleActivator(LogicalKeyboardKey.digit5, meta: true): () =>
              _onTabSelected(ShellTab.settings.index),
          const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
              _onTabSelected(ShellTab.home.index),
          const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
              _onTabSelected(ShellTab.library.index),
          const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
              _onTabSelected(ShellTab.search.index),
          const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
              _onTabSelected(ShellTab.notes.index),
          const SingleActivator(LogicalKeyboardKey.digit5, control: true): () =>
              _onTabSelected(ShellTab.settings.index),
          const SingleActivator(LogicalKeyboardKey.slash, meta: true):
              _openShortcutsHelp,
          const SingleActivator(LogicalKeyboardKey.slash, control: true):
              _openShortcutsHelp,
        },
        child: Focus(autofocus: false, child: child),
      );
    }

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

    // Desktop: Slim Left Rail ~108px ala OpenTurath AI Pengaturan
    return MainShellController(
      switchTab: _onTabSelected,
      child: wrapShortcuts(
        Scaffold(
          backgroundColor: OTColors.canvas(dark),
          body: Row(
            children: [
              Container(
                width: 108,
                decoration: BoxDecoration(
                  color: OTColors.railBg(dark),
                  border: BorderDirectional(
                    end: BorderSide(color: OTColors.railBorder(dark)),
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.sm,
                      vertical: OTSpacing.lg,
                    ),
                    child: Column(
                      children: [
                        OpenTurathMark(
                          size: 62,
                          color: OTColors.railText(dark),
                        ),
                        const SizedBox(height: OTSpacing.xl),
                        for (var i = 0; i < navItems.length; i++) ...[
                          _SlimRailButton(
                            icon: i == _currentIndex
                                ? navItems[i].active
                                : navItems[i].icon,
                            label: navItems[i].label,
                            selected: i == _currentIndex,
                            dark: dark,
                            onTap: () => _onTabSelected(i),
                          ),
                          const SizedBox(height: OTSpacing.sm),
                        ],
                        const Spacer(),
                        Divider(height: 1, color: OTColors.railBorder(dark)),
                        const SizedBox(height: OTSpacing.sm),
                        Tooltip(
                          message: Loc.pick(
                            'Pintasan Keyboard (⌘/)',
                            'Keyboard Shortcuts (⌘/)',
                            'الاختصارات (⌘/)',
                          ),
                          child: InkWell(
                            onTap: _openShortcutsHelp,
                            borderRadius: OTRadius.inputBorder,
                            child: Padding(
                              padding: const EdgeInsets.all(OTSpacing.sm),
                              child: Icon(
                                Icons.keyboard_outlined,
                                size: 18,
                                color: OTColors.railMuted(dark),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlimRailButton extends StatefulWidget {
  const _SlimRailButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  @override
  State<_SlimRailButton> createState() => _SlimRailButtonState();
}

class _SlimRailButtonState extends State<_SlimRailButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final selected = widget.selected;
    final primary = OTColors.railText(dark);
    final muted = OTColors.railMuted(dark);

    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: OTRadius.cardBorder,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.xs,
                vertical: OTSpacing.xs,
              ),
              decoration: BoxDecoration(
                borderRadius: OTRadius.cardBorder,
                border: Border.all(
                  color: _focused ? primary : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: OTMotion.resolve(context, OTMotion.fast),
                    width: 48,
                    height: 32,
                    decoration: BoxDecoration(
                      color: selected
                          ? OTColors.accent(dark)
                          : _hovered
                              ? OTColors.railElevated(dark)
                              : Colors.transparent,
                      borderRadius: OTRadius.pillBorder,
                    ),
                    child: Icon(
                      widget.icon,
                      size: 19,
                      color: selected
                          ? OTColors.onAccent(dark)
                          : _hovered
                              ? primary
                              : muted,
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: selected
                          ? OTTypography.captionMedium(color: primary)
                          : OTTypography.caption(color: muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
