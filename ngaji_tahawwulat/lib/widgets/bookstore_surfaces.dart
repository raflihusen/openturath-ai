import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/design/ot_buttons.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';

/// Tab garis bawah editorial (ala Kinfolk / Readwise / Craft) tanpa kotak kapsul berat.
class EditorialUnderlineTabs<T> extends StatelessWidget {
  const EditorialUnderlineTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<({T value, String label})> items;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            _UnderlineTabItem(
              label: items[i].label,
              active: items[i].value == selected,
              dark: dark,
              onTap: () => onSelected(items[i].value),
            ),
            if (i + 1 < items.length) const SizedBox(width: OTSpacing.lg),
          ],
        ],
      ),
    );
  }
}

class _UnderlineTabItem extends StatefulWidget {
  const _UnderlineTabItem({
    required this.label,
    required this.active,
    required this.dark,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool dark;
  final VoidCallback onTap;

  @override
  State<_UnderlineTabItem> createState() => _UnderlineTabItemState();
}

class _UnderlineTabItemState extends State<_UnderlineTabItem> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final dark = widget.dark;
    final color = active
        ? OTColors.textPrimary(dark)
        : _hovered
            ? OTColors.textPrimary(dark)
            : OTColors.textSecondary(dark);

    return Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: OTRadius.xsBorder,
          child: Container(
            padding: const EdgeInsets.symmetric(
              vertical: OTSpacing.sm,
              horizontal: OTSpacing.xs,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: _focused
                      ? OTColors.accent(dark)
                      : active
                          ? OTColors.accent(dark)
                          : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Text(
              widget.label,
              style: active
                  ? OTTypography.bodyMedium(color: color)
                  : OTTypography.body(color: color),
            ),
          ),
        ),
      ),
    );
  }
}

/// Baris daftar arsitektural tipis tanpa bingkai kartu bertumpuk (Craft / Apple Books).
class EditorialLedgerRow extends StatelessWidget {
  const EditorialLedgerRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
    this.trailingIcon,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: OTTypography.body(color: secondary)),
          ),
          const SizedBox(width: OTSpacing.md),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: OTTypography.bodyMedium(color: primary),
            ),
          ),
          if (trailingIcon != null) ...[
            const SizedBox(width: OTSpacing.xs),
            Icon(trailingIcon, size: 16, color: secondary),
          ],
        ],
      ),
    );

    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.xsBorder,
      child: row,
    );
  }
}

/// Segmented tab bar minimalis dengan dukungan fokus keyboard kontras tinggi.
class BookstoreSegmentedTabs<T> extends StatelessWidget {
  const BookstoreSegmentedTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<({T value, String label})> items;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(OTSpacing.xs),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.pillBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              _SegmentItem(
                label: items[i].label,
                active: items[i].value == selected,
                dark: dark,
                onTap: () => onSelected(items[i].value),
              ),
              if (i + 1 < items.length) const SizedBox(width: OTSpacing.xs),
            ],
          ],
        ),
      ),
    );
  }
}

class _SegmentItem extends StatefulWidget {
  const _SegmentItem({
    required this.label,
    required this.active,
    required this.dark,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool dark;
  final VoidCallback onTap;

  @override
  State<_SegmentItem> createState() => _SegmentItemState();
}

class _SegmentItemState extends State<_SegmentItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final dark = widget.dark;
    return Semantics(
      button: true,
      selected: active,
      label: widget.label,
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: OTRadius.chipBorder,
          child: AnimatedContainer(
            duration: OTMotion.resolve(context, OTMotion.fast),
            curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(
            horizontal: OTSpacing.md,
            vertical: OTSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: active ? OTColors.surface(dark) : Colors.transparent,
            borderRadius: OTRadius.chipBorder,
            border: Border.all(
              color: _focused
                  ? OTColors.accent(dark)
                  : active
                      ? OTColors.borderSubtle(dark)
                      : Colors.transparent,
              width: _focused ? 2 : 1,
            ),
          ),
          child: Text(
            widget.label,
            style: OTTypography.captionMedium(
              color: active
                  ? OTColors.textPrimary(dark)
                  : OTColors.textSecondary(dark),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Bilah navigasi bawah minimalis kaca-kertas untuk layar ponsel (< 640px).
class BookstoreCurvedBottomBar extends StatelessWidget {
  const BookstoreCurvedBottomBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<({IconData icon, IconData active, String label})> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: OTColors.surface(dark).withValues(alpha: 0.92),
            border: Border(
              top: BorderSide(color: OTColors.borderSubtle(dark)),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.base,
                vertical: OTSpacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _BottomDockButton(
                        icon: i == currentIndex ? items[i].active : items[i].icon,
                        label: items[i].label,
                        active: i == currentIndex,
                        dark: dark,
                        onTap: () => onTap(i),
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

class _BottomDockButton extends StatelessWidget {
  const _BottomDockButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.dark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? OTColors.accent(dark) : OTColors.textSecondary(dark);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: OTRadius.chipBorder,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OTSpacing.xs,
              vertical: OTSpacing.xs,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: active ? 20 : 0,
                  height: 2,
                  margin: const EdgeInsets.only(bottom: OTSpacing.xs),
                  decoration: BoxDecoration(
                    color: active ? OTColors.accent(dark) : Colors.transparent,
                    borderRadius: OTRadius.xsBorder,
                  ),
                ),
                Icon(icon, size: 22, color: color),
                const SizedBox(height: OTSpacing.xxs),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: active
                      ? OTTypography.captionMedium(color: color)
                      : OTTypography.caption(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kontainer editorial tenang untuk panel/kartu bila memang dibutuhkan.
/// Memilih antara elevasi bayangan halus ATAU garis tepi 1px agar tidak
/// menghasilkan "ghost card".
class QuietSurfaceCard extends StatelessWidget {
  const QuietSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(OTSpacing.lg),
    this.subtle = false,
    this.elevated = false,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool subtle;
  final bool elevated;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: subtle ? OTColors.surfaceSubtle(dark) : OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: elevated
            ? null
            : Border.all(color: borderColor ?? OTColors.borderSubtle(dark)),
        boxShadow: elevated && !dark
            ? [
                BoxShadow(
                  color: OTColors.shadow.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

/// Tampilan terpadu untuk status muat (loading), galat (error + Coba Lagi),
/// dan kosong (empty + tombol CTA).
class QuietStateView extends StatelessWidget {
  const QuietStateView.loading({
    super.key,
    this.message = 'Memuat data…',
  })  : _mode = _QuietStateMode.loading,
        icon = null,
        title = null,
        actionLabel = null,
        onAction = null;

  const QuietStateView.error({
    super.key,
    required this.title,
    this.message,
    this.actionLabel = 'Coba Lagi',
    required this.onAction,
  })  : _mode = _QuietStateMode.error,
        icon = Icons.cloud_off_rounded;

  const QuietStateView.empty({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  }) : _mode = _QuietStateMode.empty;

  final _QuietStateMode _mode;
  final IconData? icon;
  final String? title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    if (_mode == _QuietStateMode.loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: OTSpacing.xxl),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: OTColors.accent(dark),
                ),
              ),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: OTSpacing.md),
                Text(message!, style: OTTypography.caption(color: secondary)),
              ],
            ],
          ),
        ),
      );
    }

    final isError = _mode == _QuietStateMode.error;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: OTSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 32,
                  color: isError ? OTColors.error(dark) : secondary,
                ),
                const SizedBox(height: OTSpacing.md),
              ],
              if (title != null)
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: OTTypography.cardTitle(color: primary),
                ),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: OTSpacing.xs),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: OTTypography.body(color: secondary),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: OTSpacing.base),
                isError
                    ? FilledButton.icon(
                        onPressed: onAction,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(actionLabel!),
                      )
                    : OutlinedButton(
                        onPressed: onAction,
                        child: Text(actionLabel!),
                      ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _QuietStateMode { loading, error, empty }

/// Header section bersih satu baris tanpa ornamen berlebih.
class BookstoreSectionHeader extends StatelessWidget {
  const BookstoreSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: OTTypography.sectionTitle(
                  color: OTColors.textPrimary(dark),
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: OTSpacing.xs),
                Text(
                  subtitle!,
                  style: OTTypography.caption(
                    color: OTColors.textSecondary(dark),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Kerangka muat arsitektural tipis 1px bergaya Quiet Architectural Grid
/// menggantikan spinner besar di tengah layar.
class ArchitecturalSkeletonList extends StatelessWidget {
  const ArchitecturalSkeletonList({
    super.key,
    this.itemCount = 3,
    this.compact = false,
  });

  final int itemCount;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bar = OTColors.surfaceSubtle(dark);
    final hairline = OTColors.borderSubtle(dark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < itemCount; i++) ...[
          Container(
            padding: EdgeInsets.symmetric(
              vertical: compact ? OTSpacing.md : OTSpacing.lg,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: hairline),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 88,
                      height: 12,
                      decoration: BoxDecoration(
                        color: bar,
                        borderRadius: OTRadius.xsBorder,
                      ),
                    ),
                    const SizedBox(width: OTSpacing.md),
                    Container(
                      width: 56,
                      height: 12,
                      decoration: BoxDecoration(
                        color: bar,
                        borderRadius: OTRadius.xsBorder,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OTSpacing.md),
                FractionallySizedBox(
                  widthFactor: i.isEven ? 0.78 : 0.64,
                  child: Container(
                    height: compact ? 16 : 20,
                    decoration: BoxDecoration(
                      color: bar,
                      borderRadius: OTRadius.xsBorder,
                    ),
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: OTSpacing.sm),
                  FractionallySizedBox(
                    widthFactor: 0.92,
                    child: Container(
                      height: 14,
                      decoration: BoxDecoration(
                        color: bar,
                        borderRadius: OTRadius.xsBorder,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Pita tipis tenang ketika menampilkan arsip lokal saat koneksi offline.
class OfflineCacheBanner extends StatelessWidget {
  const OfflineCacheBanner({
    super.key,
    this.message = 'Menampilkan arsip tersimpan (mode offline).',
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OTSpacing.md,
        vertical: OTSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.inputBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 16,
            color: OTColors.textSecondary(dark),
          ),
          const SizedBox(width: OTSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: OTTypography.caption(color: OTColors.textSecondary(dark)),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: const Text('Muat Ulang'),
            ),
        ],
      ),
    );
  }
}

/// Dialog konfirmasi standar untuk aksi destruktif/permanen (verb + object).
Future<bool> showDestructiveConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final dark = Theme.of(ctx).brightness == Brightness.dark;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: OTButtons.destructive(dark),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result == true;
}

/// Strip spesifikasi edisi kitab horizontal beraturan (gaya Apple Books / Folio)
/// di antara dua garis rambut 1px agar metadata terbaca cepat tanpa kotak bertumpuk.
class EditorialSpecStrip extends StatelessWidget {
  const EditorialSpecStrip({
    super.key,
    required this.items,
  });

  final List<({String label, String value})> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final hairline = OTColors.borderSubtle(dark);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRow = constraints.maxWidth >= 460 || items.length <= 2;

        Widget buildCell(String label, String value) => Padding(
              padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.numeric(
                      OTTypography.cardTitle(color: primary),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xxs),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.caption(color: secondary),
                  ),
                ],
              ),
            );

        if (useRow) {
          return Container(
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: hairline),
              ),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0)
                      VerticalDivider(
                        width: 24,
                        thickness: 1,
                        indent: 12,
                        endIndent: 12,
                        color: hairline,
                      ),
                    Expanded(
                      child: buildCell(items[i].label, items[i].value),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        final pairs = <List<({String label, String value})>>[];
        for (var i = 0; i < items.length; i += 2) {
          pairs.add(items.sublist(
              i, (i + 2) > items.length ? items.length : i + 2));
        }

        return Container(
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: hairline),
            ),
          ),
          child: Column(
            children: [
              for (var r = 0; r < pairs.length; r++) ...[
                if (r > 0) Divider(height: 1, color: hairline),
                Row(
                  children: [
                    for (var c = 0; c < pairs[r].length; c++) ...[
                      if (c > 0) const SizedBox(width: OTSpacing.base),
                      Expanded(
                        child:
                            buildCell(pairs[r][c].label, pairs[r][c].value),
                      ),
                    ],
                    if (pairs[r].length == 1)
                      const Expanded(child: SizedBox.shrink()),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
