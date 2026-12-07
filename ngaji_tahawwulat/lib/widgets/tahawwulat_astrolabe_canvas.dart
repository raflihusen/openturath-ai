import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';

typedef TahawwulatAstrolabeCanvas = TahawwulatPuzzleCodexCanvas;

/// Panggung Motion Graphic Editorial untuk halaman Masuk Maktabah Fikih Tahawwulat:
/// Sepenuhnya otonom tanpa melacak gerakan kursor — menampilkan arsitektur gerbang
/// pustaka (mihrab & rak kodeks berlapis), medan titik konsentris tenang, lambang
/// 3 jilid simetris dengan gerak napas halus, serta sapuan cahaya terarah.
class TahawwulatPuzzleCodexCanvas extends StatefulWidget {
  const TahawwulatPuzzleCodexCanvas({super.key, this.compact = false});

  final bool compact;

  @override
  State<TahawwulatPuzzleCodexCanvas> createState() =>
      _TahawwulatPuzzleCodexCanvasState();
}

class _TahawwulatPuzzleCodexCanvasState
    extends State<TahawwulatPuzzleCodexCanvas> with SingleTickerProviderStateMixin {
  late final AnimationController _waveCtrl;

  static const _wavePeriod = Duration(milliseconds: 8000);

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(vsync: this, duration: _wavePeriod);
  }

  bool get _underTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnim =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || _underTest;
    if (disableAnim) {
      _waveCtrl.stop();
      _waveCtrl.value = 0.25;
    } else if (!_waveCtrl.isAnimating) {
      _waveCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _waveCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || _underTest;
    return AnimatedBuilder(
      animation: _waveCtrl,
      builder: (context, _) {
        return CustomPaint(
          painter: _MaktabahMotionPainter(
            phase: still ? 0.25 : _waveCtrl.value,
            compact: widget.compact,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _MaktabahMotionPainter extends CustomPainter {
  _MaktabahMotionPainter({
    required this.phase,
    required this.compact,
  });

  final double phase;
  final bool compact;

  static const Color _ink = OTColors.onHero;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final cx = w * 0.5;
    final cy = compact ? h * 0.49 : h * 0.39;
    const tau = math.pi * 2.0;
    final theta = phase * tau;

    // 1. Kisi arsitektural maktabah simetris (tiang lengkung & rak kodeks redup di latar)
    final shelfPaint = Paint()
      ..color = _ink.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final outerHalf = math.min(w * 0.44, compact ? 150.0 : 250.0);
    for (final ratio in [1.0, 0.78]) {
      final dx = outerHalf * ratio;
      final archTop = cy - dx * 0.92;
      final archPath = Path()
        ..moveTo(cx - dx, h * 0.92)
        ..lineTo(cx - dx, cy - dx * 0.15)
        ..cubicTo(
          cx - dx,
          cy - dx * 0.58,
          cx - dx * 0.45,
          archTop + dx * 0.18,
          cx,
          archTop,
        )
        ..cubicTo(
          cx + dx * 0.45,
          archTop + dx * 0.18,
          cx + dx,
          cy - dx * 0.58,
          cx + dx,
          cy - dx * 0.15,
        )
        ..lineTo(cx + dx, h * 0.92);
      canvas.drawPath(archPath, shelfPaint);
    }

    // 2. Medan titik gelombang konsentris otonom
    final gap = compact ? 24.0 : 30.0;
    final rMax = math.sqrt(w * w + h * h) * 0.62;
    final dotPaint = Paint()..isAntiAlias = true;
    final emblemRadius = math.min(w, h) * (compact ? 0.35 : 0.25);

    for (var k = 3; k * gap < rMax; k++) {
      final ringR = k * gap;
      if (ringR < emblemRadius * 0.90) continue;
      final count = math.max(12, ((tau * ringR) / gap).round());
      final angleStep = tau / count;
      final stagger = k.isOdd ? angleStep * 0.5 : 0.0;
      final waveVal = 0.5 + 0.5 * math.sin(ringR * 0.022 - theta);
      final edgeFade = (1.0 - (ringR / rMax)).clamp(0.0, 1.0);
      final innerClear =
          ((ringR - emblemRadius * 0.90) / (gap * 2.2)).clamp(0.0, 1.0);
      final alpha = (0.03 + 0.12 * waveVal) * edgeFade * innerClear;
      if (alpha <= 0.008) continue;

      final dotR = (compact ? 1.0 : 1.25) + waveVal * 0.7;
      dotPaint.color = _ink.withValues(alpha: alpha);

      for (var j = 0; j < count; j++) {
        final a = j * angleStep + stagger;
        final dx = cx + math.cos(a) * ringR;
        final dy = cy + math.sin(a) * ringR;
        if (dx < -4 || dx > w + 4 || dy < -4 || dy > h + 4) continue;
        canvas.drawCircle(Offset(dx, dy), dotR, dotPaint);
      }
    }

    // 3. Partikel cahaya naik perlahan di dalam gerbang maktabah
    final motePaint = Paint()..isAntiAlias = true;
    for (var m = 0; m < 10; m++) {
      final progress = (phase + m * 0.1) % 1.0;
      final mx = cx + math.sin(m * 1.9 + progress * 2.2) * (emblemRadius * 1.15);
      final my = cy + emblemRadius * 1.05 - progress * (emblemRadius * 2.1);
      final mAlpha = math.sin(progress * math.pi) * 0.22;
      if (mAlpha > 0.01) {
        motePaint.color = _ink.withValues(alpha: mAlpha);
        canvas.drawCircle(Offset(mx, my), compact ? 1.2 : 1.6, motePaint);
      }
    }

    // 4. Halo radial tenang di balik emblem utama
    final haloR = math.min(w, h) * (compact ? 0.44 : 0.36);
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          _ink.withValues(alpha: 0.11 + 0.03 * math.sin(theta)),
          _ink.withValues(alpha: 0.03),
          Colors.transparent,
        ],
        stops: const [0.0, 0.54, 1.0],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: haloR));
    canvas.drawCircle(Offset(cx, cy), haloR, haloPaint);

    // 5. Emblem Maktabah simetris 3 jilid (selaras SVG 128x128 terbaru) tanpa rotasi kursor
    final markSpan = math.min(w, h) * (compact ? 0.72 : 0.56);
    final scale = markSpan / 128.0;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(scale);
    canvas.translate(-64.0, -64.0);

    final solidPaint = Paint()
      ..color = _ink
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // 5a. Gerbang Mihrab simetris + sapuan cahaya lembut
    final archPath = _archPortalPath();
    canvas.drawPath(archPath, solidPaint);

    final sweepLine = _archSpinePath();
    final metrics = sweepLine.computeMetrics().toList();
    if (metrics.isNotEmpty) {
      final metric = metrics.first;
      const sweepLen = 0.24;
      final head = phase * (1.0 + sweepLen);
      final startD = ((head - sweepLen) * metric.length).clamp(0.0, metric.length);
      final endD = (head * metric.length).clamp(0.0, metric.length);
      if (endD > startD) {
        canvas.drawPath(
          metric.extractPath(startD, endD),
          Paint()
            ..color = _ink.withValues(alpha: 0.32)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7.6
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
        );
      }
    }

    // 5b. Tiga jilid tersusun simetris dengan gerak napas halus terpisah
    final volSpecs = <(Path, double)>[
      (_vol3Path(), 0.0),
      (_vol2Path(), 0.7),
    ];
    for (final (path, lag) in volSpecs) {
      final lift = math.sin(theta - lag) * 0.65;
      canvas.save();
      canvas.translate(0, lift);
      canvas.drawPath(path, solidPaint);
      canvas.restore();
    }

    final topLift = math.sin(theta - 1.4) * 1.1 - 0.35;
    canvas.save();
    canvas.translate(0, topLift);
    canvas.drawPath(_topDiamondPath(), solidPaint);
    canvas.drawPath(_vol1Path(), solidPaint);
    canvas.restore();

    canvas.restore();
  }

  static Path _archPortalPath() {
    return Path()
      ..moveTo(64.0, 10.0)
      ..lineTo(30.0, 30.0)
      ..cubicTo(20.5, 35.8, 17.0, 43.8, 17.0, 56.0)
      ..lineTo(17.0, 108.0)
      ..lineTo(25.0, 108.0)
      ..lineTo(25.0, 56.0)
      ..cubicTo(25.0, 46.8, 27.5, 41.0, 34.5, 36.8)
      ..lineTo(64.0, 19.5)
      ..lineTo(93.5, 36.8)
      ..cubicTo(100.5, 41.0, 103.0, 46.8, 103.0, 56.0)
      ..lineTo(103.0, 108.0)
      ..lineTo(111.0, 108.0)
      ..lineTo(111.0, 56.0)
      ..cubicTo(111.0, 43.8, 107.5, 35.8, 98.0, 30.0)
      ..close();
  }

  static Path _archSpinePath() {
    return Path()
      ..moveTo(21.0, 108.0)
      ..lineTo(21.0, 56.0)
      ..cubicTo(21.0, 45.3, 24.0, 38.4, 32.25, 33.4)
      ..lineTo(64.0, 14.75)
      ..lineTo(95.75, 33.4)
      ..cubicTo(104.0, 38.4, 107.0, 45.3, 107.0, 56.0)
      ..lineTo(107.0, 108.0);
  }

  static Path _topDiamondPath() {
    return Path()
      ..moveTo(64.0, 30.0)
      ..lineTo(93.0, 46.0)
      ..lineTo(64.0, 62.0)
      ..lineTo(35.0, 46.0)
      ..close();
  }

  static Path _volLayer(double yTopMid, double yBotMid) {
    const dyEdge = 17.5;
    final yEdgeTop = yTopMid - dyEdge;
    final yEdgeBot = yBotMid - dyEdge;
    return Path()
      ..moveTo(35.0, yEdgeTop)
      ..cubicTo(32.2, yEdgeTop + 3.0, 32.2, yEdgeBot - 3.0, 35.0, yEdgeBot)
      ..lineTo(64.0, yBotMid)
      ..lineTo(93.0, yEdgeBot)
      ..cubicTo(91.2, yEdgeBot - 2.8, 91.2, yEdgeTop + 4.6, 93.0, yEdgeTop + 1.8)
      ..lineTo(64.0, yTopMid)
      ..close();
  }

  static Path _vol1Path() => _volLayer(66.5, 77.0);
  static Path _vol2Path() => _volLayer(82.0, 92.5);
  static Path _vol3Path() => _volLayer(97.5, 108.0);

  @override
  bool shouldRepaint(_MaktabahMotionPainter old) =>
      old.phase != phase || old.compact != compact;
}
