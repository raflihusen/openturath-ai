import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../models/maktabah_book.dart';
import 'book_cover_thumb.dart';
import 'ot_motion_widgets.dart';

/// Kartu kitab editorial monokrom yang digunakan di Beranda dan Katalog Kitab.
class BookEditorialCard extends StatelessWidget {
  const BookEditorialCard({
    super.key,
    required this.book,
    required this.onTap,
    this.isOwned = false,
    this.isOfflineReady = false,
    this.showSeriesLabel = false,
  });

  final MaktabahBook book;
  final VoidCallback onTap;
  final bool isOwned;
  final bool isOfflineReady;
  final bool showSeriesLabel;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final badgeText = isOfflineReady
        ? 'Offline Siap'
        : isOwned
            ? 'Milik Anda'
            : (book.isFree
                ? 'Gratis'
                : ProductPricing.formatLocalPrice(book.priceIdr));

    final author = book.authorId.isNotEmpty ? book.authorId : book.authorAr;

    return OTBentoTile(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCoverThumb(book: book, width: 84, height: 118),
            const SizedBox(width: OTSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.sm,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: OTColors.surfaceSubtle(dark),
                          borderRadius: BorderRadius.circular(OTRadius.xs),
                          border: Border.all(color: OTColors.border(dark)),
                        ),
                        child: Text(
                          badgeText,
                          style: OTTypography.captionMedium(color: primary),
                        ),
                      ),
                      if (showSeriesLabel && book.seriesTitleId.isNotEmpty) ...[
                        const SizedBox(width: OTSpacing.sm),
                        Flexible(
                          child: Text(
                            book.seriesTitleId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.metadataTag(color: secondary),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        '${book.pageCount} hal · ${book.dimensionsCm}',
                        style: OTTypography.caption(color: secondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.sm),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      book.titleAr,
                      textAlign:
                          Loc.isArabic ? TextAlign.right : TextAlign.left,
                      style: OTTypography.arabicDisplay(color: primary),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    book.titleId,
                    style: OTTypography.cardTitle(color: primary),
                  ),
                  if (author.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.xxs),
                    Text(
                      author,
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                  if (book.synopsisId.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.sm),
                    Text(
                      book.synopsisId,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.body(color: secondary),
                    ),
                  ],
                  const SizedBox(height: OTSpacing.md),
                  Row(
                    children: [
                      Text(
                        '${book.lessonsCount} pelajaran · ${book.footnotesCount} catatan kaki',
                        style: OTTypography.caption(color: secondary),
                      ),
                      const Spacer(),
                      Text(
                        isOfflineReady || isOwned
                            ? 'Buka Kitab'
                            : 'Lihat Detail',
                        style: OTTypography.captionMedium(color: primary),
                      ),
                      const SizedBox(width: OTSpacing.xs),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: primary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
