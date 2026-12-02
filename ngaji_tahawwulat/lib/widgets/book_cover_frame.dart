import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/maktabah_book.dart';

/// Sampul kitab cetak penuh (*full-bleed*) tanpa bingkai buatan.
/// Menampilkan gambar sampul asli tepi-ke-tepi dengan sudut tajam elegan (`6px`),
/// lipatan punggung kertas tipis realistis, garis tepi 1px halus, dan satu bayangan
/// lembut agar sampul kitab menjadi pusat perhatian visual.
class BookCoverFrame extends StatelessWidget {
  const BookCoverFrame({
    super.key,
    required this.book,
    this.width = 128,
    this.height = 180,
    this.spineColor,
    this.elevated = true,
    this.heroTag,
  });

  final MaktabahBook book;
  final double width;
  final double height;
  final Color? spineColor;
  final bool elevated;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final fallbackBg = spineColor ?? OTColors.spineForBook(book.bookId);

    final isCompact = height < 170;

    Widget fallbackCover() => Container(
          padding: EdgeInsets.all(isCompact ? OTSpacing.sm : OTSpacing.md),
          decoration: BoxDecoration(
            color: fallbackBg,
            borderRadius: OTRadius.xsBorder,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    book.titleAr,
                    textAlign: TextAlign.center,
                    maxLines: isCompact ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: (isCompact
                            ? OTTypography.captionMedium(color: OTColors.onHero)
                            : OTTypography.arabicQuote(color: OTColors.onHero))
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    book.titleId,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.caption(color: OTColors.onHeroMuted),
                  ),
                ],
              ],
            ),
          ),
        );

    final innerArt = book.coverUrl.trim().isEmpty
        ? fallbackCover()
        : Image.network(
            book.coverUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallbackCover(),
          );

    final frame = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: OTRadius.xsBorder,
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: OTColors.shadow.withValues(alpha: 0.14),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: OTRadius.xsBorder,
        child: Stack(
          fit: StackFit.expand,
          children: [
            innerArt,
            // Lipatan punggung kertas halus di tepi kanan (jilid kitab Arab)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 8,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [
                        OTColors.shadow.withValues(alpha: 0.16),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Garis tepi halus 1px agar sampul putih tetap terdefinisi di kertas terang
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: OTRadius.xsBorder,
                    border: Border.all(
                      color: OTColors.shadow.withValues(alpha: 0.10),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (heroTag != null && heroTag!.isNotEmpty) {
      return Hero(tag: heroTag!, child: frame);
    }
    return frame;
  }
}
