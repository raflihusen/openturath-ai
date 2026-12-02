import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../models/maktabah_book.dart';
import 'book_cover_frame.dart';
import 'ot_motion_widgets.dart';

/// Baris/kartu kitab bergaya *Book Store* dengan bingkai hardcover 3D (`BookCoverFrame`),
/// harga diskon mencolok (harga aktif + coret harga reguler), serta badge status.
class BookEditorialCard extends StatelessWidget {
  const BookEditorialCard({
    super.key,
    required this.book,
    required this.onTap,
    this.isOwned = false,
    this.isOfflineReady = false,
    this.showSeriesLabel = false,
    this.heroTagPrefix = 'catalog',
  });

  final MaktabahBook book;
  final VoidCallback onTap;
  final bool isOwned;
  final bool isOfflineReady;
  final bool showSeriesLabel;
  final String heroTagPrefix;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final hasDiscount =
        !isOwned && !book.isFree && book.regularPriceIdr > book.priceIdr;
    final discountPct = hasDiscount
        ? (((book.regularPriceIdr - book.priceIdr) / book.regularPriceIdr) *
                100)
            .round()
        : 0;
    final author = book.authorId.isNotEmpty ? book.authorId : book.authorAr;

    return OTBentoTile(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCoverFrame(
              book: book,
              width: 92,
              height: 130,
              heroTag: '${heroTagPrefix}_${book.bookId}',
            ),
            const SizedBox(width: OTSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (isOfflineReady || isOwned || book.isFree)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OTSpacing.sm,
                            vertical: OTSpacing.xxs,
                          ),
                          decoration: BoxDecoration(
                            color: OTColors.primaryContainer(dark),
                            borderRadius: OTRadius.chipBorder,
                          ),
                          child: Text(
                            isOfflineReady
                                ? 'Offline Siap'
                                : isOwned
                                    ? 'Milik Anda'
                                    : 'Gratis',
                            style: OTTypography.captionMedium(
                              color: OTColors.onPrimaryContainer(dark),
                            ),
                          ),
                        )
                      else if (discountPct > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OTSpacing.sm,
                            vertical: OTSpacing.xxs,
                          ),
                          decoration: BoxDecoration(
                            color: OTColors.promoBadgeBg(dark),
                            borderRadius: OTRadius.chipBorder,
                          ),
                          child: Text(
                            'HEMAT $discountPct%',
                            style: OTTypography.metadataTag(
                              color: OTColors.promoBadgeFg(dark),
                            ),
                          ),
                        ),
                      if (showSeriesLabel && book.seriesTitleId.isNotEmpty) ...[
                        const SizedBox(width: OTSpacing.sm),
                        Flexible(
                          child: Text(
                            book.seriesTitleId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.metadataTag(
                              color: OTColors.goldText(dark),
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        '${book.pageCount} hal',
                        style: OTTypography.caption(color: secondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      book.titleAr,
                      textAlign:
                          Loc.isArabic ? TextAlign.right : TextAlign.left,
                      style: OTTypography.arabicDisplay(color: primary),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xxs),
                  Text(
                    book.titleId,
                    style: OTTypography.cardTitle(color: primary),
                  ),
                  if (author.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.xxs),
                    Text(
                      author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                  const SizedBox(height: OTSpacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (!isOwned && !book.isFree) ...[
                        Text(
                          ProductPricing.formatLocalPrice(book.priceIdr),
                          style: OTTypography.sectionTitle(
                            color: OTColors.accent(dark),
                          ),
                        ),
                        if (hasDiscount) ...[
                          const SizedBox(width: OTSpacing.sm),
                          Text(
                            ProductPricing.formatLocalPrice(
                                book.regularPriceIdr),
                            style: OTTypography.caption(color: secondary)
                                .copyWith(
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                      ] else
                        Text(
                          '${book.lessonsCount} pelajaran · ${book.footnotesCount} catatan kaki',
                          style: OTTypography.caption(color: secondary),
                        ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.md,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: OTColors.goldSurface(dark),
                          borderRadius: OTRadius.chipBorder,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isOfflineReady || isOwned
                                  ? 'Buka'
                                  : 'Detail',
                              style: OTTypography.captionMedium(
                                color: OTColors.goldText(dark),
                              ),
                            ),
                            const SizedBox(width: OTSpacing.xs),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 14,
                              color: OTColors.goldText(dark),
                            ),
                          ],
                        ),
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
