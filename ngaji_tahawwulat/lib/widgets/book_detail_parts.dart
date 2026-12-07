import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';

/// Satu angka utama kitab (jumlah halaman, bab/pelajaran, atau catatan kaki) ala OpenTurath AI.
class BookStat {
  const BookStat(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;
}

/// Baris metrik sejajar untuk kartu informasi kitab.
class BookStatStrip extends StatelessWidget {
  const BookStatStrip({super.key, required this.items});

  final List<BookStat> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);

    return Padding(
      padding: const EdgeInsets.only(top: OTSpacing.md),
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 460 && items.length > 2;
          if (narrow) {
            return Wrap(
              spacing: OTSpacing.sm,
              runSpacing: OTSpacing.sm,
              children: [
                for (final item in items)
                  SizedBox(
                    width: (box.maxWidth - OTSpacing.sm) / 2,
                    child: _StatTile(item: item, dark: dark, ink: ink, muted: muted),
                  ),
              ],
            );
          }
          return Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(width: OTSpacing.md),
                Expanded(
                  child: _StatTile(
                    item: items[i],
                    dark: dark,
                    ink: ink,
                    muted: muted,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.item,
    required this.dark,
    required this.ink,
    required this.muted,
  });

  final BookStat item;
  final bool dark;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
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
          Icon(item.icon, size: OTSpacing.lg, color: muted),
          const SizedBox(height: OTSpacing.sm),
          Text(
            item.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OTTypography.numeric(
              OTTypography.sectionTitle(color: ink),
            ),
          ),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OTTypography.caption(color: muted),
          ),
        ],
      ),
    );
  }
}

/// Satu baris pasangan label dan nilai pada kartu fakta kitab.
class BookFact {
  const BookFact(this.icon, this.label, this.value, {this.isArabic = false});

  final IconData icon;
  final String label;
  final String value;
  final bool isArabic;
}

/// Kartu berstruktur berisi baris ikon, label, dan nilai dipisahkan garis tipis
/// (mengikuti tata letak Kartu Kitab OpenTurath AI).
class BookFactsCard extends StatelessWidget {
  const BookFactsCard({super.key, required this.title, required this.rows});

  final String title;
  final List<BookFact> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);

    return Container(
      margin: const EdgeInsets.only(top: OTSpacing.md),
      padding: const EdgeInsets.fromLTRB(
        OTSpacing.base,
        OTSpacing.md,
        OTSpacing.base,
        OTSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: OTTypography.cardTitle(color: muted),
          ),
          const SizedBox(height: OTSpacing.xs),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: OTColors.borderSubtle(dark)),
            _FactRow(rows[i], ink, muted),
          ],
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow(this.fact, this.ink, this.muted);

  final BookFact fact;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(fact.icon, size: OTSpacing.base, color: muted),
        const SizedBox(width: OTSpacing.sm),
        Flexible(
          child: Text(
            fact.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OTTypography.body(color: muted),
          ),
        ),
      ],
    );

    final valText = fact.value.trim();
    final isRtlText = fact.isArabic || Loc.isArabic;
    final valueWidget = Directionality(
      textDirection: isRtlText ? TextDirection.rtl : TextDirection.ltr,
      child: Text(
        valText,
        textAlign: TextAlign.start,
        style: fact.isArabic
            ? OTTypography.arabicReading(color: ink)
            : OTTypography.body(color: ink),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                label,
                const SizedBox(height: OTSpacing.xs),
                valueWidget,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 152, child: label),
              const SizedBox(width: OTSpacing.lg),
              Expanded(child: valueWidget),
            ],
          );
        },
      ),
    );
  }
}
