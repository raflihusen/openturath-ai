import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';

/// Panggung visual animasi Maktabah yang hidup dan elegan untuk halaman Masuk.
/// Menampilkan tiga kolom sampul kitab asli Fikih Tahawwulat yang mengalir
/// berlawanan arah secara halus dalam perspektif arsitektural, dipadukan
/// cahaya ambient dan partikel lembut tanpa gangguan kursor.
class MaktabahShowcaseCanvas extends StatefulWidget {
  const MaktabahShowcaseCanvas({super.key, this.compact = false});

  final bool compact;

  @override
  State<MaktabahShowcaseCanvas> createState() => _MaktabahShowcaseCanvasState();
}

class _MaktabahShowcaseCanvasState extends State<MaktabahShowcaseCanvas>
    with SingleTickerProviderStateMixin {
  static const List<List<String>> _desktopColumns = [
    [
      'syarh_al_usus',
      'al_marsad_an_nabawi_1',
      'al_iqlid',
      'al_ihathah_wal_ihtiyath',
      'al_abniyah_al_fikriyah',
      'manhaj_as_salamah',
    ],
    [
      'al_usus_wal_munthalaqat',
      'dawair_al_iadah',
      'al_marsad_an_nabawi_2',
      'al_watsiqah',
      'fash_al_aqiq',
      'dalil_al_murid_as_salik',
    ],
    [
      'al_marsad_an_nabawi_3',
      'al_hujaj_al_bayyinat',
      'risalah_syakhshiyah',
      'syurut_al_ittishaf',
      'al_marsad_an_nabawi_4',
      'salamah_ad_darain',
    ],
  ];

  static const List<List<String>> _mobileRows = [
    [
      'syarh_al_usus',
      'al_usus_wal_munthalaqat',
      'al_iqlid',
      'dawair_al_iadah',
      'al_marsad_an_nabawi_1',
      'al_ihathah_wal_ihtiyath',
    ],
    [
      'al_marsad_an_nabawi_2',
      'al_watsiqah',
      'fash_al_aqiq',
      'al_hujaj_al_bayyinat',
      'risalah_syakhshiyah',
      'manhaj_as_salamah',
    ],
  ];

  late final AnimationController _ctrl;

  bool get _underTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 38),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnim =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || _underTest;
    if (disableAnim) {
      _ctrl.stop();
      _ctrl.value = 0.18;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || _underTest;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = still ? 0.18 : _ctrl.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Latar gelap bertekstur cahaya lembut bernapas
            CustomPaint(
              painter: _MaktabahAmbientPainter(phase: t),
            ),
            // Dinding kitab bergerak mulus
            if (widget.compact)
              _buildMobileMarquee(t)
            else
              _buildDesktopGalleryWall(t),
            // Lapisan partikel cahaya tipis untuk kesan hidup dan tenang
            CustomPaint(
              painter: _AmbientMotesPainter(phase: t, compact: widget.compact),
            ),
            // Vignette pinggiran halus agar fokus menyatu dengan bingkai gelap
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.15),
                  radius: 1.05,
                  colors: [
                    Colors.transparent,
                    OTColors.brandHero.withValues(alpha: 0.42),
                    OTColors.brandHero.withValues(alpha: 0.86),
                  ],
                  stops: const [0.35, 0.78, 1.0],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDesktopGalleryWall(double t) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stageW = constraints.maxWidth;
        final stageH = constraints.maxHeight;
        const colGap = OTSpacing.base;
        final usableW = (stageW + 48).clamp(280.0, 960.0);
        final cardW = ((usableW - colGap * 2) / 3).clamp(112.0, 178.0);
        final cardH = cardW * 1.42;
        const itemSpacing = OTSpacing.base;
        final itemPitch = cardH + itemSpacing;

        return ClipRect(
          child: OverflowBox(
            maxWidth: usableW + 80,
            maxHeight: stageH + itemPitch * 2,
            child: Transform.rotate(
              angle: -0.075,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var colIdx = 0;
                      colIdx < _desktopColumns.length;
                      colIdx++) ...[
                    if (colIdx > 0) const SizedBox(width: colGap),
                    _DriftingBookColumn(
                      bookIds: _desktopColumns[colIdx],
                      cardW: cardW,
                      cardH: cardH,
                      spacing: itemSpacing,
                      phase: t,
                      downward: colIdx == 1,
                      speedFactor: colIdx == 1 ? 1.0 : (colIdx == 0 ? 1.0 : 1.0),
                      phaseOffset: colIdx * 0.27,
                      centerEmphasis: colIdx == 1,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileMarquee(double t) {
    const cardW = 58.0;
    const cardH = 82.0;
    const gap = OTSpacing.sm;

    return ClipRect(
      child: OverflowBox(
        maxHeight: cardH * 2 + gap + 32,
        child: Transform.rotate(
          angle: -0.04,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var rowIdx = 0; rowIdx < _mobileRows.length; rowIdx++) ...[
                if (rowIdx > 0) const SizedBox(height: gap),
                _DriftingBookRow(
                  bookIds: _mobileRows[rowIdx],
                  cardW: cardW,
                  cardH: cardH,
                  spacing: gap,
                  phase: t,
                  reverse: rowIdx == 1,
                  phaseOffset: rowIdx * 0.33,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DriftingBookColumn extends StatelessWidget {
  const _DriftingBookColumn({
    required this.bookIds,
    required this.cardW,
    required this.cardH,
    required this.spacing,
    required this.phase,
    required this.downward,
    required this.speedFactor,
    required this.phaseOffset,
    required this.centerEmphasis,
  });

  final List<String> bookIds;
  final double cardW;
  final double cardH;
  final double spacing;
  final double phase;
  final bool downward;
  final double speedFactor;
  final double phaseOffset;
  final bool centerEmphasis;

  @override
  Widget build(BuildContext context) {
    final unitH = (cardH + spacing) * bookIds.length;
    final p = (phase * speedFactor + phaseOffset) % 1.0;
    final dy = downward ? (-unitH + p * unitH) : (-p * unitH);
    final repeated = [...bookIds, ...bookIds];

    return SizedBox(
      width: cardW,
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Opacity(
          opacity: centerEmphasis ? 0.94 : 0.76,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final id in repeated) ...[
                _ShowcaseCoverTile(bookId: id, width: cardW, height: cardH),
                SizedBox(height: spacing),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DriftingBookRow extends StatelessWidget {
  const _DriftingBookRow({
    required this.bookIds,
    required this.cardW,
    required this.cardH,
    required this.spacing,
    required this.phase,
    required this.reverse,
    required this.phaseOffset,
  });

  final List<String> bookIds;
  final double cardW;
  final double cardH;
  final double spacing;
  final double phase;
  final bool reverse;
  final double phaseOffset;

  @override
  Widget build(BuildContext context) {
    final unitW = (cardW + spacing) * bookIds.length;
    final p = (phase + phaseOffset) % 1.0;
    final dx = reverse ? (-unitW + p * unitW) : (-p * unitW);
    final repeated = [...bookIds, ...bookIds, ...bookIds];

    return SizedBox(
      height: cardH,
      child: OverflowBox(
        alignment: Alignment.centerLeft,
        maxWidth: unitW * 3,
        child: Transform.translate(
          offset: Offset(dx, 0),
          child: Opacity(
            opacity: 0.78,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in repeated) ...[
                  _ShowcaseCoverTile(bookId: id, width: cardW, height: cardH),
                  SizedBox(width: spacing),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShowcaseCoverTile extends StatelessWidget {
  const _ShowcaseCoverTile({
    required this.bookId,
    required this.width,
    required this.height,
  });

  final String bookId;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: OTColors.surfaceDark,
        borderRadius: OTRadius.inputBorder,
        border: Border.all(
          color: OTColors.onHero.withValues(alpha: 0.16),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: OTColors.shadow.withValues(alpha: 0.42),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: OTRadius.inputBorder,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/covers/$bookId.webp',
              fit: BoxFit.cover,
              cacheWidth: (width * 2).round(),
              errorBuilder: (_, __, ___) => ColoredBox(
                color: OTColors.surfaceSubtleDark,
                child: Icon(
                  Icons.menu_book_rounded,
                  color: OTColors.onHero.withValues(alpha: 0.3),
                ),
              ),
            ),
            // Kilau tepi jilid halus
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.transparent,
                      OTColors.shadow.withValues(alpha: 0.28),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MaktabahAmbientPainter extends CustomPainter {
  const _MaktabahAmbientPainter({required this.phase});

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final breathe = 0.5 + 0.5 * math.sin(phase * math.pi * 4);
    final center = Offset(
      size.width * (0.48 + 0.04 * math.cos(phase * math.pi * 2)),
      size.height * (0.34 + 0.03 * math.sin(phase * math.pi * 2)),
    );
    final radius = math.max(size.width, size.height) * 0.72;
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          OTColors.onHero.withValues(alpha: 0.09 + 0.03 * breathe),
          OTColors.onHero.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, glow);
  }

  @override
  bool shouldRepaint(covariant _MaktabahAmbientPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

class _AmbientMotesPainter extends CustomPainter {
  const _AmbientMotesPainter({required this.phase, required this.compact});

  final double phase;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final count = compact ? 10 : 22;
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < count; i++) {
      final seed = (i + 1) * 0.61803398875;
      final baseX = (seed * 7.3) % 1.0;
      final baseY = (seed * 13.7) % 1.0;
      final y = (baseY - phase * (0.8 + (i % 3) * 0.25)) % 1.0;
      final driftX =
          baseX + 0.018 * math.sin((phase * 2 + seed) * math.pi * 2);
      final twinkle = 0.35 +
          0.65 * (0.5 + 0.5 * math.sin((phase * 6 + seed * 10) * math.pi * 2));
      final r = compact ? 1.2 : (1.1 + (i % 3) * 0.65);
      paint.color = OTColors.onHero.withValues(alpha: 0.14 * twinkle);
      canvas.drawCircle(
        Offset(driftX * size.width, y * size.height),
        r,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientMotesPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.compact != compact;
}
