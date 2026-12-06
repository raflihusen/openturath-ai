import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../models/maktabah_book.dart';
import 'book_cover_thumb.dart';

enum TahawwulatCatalogFilter { all, offline, exclusive, translation }

/// Grid katalog kitab Fikih Tahawwulat terpusat (minimalis monokrom, judul singkat 1-3 kata,
/// serta bingkai kolektor khusus untuk kitab edisi eksklusif berbayar).
class CenteredCatalogGrid extends StatelessWidget {
  const CenteredCatalogGrid({
    super.key,
    required this.books,
    required this.downloadedIds,
    required this.lastReadPages,
    required this.isVip,
    required this.onTapBook,
    this.padding = EdgeInsets.zero,
  });

  final List<MaktabahBook> books;
  final Set<String> downloadedIds;
  final Map<String, int> lastReadPages;
  final bool isVip;
  final ValueChanged<MaktabahBook> onTapBook;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final useWrap = books.length <= 3;

    if (useWrap) {
      return Padding(
        padding: padding,
        child: Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: OTSpacing.base,
            runSpacing: OTSpacing.base,
            children: [
              for (final book in books)
                SizedBox(
                  width: 216,
                  height: 336,
                  child: _CenteredBookGridCard(
                    book: book,
                    isDownloaded: downloadedIds.contains(book.bookId),
                    lastReadPage: lastReadPages[book.bookId],
                    isOwned: book.isOwned || book.isFree || isVip,
                    onTap: () => onTapBook(book),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: padding,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 232,
          mainAxisExtent: 336,
          mainAxisSpacing: OTSpacing.base,
          crossAxisSpacing: OTSpacing.base,
        ),
        itemCount: books.length,
        itemBuilder: (context, index) {
          final book = books[index];
          return _CenteredBookGridCard(
            book: book,
            isDownloaded: downloadedIds.contains(book.bookId),
            lastReadPage: lastReadPages[book.bookId],
            isOwned: book.isOwned || book.isFree || isVip,
            onTap: () => onTapBook(book),
          );
        },
      ),
    );
  }
}

class _CenteredBookGridCard extends StatefulWidget {
  const _CenteredBookGridCard({
    required this.book,
    required this.isDownloaded,
    required this.lastReadPage,
    required this.isOwned,
    required this.onTap,
  });

  final MaktabahBook book;
  final bool isDownloaded;
  final int? lastReadPage;
  final bool isOwned;
  final VoidCallback onTap;

  @override
  State<_CenteredBookGridCard> createState() => _CenteredBookGridCardState();
}

class _CenteredBookGridCardState extends State<_CenteredBookGridCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final book = widget.book;
    final isExclusive = book.isExclusiveEdition;
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);

    final bgColor = isExclusive
        ? OTColors.primaryContainer(dark)
        : (_hovered ? OTColors.surfaceSubtle(dark) : OTColors.surface(dark));

    final outerBorderColor = isExclusive
        ? OTColors.accent(dark)
        : (_hovered ? OTColors.borderStrong(dark) : OTColors.border(dark));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(OTSpacing.md),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: OTRadius.cardBorder,
            border: Border.all(
              color: outerBorderColor,
              width: isExclusive ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Lencana Eksklusif monokrom di bagian atas untuk edisi berbayar
              if (isExclusive) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.sm,
                    vertical: OTSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: OTColors.accent(dark),
                    borderRadius: OTRadius.chipBorder,
                  ),
                  child: Text(
                    Loc.pick(
                      'EKSKLUSIF · ٣٩ درسًا',
                      'EXCLUSIVE · 39 LESSONS',
                      'إصدار خاص · ٣٩ درسًا',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.metadataTag(
                      color: OTColors.onAccent(dark),
                    ),
                  ),
                ),
                const SizedBox(height: OTSpacing.sm),
              ] else
                const SizedBox(height: OTSpacing.xs),

              // Sampul terpusat rapi dengan sudut membulat lembut
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: Container(
                      padding: isExclusive
                          ? const EdgeInsets.all(OTSpacing.xs)
                          : EdgeInsets.zero,
                      decoration: isExclusive
                          ? BoxDecoration(
                              borderRadius: OTRadius.cardBorder,
                              border: Border.all(
                                color: OTColors.borderStrong(dark),
                              ),
                            )
                          : null,
                      child: BookCoverThumb(
                        book: book,
                        width: 112,
                        height: 158,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),

              // Judul singkat Arab (LotusHusenApp, rata tengah, 1-3 kata bersih)
              Directionality(
                textDirection: TextDirection.rtl,
                child: Text(
                  book.displayShortTitleAr,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: OTTypography.arabicCardTitle(color: ink),
                ),
              ),
              const SizedBox(height: OTSpacing.xs),

              // Judul singkat Indonesia/Latin (GoogleSans, rata tengah)
              Text(
                book.displayShortTitleId,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: OTTypography.cardTitle(color: ink),
              ),
              const SizedBox(height: OTSpacing.sm),

              // Baris status terbawah terpusat: harga eksklusif atau halaman / terakhir dibaca
              if (isExclusive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.md,
                    vertical: OTSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: widget.isOwned
                        ? OTColors.surface(dark)
                        : OTColors.accent(dark).withValues(alpha: 0.08),
                    borderRadius: OTRadius.chipBorder,
                    border: Border.all(color: OTColors.borderStrong(dark)),
                  ),
                  child: Text(
                    widget.isOwned
                        ? Loc.pick('Milik Anda · Siap Baca', 'Owned · Ready', 'مملوك · جاهز')
                        : '${ProductPricing.formatLocalPrice(book.priceIdr)} · ${book.pageCount} hal',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: OTTypography.captionMedium(color: ink),
                  ),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.isDownloaded) ...[
                      Icon(
                        Icons.offline_pin_outlined,
                        size: 13,
                        color: muted,
                      ),
                      const SizedBox(width: OTSpacing.xs),
                    ],
                    Flexible(
                      child: Text(
                        widget.lastReadPage != null
                            ? '${Loc.pick('Hal.', 'P.', 'ص')} ${widget.lastReadPage} / ${book.pageCount}'
                            : '${book.pageCount} ${Loc.pick('hal', 'pp', 'ص')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: OTTypography.caption(color: muted),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
