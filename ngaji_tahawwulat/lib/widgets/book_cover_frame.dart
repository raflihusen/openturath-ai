import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/maktabah_book.dart';

/// Bingkai jilid *hardcover* khas toko kitab (terinspirasi Lifemasto Book Store):
/// sampul kitab dibingkai punggung berwarna aksen di tepi kiri + bingkai jilid
/// zamrud-obsidian + bayangan fisik lembut.
class BookCoverFrame extends StatelessWidget {
  const BookCoverFrame({
    super.key,
    required this.book,
    this.width = 96,
    this.height = 136,
    this.spineColor,
    this.heroTag,
    this.elevated = true,
  });

  final MaktabahBook book;
  final double width;
  final double height;
  final Color? spineColor;
  final String? heroTag;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final accentSpine = spineColor ?? OTColors.spineForBook(book.bookId);

    Widget fallbackCover() => Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                OTColors.brandHeroElevated,
                OTColors.brandHero,
              ],
            ),
            borderRadius: OTRadius.xsBorder,
            border: Border.all(
              color: OTColors.brandGold.withValues(alpha: 0.45),
            ),
          ),
          padding: const EdgeInsets.all(OTSpacing.sm),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 24,
                height: 2,
                color: OTColors.brandGold.withValues(alpha: 0.8),
              ),
              const SizedBox(height: OTSpacing.sm),
              Directionality(
                textDirection: TextDirection.rtl,
                child: Text(
                  book.titleAr,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: OTTypography.captionMedium(color: OTColors.onHero),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
              Container(
                width: 16,
                height: 2,
                color: OTColors.brandGold.withValues(alpha: 0.55),
              ),
            ],
          ),
        );

    final innerArt = book.coverUrl.trim().isEmpty
        ? fallbackCover()
        : ClipRRect(
            borderRadius: OTRadius.xsBorder,
            child: Image.network(
              book.coverUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallbackCover(),
            ),
          );

    final frame = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(OTRadius.xs + 4),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          stops: const [0.0, 0.30, 0.30, 1.0],
          colors: [
            accentSpine,
            accentSpine,
            OTColors.brandHero,
            OTColors.brandHero,
          ],
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: OTColors.shadow.withValues(alpha: 0.22),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: OTColors.shadow.withValues(alpha: 0.08),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.all(OTSpacing.xs),
      child: Stack(
        fit: StackFit.expand,
        children: [
          innerArt,
          // Sorotan lekukan jilid kiri halus agar terasa seperti buku cetak
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 6,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      OTColors.shadow.withValues(alpha: 0.26),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (heroTag == null || heroTag!.isEmpty) return frame;
    return Hero(tag: heroTag!, child: Material(color: Colors.transparent, child: frame));
  }
}

/// Bingkai jilid *teaser* untuk edisi kitab Fikih Tahawwulat yang segera hadir.
class UpcomingBookCoverTile extends StatelessWidget {
  const UpcomingBookCoverTile({
    super.key,
    required this.titleAr,
    required this.titleId,
    required this.spineColor,
    required this.tag,
    this.onTap,
  });

  final String titleAr;
  final String titleId;
  final Color spineColor;
  final String tag;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.cardBorder,
      child: SizedBox(
        width: 148,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 148,
              height: 196,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(OTRadius.xs + 6),
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0.0, 0.28, 0.28, 1.0],
                  colors: [
                    spineColor,
                    spineColor,
                    OTColors.brandHero,
                    OTColors.brandHero,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: OTColors.shadow.withValues(alpha: 0.16),
                    blurRadius: 14,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(OTSpacing.xs),
              child: Container(
                padding: const EdgeInsets.all(OTSpacing.md),
                decoration: BoxDecoration(
                  borderRadius: OTRadius.xsBorder,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      OTColors.brandHeroElevated,
                      OTColors.brandHero,
                    ],
                  ),
                  border: Border.all(
                    color: OTColors.brandGold.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: OTColors.brandGold.withValues(alpha: 0.2),
                        borderRadius: OTRadius.chipBorder,
                      ),
                      child: Text(
                        tag,
                        style: OTTypography.metadataTag(
                            color: OTColors.brandGoldBright),
                      ),
                    ),
                    const Spacer(),
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(
                        titleAr,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: OTTypography.arabicQuote(color: OTColors.onHero),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 28,
                      height: 2,
                      color: OTColors.brandGold.withValues(alpha: 0.7),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: OTSpacing.sm),
            Text(
              titleId,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: OTTypography.captionMedium(color: primary),
            ),
            const SizedBox(height: OTSpacing.xxs),
            Text(
              'Segera Hadir',
              style: OTTypography.caption(color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}
