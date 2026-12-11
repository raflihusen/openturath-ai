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
/// ledakan mini dan morfosis vektor 4 kotak ↔ 3 baris.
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
              HapticFeedback.mediumImpact();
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
                    const Duration(milliseconds: 520),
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
    // Impuls menyebar mikro di puncak transisi (p = 0.5) selaras animasi ledakan kartu
    final burst = math.sin(p * math.pi);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;

    void drawPiece(
      Rect rect,
      double radius,
      double rotAngle, {
      double opacity = 1.0,
    }) {
      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(rotAngle);
      final pPaint = opacity >= 0.99
          ? paint
          : (Paint()
            ..color = color.withValues(alpha: opacity)
            ..style = PaintingStyle.fill);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: rect.width,
            height: rect.height,
          ),
          Radius.circular(radius),
        ),
        pPaint,
      );
      canvas.restore();
    }

    // Keping 1 -> Bilah atas
    drawPiece(
      Rect.fromLTWH(
        ui.lerpDouble(0.5, 0.5, p)! - burst * 2.2,
        ui.lerpDouble(0.5, 1.2, p)! - burst * 2.4,
        ui.lerpDouble(w * 0.42, w - 1.0, p)!,
        ui.lerpDouble(h * 0.42, 2.5, p)!,
      ),
      ui.lerpDouble(2.0, 1.25, p)!,
      -burst * 0.28,
    );

    // Keping 2 (kanan atas) -> meledak keluar lalu menyatu
    if (p < 0.85) {
      final fade = (1.0 - (p / 0.85)).clamp(0.0, 1.0);
      drawPiece(
        Rect.fromLTWH(
          ui.lerpDouble(w * 0.54, w * 0.34, p)! + burst * 2.8,
          ui.lerpDouble(0.5, 1.2, p)! - burst * 2.0,
          ui.lerpDouble(w * 0.42, w * 0.62, p)!,
          ui.lerpDouble(h * 0.42, 2.5, p)!,
        ),
        ui.lerpDouble(2.0, 1.25, p)!,
        burst * 0.38,
        opacity: fade,
      );
    }

    // Keping 3 -> Bilah tengah
    drawPiece(
      Rect.fromLTWH(
        0.5 - burst * 2.6,
        ui.lerpDouble(h * 0.54, (h - 2.5) / 2, p)! + burst * 1.4,
        ui.lerpDouble(w * 0.42, w - 1.0, p)!,
        ui.lerpDouble(h * 0.42, 2.5, p)!,
      ),
      ui.lerpDouble(2.0, 1.25, p)!,
      burst * 0.22,
    );

    // Keping 4 -> Bilah bawah
    drawPiece(
      Rect.fromLTWH(
        ui.lerpDouble(w * 0.54, 0.5, p)! + burst * 2.4,
        ui.lerpDouble(h * 0.54, h - 3.7, p)! + burst * 2.4,
        ui.lerpDouble(w * 0.42, w - 1.0, p)!,
        ui.lerpDouble(h * 0.42, 2.5, p)!,
      ),
      ui.lerpDouble(2.0, 1.25, p)!,
      -burst * 0.32,
    );
  }

  @override
  bool shouldRepaint(covariant _MorphingGridListPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _BurstReorderDelta {
  const _BurstReorderDelta({
    required this.dx,
    required this.dy,
    required this.sx,
    required this.sy,
    required this.burstX,
    required this.burstY,
    required this.burstRotZ,
    required this.burstRotX,
    required this.burstRotY,
    required this.burstScale,
    required this.stagger,
  });

  final double dx;
  final double dy;
  final double sx;
  final double sy;
  final double burstX;
  final double burstY;
  final double burstRotZ;
  final double burstRotX;
  final double burstRotY;
  final double burstScale;
  final double stagger;
}

/// Katalog kitab Fikih Tahawwulat mendukung mode Grid & Daftar (List) dengan
/// animasi kinetik "Radial Explosion → Chaotic 3D Scatter → Magnetic Snap Reorder":
/// saat berganti tata letak, seluruh kartu kitab meledak menyebar secara organik
/// dalam ruang 3D lalu tertarik kembali secara magnetis membentuk susunan baru.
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
  Map<String, _BurstReorderDelta> _burstDeltas = <String, _BurstReorderDelta>{};
  late final AnimationController _morphCtrl;

  @override
  void initState() {
    super.initState();
    _morphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 880),
    )..value = 1.0;
    _morphCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && _burstDeltas.isNotEmpty) {
        if (mounted) setState(() => _burstDeltas = const {});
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

  /// Hash deterministik halus (0.0 .. 1.0) per kitab dan kanal agar tiap kartu
  /// meledak dengan vektor, rotasi 3D, dan kedalaman acak yang organik.
  static double _organicHash(String id, int salt) {
    var h = 2166136261 ^ (salt * 16777619);
    for (var i = 0; i < id.length; i++) {
      h ^= id.codeUnitAt(i);
      h = (h * 16777619) & 0x7fffffff;
    }
    h ^= (h >> 13);
    h = (h * 1274126177) & 0x7fffffff;
    return ((h ^ (h >> 16)) & 0xffff) / 65535.0;
  }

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
        _burstDeltas = const {};
        _morphCtrl.value = 1.0;
        return;
      }
      // FIRST: rekam koordinat seluruh kartu sebelum ledakan
      _firstRects = _measureMountedRects();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _firstRects.isEmpty) return;
        // LAST: ukur koordinat tujuan, hitung episentrum ledakan + vektor 3D
        final lastRects = _measureMountedRects();
        if (lastRects.isEmpty) return;

        var sumX = 0.0;
        var sumY = 0.0;
        var count = 0;
        for (final r in _firstRects.values) {
          sumX += r.center.dx;
          sumY += r.center.dy;
          count++;
        }
        final epiX = count > 0 ? sumX / count : 0.0;
        final epiY = count > 0 ? sumY / count : 0.0;

        final deltas = <String, _BurstReorderDelta>{};
        var idx = 0;
        for (final entry in lastRects.entries) {
          final id = entry.key;
          final first = _firstRects[id];
          final last = entry.value;
          if (last.width <= 0 || last.height <= 0) continue;

          final dx = first != null
              ? (first.center.dx - last.center.dx).clamp(-620.0, 620.0)
              : 0.0;
          final dy = first != null
              ? (first.center.dy - last.center.dy).clamp(-680.0, 680.0)
              : 0.0;
          final sx = first != null
              ? (first.width / last.width).clamp(0.45, 2.2)
              : 0.9;
          final sy = first != null
              ? (first.height / last.height).clamp(0.45, 2.2)
              : 0.9;

          // Arah ledakan radial dari episentrum + jitter acak organik (gaya timeline meledak)
          final srcCenter = first?.center ?? last.center;
          final h1 = _organicHash(id, 11);
          final h2 = _organicHash(id, 29);
          final h3 = _organicHash(id, 47);
          final h4 = _organicHash(id, 71);
          final h5 = _organicHash(id, 97);
          final h6 = _organicHash(id, 131);

          final baseAngle = math.atan2(
            srcCenter.dy - epiY + (h6 - 0.5) * 48.0,
            srcCenter.dx - epiX + (h1 - 0.5) * 48.0,
          );
          final chaosAngle = baseAngle + (h2 - 0.5) * 1.15;
          final burstMag = 125.0 + h1 * 195.0;
          final burstX = math.cos(chaosAngle) * burstMag;
          final burstY = math.sin(chaosAngle) * burstMag * 0.84;

          final burstRotZ = (h3 * 2.0 - 1.0) * 0.44; // ±25 derajat
          final burstRotX = (h4 * 2.0 - 1.0) * 0.52; // pitch 3D
          final burstRotY = (h5 * 2.0 - 1.0) * 0.58; // yaw 3D
          final burstScale = 0.72 + h6 * 0.42; // kedalaman kamera (0.72x .. 1.14x)
          final stagger = ((idx.clamp(0, 14) * 0.014) + h2 * 0.05).clamp(0.0, 0.22);

          deltas[id] = _BurstReorderDelta(
            dx: dx,
            dy: dy,
            sx: sx,
            sy: sy,
            burstX: burstX,
            burstY: burstY,
            burstRotZ: burstRotZ,
            burstRotX: burstRotX,
            burstRotY: burstRotY,
            burstScale: burstScale,
            stagger: stagger,
          );
          idx++;
        }
        _firstRects = const {};
        if (deltas.isEmpty) return;
        setState(() => _burstDeltas = deltas);
        _morphCtrl.forward(from: 0.0);
      });
    }
  }

  /// Envelope 3-fase: Antisipasi mikro -> Ledakan cepat -> Tarikan magnetis dengan lock-in elastis.
  static double _burstEnvelope(double u) {
    if (u <= 0.0 || u >= 1.0) return 0.0;
    if (u < 0.08) {
      // Tarik napas kompresi mikro sebelum meledak
      return -0.08 * math.sin((u / 0.08) * (math.pi / 2));
    }
    if (u < 0.36) {
      // Detonasi cepat keluar secara dramatis
      final p = (u - 0.08) / 0.28;
      return Curves.easeOutExpo.transform(p);
    }
    // Fase penyusunan kembali secara magnetis dengan sedikit elastic settle
    final p = (u - 0.36) / 0.64;
    final decay = 1.0 - Curves.easeInOutCubicEmphasized.transform(p);
    final microSnap = -0.045 * math.sin(p * math.pi * 2.0) * (1.0 - p);
    return (decay + microSnap).clamp(-0.08, 1.05);
  }

  Widget _wrapMorph(String bookId, int index, Widget child) {
    final delta = _burstDeltas[bookId];
    final key = _keyFor(bookId);
    if (delta == null) {
      return KeyedSubtree(key: key, child: child);
    }
    return KeyedSubtree(
      key: key,
      child: AnimatedBuilder(
        animation: _morphCtrl,
        child: child,
        builder: (context, builtChild) {
          final u = ((_morphCtrl.value - delta.stagger) / (1.0 - delta.stagger))
              .clamp(0.0, 1.0);
          final burstEnv = _burstEnvelope(u);

          // Perpindahan dari koordinat lama -> baru terjadi terutama saat kartu melayang
          final travelRaw = ((u - 0.14) / 0.78).clamp(0.0, 1.0);
          final travelT = Curves.easeInOutCubicEmphasized.transform(travelRaw);
          final invTravel = 1.0 - travelT;

          final tx = delta.dx * invTravel + delta.burstX * burstEnv;
          final ty = delta.dy * invTravel + delta.burstY * burstEnv;

          final baseSx = ui.lerpDouble(delta.sx, 1.0, travelT)!;
          final baseSy = ui.lerpDouble(delta.sy, 1.0, travelT)!;
          final airFactor = burstEnv.clamp(0.0, 1.0);
          final depthScale = ui.lerpDouble(1.0, delta.burstScale, airFactor)!;

          // Sentuhan micro-overshoot skala saat kartu mengunci ke slot akhirnya
          final lockPulse = u > 0.82
              ? 1.0 + 0.025 * math.sin(((u - 0.82) / 0.18) * math.pi)
              : 1.0;

          final m = Matrix4.identity()
            ..setEntry(3, 2, 0.0014)
            ..translateByDouble(tx, ty, 0.0, 1.0)
            ..rotateX(delta.burstRotX * burstEnv)
            ..rotateY(delta.burstRotY * burstEnv)
            ..rotateZ(delta.burstRotZ * burstEnv)
            ..scaleByDouble(
              baseSx * depthScale * lockPulse,
              baseSy * depthScale * lockPulse,
              1.0,
              1.0,
            );

          return Transform(
            alignment: Alignment.center,
            transform: m,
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
