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
    final markSpan = math.min(w, h) * (compact ? 0.72 : 0.56);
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

    // 3b. 3 Jilid Kitab Solid tersusun dengan gerak napas bertahap sangat halus
    final volSpecs = <(Path, double)>[
      (_vol3Path(), 0.0),
      (_vol2Path(), 0.65),
    ];
    for (final (path, lag) in volSpecs) {
      final lift = math.sin(theta - lag) * 0.55;
      canvas.save();
      canvas.translate(0, lift);
      canvas.drawPath(path, solidPaint);
      canvas.restore();
    }

    // Jilid puncak + sampul atas (Fikih Tahawwulat) bernapas selaras
    final topLift = math.sin(theta - 1.30) * 1.15 - 0.5;
    canvas.save();
    canvas.translate(0, topLift);
    canvas.drawPath(_topDiamondPath(), solidPaint);
    canvas.drawPath(_vol1Path(), solidPaint);
    canvas.restore();

    canvas.restore();
  }

  static Path _archPortalPath() {
    return Path()
      ..moveTo(64.0, 12.0)
      ..lineTo(36.2, 29.2)
      ..cubicTo(25.4, 35.9, 20.5, 44.3, 20.5, 57.2)
      ..lineTo(20.5, 108.0)
      ..lineTo(27.9, 108.0)
      ..lineTo(27.9, 57.2)
      ..cubicTo(27.9, 46.5, 31.9, 39.9, 40.6, 34.5)
      ..lineTo(64.0, 20.7)
      ..lineTo(87.4, 34.5)
      ..cubicTo(96.1, 39.9, 100.1, 46.5, 100.1, 57.2)
      ..lineTo(100.1, 108.0)
      ..lineTo(107.5, 108.0)
      ..lineTo(107.5, 57.2)
      ..cubicTo(107.5, 44.3, 102.6, 35.9, 91.8, 29.2)
      ..close();
  }

  static Path _archSpinePath() {
    return Path()
      ..moveTo(24.2, 108.0)
      ..lineTo(24.2, 57.2)
      ..cubicTo(24.2, 45.4, 28.7, 37.9, 38.4, 31.85)
      ..lineTo(64.0, 16.35)
      ..lineTo(89.6, 31.85)
      ..cubicTo(99.3, 37.9, 103.8, 45.4, 103.8, 57.2)
      ..lineTo(103.8, 108.0);
  }

  static Path _topDiamondPath() {
    return Path()
      ..moveTo(64.0, 30.8)
      ..lineTo(89.0, 45.4)
      ..lineTo(64.0, 59.9)
      ..lineTo(39.0, 45.4)
      ..close();
  }

  static Path _volBand(
    double yTopMid,
    double yBotMid, {
    required bool hasTopLip,
  }) {
    const dyL = 13.8;
    const dyR = 14.5;
    final ytL = yTopMid - dyL;
    final ybL = yBotMid - dyL;
    final ytR = yTopMid - dyR;
    final ybR = yBotMid - dyR;
    if (hasTopLip) {
      return Path()
        ..moveTo(37.9, ytL)
        ..cubicTo(35.8, ytL + 2.1, 35.8, ybL - 2.1, 37.9, ybL)
        ..lineTo(64.0, yBotMid)
        ..lineTo(90.8, ybR - 0.1)
        ..cubicTo(91.2, ybR - 0.35, 91.2, ybR - 0.95, 90.5, ybR - 1.15)
        ..lineTo(89.0, ybR - 1.6)
        ..lineTo(89.0, ytR + 1.7)
        ..lineTo(90.5, ytR + 1.25)
        ..cubicTo(91.2, ytR + 1.05, 91.2, ytR + 0.4, 90.8, ytR + 0.15)
        ..lineTo(64.0, yTopMid)
        ..close();
    }
    return Path()
      ..moveTo(37.8, ytL - 0.2)
      ..cubicTo(35.8, ytL + 2.0, 35.8, ybL - 2.0, 37.9, ybL)
      ..lineTo(64.0, yBotMid)
      ..lineTo(90.8, ybR - 0.1)
      ..cubicTo(91.2, ybR - 0.35, 91.2, ybR - 0.95, 90.5, ybR - 1.15)
      ..lineTo(89.0, ybR - 1.6)
      ..lineTo(89.0, ytR + 0.4)
      ..lineTo(64.0, yTopMid)
      ..close();
  }

  static Path _vol1Path() => _volBand(63.6, 72.4, hasTopLip: false);
  static Path _vol2Path() => _volBand(76.4, 86.2, hasTopLip: true);
  static Path _vol3Path() => _volBand(90.2, 100.0, hasTopLip: true);

  @override
  bool shouldRepaint(_MaktabahMotionPainter old) =>
      old.phase != phase || old.tilt != tilt || old.compact != compact;
}
