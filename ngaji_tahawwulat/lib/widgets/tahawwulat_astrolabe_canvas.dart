import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';

typedef TahawwulatAstrolabeCanvas = TahawwulatPuzzleCodexCanvas;

/// Panggung Motion Graphic Editorial untuk halaman Masuk Maktabah Fikih Tahawwulat:
/// 1) Medan gelombang titik konsentris tenang (selaras bahasa gerak `openturath.id`).
/// 2) Lambang resmi Gerbang Mihrab + 4 susunan kitab solid (identik 1:1 dengan SVG,
///    tanpa stroke abu-abu bertumpuk) dengan gerak napas halus per jilid.
/// 3) Sapuan cahaya presisi menyusuri puncak lengkung mihrab serta paralaks kursor lembut.
class TahawwulatPuzzleCodexCanvas extends StatefulWidget {
  const TahawwulatPuzzleCodexCanvas({super.key, this.compact = false});

  final bool compact;

  @override
  State<TahawwulatPuzzleCodexCanvas> createState() =>
      _TahawwulatPuzzleCodexCanvasState();
}

class _TahawwulatPuzzleCodexCanvasState
    extends State<TahawwulatPuzzleCodexCanvas> with TickerProviderStateMixin {
  late final AnimationController _waveCtrl;
  late final AnimationController _tiltCtrl;

  Offset _targetTilt = Offset.zero;
  Offset _currentTilt = Offset.zero;
  Offset _fromTilt = Offset.zero;

  static const _wavePeriod = Duration(milliseconds: 6400);

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(vsync: this, duration: _wavePeriod);
    _tiltCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_tiltCtrl.value);
        _currentTilt = Offset.lerp(_fromTilt, _targetTilt, t) ?? _targetTilt;
      });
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
    _tiltCtrl.dispose();
    super.dispose();
  }

  void _onHover(PointerEvent e, BoxConstraints box) {
    final w = math.max(1.0, box.maxWidth);
    final h = math.max(1.0, box.maxHeight);
    final nx = ((e.localPosition.dx / w) - 0.5).clamp(-0.5, 0.5) * 2.0;
    final ny = ((e.localPosition.dy / h) - 0.5).clamp(-0.5, 0.5) * 2.0;
    _fromTilt = _currentTilt;
    _targetTilt = Offset(nx, ny);
    _tiltCtrl.forward(from: 0);
  }

  void _onHoverExit(PointerEvent _) {
    _fromTilt = _currentTilt;
    _targetTilt = Offset.zero;
    _tiltCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final still =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || _underTest;
    return LayoutBuilder(
      builder: (context, constraints) {
        return MouseRegion(
          onHover: (e) => _onHover(e, constraints),
          onExit: _onHoverExit,
          child: AnimatedBuilder(
            animation: Listenable.merge([_waveCtrl, _tiltCtrl]),
            builder: (context, _) {
              return CustomPaint(
                painter: _MaktabahMotionPainter(
                  phase: still ? 0.25 : _waveCtrl.value,
                  tilt: _currentTilt,
                  compact: widget.compact,
                ),
                size: Size.infinite,
              );
            },
          ),
        );
      },
    );
  }
}

class _MaktabahMotionPainter extends CustomPainter {
  _MaktabahMotionPainter({
    required this.phase,
    required this.tilt,
    required this.compact,
  });

  final double phase;
  final Offset tilt;
  final bool compact;

  static const Color _ink = OTColors.onHero;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final cx = w * 0.5 + tilt.dx * 10.0;
    final cy = (compact ? h * 0.50 : h * 0.39) + tilt.dy * 8.0;
    const tau = math.pi * 2.0;
    final theta = phase * tau;

    // 1. Medan titik gelombang konsentris (selaras DNA gerak OpenTurath AI)
    final gap = compact ? 22.0 : 28.0;
    final rMax = math.sqrt(w * w + h * h) * 0.65;
    final dotPaint = Paint()..isAntiAlias = true;
    final emblemRadius = math.min(w, h) * (compact ? 0.34 : 0.24);

    for (var k = 3; k * gap < rMax; k++) {
      final ringR = k * gap;
      if (ringR < emblemRadius * 0.88) continue;
      final count = math.max(12, ((tau * ringR) / gap).round());
      final angleStep = tau / count;
      final stagger = k.isOdd ? angleStep * 0.5 : 0.0;
      final waveVal = 0.5 + 0.5 * math.sin(ringR * 0.024 - theta);
      final edgeFade = (1.0 - (ringR / rMax)).clamp(0.0, 1.0);
      final innerClear =
          ((ringR - emblemRadius * 0.88) / (gap * 2.2)).clamp(0.0, 1.0);
      final alpha = (0.04 + 0.16 * waveVal) * edgeFade * innerClear;
      if (alpha <= 0.008) continue;

      final dotR = (compact ? 1.05 : 1.35) + waveVal * 0.85;
      dotPaint.color = _ink.withValues(alpha: alpha);

      for (var j = 0; j < count; j++) {
        final a = j * angleStep + stagger;
        final dx = cx + math.cos(a) * ringR;
        final dy = cy + math.sin(a) * ringR;
        if (dx < -4 || dx > w + 4 || dy < -4 || dy > h + 4) continue;
        canvas.drawCircle(Offset(dx, dy), dotR, dotPaint);
      }
    }

    // 2. Halo radial lembut di balik emblem agar siluet utama berdiri tegas
    final haloR = math.min(w, h) * (compact ? 0.42 : 0.34);
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          _ink.withValues(alpha: 0.10),
          _ink.withValues(alpha: 0.03),
          Colors.transparent,
        ],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: haloR));
    canvas.drawCircle(Offset(cx, cy), haloR, haloPaint);

    // 3. Emblem Maktabah solid murni 1:1 (tanpa garis tepi abu-abu)
    final markSpan = math.min(w, h) * (compact ? 0.64 : 0.48);
    final scale = markSpan / 128.0;

    canvas.save();
    canvas.translate(cx, cy);
    final perspective = Matrix4.identity()
      ..setEntry(3, 2, 0.0010)
      ..rotateY(tilt.dx * 0.11 + math.sin(theta) * 0.025)
      ..rotateX(-tilt.dy * 0.08 + math.cos(theta) * 0.018);
    canvas.transform(perspective.storage);
    canvas.scale(scale);
    canvas.translate(-64.0, -64.0);

    final solidPaint = Paint()
      ..color = _ink
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // 3a. Gerbang Mihrab Runcing Solid + sapuan cahaya halus sepanjang garis tengah
    final archPath = _archPortalPath();
    canvas.drawPath(archPath, solidPaint);

    final sweepLine = _archSpinePath();
    final metrics = sweepLine.computeMetrics().toList();
    if (metrics.isNotEmpty) {
      final metric = metrics.first;
      const sweepLen = 0.28;
      final head = phase * (1.0 + sweepLen);
      final startD = ((head - sweepLen) * metric.length).clamp(0.0, metric.length);
      final endD = (head * metric.length).clamp(0.0, metric.length);
      if (endD > startD) {
        canvas.drawPath(
          metric.extractPath(startD, endD),
          Paint()
            ..color = _ink.withValues(alpha: 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8.4
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5),
        );
      }
    }

    // 3b. 4 Jilid Kitab Solid tersusun dengan gerak napas bertahap sangat halus
    final volSpecs = <(Path, double)>[
      (_vol4Path(), 0.0),
      (_vol3Path(), 0.55),
      (_vol2Path(), 1.10),
    ];
    for (final (path, lag) in volSpecs) {
      final lift = math.sin(theta - lag) * 0.55;
      canvas.save();
      canvas.translate(0, lift);
      canvas.drawPath(path, solidPaint);
      canvas.restore();
    }

    // Jilid puncak + sampul atas (Fikih Tahawwulat) bernapas selaras
    final topLift = math.sin(theta - 1.65) * 1.15 - 0.6;
    canvas.save();
    canvas.translate(0, topLift);
    canvas.drawPath(_topDiamondPath(), solidPaint);
    canvas.drawPath(_vol1Path(), solidPaint);
    canvas.restore();

    canvas.restore();
  }

  static Path _archPortalPath() {
    return Path()
      ..moveTo(64.0, 21.85)
      ..lineTo(42.0, 35.4)
      ..cubicTo(33.4, 40.7, 29.5, 47.4, 29.5, 57.6)
      ..lineTo(29.5, 95.5)
      ..lineTo(35.4, 95.5)
      ..lineTo(35.4, 57.6)
      ..cubicTo(35.4, 49.0, 38.6, 43.9, 45.6, 39.6)
      ..lineTo(64.0, 28.75)
      ..lineTo(82.4, 39.6)
      ..cubicTo(89.4, 43.9, 92.5, 49.0, 92.5, 57.6)
      ..lineTo(92.5, 95.5)
      ..lineTo(98.4, 95.5)
      ..lineTo(98.4, 57.6)
      ..cubicTo(98.4, 47.4, 94.5, 40.7, 85.9, 35.4)
      ..close();
  }

  static Path _archSpinePath() {
    return Path()
      ..moveTo(32.45, 95.5)
      ..lineTo(32.45, 57.6)
      ..cubicTo(32.45, 48.2, 36.0, 42.3, 43.8, 37.5)
      ..lineTo(64.0, 25.3)
      ..lineTo(84.2, 37.5)
      ..cubicTo(92.0, 42.3, 95.45, 48.2, 95.45, 57.6)
      ..lineTo(95.45, 95.5);
  }

  static Path _topDiamondPath() {
    return Path()
      ..moveTo(64.0, 37.0)
      ..lineTo(85.1, 49.35)
      ..lineTo(64.0, 61.55)
      ..lineTo(42.9, 49.35)
      ..close();
  }

  static Path _volBand(
    double yTopMid,
    double yBotMid, {
    required bool hasTopLip,
  }) {
    const dyL = 12.25;
    const dyR = 12.85;
    final ytL = yTopMid - dyL;
    final ybL = yBotMid - dyL;
    final ytR = yTopMid - dyR;
    final ybR = yBotMid - dyR;
    if (hasTopLip) {
      return Path()
        ..moveTo(42.6, ytL)
        ..cubicTo(40.7, ytL + 1.8, 40.7, ybL - 1.8, 42.6, ybL)
        ..lineTo(64.0, yBotMid)
        ..lineTo(86.7, ybR - 0.1)
        ..cubicTo(87.0, ybR - 0.3, 87.0, ybR - 0.8, 86.4, ybR - 1.0)
        ..lineTo(85.2, ybR - 1.4)
        ..lineTo(85.2, ytR + 1.5)
        ..lineTo(86.4, ytR + 1.1)
        ..cubicTo(87.0, ytR + 0.9, 87.0, ytR + 0.35, 86.7, ytR + 0.15)
        ..lineTo(64.0, yTopMid)
        ..close();
    }
    return Path()
      ..moveTo(42.5, ytL - 0.2)
      ..cubicTo(40.7, ytL + 1.7, 40.7, ybL - 1.7, 42.6, ybL)
      ..lineTo(64.0, yBotMid)
      ..lineTo(86.7, ybR - 0.1)
      ..cubicTo(87.0, ybR - 0.3, 87.0, ybR - 0.8, 86.4, ybR - 1.0)
      ..lineTo(85.2, ybR - 1.4)
      ..lineTo(85.2, ytR + 0.4)
      ..lineTo(64.0, yTopMid)
      ..close();
  }

  static Path _vol1Path() => _volBand(64.62, 72.00, hasTopLip: false);
  static Path _vol2Path() => _volBand(75.00, 83.38, hasTopLip: true);
  static Path _vol3Path() => _volBand(86.38, 94.62, hasTopLip: true);
  static Path _vol4Path() => _volBand(97.62, 106.00, hasTopLip: true);

  @override
  bool shouldRepaint(_MaktabahMotionPainter old) =>
      old.phase != phase || old.tilt != tilt || old.compact != compact;
}
