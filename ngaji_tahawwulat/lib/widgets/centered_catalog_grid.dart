import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../models/maktabah_book.dart';
import 'book_cover_frame.dart';

enum TahawwulatCatalogFilter { all, offline, exclusive, translation }

/// Grid katalog kitab Fikih Tahawwulat terpusat: sampul besar beresolusi tinggi,
/// judul singkat 1-3 kata bersih, serta perlakuan monokrom editorial khusus
/// bagi kitab edisi eksklusif tanpa tempelan angka pelajaran hardcoded.
class CenteredCatalogGrid extends StatelessWidget {
  const CenteredCatalogGrid({
    super.key,
    required this.books,
    required this.downloadedIds,
    required this.lastReadPages,
    this.completedIds = const <String>{},
    required this.isVip,
    required this.onTapBook,
    this.padding = EdgeInsets.zero,
  });

  final List<MaktabahBook> books;
  final Set<String> downloadedIds;
  final Map<String, int> lastReadPages;
  final Set<String> completedIds;
  final bool isVip;
  final ValueChanged<MaktabahBook> onTapBook;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final useWrap = books.length <= 3;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.8);
    final cardHeight = 416.0 + ((textScale - 1.0) * 86.0);

    if (useWrap) {
      return Padding(
        padding: padding,
        child: Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: OTSpacing.lg,
            runSpacing: OTSpacing.lg,
            children: [
              for (final book in books)
                SizedBox(
                  width: 256,
                  height: cardHeight,
                  child: _CenteredBookGridCard(
                    book: book,
                    isDownloaded: downloadedIds.contains(book.bookId),
                    lastReadPage: lastReadPages[book.bookId],
                    isCompleted: completedIds.contains(book.bookId) ||
                        (lastReadPages[book.bookId] != null &&
                            book.pageCount > 1 &&
                            lastReadPages[book.bookId]! >= book.pageCount),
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
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 280,
          mainAxisExtent: cardHeight,
          mainAxisSpacing: OTSpacing.lg,
          crossAxisSpacing: OTSpacing.lg,
        ),
        itemCount: books.length,
        itemBuilder: (context, index) {
          final book = books[index];
          return _CenteredBookGridCard(
            book: book,
            isDownloaded: downloadedIds.contains(book.bookId),
            lastReadPage: lastReadPages[book.bookId],
            isCompleted: completedIds.contains(book.bookId) ||
                (lastReadPages[book.bookId] != null &&
                    book.pageCount > 1 &&
                    lastReadPages[book.bookId]! >= book.pageCount),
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
    required this.isCompleted,
    required this.isOwned,
    required this.onTap,
  });

  final MaktabahBook book;
  final bool isDownloaded;
  final int? lastReadPage;
  final bool isCompleted;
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
      child: Semantics(
        button: true,
        label: '${book.displayShortTitleId}. ${book.displayShortTitleAr}',
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: OTRadius.cardBorder,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(
              OTSpacing.base,
              OTSpacing.base,
              OTSpacing.base,
              OTSpacing.md,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: OTRadius.cardBorder,
              border: Border.all(
                color: outerBorderColor,
                width: isExclusive ? 1.6 : 1.0,
              ),
              boxShadow: isExclusive
                  ? [
                      BoxShadow(
                        color: OTColors.shadow
                            .withValues(alpha: dark ? 0.32 : 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (isExclusive) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Container(
                            height: 1,
                            color: OTColors.borderSubtle(dark),
                          ),
                        ),
                        const SizedBox(width: OTSpacing.xs),
                        Flexible(
                          flex: 8,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Container(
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
                                  '◆ EKSKLUSIF',
                                  '◆ EXCLUSIVE',
                                  '◆ خاص',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: OTTypography.metadataTag(
                                  color: OTColors.onAccent(dark),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: OTSpacing.xs),
                        Expanded(
                          child: Container(
                            height: 1,
                            color: OTColors.borderSubtle(dark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: OTSpacing.sm),
                  ],

                  // Sampul kitab besar & tajam (BookCoverFrame memprioritaskan .webp lokal)
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: BookCoverFrame(
                        book: book,
                        width: 176,
                        height: 248,
                        interactive: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: OTSpacing.md),

                // Judul singkat Arab (LotusHusenApp, rata tengah, 1-3 kata)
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: OTTypography.cardTitle(color: ink),
                ),
                const SizedBox(height: OTSpacing.sm),

                if (isExclusive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OTSpacing.md,
                      vertical: OTSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: widget.isOwned
                          ? OTColors.surface(dark)
                          : OTColors.accent(dark),
                      borderRadius: OTRadius.chipBorder,
                      border: Border.all(color: OTColors.borderStrong(dark)),
                    ),
                    child: Text(
                      widget.isOwned
                          ? Loc.pick(
                              'Milik Anda · Siap Baca',
                              'Owned · Ready',
                              'مملوك · جاهز',
                            )
                          : Loc.pick(
                              '${ProductPricing.formatLocalPrice(book.priceIdr)} · ${book.pageCount} hal',
                              '${ProductPricing.formatLocalPrice(book.priceIdr)} · ${book.pageCount} pp',
                              '${ProductPricing.formatLocalPrice(book.priceIdr)} · ${toArabicIndicDigits(book.pageCount)} ص',
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: OTTypography.captionMedium(
                        color: widget.isOwned ? ink : OTColors.onAccent(dark),
                      ),
                    ),
                  )
                else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.isCompleted) ...[
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 13,
                          color: ink,
                        ),
                        const SizedBox(width: OTSpacing.xs),
                      ] else if (widget.isDownloaded) ...[
                        Icon(
                          Icons.offline_pin_outlined,
                          size: 13,
                          color: muted,
                        ),
                        const SizedBox(width: OTSpacing.xs),
                      ],
                      Flexible(
                        child: Text(
                          widget.isCompleted
                              ? Loc.pick('Selesai', 'Finished', 'مكتمل')
                              : (widget.lastReadPage != null
                                  ? (Loc.isArabic
                                      ? 'ص ${toArabicIndicDigits(widget.lastReadPage!)} / ${toArabicIndicDigits(book.pageCount)}'
                                      : '${Loc.pick('Hal.', 'P.', 'ص')} ${widget.lastReadPage} / ${book.pageCount}')
                                  : (Loc.isArabic
                                      ? '${toArabicIndicDigits(book.pageCount)} ص'
                                      : '${book.pageCount} ${Loc.pick('hal', 'pp', 'ص')}')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: OTTypography.caption(
                            color: widget.isCompleted ? ink : muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.isCompleted ||
                      (widget.lastReadPage != null && book.pageCount > 0)) ...[
                    const SizedBox(height: OTSpacing.xs),
                    ClipRRect(
                      borderRadius: OTRadius.pillBorder,
                      child: LinearProgressIndicator(
                        value: widget.isCompleted
                            ? 1.0
                            : (widget.lastReadPage! / book.pageCount)
                                .clamp(0.0, 1.0),
                        minHeight: 3,
                        backgroundColor: OTColors.borderSubtle(dark),
                        color: OTColors.accent(dark),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
