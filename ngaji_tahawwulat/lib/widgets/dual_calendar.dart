import 'dart:async';
import 'package:flutter/material.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/hijri_date_utils.dart';
import '../core/localization.dart';

String reviewCopy(String id, String ar, String en) => switch (Loc.language) {
      'ar' => ar,
      'en' => en,
      _ => id,
    };

/// Both dates always use one clock snapshot; refresh at midnight and resume.
class DualCalendar extends StatefulWidget {
  const DualCalendar({super.key, this.date});
  final DateTime? date;
  @override
  State<DualCalendar> createState() => _DualCalendarState();
}

class _DualCalendarState extends State<DualCalendar>
    with WidgetsBindingObserver {
  Timer? timer;
  late DateTime now;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  void refresh() {
    now = widget.date ?? DateTime.now();
    timer?.cancel();
    if (widget.date == null) {
      final next = DateTime(now.year, now.month, now.day + 1);
      timer = Timer(next.difference(now), () {
        if (mounted) setState(refresh);
      });
    }
  }

  @override
  void didUpdateWidget(DualCalendar old) {
    super.didUpdateWidget(old);
    if (old.date != widget.date) refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(refresh);
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    Widget part(
        String label, ({int day, String month, int year, String era}) date) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OTTypography.captionMedium(color: secondary),
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            '${date.day}',
            style: OTTypography.numeric(
              OTTypography.pageTitle(color: primary),
            ).copyWith(
              fontSize: OTFontSize.calendarDay,
              fontWeight: FontWeight.w700,
              height: 1.05,
            ),
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            date.month,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OTTypography.bodyMedium(color: primary),
          ),
          Text(
            '${date.year} ${date.era}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OTTypography.numeric(
              OTTypography.caption(color: secondary),
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.border(dark)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_month_outlined,
                size: 18,
                color: secondary,
              ),
              const SizedBox(width: OTSpacing.sm),
              Expanded(
                child: Text(
                  reviewCopy('Kalender', 'التقويم', 'Calendar'),
                  style: OTTypography.captionMedium(color: secondary),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: reviewCopy(
                    'Metode kalender', 'طريقة التقويم', 'Calendar method'),
                icon: Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: secondary,
                  semanticLabel: reviewCopy(
                      'Metode kalender', 'طريقة التقويم', 'Calendar method'),
                ),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text(reviewCopy(
                        'Metode kalender', 'طريقة التقويم', 'Calendar method')),
                    content: Text(reviewCopy(
                        'Tanggal Hijriah menggunakan perhitungan tabular, bukan penetapan rukyat. Tanggal mengikuti waktu lokal perangkat.',
                        'يُحسب التاريخ الهجري حسابياً ولا يمثل إثبات الرؤية. يتبع التقويم الوقت المحلي للجهاز.',
                        'Hijri dates use tabular calculation, not a moon-sighting determination. Dates follow local device time.')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                            MaterialLocalizations.of(context).closeButtonLabel),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.xs),
          LayoutBuilder(
            builder: (context, box) {
              final h = part(reviewCopy('Hijriah', 'هجري', 'Hijri'),
                  HijriDateUtils.hijriParts(now));
              final g = part(reviewCopy('Masehi', 'ميلادي', 'Gregorian'),
                  HijriDateUtils.gregorianParts(now));
              if (MediaQuery.textScalerOf(context).scale(16) >= 24) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [h, const Divider(height: 24), g],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: h),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.md),
                      child: VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: OTColors.borderSubtle(dark),
                      ),
                    ),
                    Expanded(child: g),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
