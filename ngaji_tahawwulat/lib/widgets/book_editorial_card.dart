import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../models/maktabah_book.dart';
import 'book_cover_frame.dart';

/// Kartu kitab editorial minimalis: sampul penuh dominan + maksimal 3 baris teks.
/// Bebas lencana promo berisik, bebas panah dekoratif, dan mendukung fokus keyboard.
class BookEditorialCard extends StatefulWidget {
  const BookEditorialCard({
    super.key,
    required this.book,
    required this.isOwned,
    required this.isOfflineReady,
    required this.onTap,
    this.lastReadPage,
    this.isCompleted = false,
    this.showSeriesLabel = false,
  });

  final MaktabahBook book;
  final bool isOwned;
  final bool isOfflineReady;
  final VoidCallback onTap;
  final int? lastReadPage;
  final bool isCompleted;
  final bool showSeriesLabel;

  @override
  State<BookEditorialCard> createState() => _BookEditorialCardState();
}

class _BookEditorialCardState extends State<BookEditorialCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final book = widget.book;
    final author = Loc.isArabic ? book.authorAr : book.authorId;
    final progressPct = widget.isCompleted
        ? 1.0
        : (widget.lastReadPage != null && book.pageCount > 0
            ? (widget.lastReadPage! / book.pageCount).clamp(0.0, 1.0)
            : null);

    String statusLabel() {
      if (widget.isCompleted) {
        return Loc.pick('Selesai · 100%', 'Finished · 100%', 'مكتمل · ١٠٠٪');
      }
      if (widget.isOfflineReady && widget.lastReadPage != null) {
        return Loc.isArabic
            ? 'ص ${toArabicIndicDigits(widget.lastReadPage!)} / ${toArabicIndicDigits(book.pageCount)}'
            : '${Loc.pick('Hal.', 'P.', 'ص')} ${widget.lastReadPage} / ${book.pageCount}';
      }
      if (widget.isOfflineReady) {
        return Loc.pick('Tersedia Offline', 'Available Offline', 'متاح أوفلاين');
      }
      if (widget.isOwned) {
        return Loc.pick('Milik Anda', 'Owned', 'مملوك');
      }
      if (book.isFree) {
        return Loc.isArabic
            ? '${toArabicIndicDigits(book.pageCount)} ص'
            : '${book.pageCount} ${Loc.pick('hal', 'pp', 'ص')}';
      }
      return ProductPricing.formatLocalPrice(book.priceIdr);
    }

    return Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      child: Material(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: OTRadius.cardBorder,
          child: Container(
            padding: const EdgeInsets.all(OTSpacing.base),
            decoration: BoxDecoration(
              borderRadius: OTRadius.cardBorder,
              border: Border.all(
                color: _focused
                    ? OTColors.accent(dark)
                    : OTColors.borderSubtle(dark),
                width: _focused ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                BookCoverFrame(
                  book: book,
                  width: 84,
                  height: 118,
                  elevated: false,
                  heroTag: 'cover_${book.bookId}',
                ),
                const SizedBox(width: OTSpacing.base),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Text(
                          book.titleAr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              Loc.isArabic ? TextAlign.right : TextAlign.left,
                          style: OTTypography.arabicQuote(color: primary)
                              .copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (!Loc.isArabic && book.titleId.trim().isNotEmpty) ...[
                        const SizedBox(height: OTSpacing.xs),
                        Text(
                          book.titleId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OTTypography.cardTitle(color: primary),
                        ),
                      ],
                      if (author.isNotEmpty) ...[
                        const SizedBox(height: OTSpacing.xs),
                        Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OTTypography.caption(color: secondary),
                        ),
                      ],
                      const SizedBox(height: OTSpacing.md),
                      if (progressPct != null) ...[
                        ClipRRect(
                          borderRadius: OTRadius.xsBorder,
                          child: LinearProgressIndicator(
                            value: progressPct,
                            minHeight: 4,
                            backgroundColor: OTColors.surfaceSubtle(dark),
                            color: OTColors.accent(dark),
                          ),
                        ),
                        const SizedBox(height: OTSpacing.xs),
                      ],
                      Row(
                        children: [
                          Text(
                            statusLabel(),
                            style: OTTypography.captionMedium(
                              color: widget.isOwned || book.isFree
                                  ? OTColors.accent(dark)
                                  : primary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            Loc.isArabic
                                ? '${toArabicIndicDigits(book.pageCount)} ص'
                                : '${book.pageCount} ${Loc.pick('hal', 'pp', 'ص')}',
                            style: OTTypography.caption(color: secondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu kisi sampul penuh (*Cover-First Grid Tile*) untuk pustaka >= 3 kitab.
class BookCoverGridTile extends StatefulWidget {
  const BookCoverGridTile({
    super.key,
    required this.book,
    required this.isOwned,
    required this.isOfflineReady,
    required this.onTap,
    this.lastReadPage,
  });

  final MaktabahBook book;
  final bool isOwned;
  final bool isOfflineReady;
  final VoidCallback onTap;
  final int? lastReadPage;

  @override
  State<BookCoverGridTile> createState() => _BookCoverGridTileState();
}

class _BookCoverGridTileState extends State<BookCoverGridTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final book = widget.book;
    final progressPct = widget.lastReadPage != null && book.pageCount > 0
        ? (widget.lastReadPage! / book.pageCount).clamp(0.0, 1.0)
        : null;

    return Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: OTRadius.cardBorder,
        child: Container(
          padding: const EdgeInsets.all(OTSpacing.md),
          decoration: BoxDecoration(
            color: OTColors.surface(dark),
            borderRadius: OTRadius.cardBorder,
            border: Border.all(
              color: _focused
                  ? OTColors.accent(dark)
                  : OTColors.borderSubtle(dark),
              width: _focused ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: BookCoverFrame(
                  book: book,
                  width: 140,
                  height: 198,
                  heroTag: 'grid_cover_${book.bookId}',
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              Directionality(
                textDirection: TextDirection.rtl,
                child: Text(
                  book.titleAr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.arabicQuote(color: primary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (!Loc.isArabic && book.titleId.trim().isNotEmpty) ...[
                const SizedBox(height: OTSpacing.xs),
                Text(
                  book.titleId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.captionMedium(color: primary),
                ),
              ],
              const SizedBox(height: OTSpacing.xs),
              if (progressPct != null)
                ClipRRect(
                  borderRadius: OTRadius.xsBorder,
                  child: LinearProgressIndicator(
                    value: progressPct,
                    minHeight: 4,
                    backgroundColor: OTColors.surfaceSubtle(dark),
                    color: OTColors.accent(dark),
                  ),
                )
              else
                Text(
                  widget.isOfflineReady
                      ? Loc.pick('Offline', 'Offline', 'أوفلاين')
                      : widget.isOwned
                          ? Loc.pick('Milik Anda', 'Owned', 'مملوك')
                          : book.isFree
                              ? (Loc.isArabic
                                  ? '${book.pageCount} ص'
                                  : '${book.pageCount} ${Loc.pick('hal', 'pp', 'ص')}')
                              : ProductPricing.formatLocalPrice(book.priceIdr),
                  style: OTTypography.caption(color: secondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
