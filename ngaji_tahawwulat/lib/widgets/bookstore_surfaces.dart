import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';

/// Segmented pill tab bar khas toko kitab (terinspirasi Lifemasto: New Books / Popular Books).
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
        borderRadius: OTRadius.chipBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(right: OTSpacing.xs),
                child: _SegmentItem(
                  label: item.label,
                  active: item.value == selected,
                  dark: dark,
                  onTap: () => onSelected(item.value),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.chipBorder,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.base,
          vertical: OTSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: active ? OTColors.accent(dark) : Colors.transparent,
          borderRadius: OTRadius.chipBorder,
        ),
        child: Text(
          label,
          style: OTTypography.captionMedium(
            color: active
                ? OTColors.onAccent(dark)
                : OTColors.textSecondary(dark),
          ),
        ),
      ),
    );
  }
}

/// Bilah navigasi bawah melengkung khas Lifemasto untuk layar ponsel (< 600px).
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
    return Container(
      decoration: const BoxDecoration(
        color: OTColors.brandHero,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(OTRadius.hero),
          topRight: Radius.circular(OTRadius.card),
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
                _BottomDockButton(
                  icon: i == currentIndex ? items[i].active : items[i].icon,
                  label: items[i].label,
                  active: i == currentIndex,
                  onTap: () => onTap(i),
                ),
            ],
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
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.chipBorder,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.md,
          vertical: OTSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: active
              ? OTColors.brandGold.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: OTRadius.chipBorder,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: active ? OTColors.brandGoldBright : OTColors.onHeroMuted,
            ),
            if (active) ...[
              const SizedBox(width: OTSpacing.xs),
              Text(
                label,
                style: OTTypography.captionMedium(color: OTColors.onHero),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Latar kurva melengkung zamrud di atas kertas hangat untuk Beranda & Detail Kitab.
class CurvedEmeraldBackdrop extends StatelessWidget {
  const CurvedEmeraldBackdrop({
    super.key,
    required this.height,
    this.child,
  });

  final double height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _EmeraldWaveClipper(),
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: height),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              OTColors.brandHero,
              OTColors.brandHeroElevated,
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}

class _EmeraldWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..lineTo(0, size.height - 36)
      ..quadraticBezierTo(
        size.width * 0.12,
        size.height,
        size.width * 0.45,
        size.height - 14,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height - 28,
        size.width,
        size.height - 4,
      )
      ..lineTo(size.width, 0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
