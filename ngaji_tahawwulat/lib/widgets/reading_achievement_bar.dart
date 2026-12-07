import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../models/maktabah_book.dart';
import 'bookstore_surfaces.dart';

enum ReadingStatusFilter { all, completed, inProgress, unread }

class ReadingAchievementSummary {
  const ReadingAchievementSummary({
    required this.totalBooks,
    required this.completedIds,
    required this.inProgressIds,
  });

  final int totalBooks;
  final Set<String> completedIds;
  final Set<String> inProgressIds;

  int get completedCount => completedIds.length;
  int get inProgressCount => inProgressIds.length;
  int get unreadCount =>
      (totalBooks - completedCount - inProgressCount).clamp(0, totalBooks);

  double get completionFraction =>
      totalBooks <= 0 ? 0.0 : (completedCount / totalBooks).clamp(0.0, 1.0);

  int get completionPercent => (completionFraction * 100).round();

  static ReadingAchievementSummary compute(
    List<MaktabahBook> books,
    Map<String, BookReadingProgress> progressMap,
  ) {
    final completed = <String>{};
    final inProgress = <String>{};
    for (final book in books) {
      final p = progressMap[book.bookId];
      if (p == null) continue;
      final reachedEnd =
          book.pageCount > 1 && p.pdfPage >= book.pageCount;
      if (p.isCompleted || reachedEnd) {
        completed.add(book.bookId);
      } else if (p.pdfPage > 1 || p.lastScrollRatio > 0.02) {
        inProgress.add(book.bookId);
      }
    }
    return ReadingAchievementSummary(
      totalBooks: books.length,
      completedIds: completed,
      inProgressIds: inProgress,
    );
  }
}

/// Kartu ringkas pencapaian mutalaah bergaya Apple Books:
/// menampilkan persentase khatam, rasio jumlah kitab selesai, serta pill penyaring.
class ReadingAchievementBar extends StatelessWidget {
  const ReadingAchievementBar({
    super.key,
    required this.summary,
    this.selectedFilter = ReadingStatusFilter.all,
    this.onSelectFilter,
    this.onOpenLibrary,
  });

  final ReadingAchievementSummary summary;
  final ReadingStatusFilter selectedFilter;
  final ValueChanged<ReadingStatusFilter>? onSelectFilter;
  final VoidCallback? onOpenLibrary;

  String _milestoneLabel() {
    final pct = summary.completionPercent;
    if (summary.completedCount == 0 && summary.inProgressCount == 0) {
      return Loc.pick(
        'Mulai mutalaah kitab pertama Anda',
        'Start reading your first volume',
        'ابدأ مطالعة كتابك الأول',
      );
    }
    if (pct >= 100) {
      return Loc.pick(
        'Khatam Seluruh Khazanah',
        'Complete Collection Finished',
        'أتممت مكتبة فقه التحوّلات بالكامل',
      );
    }
    if (pct >= 50) {
      return Loc.pick(
        'Separuh Perjalanan Ilmiah Terlampaui',
        'Over Halfway Through the Library',
        'تجاوزت نصف مسيرة المطالعة',
      );
    }
    return Loc.pick(
      'Istiqamah Menambah Khataman',
      'Building Reading Consistency',
      'استمر في إتمام كتبك المقررة',
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final completedLabel = Loc.isArabic
        ? '${toArabicIndicDigits(summary.completedCount)} / ${toArabicIndicDigits(summary.totalBooks)} كتاب مكتمل'
        : Loc.pick(
            '${summary.completedCount} / ${summary.totalBooks} Kitab Selesai',
            '${summary.completedCount} / ${summary.totalBooks} Books Finished',
            '${toArabicIndicDigits(summary.completedCount)} / ${toArabicIndicDigits(summary.totalBooks)} كتاب مكتمل',
          );
    final pctLabel = Loc.isArabic
        ? '${toArabicIndicDigits(summary.completionPercent)}٪'
        : '${summary.completionPercent}%';

    return QuietSurfaceCard(
      padding: const EdgeInsets.all(OTSpacing.base),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.workspace_premium_outlined,
                size: 18,
                color: primary,
              ),
              const SizedBox(width: OTSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Loc.pick(
                        'Pencapaian Mutalaah',
                        'Reading Goals & Completion',
                        'إنجاز المطالعة',
                      ),
                      style: OTTypography.sectionHeading(color: primary),
                    ),
                    const SizedBox(height: OTSpacing.xxs),
                    Text(
                      _milestoneLabel(),
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.md,
                  vertical: OTSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: OTColors.surfaceSubtle(dark),
                  borderRadius: OTRadius.pillBorder,
                  border: Border.all(color: OTColors.borderStrong(dark)),
                ),
                child: Text(
                  '$completedLabel · $pctLabel',
                  style: OTTypography.numeric(
                    OTTypography.captionMedium(color: primary),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.md),
          ClipRRect(
            borderRadius: OTRadius.pillBorder,
            child: LinearProgressIndicator(
              value: summary.completionFraction,
              minHeight: 6,
              backgroundColor: OTColors.borderSubtle(dark),
              color: OTColors.accent(dark),
            ),
          ),
          const SizedBox(height: OTSpacing.md),
          Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusChip(
                label: Loc.isArabic
                    ? 'الكل (${toArabicIndicDigits(summary.totalBooks)})'
                    : Loc.pick(
                        'Semua (${summary.totalBooks})',
                        'All (${summary.totalBooks})',
                        'الكل (${toArabicIndicDigits(summary.totalBooks)})',
                      ),
                selected: selectedFilter == ReadingStatusFilter.all &&
                    onSelectFilter != null,
                dark: dark,
                onTap: onSelectFilter != null
                    ? () => onSelectFilter!(ReadingStatusFilter.all)
                    : onOpenLibrary,
              ),
              _StatusChip(
                label: Loc.isArabic
                    ? 'مكتمل (${toArabicIndicDigits(summary.completedCount)})'
                    : Loc.pick(
                        'Selesai (${summary.completedCount})',
                        'Finished (${summary.completedCount})',
                        'مكتمل (${toArabicIndicDigits(summary.completedCount)})',
                      ),
                selected: selectedFilter == ReadingStatusFilter.completed &&
                    onSelectFilter != null,
                dark: dark,
                onTap: onSelectFilter != null
                    ? () => onSelectFilter!(ReadingStatusFilter.completed)
                    : onOpenLibrary,
              ),
              _StatusChip(
                label: Loc.isArabic
                    ? 'قيد القراءة (${toArabicIndicDigits(summary.inProgressCount)})'
                    : Loc.pick(
                        'Dibaca (${summary.inProgressCount})',
                        'Reading (${summary.inProgressCount})',
                        'قيد القراءة (${toArabicIndicDigits(summary.inProgressCount)})',
                      ),
                selected: selectedFilter == ReadingStatusFilter.inProgress &&
                    onSelectFilter != null,
                dark: dark,
                onTap: onSelectFilter != null
                    ? () => onSelectFilter!(ReadingStatusFilter.inProgress)
                    : onOpenLibrary,
              ),
              _StatusChip(
                label: Loc.isArabic
                    ? 'لم يُقرأ (${toArabicIndicDigits(summary.unreadCount)})'
                    : Loc.pick(
                        'Belum Dibaca (${summary.unreadCount})',
                        'Unread (${summary.unreadCount})',
                        'لم يُقرأ (${toArabicIndicDigits(summary.unreadCount)})',
                      ),
                selected: selectedFilter == ReadingStatusFilter.unread &&
                    onSelectFilter != null,
                dark: dark,
                onTap: onSelectFilter != null
                    ? () => onSelectFilter!(ReadingStatusFilter.unread)
                    : onOpenLibrary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.selected,
    required this.dark,
    this.onTap,
  });

  final String label;
  final bool selected;
  final bool dark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? OTColors.accent(dark)
        : OTColors.surfaceSubtle(dark);
    final fg = selected
        ? OTColors.onAccent(dark)
        : OTColors.textSecondary(dark);
    return Material(
      color: bg,
      borderRadius: OTRadius.pillBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: OTRadius.pillBorder,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OTSpacing.md,
            vertical: OTSpacing.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: OTRadius.pillBorder,
            border: Border.all(
              color: selected
                  ? OTColors.accent(dark)
                  : OTColors.borderSubtle(dark),
            ),
          ),
          child: Text(
            label,
            style: OTTypography.numeric(
              OTTypography.captionMedium(color: fg),
            ),
          ),
        ),
      ),
    );
  }
}
