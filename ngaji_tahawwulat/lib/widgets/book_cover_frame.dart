import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/maktabah_book.dart';
import '../services/bundled_free_book_keys.dart';
import '../services/otbook_vault_service.dart';

/// Objek sampul kitab fisik (*full-bleed*) bernuansa galeri Apple Books / Literal.
/// Menampilkan sampul cetak asli penuh tanpa bingkai buatan, disertai ketebalan
/// tipis tumpukan kertas di sisi kiri (bukaan kitab Arab RTL), lipatan punggung
/// realistis di sisi kanan, bayangan studio dua lapis, dan animasi angkat halus
/// saat disentuh kursor di desktop.
class BookCoverFrame extends StatefulWidget {
  const BookCoverFrame({
    super.key,
    required this.book,
    this.width = 128,
    this.height = 180,
    this.spineColor,
    this.elevated = true,
    this.interactive = false,
    this.showPageBlock = false,
    this.heroTag,
  });

  final MaktabahBook book;
  final double width;
  final double height;
  final Color? spineColor;
  final bool elevated;
  final bool interactive;
  final bool showPageBlock;
  final String? heroTag;

  @override
  State<BookCoverFrame> createState() => _BookCoverFrameState();
}

class _BookCoverFrameState extends State<BookCoverFrame> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fallbackBg = widget.spineColor ?? OTColors.surfaceSubtle(dark);
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);
    final isCompact = widget.height < 170;
    final showPages = widget.showPageBlock && !isCompact;
    final lift = widget.interactive && _hovered;

    Widget fallbackCover() => Container(
          padding: EdgeInsets.all(isCompact ? OTSpacing.sm : OTSpacing.md),
          decoration: BoxDecoration(
            color: fallbackBg,
            borderRadius: OTRadius.xsBorder,
            border: Border.all(color: OTColors.border(dark)),
          ),
          child: Container(
            padding: EdgeInsets.all(isCompact ? OTSpacing.xs : OTSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: OTRadius.xsBorder,
              border: Border.all(
                color: OTColors.borderSubtle(dark),
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (!isCompact) ...[
                    Container(
                      width: 24,
                      height: 1,
                      color: OTColors.borderStrong(dark),
                    ),
                    const SizedBox(height: OTSpacing.sm),
                  ],
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      book.displayShortTitleAr,
                      textAlign: TextAlign.center,
                      maxLines: isCompact ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: (isCompact
                              ? OTTypography.arabicCardTitle(color: ink)
                              : OTTypography.arabicQuote(color: ink))
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (!isCompact) ...[
                    const SizedBox(height: OTSpacing.xs),
                    Text(
                      book.displayShortTitleId,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.caption(color: muted),
                    ),
                    const SizedBox(height: OTSpacing.sm),
                    Container(
                      width: 16,
                      height: 1,
                      color: OTColors.borderStrong(dark),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );

    final decodeWidth = (widget.width * 2).round().clamp(120, 640);
    final cachedOtaCover =
        OtbookVaultService.resolveCachedCoverSync(book.bookId, book.bookVersion);
    final preferRemoteCover = book.coverUrl.trim().isNotEmpty &&
        !BundledFreeBookKeys.hasBundledAsset(
          book.bookId,
          bookVersion: book.bookVersion,
        ) &&
        book.bookId != 'syarh_al_usus';

    Widget assetOrFallback() => Image.asset(
          'assets/covers/${book.bookId}.webp',
          fit: BoxFit.cover,
          cacheWidth: decodeWidth,
          errorBuilder: (_, __, ___) => fallbackCover(),
        );

    Widget networkOrAssetFallback() {
      final url = book.coverUrl.trim();
      if (url.isEmpty) return assetOrFallback();
      return Image.network(
        url,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        errorBuilder: (_, __, ___) => assetOrFallback(),
      );
    }

    // Prioritaskan sampul OTA tersimpan lokal -> sampul remote versi baru -> aset lokal `.webp`
    final Widget innerArt;
    if (cachedOtaCover != null) {
      innerArt = Image.file(
        cachedOtaCover,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        errorBuilder: (_, __, ___) => assetOrFallback(),
      );
    } else if (preferRemoteCover) {
      innerArt = networkOrAssetFallback();
    } else {
      innerArt = Image.asset(
        'assets/covers/${book.bookId}.webp',
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        errorBuilder: (_, __, ___) => networkOrAssetFallback(),
      );
    }

    final coverWidget = AnimatedContainer(
      duration: OTMotion.resolve(context, OTMotion.normal),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, lift ? -5 : 0, 0),
      width: widget.width + (showPages ? 4 : 0),
      height: widget.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Tumpukan tipis kertas kitab di sisi kiri (bukaan kitab Arab RTL)
          if (showPages)
            Positioned(
              left: 0,
              top: 3,
              bottom: 3,
              width: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: OTColors.canvasLight,
                  borderRadius: OTRadius.xsBorder,
                  border: Border.all(
                    color: OTColors.shadow.withValues(alpha: 0.14),
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      OTColors.surfaceSubtleLight,
                      OTColors.surfaceLight,
                      OTColors.surfaceSubtleLight,
                    ],
                  ),
                ),
              ),
            ),

          // Sampul depan cetak penuh + bayangan studio 2 lapis
          Positioned(
            left: showPages ? 4 : 0,
            top: 0,
            right: 0,
            bottom: 0,
            child: AnimatedContainer(
              duration: OTMotion.resolve(context, OTMotion.normal),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                borderRadius: OTRadius.xsBorder,
                boxShadow: widget.elevated
                    ? [
                        // Bayangan kontak halus di bawah kitab agar sampul putih tetap bersih
                        BoxShadow(
                          color: OTColors.shadow
                              .withValues(alpha: lift ? 0.14 : 0.09),
                          blurRadius: lift ? 6 : 3,
                          offset: Offset(0, lift ? 4 : 2),
                        ),
                        // Bayangan ruang lembut berjarak
                        BoxShadow(
                          color: OTColors.shadow
                              .withValues(alpha: lift ? 0.14 : 0.08),
                          blurRadius: lift ? 22 : 12,
                          offset: Offset(0, lift ? 12 : 6),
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
                    // Lipatan engsel punggung kanan (jilid Arab)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: 10,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerRight,
                              end: Alignment.centerLeft,
                              stops: const [0.0, 0.35, 0.55, 1.0],
                              colors: [
                                OTColors.shadow.withValues(alpha: 0.16),
                                OTColors.shadow.withValues(alpha: 0.05),
                                OTColors.surfaceLight.withValues(alpha: 0.12),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Garis tepi presisi 1px agar sampul berlatar putih tetap berbatas tegas
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: OTRadius.xsBorder,
                            border: Border.all(
                              color: OTColors.shadow
                                  .withValues(alpha: dark ? 0.42 : 0.16),
                              width: 1.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final wrapped = widget.interactive
        ? MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: coverWidget,
          )
        : coverWidget;

    if (widget.heroTag != null && widget.heroTag!.isNotEmpty) {
      return Hero(tag: widget.heroTag!, child: wrapped);
    }
    return wrapped;
  }
}
