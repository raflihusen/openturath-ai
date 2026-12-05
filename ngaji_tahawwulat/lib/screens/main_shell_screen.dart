import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/quick_search_dialog.dart';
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
  bool _sidebarCollapsed = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab.clamp(0, 2);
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
    final clamped = index.clamp(0, 2);
    if (!mounted) return;
    AppSnackBar.clear(context);
    if (_pageController.hasClients && _currentIndex != clamped) {
      _pageController.jumpToPage(clamped);
    }
    setState(() => _currentIndex = clamped);
    HapticFeedback.selectionClick();
  }

  void _openQuickSearch() {
    if (!mounted) return;
    QuickSearchDialog.show(context);
  }

  void _openShortcutsHelp() {
    if (!mounted) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final items = [
      ('⌘K / Ctrl+K', Loc.pick('Cari kitab & ibarah Arab', 'Search books & Arabic passages', 'بحث في الكتب والعبارات')),
      ('⌘1 – ⌘3', Loc.pick('Pindah tab (Maktabah, Catatan, Akun)', 'Switch tabs (Library, Notes, Account)', 'التبديل بين التبويبات')),
      ('Z', Loc.pick('Mode baca fokus (Zen) di Reader', 'Zen reading mode in Reader', 'وضع القراءة المركّزة')),
      ('← / →', Loc.pick('Halaman sebelumnya / berikutnya', 'Previous / next page', 'الصفحة السابقة / التالية')),
      ('+ / - / 0', Loc.pick('Perbesar / perkecil / reset zoom', 'Zoom in / out / reset', 'تكبير / تصغير / إعادة')),
      ('?', Loc.pick('Tampilkan daftar pintasan ini', 'Show this shortcuts guide', 'عرض دليل الاختصارات')),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          Loc.pick('Pintasan Keyboard', 'Keyboard Shortcuts', 'اختصارات لوحة المفاتيح'),
        ),
        content: SizedBox(
          width: 420,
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
    final isExtendedSidebar = width >= 960 && !_sidebarCollapsed;

    final pages = [
      DashboardScreen(searchFocusNode: _searchFocus),
      const BookmarkScreen(),
      const ProfileScreen(),
    ];

    final navItems = [
      (
        icon: Icons.auto_stories_outlined,
        active: Icons.auto_stories_rounded,
        label: Loc.pick('Maktabah', 'Library', 'المكتبة'),
      ),
      (
        icon: Icons.bookmarks_outlined,
        active: Icons.bookmarks_rounded,
        label: Loc.pick('Catatan', 'Notes', 'الملاحظات'),
      ),
      (
        icon: Icons.person_outline_rounded,
        active: Icons.person_rounded,
        label: Loc.pick('Akun', 'Account', 'الحساب'),
      ),
    ];

    final body = PageView(
      controller: _pageController,
      physics: const NeverScrollableScrollPhysics(),
      children: pages,
    );

    Widget wrapShortcuts(Widget child) {
      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
              _openQuickSearch,
          const SingleActivator(LogicalKeyboardKey.keyK, control: true):
              _openQuickSearch,
          const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () =>
              _onTabSelected(0),
          const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () =>
              _onTabSelected(1),
          const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () =>
              _onTabSelected(2),
          const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
              _onTabSelected(0),
          const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
              _onTabSelected(1),
          const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
              _onTabSelected(2),
          const SingleActivator(LogicalKeyboardKey.slash, shift: true):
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

    // Desktop: Sidebar Apple Books / Readwise (tenang di Terang, obsidian di Gelap)
    return MainShellController(
      switchTab: _onTabSelected,
      child: wrapShortcuts(
        Scaffold(
          backgroundColor: OTColors.canvas(dark),
          body: Row(
            children: [
              AnimatedContainer(
                duration: OTMotion.resolve(context, OTMotion.fast),
                curve: Curves.easeOutCubic,
                width: isExtendedSidebar ? 220 : 72,
                decoration: BoxDecoration(
                  color: OTColors.railBg(dark),
                  border: BorderDirectional(
                    end: BorderSide(color: OTColors.railBorder(dark)),
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.md,
                      vertical: OTSpacing.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: isExtendedSidebar
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OTSpacing.xs,
                          ),
                          child: Row(
                            mainAxisAlignment: isExtendedSidebar
                                ? MainAxisAlignment.start
                                : MainAxisAlignment.center,
                            children: [
                              OpenTurathMark(
                                size: 24,
                                color: OTColors.railAccent(dark),
                              ),
                              if (isExtendedSidebar) ...[
                                const SizedBox(width: OTSpacing.md),
                                Expanded(
                                  child: Text(
                                    AppCopy.appName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OTTypography.cardTitle(
                                      color: OTColors.railText(dark),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: OTSpacing.base),
                        _RailSearchTrigger(
                          extended: isExtendedSidebar,
                          dark: dark,
                          label: Loc.pick('Cari', 'Search', 'بحث'),
                          onTap: _openQuickSearch,
                        ),
                        const SizedBox(height: OTSpacing.lg),
                        for (var i = 0; i < navItems.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: OTSpacing.xs),
                            child: _EditorialSidebarItem(
                              icon: i == _currentIndex
                                  ? navItems[i].active
                                  : navItems[i].icon,
                              label: navItems[i].label,
                              selected: i == _currentIndex,
                              extended: isExtendedSidebar,
                              dark: dark,
                              onTap: () => _onTabSelected(i),
                            ),
                          ),
                        const Spacer(),
                        Divider(height: 1, color: OTColors.railBorder(dark)),
                        const SizedBox(height: OTSpacing.sm),
                        _EditorialSidebarAction(
                          icon: Icons.keyboard_outlined,
                          label: Loc.pick('Pintasan', 'Shortcuts', 'اختصارات'),
                          shortcut: '?',
                          extended: isExtendedSidebar,
                          dark: dark,
                          onTap: _openShortcutsHelp,
                        ),
                        if (width >= 960) ...[
                          const SizedBox(height: OTSpacing.xs),
                          _EditorialSidebarAction(
                            icon: _sidebarCollapsed
                                ? Icons.chevron_right_rounded
                                : Icons.chevron_left_rounded,
                            label: Loc.pick('Ringkas', 'Collapse', 'طي'),
                            extended: isExtendedSidebar,
                            dark: dark,
                            onTap: () => setState(
                              () => _sidebarCollapsed = !_sidebarCollapsed,
                            ),
                          ),
                        ],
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

class _EditorialSidebarItem extends StatefulWidget {
  const _EditorialSidebarItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.extended,
    required this.dark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool extended;
  final bool dark;
  final VoidCallback onTap;

  @override
  State<_EditorialSidebarItem> createState() => _EditorialSidebarItemState();
}

class _EditorialSidebarItemState extends State<_EditorialSidebarItem> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final selected = widget.selected;
    final fg = selected
        ? OTColors.railAccent(dark)
        : _hovered
            ? OTColors.railText(dark)
            : OTColors.railMuted(dark);

    final content = AnimatedContainer(
      duration: OTMotion.resolve(context, OTMotion.fast),
      padding: EdgeInsets.symmetric(
        horizontal: widget.extended ? OTSpacing.md : OTSpacing.sm,
        vertical: OTSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: selected
            ? OTColors.railElevated(dark)
            : _hovered
                ? OTColors.surface(dark).withValues(alpha: 0.6)
                : Colors.transparent,
        borderRadius: OTRadius.inputBorder,
        border: Border.all(
          color: _focused ? OTColors.railAccent(dark) : Colors.transparent,
          width: _focused ? 2 : 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: widget.extended
            ? MainAxisAlignment.start
            : MainAxisAlignment.center,
        children: [
          Icon(
            widget.icon,
            size: 18,
            color: fg,
          ),
          if (widget.extended) ...[
            const SizedBox(width: OTSpacing.md),
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: selected
                    ? OTTypography.bodyMedium(color: OTColors.railText(dark))
                    : OTTypography.body(color: fg),
              ),
            ),
          ],
        ],
      ),
    );

    final tile = Semantics(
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
            borderRadius: OTRadius.inputBorder,
            child: content,
          ),
        ),
      ),
    );

    return widget.extended ? tile : Tooltip(message: widget.label, child: tile);
  }
}

class _RailSearchTrigger extends StatefulWidget {
  const _RailSearchTrigger({
    required this.extended,
    required this.dark,
    required this.label,
    required this.onTap,
  });

  final bool extended;
  final bool dark;
  final String label;
  final VoidCallback onTap;

  @override
  State<_RailSearchTrigger> createState() => _RailSearchTriggerState();
}

class _RailSearchTriggerState extends State<_RailSearchTrigger> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final muted = OTColors.railMuted(dark);
    final box = Semantics(
      button: true,
      label: widget.label,
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: OTRadius.inputBorder,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: widget.extended ? OTSpacing.md : OTSpacing.sm,
                vertical: OTSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: OTColors.surface(dark),
                borderRadius: OTRadius.inputBorder,
                border: Border.all(
                  color: _focused
                      ? OTColors.railAccent(dark)
                      : _hovered
                          ? OTColors.borderStrong(dark)
                          : OTColors.railBorder(dark),
                  width: _focused ? 2 : 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: widget.extended
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_rounded, size: 16, color: muted),
                  if (widget.extended) ...[
                    const SizedBox(width: OTSpacing.sm),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.caption(color: muted),
                      ),
                    ),
                    Text(
                      '⌘K',
                      style: OTTypography.numeric(
                        OTTypography.caption(
                          color: OTColors.textTertiary(dark),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return widget.extended ? box : Tooltip(message: widget.label, child: box);
  }
}

class _EditorialSidebarAction extends StatefulWidget {
  const _EditorialSidebarAction({
    required this.icon,
    required this.label,
    required this.extended,
    required this.dark,
    required this.onTap,
    this.shortcut,
  });

  final IconData icon;
  final String label;
  final String? shortcut;
  final bool extended;
  final bool dark;
  final VoidCallback onTap;

  @override
  State<_EditorialSidebarAction> createState() => _EditorialSidebarActionState();
}

class _EditorialSidebarActionState extends State<_EditorialSidebarAction> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final muted = _hovered ? OTColors.railText(dark) : OTColors.railMuted(dark);
    final child = Semantics(
      button: true,
      label: widget.label,
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: OTRadius.inputBorder,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: widget.extended ? OTSpacing.md : OTSpacing.sm,
                vertical: OTSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: _hovered
                    ? OTColors.railElevated(dark).withValues(alpha: 0.45)
                    : Colors.transparent,
                borderRadius: OTRadius.inputBorder,
                border: Border.all(
                  color: _focused
                      ? OTColors.railAccent(dark)
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisAlignment: widget.extended
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Icon(widget.icon, size: 17, color: muted),
                  if (widget.extended) ...[
                    const SizedBox(width: OTSpacing.md),
                    Expanded(
                      child: Text(
                        widget.label,
                        style: OTTypography.caption(color: muted),
                      ),
                    ),
                    if (widget.shortcut != null)
                      Text(
                        widget.shortcut!,
                        style: OTTypography.numeric(
                          OTTypography.caption(
                            color: OTColors.railMuted(dark)
                                .withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return widget.extended
        ? child
        : Tooltip(message: widget.label, child: child);
  }
}
