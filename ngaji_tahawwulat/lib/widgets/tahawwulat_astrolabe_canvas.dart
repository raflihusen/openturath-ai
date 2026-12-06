import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_typography.dart';

typedef TahawwulatAstrolabeCanvas = TahawwulatPuzzleCodexCanvas;

/// Kanvas kinetik utama Login (`Monochrome Editorial` dengan fisika *Spring* & *Momentum*):
/// 1) Menampilkan Kodeks Kitab Puzzle Fikih Tahawwulat (3 kuadran mapan: Islam, Iman, Ihsan
///    serta keping ke-4 `علامات الساعة / التحولات` yang meluncur dengan kurva SpringSimulation).
/// 2) Saat keping ke-4 terkunci ke soket, memancarkan riak akustik tipis & kilau spekular diagonal.
/// 3) Bereaksi lembut terhadap gerakan kursor (*micro-parallax inertia*) di desktop.
class TahawwulatPuzzleCodexCanvas extends StatefulWidget {
  const TahawwulatPuzzleCodexCanvas({super.key, this.compact = false});

  final bool compact;

  @override
  State<TahawwulatPuzzleCodexCanvas> createState() =>
      _TahawwulatPuzzleCodexCanvasState();
}

class _TahawwulatPuzzleCodexCanvasState
    extends State<TahawwulatPuzzleCodexCanvas> with TickerProviderStateMixin {
  late final AnimationController _cycleCtrl;
  late final AnimationController _snapSpringCtrl;
  late final AnimationController _tiltCtrl;

  Offset _targetTilt = Offset.zero;
  Offset _currentTilt = Offset.zero;
  Offset _fromTilt = Offset.zero;

  static const SpringDescription _snapSpring = SpringDescription(
    mass: 1.0,
    stiffness: 185.0,
    damping: 15.5,
  );

  double _lastCycleVal = 0.0;

  @override
  void initState() {
    super.initState();
    _cycleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..addListener(() {
        // AnimationController.repeat() tidak memicu status completed,
        // sehingga wrap-around nilai dideteksi manual untuk memicu spring snap berkala.
        if (_cycleCtrl.value < _lastCycleVal && _cycleCtrl.isAnimating) {
          _fireSpringSnap();
        }
        _lastCycleVal = _cycleCtrl.value;
      });
    _snapSpringCtrl = AnimationController.unbounded(vsync: this);
    _tiltCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_tiltCtrl.value);
        _currentTilt = Offset.lerp(_fromTilt, _targetTilt, t) ?? _targetTilt;
      });
  }

  void _fireSpringSnap() {
    if (!mounted) return;
    _snapSpringCtrl.animateWith(
      SpringSimulation(_snapSpring, 0.0, 1.0, 1.6),
    );
  }

  bool get _underTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnim =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || _underTest;
    if (disableAnim) {
      _cycleCtrl.stop();
      _cycleCtrl.value = 0.28;
      _snapSpringCtrl.value = 1.0;
    } else if (!_cycleCtrl.isAnimating) {
      _cycleCtrl.repeat();
      _fireSpringSnap();
    }
  }

  @override
  void dispose() {
    _cycleCtrl.dispose();
    _snapSpringCtrl.dispose();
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
    return LayoutBuilder(
      builder: (context, constraints) {
        return MouseRegion(
          onHover: (e) => _onHover(e, constraints),
          onExit: _onHoverExit,
          child: AnimatedBuilder(
            animation: Listenable.merge([
              _cycleCtrl,
              _snapSpringCtrl,
              _tiltCtrl,
            ]),
            builder: (context, _) {
              return CustomPaint(
                painter: _PuzzleCodexPainter(
                  cycle: _cycleCtrl.value,
                  springSnap: _snapSpringCtrl.value.clamp(-0.2, 1.35),
                  tilt: _currentTilt,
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

class _PuzzleCodexPainter extends CustomPainter {
  _PuzzleCodexPainter({
    required this.cycle,
    required this.springSnap,
    required this.tilt,
  });

  final double cycle;
  final double springSnap;
  final Offset tilt;

  static const Color _ink = OTColors.onHero;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5 + tilt.dx * 10.0;
    final cy = h * 0.40 + tilt.dy * 8.0;
    final baseR = math.min(w, h) * 0.34;
    final theta = cycle * 2 * math.pi;

    // 1. Kisi cakrawala orbit halus & sumbu koordinat kitab
    final gridPaint = Paint()
      ..color = _ink.withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (final m in [0.68, 1.0, 1.35]) {
      canvas.drawCircle(Offset(cx, cy), baseR * m, gridPaint);
    }

    // Garis lintang diagonal kaligrafi halus
    canvas.drawLine(
      Offset(cx - baseR * 1.4, cy),
      Offset(cx + baseR * 1.4, cy),
      Paint()
        ..color = _ink.withValues(alpha: 0.04)
        ..strokeWidth = 1.0,
    );

    // 2. Fragmen istilah Arab mengambang dengan fase paralaks pelan
    final labels = ['فقه التحولات', 'أصول', '٤٤ كتابًا', 'النمط الأوسط', 'الشروح'];
    for (var i = 0; i < labels.length; i++) {
      final angle = theta * 0.3 + i * (2 * math.pi / labels.length);
      final orbitR = baseR * (0.95 + (i % 2) * 0.28);
      final lx = cx + math.cos(angle) * orbitR;
      final ly = cy + math.sin(angle) * orbitR * 0.72;
      final alpha = (0.04 + 0.05 * (0.5 + 0.5 * math.sin(theta + i)))
          .clamp(0.03, 0.10);
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: OTTypography.arabicQuote(color: _ink.withValues(alpha: alpha)),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, Offset(lx - tp.width / 2, ly - tp.height / 2));
    }

    // 3. Proyeksi 3D ringan mengikuti tilt kursor + gelombang napas lambat
    final codexScale = (math.min(w, h) * 0.50) / 128.0;
    canvas.save();
    canvas.translate(cx, cy);
    final perspective = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateY(tilt.dx * 0.14 + math.sin(theta) * 0.03)
      ..rotateX(-tilt.dy * 0.10 + math.cos(theta) * 0.02);
    canvas.transform(perspective.storage);
    canvas.scale(codexScale);
    canvas.translate(-64.0, -64.0);

    // Hitung jarak pisah / kunci keping ke-4 berbasis siklus + spring velocity
    // Siklus: [0..0.22] meluncur mengunci, [0.22..0.72] terkunci mantap + kilau spekular,
    // [0.72..1.0] mengangkat perlahan kembali agar alur puzzle terasa hidup.
    double detachFactor;
    if (cycle < 0.22) {
      final t = (cycle / 0.22).clamp(0.0, 1.0);
      // Gabungkan kurva easeOutBack ringan untuk sensasi snap
      final back = Curves.easeOutBack.transform(t);
      detachFactor = 1.0 - back;
    } else if (cycle < 0.72) {
      detachFactor = 0.0;
    } else {
      final t = ((cycle - 0.72) / 0.28).clamp(0.0, 1.0);
      detachFactor = Curves.easeInOutCubic.transform(t);
    }

    // Efek gabungan siklus dan spring awal
    final effectiveDetach = (detachFactor * 0.85 + (1.0 - springSnap.clamp(0.0, 1.0)) * 0.65)
        .clamp(-0.12, 1.25);

    // Path lengkung mihrab + 4 jilid kitab tersusun (selaras ngaji_tahawwulat_logo.svg)
    final pArch = _archPortalPath();
    final baseVolumes = [_vol2Path(), _vol3Path(), _vol4Path()];

    final archPaint = Paint()
      ..color = _ink.withValues(alpha: 0.78)
      ..style = PaintingStyle.fill;
    canvas.drawPath(pArch, archPaint);

    final baseFill = Paint()
      ..color = _ink.withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;
    final baseStroke = Paint()
      ..color = _ink.withValues(alpha: 0.58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;

    for (final path in baseVolumes) {
      canvas.drawPath(path, baseFill);
      canvas.drawPath(path, baseStroke);
    }

    // Jilid puncak ('Fikih Tahawwulat') terangkat ringan lalu mengunci presisi ke tumpukan
    canvas.save();
    canvas.translate(0, -effectiveDetach * 7.5);

    final topFill = Paint()
      ..color = _ink.withValues(alpha: 0.92)
      ..style = PaintingStyle.fill;
    final topStroke = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    final pDiamond = _topDiamondPath();
    final pVol1 = _vol1Path();
    canvas.drawPath(pDiamond, topFill);
    canvas.drawPath(pDiamond, topStroke);
    canvas.drawPath(pVol1, topFill);
    canvas.drawPath(pVol1, topStroke);
    canvas.restore();

    // Riak presisi saat jilid keempat mengunci di bawah puncak gerbang (cycle 0.20..0.46)
    if (cycle >= 0.20 && cycle <= 0.46) {
      final rp = ((cycle - 0.20) / 0.26).clamp(0.0, 1.0);
      final rippleR = 6.0 + Curves.easeOutCubic.transform(rp) * 32.0;
      canvas.drawCircle(
        const Offset(64.0, 49.4),
        rippleR,
        Paint()
          ..color = _ink.withValues(alpha: (1.0 - rp) * 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * (1.0 - rp * 0.6),
      );
    }

    canvas.restore();

    // 4. Titik orbital mikro di sekitar kodeks
    for (var i = 0; i < 4; i++) {
      final a = theta + i * math.pi * 0.5;
      final r = baseR * (i.isEven ? 0.68 : 1.0);
      canvas.drawCircle(
        Offset(cx + math.cos(a) * r, cy + math.sin(a) * r),
        i == 3 ? 2.6 : 1.8,
        Paint()..color = _ink.withValues(alpha: i == 3 ? 0.65 : 0.26),
      );
    }
  }

  static Path _archPortalPath() {
    return Path()
      ..moveTo(64.0, 21.8)
      ..lineTo(45.2, 33.4)
      ..cubicTo(34.4, 40.1, 29.5, 46.8, 29.5, 58.6)
      ..lineTo(29.5, 95.5)
      ..lineTo(35.4, 95.5)
      ..lineTo(35.4, 58.6)
      ..cubicTo(35.4, 48.9, 39.2, 43.8, 48.2, 38.2)
      ..lineTo(64.0, 28.5)
      ..lineTo(79.8, 38.2)
      ..cubicTo(88.8, 43.8, 92.6, 48.9, 92.6, 58.6)
      ..lineTo(92.6, 95.5)
      ..lineTo(98.5, 95.5)
      ..lineTo(98.5, 58.6)
      ..cubicTo(98.5, 46.8, 93.6, 40.1, 82.8, 33.4)
      ..close();
  }

  static Path _topDiamondPath() {
    return Path()
      ..moveTo(64.0, 37.0)
      ..lineTo(85.4, 49.4)
      ..lineTo(64.0, 61.8)
      ..lineTo(42.6, 49.4)
      ..close();
  }

  static Path _stackedSpinePath(double y0) {
    return Path()
      ..moveTo(42.6, y0)
      ..cubicTo(40.5, y0 + 2.4, 40.5, y0 + 6.0, 43.0, y0 + 8.8)
      ..lineTo(64.0, y0 + 21.1)
      ..lineTo(85.4, y0 + 8.7)
      ..cubicTo(84.4, y0 + 7.2, 84.4, y0 + 5.2, 85.4, y0 + 3.6)
      ..lineTo(86.7, y0 + 2.8)
      ..lineTo(64.0, y0 + 15.9)
      ..close();
  }

  static Path _vol1Path() => _stackedSpinePath(51.6);
  static Path _vol2Path() => _stackedSpinePath(63.0);
  static Path _vol3Path() => _stackedSpinePath(74.4);
  static Path _vol4Path() => _stackedSpinePath(85.8);

  @override
  bool shouldRepaint(_PuzzleCodexPainter old) =>
      old.cycle != cycle || old.springSnap != springSnap || old.tilt != tilt;
}
