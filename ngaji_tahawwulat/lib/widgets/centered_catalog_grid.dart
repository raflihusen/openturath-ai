import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../models/maktabah_book.dart';
import 'book_cover_frame.dart';

enum TahawwulatCatalogFilter { all, offline, exclusive, translation }

enum CatalogViewMode { grid, list }

/// Penyimpan preferensi tampilan Grid ↔ Daftar (List) Maktabah secara persisten.
abstract final class CatalogViewPrefs {
  static const _key = 'maktabah_catalog_view_mode_v1';

  static Future<CatalogViewMode> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_key) == 'list'
          ? CatalogViewMode.list
          : CatalogViewMode.grid;
    } catch (_) {
      return CatalogViewMode.grid;
    }
  }

  static Future<void> save(CatalogViewMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        mode == CatalogViewMode.list ? 'list' : 'grid',
      );
    } catch (_) {}
  }
}

/// Sakelar Grid ↔ Daftar (List) dengan ikon vektor bermorfosis mulus:
/// 4 kotak galeri (2×2) secara fisik memanjang dan meluncur menjadi 3 baris
/// daftar (dan sebaliknya) mengikuti pegas halus.
class CatalogViewModeToggle extends StatelessWidget {
  const CatalogViewModeToggle({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final CatalogViewMode mode;
  final ValueChanged<CatalogViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final isList = mode == CatalogViewMode.list;

    return Tooltip(
      message: isList
          ? Loc.pick(
              'Ubah ke tampilan Grid',
              'Switch to Grid view',
              'التبديل إلى عرض الشبكة',
            )
          : Loc.pick(
              'Ubah ke tampilan Daftar',
              'Switch to List view',
              'التبديل إلى عرض القائمة',
            ),
      child: Material(
        color: OTColors.surfaceSubtle(dark),
        shape: StadiumBorder(
          side: BorderSide(color: OTColors.border(dark)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(isList ? CatalogViewMode.grid : CatalogViewMode.list);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OTSpacing.md,
              vertical: OTSpacing.sm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: isList ? 1.0 : 0.0),
                  duration: OTMotion.resolve(
                    context,
                    const Duration(milliseconds: 360),
                  ),
                  curve: Curves.easeInOutCubicEmphasized,
                  builder: (context, t, _) {
                    return CustomPaint(
                      size: const Size(16, 16),
                      painter: _MorphingGridListPainter(
                        progress: t,
                        color: primary,
                      ),
                    );
                  },
                ),
                const SizedBox(width: OTSpacing.xs),
                AnimatedSwitcher(
                  duration: OTMotion.resolve(
                    context,
                    const Duration(milliseconds: 220),
                  ),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: child,
                  ),
                  child: Text(
                    isList
                        ? Loc.pick('Daftar', 'List', 'قائمة')
                        : Loc.pick('Grid', 'Grid', 'شبكة'),
                    key: ValueKey(mode),
                    style: OTTypography.captionMedium(color: primary),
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

class _MorphingGridListPainter extends CustomPainter {
  const _MorphingGridListPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;

    // Baris 1: kotak kiri-atas & kanan-atas menyatu menjadi bilah daftar atas
    final r1Left = ui.lerpDouble(0.5, 0.5, p)!;
    final r1Top = ui.lerpDouble(0.5, 1.2, p)!;
    final r1W = ui.lerpDouble(w * 0.42, w - 1.0, p)!;
    final r1H = ui.lerpDouble(h * 0.42, 2.6, p)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(r1Left, r1Top, r1W, r1H),
        Radius.circular(ui.lerpDouble(2.0, 1.3, p)!),
      ),
      paint,
    );

    // Kotak kanan-atas memudar & meluncur masuk ke barisan atas
    if (p < 0.85) {
      final fade = (1.0 - (p / 0.85)).clamp(0.0, 1.0);
      final rightTopPaint = Paint()
        ..color = color.withValues(alpha: fade)
        ..style = PaintingStyle.fill;
      final rtX = ui.lerpDouble(w * 0.54, w * 0.32, p)!;
      final rtY = ui.lerpDouble(0.5, 1.2, p)!;
      final rtW = ui.lerpDouble(w * 0.42, w * 0.64, p)!;
      final rtH = ui.lerpDouble(h * 0.42, 2.6, p)!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rtX, rtY, rtW, rtH),
          Radius.circular(ui.lerpDouble(2.0, 1.3, p)!),
        ),
        rightTopPaint,
      );
    }

    // Baris 2: kotak kiri-bawah naik ke tengah & memanjang jadi bilah tengah
    final r2Left = 0.5;
    final r2Top = ui.lerpDouble(h * 0.54, (h - 2.6) / 2, p)!;
    final r2W = ui.lerpDouble(w * 0.42, w - 1.0, p)!;
    final r2H = ui.lerpDouble(h * 0.42, 2.6, p)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(r2Left, r2Top, r2W, r2H),
        Radius.circular(ui.lerpDouble(2.0, 1.3, p)!),
      ),
      paint,
    );

    // Baris 3: kotak kanan-bawah meluncur ke kiri bawah & memanjang jadi bilah bawah
    final r3Left = ui.lerpDouble(w * 0.54, 0.5, p)!;
    final r3Top = ui.lerpDouble(h * 0.54, h - 3.8, p)!;
    final r3W = ui.lerpDouble(w * 0.42, w - 1.0, p)!;
    final r3H = ui.lerpDouble(h * 0.42, 2.6, p)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(r3Left, r3Top, r3W, r3H),
        Radius.circular(ui.lerpDouble(2.0, 1.3, p)!),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _MorphingGridListPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _FlipDelta {
  const _FlipDelta({
    required this.dx,
    required this.dy,
    required this.sx,
    required this.sy,
  });

  final double dx;
  final double dy;
  final double sx;
  final double sy;
}

/// Katalog kitab Fikih Tahawwulat mendukung mode Grid & Daftar (List) dengan
/// animasi spasial FLIP (*First → Last → Invert → Play*): setiap kartu kitab
/// meluncur mulus dari posisi tata letak lamanya ke posisi barunya dengan
/// gelombang bertahap (*stagger*) dan pegas organik.
class CenteredCatalogGrid extends StatefulWidget {
  const CenteredCatalogGrid({
    super.key,
    required this.books,
    required this.downloadedIds,
    required this.lastReadPages,
    this.completedIds = const <String>{},
    required this.isVip,
    required this.onTapBook,
    this.padding = EdgeInsets.zero,
    this.viewMode = CatalogViewMode.grid,
  });

  final List<MaktabahBook> books;
  final Set<String> downloadedIds;
  final Map<String, int> lastReadPages;
  final Set<String> completedIds;
  final bool isVip;
  final ValueChanged<MaktabahBook> onTapBook;
  final EdgeInsetsGeometry padding;
  final CatalogViewMode viewMode;

  @override
  State<CenteredCatalogGrid> createState() => _CenteredCatalogGridState();
}

class _CenteredCatalogGridState extends State<CenteredCatalogGrid>
    with SingleTickerProviderStateMixin {
  final Map<String, GlobalKey> _itemKeys = <String, GlobalKey>{};
  Map<String, Rect> _firstRects = <String, Rect>{};
  Map<String, _FlipDelta> _flipDeltas = <String, _FlipDelta>{};
  late final AnimationController _morphCtrl;

  @override
  void initState() {
    super.initState();
    _morphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..value = 1.0;
    _morphCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && _flipDeltas.isNotEmpty) {
        if (mounted) setState(() => _flipDeltas = const {});
      }
    });
  }

  @override
  void dispose() {
    _morphCtrl.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String bookId) =>
      _itemKeys.putIfAbsent(bookId, () => GlobalKey(debugLabel: 'cat_$bookId'));

  Map<String, Rect> _measureMountedRects() {
    final out = <String, Rect>{};
    for (final entry in _itemKeys.entries) {
      final ctx = entry.value.currentContext;
      if (ctx == null) continue;
      final ro = ctx.findRenderObject();
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        final topLeft = ro.localToGlobal(Offset.zero);
        out[entry.key] = topLeft & ro.size;
      }
    }
    return out;
  }

  @override
  void didUpdateWidget(covariant CenteredCatalogGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewMode != widget.viewMode) {
      final reduceMotion =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduceMotion) {
        _flipDeltas = const {};
        _morphCtrl.value = 1.0;
        return;
      }
      // FIRST: rekam posisi tiap kartu sebelum tata letak baru dirender
      _firstRects = _measureMountedRects();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _firstRects.isEmpty) return;
        // LAST: ukur posisi baru lalu hitung delta INVERT -> PLAY
        final lastRects = _measureMountedRects();
        final deltas = <String, _FlipDelta>{};
        for (final entry in lastRects.entries) {
          final first = _firstRects[entry.key];
          if (first == null) continue;
          final last = entry.value;
          if (last.width <= 0 || last.height <= 0) continue;
          final dx = (first.left - last.left).clamp(-560.0, 560.0);
          final dy = (first.top - last.top).clamp(-640.0, 640.0);
          final sx = (first.width / last.width).clamp(0.45, 2.2);
          final sy = (first.height / last.height).clamp(0.45, 2.2);
          if (dx.abs() > 1 || dy.abs() > 1 || (sx - 1).abs() > 0.02) {
            deltas[entry.key] = _FlipDelta(dx: dx, dy: dy, sx: sx, sy: sy);
          }
        }
        _firstRects = const {};
        if (deltas.isEmpty) return;
        setState(() => _flipDeltas = deltas);
        _morphCtrl.forward(from: 0.0);
      });
    }
  }

  Widget _wrapMorph(String bookId, int index, Widget child) {
    final delta = _flipDeltas[bookId];
    final key = _keyFor(bookId);
    if (delta == null) {
      return KeyedSubtree(key: key, child: child);
    }
    final staggerStart = (index.clamp(0, 10) * 0.032).clamp(0.0, 0.32);
    return KeyedSubtree(
      key: key,
      child: AnimatedBuilder(
        animation: _morphCtrl,
        child: child,
        builder: (context, builtChild) {
          final raw = ((_morphCtrl.value - staggerStart) / (1.0 - staggerStart))
              .clamp(0.0, 1.0);
          final t = Curves.easeOutQuart.transform(raw);
          final inv = 1.0 - t;
          final tx = delta.dx * inv;
          final ty = delta.dy * inv;
          final sx = ui.lerpDouble(delta.sx, 1.0, t)!;
          final sy = ui.lerpDouble(delta.sy, 1.0, t)!;
          return Transform(
            alignment: Alignment.topLeft,
            transform: Matrix4.identity()
              ..translateByDouble(tx, ty, 0.0, 1.0)
              ..scaleByDouble(sx, sy, 1.0, 1.0),
            child: builtChild,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final books = widget.books;
    final downloadedIds = widget.downloadedIds;
    final lastReadPages = widget.lastReadPages;
    final completedIds = widget.completedIds;
    final isVip = widget.isVip;

    if (widget.viewMode == CatalogViewMode.list) {
      return Padding(
        padding: widget.padding,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: books.length,
              separatorBuilder: (_, __) => const SizedBox(height: OTSpacing.sm),
              itemBuilder: (context, index) {
                final book = books[index];
                final lastPage = lastReadPages[book.bookId];
                final isCompleted = completedIds.contains(book.bookId) ||
                    (lastPage != null &&
                        book.pageCount > 1 &&
                        lastPage >= book.pageCount);
                return _wrapMorph(
                  book.bookId,
                  index,
                  _EditorialBookListCard(
                    book: book,
                    isDownloaded: downloadedIds.contains(book.bookId),
                    lastReadPage: lastPage,
                    isCompleted: isCompleted,
                    isOwned: book.isOwned || book.isFree || isVip,
                    onTap: () => widget.onTapBook(book),
                  ),
                );
              },
            ),
          ),
        ),
      );
    }

    final useWrap = books.length <= 3;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.8);
    final cardHeight = 416.0 + ((textScale - 1.0) * 86.0);

    if (useWrap) {
      return Padding(
        padding: widget.padding,
        child: Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: OTSpacing.lg,
            runSpacing: OTSpacing.lg,
            children: [
              for (var i = 0; i < books.length; i++)
                _wrapMorph(
                  books[i].bookId,
                  i,
                  SizedBox(
                    width: 256,
                    height: cardHeight,
                    child: _CenteredBookGridCard(
                      book: books[i],
                      isDownloaded: downloadedIds.contains(books[i].bookId),
                      lastReadPage: lastReadPages[books[i].bookId],
                      isCompleted: completedIds.contains(books[i].bookId) ||
                          (lastReadPages[books[i].bookId] != null &&
                              books[i].pageCount > 1 &&
                              lastReadPages[books[i].bookId]! >=
                                  books[i].pageCount),
                      isOwned: books[i].isOwned || books[i].isFree || isVip,
                      onTap: () => widget.onTapBook(books[i]),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: widget.padding,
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
          return _wrapMorph(
            book.bookId,
            index,
            _CenteredBookGridCard(
              book: book,
              isDownloaded: downloadedIds.contains(book.bookId),
              lastReadPage: lastReadPages[book.bookId],
              isCompleted: completedIds.contains(book.bookId) ||
                  (lastReadPages[book.bookId] != null &&
                      book.pageCount > 1 &&
                      lastReadPages[book.bookId]! >= book.pageCount),
              isOwned: book.isOwned || book.isFree || isVip,
              onTap: () => widget.onTapBook(book),
            ),
          );
        },
      ),
    );
  }
}

class _EditorialBookListCard extends StatefulWidget {
  const _EditorialBookListCard({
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
  State<_EditorialBookListCard> createState() => _EditorialBookListCardState();
}

class _EditorialBookListCardState extends State<_EditorialBookListCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final book = widget.book;
    final isExclusive = book.isExclusiveEdition;
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);

    final bgColor = isExclusive
        ? OTColors.primaryContainer(dark)
        : (_hovered ? OTColors.surfaceSubtle(dark) : OTColors.surface(dark));
    final borderColor = isExclusive
        ? OTColors.accent(dark)
        : (_hovered ? OTColors.borderStrong(dark) : OTColors.border(dark));

    final hasProgress = widget.isCompleted ||
        (widget.lastReadPage != null && book.pageCount > 0);
    final progressValue = widget.isCompleted
        ? 1.0
        : (widget.lastReadPage != null && book.pageCount > 0
            ? (widget.lastReadPage! / book.pageCount).clamp(0.0, 1.0)
            : 0.0);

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
            padding: const EdgeInsets.all(OTSpacing.md),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: OTRadius.cardBorder,
              border: Border.all(
                color: borderColor,
                width: isExclusive ? 1.5 : 1.0,
              ),
              boxShadow: isExclusive
                  ? [
                      BoxShadow(
                        color: OTColors.shadow
                            .withValues(alpha: dark ? 0.28 : 0.06),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                BookCoverFrame(
                  book: book,
                  width: 58,
                  height: 82,
                  interactive: false,
                  showPageBlock: false,
                ),
                const SizedBox(width: OTSpacing.base),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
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
                                  '◆ EKSKLUSIF',
                                  '◆ EXCLUSIVE',
                                  '◆ خاص',
                                ),
                                style: OTTypography.metadataTag(
                                  color: OTColors.onAccent(dark),
                                ),
                              ),
                            ),
                            const SizedBox(width: OTSpacing.sm),
                          ],
                          Expanded(
                            child: Directionality(
                              textDirection: TextDirection.rtl,
                              child: Text(
                                book.titleAr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.start,
                                style: OTTypography.arabicCardTitle(color: ink),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: OTSpacing.xxs),
                      Text(
                        book.titleId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.bodyMedium(color: ink),
                      ),
                      const SizedBox(height: OTSpacing.xs),
                      Row(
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
                                  ? Loc.pick('Selesai dibaca', 'Finished', 'مكتمل')
                                  : (widget.lastReadPage != null
                                      ? (Loc.isArabic
                                          ? 'ص ${toArabicIndicDigits(widget.lastReadPage!)} · ${toArabicIndicDigits(book.pageCount)} صفحة'
                                          : '${Loc.pick('Hal.', 'P.', 'ص')} ${widget.lastReadPage} · ${book.pageCount} ${Loc.pick('halaman', 'pages', 'صفحة')}')
                                      : (Loc.isArabic
                                          ? '${toArabicIndicDigits(book.pageCount)} صفحة'
                                          : '${book.pageCount} ${Loc.pick('halaman', 'pages', 'صفحة')}')),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OTTypography.caption(
                                color: widget.isCompleted ? ink : muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (hasProgress) ...[
                        const SizedBox(height: OTSpacing.xs),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: ClipRRect(
                            borderRadius: OTRadius.pillBorder,
                            child: LinearProgressIndicator(
                              value: progressValue,
                              minHeight: 3,
                              backgroundColor: OTColors.borderSubtle(dark),
                              color: OTColors.accent(dark),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: OTSpacing.sm),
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
                          ? Loc.pick('Milik Anda', 'Owned', 'مملوك')
                          : ProductPricing.formatLocalPrice(book.priceIdr),
                      style: OTTypography.captionMedium(
                        color: widget.isOwned ? ink : OTColors.onAccent(dark),
                      ),
                    ),
                  )
                else
                  Icon(
                    isRtl
                        ? Icons.chevron_left_rounded
                        : Icons.chevron_right_rounded,
                    size: 20,
                    color: muted,
                  ),
              ],
            ),
          ),
        ),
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
