import 'dart:math' as math;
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

/// Sakelar ikon murni Grid ↔ Daftar (tanpa teks label) dengan animasi
/// morph vektor halus 4 kotak ↔ 3 baris.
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
    final tooltipText = isList
        ? Loc.pick(
            'Ubah ke tampilan Grid',
            'Switch to Grid view',
            'التبديل إلى عرض الشبكة',
          )
        : Loc.pick(
            'Ubah ke tampilan Daftar',
            'Switch to List view',
            'التبديل إلى عرض القائمة',
          );

    return Tooltip(
      message: tooltipText,
      child: Semantics(
        button: true,
        label: tooltipText,
        child: Material(
          color: OTColors.surfaceSubtle(dark),
          shape: CircleBorder(
            side: BorderSide(color: OTColors.border(dark)),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(isList ? CatalogViewMode.grid : CatalogViewMode.list);
            },
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: isList ? 1.0 : 0.0),
                  duration: OTMotion.resolve(
                    context,
                    const Duration(milliseconds: 460),
                  ),
                  curve: const Cubic(0.32, 0.0, 0.14, 1.0),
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
              ),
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

    void drawPiece(Rect rect, double radius, {double opacity = 1.0}) {
      final pPaint = opacity >= 0.99
          ? paint
          : (Paint()
            ..color = color.withValues(alpha: opacity)
            ..style = PaintingStyle.fill);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        pPaint,
      );
    }

    // Kotak kiri atas -> memanjang mulus menjadi bilah atas
    drawPiece(
      Rect.fromLTWH(
        0.5,
        ui.lerpDouble(0.5, 1.2, p)!,
        ui.lerpDouble(w * 0.42, w - 1.0, p)!,
        ui.lerpDouble(h * 0.42, 2.5, p)!,
      ),
      ui.lerpDouble(2.0, 1.25, p)!,
    );

    // Kotak kanan atas -> meluncur menyatu ke bilah atas
    if (p < 0.72) {
      final fade = (1.0 - (p / 0.72)).clamp(0.0, 1.0);
      drawPiece(
        Rect.fromLTWH(
          ui.lerpDouble(w * 0.54, w * 0.36, p)!,
          ui.lerpDouble(0.5, 1.2, p)!,
          ui.lerpDouble(w * 0.42, w * 0.60, p)!,
          ui.lerpDouble(h * 0.42, 2.5, p)!,
        ),
        ui.lerpDouble(2.0, 1.25, p)!,
        opacity: fade,
      );
    }

    // Kotak kiri bawah -> meluncur naik ke bilah tengah
    drawPiece(
      Rect.fromLTWH(
        0.5,
        ui.lerpDouble(h * 0.54, (h - 2.5) / 2, p)!,
        ui.lerpDouble(w * 0.42, w - 1.0, p)!,
        ui.lerpDouble(h * 0.42, 2.5, p)!,
      ),
      ui.lerpDouble(2.0, 1.25, p)!,
    );

    // Kotak kanan bawah -> meluncur & memanjang menjadi bilah bawah
    drawPiece(
      Rect.fromLTWH(
        ui.lerpDouble(w * 0.54, 0.5, p)!,
        ui.lerpDouble(h * 0.54, h - 3.7, p)!,
        ui.lerpDouble(w * 0.42, w - 1.0, p)!,
        ui.lerpDouble(h * 0.42, 2.5, p)!,
      ),
      ui.lerpDouble(2.0, 1.25, p)!,
    );
  }

  @override
  bool shouldRepaint(covariant _MorphingGridListPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _CardGeometrySnapshot {
  const _CardGeometrySnapshot({
    required this.book,
    required this.isDownloaded,
    required this.lastReadPage,
    required this.isCompleted,
    required this.isOwned,
    required this.cardLocal,
    required this.coverLocal,
    required this.cardGlobal,
    required this.fromGrid,
  });

  final MaktabahBook book;
  final bool isDownloaded;
  final int? lastReadPage;
  final bool isCompleted;
  final bool isOwned;
  final Rect cardLocal;
  final Rect coverLocal;
  final Rect cardGlobal;
  final bool fromGrid;
}

class _MorphItemSpec {
  const _MorphItemSpec({
    required this.book,
    required this.isDownloaded,
    required this.lastReadPage,
    required this.isCompleted,
    required this.isOwned,
    required this.firstCard,
    required this.firstCover,
    required this.lastCard,
    required this.lastCover,
    required this.fromGrid,
    required this.toGrid,
    required this.stagger,
    required this.arcLift,
  });

  final MaktabahBook book;
  final bool isDownloaded;
  final int? lastReadPage;
  final bool isCompleted;
  final bool isOwned;
  final Rect? firstCard;
  final Rect? firstCover;
  final Rect lastCard;
  final Rect lastCover;
  final bool fromGrid;
  final bool toGrid;
  final double stagger;
  final double arcLift;
}

/// Katalog kitab Fikih Tahawwulat mendukung mode Grid & Daftar (List) dengan
/// animasi PowerPoint Morph (Magic Move) sejati: bingkai kartu mengubah ukuran
/// geometri aslinya tanpa distorsi, sampul kitab meluncur halus dari posisi &
/// ukuran lama ke posisi & ukuran baru, serta teks melakukan cross-morph bersih.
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
  static const Curve _morphCurve = Cubic(0.32, 0.0, 0.14, 1.0);

  final GlobalKey _rootKey = GlobalKey(debugLabel: 'catalog_morph_root');
  final Map<String, GlobalKey> _cardKeys = <String, GlobalKey>{};
  final Map<String, GlobalKey> _coverKeys = <String, GlobalKey>{};

  Map<String, _CardGeometrySnapshot> _pendingFirstSnapshots = const {};
  List<_MorphItemSpec> _morphItems = const [];
  Set<String> _morphedBookIds = const {};
  bool _awaitingTargetMeasure = false;
  late final AnimationController _morphCtrl;

  @override
  void initState() {
    super.initState();
    _morphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    )..value = 1.0;
    _morphCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          (_morphItems.isNotEmpty || _morphedBookIds.isNotEmpty)) {
        if (mounted) {
          setState(() {
            _morphItems = const [];
            _morphedBookIds = const {};
            _pendingFirstSnapshots = const {};
            _awaitingTargetMeasure = false;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _morphCtrl.dispose();
    super.dispose();
  }

  GlobalKey _cardKeyFor(String bookId) =>
      _cardKeys.putIfAbsent(bookId, () => GlobalKey(debugLabel: 'card_$bookId'));

  GlobalKey _coverKeyFor(String bookId) => _coverKeys.putIfAbsent(
        bookId,
        () => GlobalKey(debugLabel: 'cover_$bookId'),
      );

  void _clearMorphState() {
    _morphCtrl.stop();
    _morphCtrl.value = 1.0;
    _pendingFirstSnapshots = const {};
    _morphItems = const [];
    _morphedBookIds = const {};
    _awaitingTargetMeasure = false;
  }

  Map<String, _CardGeometrySnapshot> _captureSnapshots({
    required List<MaktabahBook> books,
    required bool isGrid,
  }) {
    final rootCtx = _rootKey.currentContext;
    if (rootCtx == null) return const {};
    final rootBox = rootCtx.findRenderObject();
    if (rootBox is! RenderBox || !rootBox.hasSize || !rootBox.attached) {
      return const {};
    }

    final bookById = <String, MaktabahBook>{
      for (final b in books) b.bookId: b,
    };
    final out = <String, _CardGeometrySnapshot>{};
    for (final entry in _cardKeys.entries) {
      final book = bookById[entry.key];
      if (book == null) continue;
      final cardCtx = entry.value.currentContext;
      if (cardCtx == null) continue;
      final cardBox = cardCtx.findRenderObject();
      if (cardBox is! RenderBox || !cardBox.hasSize || !cardBox.attached) {
        continue;
      }

      final cardGlobalTopLeft = cardBox.localToGlobal(Offset.zero);
      final cardGlobal = cardGlobalTopLeft & cardBox.size;
      final cardLocalTopLeft =
          cardBox.localToGlobal(Offset.zero, ancestor: rootBox);
      final cardLocal = cardLocalTopLeft & cardBox.size;

      Rect coverLocal;
      final coverCtx = _coverKeys[entry.key]?.currentContext;
      final coverBox = coverCtx?.findRenderObject();
      if (coverBox is RenderBox && coverBox.hasSize && coverBox.attached) {
        coverLocal = MatrixUtils.transformRect(
          coverBox.getTransformTo(rootBox),
          Offset.zero & coverBox.size,
        );
      } else {
        coverLocal = Rect.fromCenter(
          center: cardLocal.center,
          width: math.min(58.0, cardLocal.width * 0.4),
          height: math.min(82.0, cardLocal.height * 0.6),
        );
      }

      final lastPage = widget.lastReadPages[book.bookId];
      final isCompleted = widget.completedIds.contains(book.bookId) ||
          (lastPage != null && book.pageCount > 1 && lastPage >= book.pageCount);

      out[entry.key] = _CardGeometrySnapshot(
        book: book,
        isDownloaded: widget.downloadedIds.contains(book.bookId),
        lastReadPage: lastPage,
        isCompleted: isCompleted,
        isOwned: book.isOwned || book.isFree || widget.isVip,
        cardLocal: cardLocal,
        coverLocal: coverLocal,
        cardGlobal: cardGlobal,
        fromGrid: isGrid,
      );
    }
    return out;
  }

  @override
  void didUpdateWidget(covariant CenteredCatalogGrid oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.books.length != widget.books.length &&
        (_morphItems.isNotEmpty || _awaitingTargetMeasure)) {
      _clearMorphState();
      return;
    }

    if (oldWidget.viewMode != widget.viewMode) {
      final reduceMotion =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduceMotion) {
        _clearMorphState();
        return;
      }

      // Jika sedang berjalan di tengah transisi dan user menekan lagi, reset bersih dulu
      if (_morphCtrl.isAnimating || _awaitingTargetMeasure) {
        _clearMorphState();
      }

      final first = _captureSnapshots(
        books: oldWidget.books,
        isGrid: oldWidget.viewMode == CatalogViewMode.grid,
      );
      if (first.isEmpty) {
        _clearMorphState();
        return;
      }

      final viewportH = MediaQuery.sizeOf(context).height;
      // Saring hanya kartu di sekitar viewport agar 1 frame tahan-gambar ringan & tajam
      final visibleFirst = <String, _CardGeometrySnapshot>{};
      for (final e in first.entries) {
        final g = e.value.cardGlobal;
        if (g.bottom >= -260 && g.top <= viewportH + 340) {
          visibleFirst[e.key] = e.value;
        }
      }

      _pendingFirstSnapshots = visibleFirst.isNotEmpty ? visibleFirst : first;
      _morphedBookIds = _pendingFirstSnapshots.keys.toSet();
      _awaitingTargetMeasure = true;

      final targetIsGrid = widget.viewMode == CatalogViewMode.grid;
      final sourceIsGrid = oldWidget.viewMode == CatalogViewMode.grid;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_awaitingTargetMeasure) return;
        final last = _captureSnapshots(
          books: widget.books,
          isGrid: targetIsGrid,
        );
        if (last.isEmpty) {
          setState(_clearMorphState);
          return;
        }

        final vpH = MediaQuery.sizeOf(context).height;
        final items = <_MorphItemSpec>[];
        final morphedIds = <String>{};

        for (var i = 0; i < widget.books.length; i++) {
          final book = widget.books[i];
          final id = book.bookId;
          final target = last[id];
          if (target == null) continue;

          final src = _pendingFirstSnapshots[id];
          final targetVisible =
              target.cardGlobal.bottom >= -240 && target.cardGlobal.top <= vpH + 320;
          final srcVisible = src != null &&
              src.cardGlobal.bottom >= -240 &&
              src.cardGlobal.top <= vpH + 320;

          if (!targetVisible && !srcVisible) continue;

          // Jika jarak perjalanan terlalu jauh (luar layar), perlakukan sebagai kartu masuk lembut
          final tooFar = src != null &&
              (src.cardLocal.center - target.cardLocal.center).distance >
                  vpH * 1.45;
          final effectiveSrc = tooFar ? null : src;

          // Gelombang stagger halus mengikuti urutan baca agar transisi mengalir seperti air
          final waveIndex = items.length.clamp(0, 12);
          final stagger = (waveIndex * 0.012).clamp(0.0, 0.14);

          // Busur melengkung sangat halus pada lintasan diagonal agar terasa seperti Magic Move
          final dx = effectiveSrc != null
              ? (target.coverLocal.center.dx - effectiveSrc.coverLocal.center.dx)
              : 0.0;
          final arcLift = dx.abs() > 24.0
              ? (dx > 0 ? -8.0 : 8.0) * (dx.abs() / 420.0).clamp(0.35, 1.0)
              : 0.0;

          items.add(
            _MorphItemSpec(
              book: target.book,
              isDownloaded: target.isDownloaded,
              lastReadPage: target.lastReadPage,
              isCompleted: target.isCompleted,
              isOwned: target.isOwned,
              firstCard: effectiveSrc?.cardLocal,
              firstCover: effectiveSrc?.coverLocal,
              lastCard: target.cardLocal,
              lastCover: target.coverLocal,
              fromGrid: sourceIsGrid,
              toGrid: targetIsGrid,
              stagger: stagger,
              arcLift: arcLift,
            ),
          );
          morphedIds.add(id);
          if (items.length >= 18) break;
        }

        if (items.isEmpty) {
          setState(_clearMorphState);
          return;
        }

        setState(() {
          _awaitingTargetMeasure = false;
          _pendingFirstSnapshots = const {};
          _morphItems = items;
          _morphedBookIds = morphedIds;
        });
        _morphCtrl.forward(from: 0.0);
      });
    }
  }

  Widget _wrapSlot(String bookId, Widget child) {
    final hidden = _awaitingTargetMeasure || _morphedBookIds.contains(bookId);
    return KeyedSubtree(
      key: _cardKeyFor(bookId),
      child: Opacity(
        opacity: hidden ? 0.0 : 1.0,
        child: child,
      ),
    );
  }

  Widget _buildMorphCardContent({
    required _MorphItemSpec item,
    required bool asGrid,
  }) {
    if (asGrid) {
      return _CenteredBookGridCard(
        book: item.book,
        isDownloaded: item.isDownloaded,
        lastReadPage: item.lastReadPage,
        isCompleted: item.isCompleted,
        isOwned: item.isOwned,
        onTap: () {},
        hideCover: true,
        hideShell: true,
      );
    }
    return _EditorialBookListCard(
      book: item.book,
      isDownloaded: item.isDownloaded,
      lastReadPage: item.lastReadPage,
      isCompleted: item.isCompleted,
      isOwned: item.isOwned,
      onTap: () {},
      hideCover: true,
      hideShell: true,
    );
  }

  Widget _buildHoldFrameOverlay(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final snap in _pendingFirstSnapshots.values) ...[
            Positioned(
              left: snap.cardLocal.left,
              top: snap.cardLocal.top,
              width: snap.cardLocal.width,
              height: snap.cardLocal.height,
              child: _MorphCardShell(
                dark: dark,
                isExclusive: snap.book.isExclusiveEdition,
                liftFactor: 0.0,
                child: snap.fromGrid
                    ? _CenteredBookGridCard(
                        book: snap.book,
                        isDownloaded: snap.isDownloaded,
                        lastReadPage: snap.lastReadPage,
                        isCompleted: snap.isCompleted,
                        isOwned: snap.isOwned,
                        onTap: () {},
                        hideCover: true,
                        hideShell: true,
                      )
                    : _EditorialBookListCard(
                        book: snap.book,
                        isDownloaded: snap.isDownloaded,
                        lastReadPage: snap.lastReadPage,
                        isCompleted: snap.isCompleted,
                        isOwned: snap.isOwned,
                        onTap: () {},
                        hideCover: true,
                        hideShell: true,
                      ),
              ),
            ),
            Positioned(
              left: snap.coverLocal.left,
              top: snap.coverLocal.top,
              width: snap.coverLocal.width,
              height: snap.coverLocal.height,
              child: FittedBox(
                fit: BoxFit.contain,
                child: BookCoverFrame(
                  book: snap.book,
                  width: 176,
                  height: 248,
                  interactive: false,
                  showPageBlock: false,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveMorphOverlay(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _morphCtrl,
        builder: (context, _) {
          final layers = <Widget>[];

          for (final item in _morphItems) {
            final u = ((_morphCtrl.value - item.stagger) / (1.0 - item.stagger))
                .clamp(0.0, 1.0);
            final t = _morphCurve.transform(u);
            final lift = math.sin(t * math.pi);

            if (item.firstCard == null || item.firstCover == null) {
              // Kartu baru yang baru masuk viewport: luncur naik halus + fade in
              final enterU = ((u - 0.16) / 0.84).clamp(0.0, 1.0);
              final enterT = _morphCurve.transform(enterU);
              final enterOpacity =
                  Curves.easeOut.transform(enterU).clamp(0.0, 1.0);
              final dy = (1.0 - enterT) * 20.0;

              layers.add(
                Positioned(
                  left: item.lastCard.left,
                  top: item.lastCard.top + dy,
                  width: item.lastCard.width,
                  height: item.lastCard.height,
                  child: Opacity(
                    opacity: enterOpacity,
                    child: _MorphCardShell(
                      dark: dark,
                      isExclusive: item.book.isExclusiveEdition,
                      liftFactor: 0.0,
                      child: _buildMorphCardContent(
                        item: item,
                        asGrid: item.toGrid,
                      ),
                    ),
                  ),
                ),
              );
              layers.add(
                Positioned(
                  left: item.lastCover.left,
                  top: item.lastCover.top + dy,
                  width: item.lastCover.width,
                  height: item.lastCover.height,
                  child: Opacity(
                    opacity: enterOpacity,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: BookCoverFrame(
                        book: item.book,
                        width: 176,
                        height: 248,
                        interactive: false,
                        showPageBlock: false,
                      ),
                    ),
                  ),
                ),
              );
              continue;
            }

            final firstCard = item.firstCard!;
            final firstCover = item.firstCover!;
            final cardRect = Rect.lerp(firstCard, item.lastCard, t)!;
            final rawCoverRect = Rect.lerp(firstCover, item.lastCover, t)!;
            final coverRect = rawCoverRect.shift(Offset(0, item.arcLift * lift));

            // Cross-morph teks 2 tahap: teks lama meluruh halus (0..26%),
            // teks baru meluncur masuk bersih tanpa text-wrapping di tengah jalan (26..90%)
            final outOpacity = (1.0 - (u / 0.26)).clamp(0.0, 1.0);
            final inRaw = ((u - 0.26) / 0.64).clamp(0.0, 1.0);
            final inOpacity = Curves.easeOut.transform(inRaw);
            final inSlideY = (1.0 - Curves.easeOutCubic.transform(inRaw)) * 6.0;

            layers.add(
              Positioned(
                left: cardRect.left,
                top: cardRect.top,
                width: cardRect.width,
                height: cardRect.height,
                child: _MorphCardShell(
                  dark: dark,
                  isExclusive: item.book.isExclusiveEdition,
                  liftFactor: lift,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (outOpacity > 0.01)
                        Opacity(
                          opacity: outOpacity,
                          child: OverflowBox(
                            alignment: item.fromGrid
                                ? Alignment.center
                                : AlignmentDirectional.centerStart,
                            minWidth: firstCard.width,
                            maxWidth: firstCard.width,
                            minHeight: firstCard.height,
                            maxHeight: firstCard.height,
                            child: _buildMorphCardContent(
                              item: item,
                              asGrid: item.fromGrid,
                            ),
                          ),
                        ),
                      if (inOpacity > 0.01)
                        Opacity(
                          opacity: inOpacity,
                          child: Transform.translate(
                            offset: Offset(0, inSlideY),
                            child: OverflowBox(
                              alignment: item.toGrid
                                  ? Alignment.center
                                  : AlignmentDirectional.centerStart,
                              minWidth: item.lastCard.width,
                              maxWidth: item.lastCard.width,
                              minHeight: item.lastCard.height,
                              maxHeight: item.lastCard.height,
                              child: _buildMorphCardContent(
                                item: item,
                                asGrid: item.toGrid,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );

            // Sampul kitab tepat di atas bingkainya sendiri (Z-order berpasangan)
            // meluncur bebas & tajam dari Rect lama ke Rect baru
            layers.add(
              Positioned(
                left: coverRect.left,
                top: coverRect.top,
                width: coverRect.width,
                height: coverRect.height,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: BookCoverFrame(
                    book: item.book,
                    width: 176,
                    height: 248,
                    interactive: false,
                    showPageBlock: false,
                  ),
                ),
              ),
            );
          }

          return Stack(
            clipBehavior: Clip.none,
            children: layers,
          );
        },
      ),
    );
  }

  Widget _buildCatalogLayout(BuildContext context) {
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
              clipBehavior: Clip.none,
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
                return _wrapSlot(
                  book.bookId,
                  _EditorialBookListCard(
                    book: book,
                    isDownloaded: downloadedIds.contains(book.bookId),
                    lastReadPage: lastPage,
                    isCompleted: isCompleted,
                    isOwned: book.isOwned || book.isFree || isVip,
                    onTap: () => widget.onTapBook(book),
                    coverKey: _coverKeyFor(book.bookId),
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
                _wrapSlot(
                  books[i].bookId,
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
                      coverKey: _coverKeyFor(books[i].bookId),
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
        clipBehavior: Clip.none,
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
          return _wrapSlot(
            book.bookId,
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
              coverKey: _coverKeyFor(book.bookId),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = _buildCatalogLayout(context);
    final showHold = _awaitingTargetMeasure && _pendingFirstSnapshots.isNotEmpty;
    final showMorph = !_awaitingTargetMeasure && _morphItems.isNotEmpty;

    return Stack(
      key: _rootKey,
      clipBehavior: Clip.none,
      children: [
        layout,
        if (showHold) Positioned.fill(child: _buildHoldFrameOverlay(context)),
        if (showMorph) Positioned.fill(child: _buildActiveMorphOverlay(context)),
      ],
    );
  }
}

/// Bingkai kartu yang mengubah ukuran secara halus saat PowerPoint Morph aktif,
/// dengan garis tepi tetap tajam 1px dan elevasi lembut saat melayang.
class _MorphCardShell extends StatelessWidget {
  const _MorphCardShell({
    required this.dark,
    required this.isExclusive,
    required this.liftFactor,
    required this.child,
  });

  final bool dark;
  final bool isExclusive;
  final double liftFactor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bgColor = isExclusive
        ? OTColors.primaryContainer(dark)
        : OTColors.surface(dark);
    final borderColor =
        isExclusive ? OTColors.accent(dark) : OTColors.border(dark);
    final shadowAlpha = (dark ? 0.24 : 0.08) * liftFactor +
        (isExclusive ? (dark ? 0.22 : 0.06) : 0.0);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: OTRadius.cardBorder,
        border: Border.all(
          color: borderColor,
          width: isExclusive ? 1.5 : 1.0,
        ),
        boxShadow: shadowAlpha > 0.01
            ? [
                BoxShadow(
                  color: OTColors.shadow.withValues(alpha: shadowAlpha),
                  blurRadius: 12 + liftFactor * 14,
                  offset: Offset(0, 4 + liftFactor * 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: OTRadius.cardBorder,
        child: child,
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
    this.coverKey,
    this.hideCover = false,
    this.hideShell = false,
  });

  final MaktabahBook book;
  final bool isDownloaded;
  final int? lastReadPage;
  final bool isCompleted;
  final bool isOwned;
  final VoidCallback onTap;
  final Key? coverKey;
  final bool hideCover;
  final bool hideShell;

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
            decoration: widget.hideShell
                ? null
                : BoxDecoration(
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
                Visibility(
                  visible: !widget.hideCover,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: KeyedSubtree(
                    key: widget.coverKey,
                    child: BookCoverFrame(
                      book: book,
                      width: 58,
                      height: 82,
                      interactive: false,
                      showPageBlock: false,
                    ),
                  ),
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
    this.coverKey,
    this.hideCover = false,
    this.hideShell = false,
  });

  final MaktabahBook book;
  final bool isDownloaded;
  final int? lastReadPage;
  final bool isCompleted;
  final bool isOwned;
  final VoidCallback onTap;
  final Key? coverKey;
  final bool hideCover;
  final bool hideShell;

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
            decoration: widget.hideShell
                ? null
                : BoxDecoration(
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
                    child: Visibility(
                      visible: !widget.hideCover,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: KeyedSubtree(
                          key: widget.coverKey,
                          child: BookCoverFrame(
                            book: book,
                            width: 176,
                            height: 248,
                            interactive: !widget.hideCover,
                          ),
                        ),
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
