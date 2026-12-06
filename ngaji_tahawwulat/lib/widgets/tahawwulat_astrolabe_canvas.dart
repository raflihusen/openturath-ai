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

    // Path 4 kepingan puzzle + buaian punggung kitab (selaras ngaji_tahawwulat_logo.svg)
    final pTopLeft = _topLeftPiece();
    final pBotLeft = _botLeftPiece();
    final pBotRight = _botRightPiece();
    final pTopRight = _topRightBasePiece();
    final pCradle = _cradlePath();

    final fixedFill = Paint()
      ..color = _ink.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    final fixedStroke = Paint()
      ..color = _ink.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35;

    for (final path in [pTopLeft, pBotLeft, pBotRight]) {
      canvas.drawPath(path, fixedFill);
      canvas.drawPath(path, fixedStroke);
    }

    // Keping ke-4 ('Fikih Tahawwulat') dengan transformasi kinetik & rotasi ringan
    canvas.save();
    const pieceCenter = Offset(88.8, 43.0);
    canvas.translate(
      pieceCenter.dx + effectiveDetach * 11.5,
      pieceCenter.dy - effectiveDetach * 13.0,
    );
    canvas.rotate(effectiveDetach * 0.09);
    canvas.translate(-pieceCenter.dx, -pieceCenter.dy);

    final fourthFill = Paint()
      ..color = _ink.withValues(alpha: 0.90)
      ..style = PaintingStyle.fill;
    final fourthStroke = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawPath(pTopRight, fourthFill);
    canvas.drawPath(pTopRight, fourthStroke);
    canvas.restore();

    // Riak presisi saat keping ke-4 tepat mengunci (cycle 0.20..0.46)
    if (cycle >= 0.20 && cycle <= 0.46) {
      final rp = ((cycle - 0.20) / 0.26).clamp(0.0, 1.0);
      final rippleR = 6.0 + Curves.easeOutCubic.transform(rp) * 34.0;
      canvas.drawCircle(
        const Offset(88.8, 59.0),
        rippleR,
        Paint()
          ..color = _ink.withValues(alpha: (1.0 - rp) * 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * (1.0 - rp * 0.6),
      );
    }

    // Buaian penjilidan kitab di dasar
    canvas.drawPath(
      pCradle,
      Paint()
        ..color = _ink.withValues(alpha: 0.68)
        ..style = PaintingStyle.fill,
    );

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

  static Path _topLeftPiece() {
    return Path()
      ..moveTo(25, 22)
      ..cubicTo(36, 22, 49, 24.4, 58, 27.4)
      ..cubicTo(59.8, 28, 60.5, 29.3, 60.5, 31.2)
      ..lineTo(60.5, 54.4)
      ..cubicTo(60.5, 55.8, 59.5, 56.7, 58.1, 56.6)
      ..lineTo(45.8, 55.5)
      ..cubicTo(44.3, 55.4, 43.8, 56.5, 44.5, 57.7)
      ..cubicTo(46.3, 60.6, 44.5, 64.8, 39.2, 64.8)
      ..cubicTo(33.9, 64.8, 32.1, 60.6, 33.9, 57.7)
      ..cubicTo(34.6, 56.5, 34.1, 55.2, 32.6, 55.1)
      ..lineTo(20.4, 54)
      ..cubicTo(19, 53.9, 18, 52.9, 18, 51.5)
      ..lineTo(18, 29)
      ..cubicTo(18, 24.8, 21, 22, 25, 22)
      ..close();
  }

  static Path _botLeftPiece() {
    return Path()
      ..moveTo(20.4, 58.6)
      ..lineTo(29.4, 59.4)
      ..cubicTo(30.8, 59.5, 31.3, 60.6, 30.6, 62)
      ..cubicTo(28.6, 65.8, 32, 70, 39.2, 70)
      ..cubicTo(46.4, 70, 49.8, 65.8, 47.8, 62)
      ..cubicTo(47.1, 60.6, 47.6, 59.8, 49, 59.9)
      ..lineTo(58.1, 60.7)
      ..cubicTo(59.5, 60.8, 60.5, 61.8, 60.5, 63.2)
      ..lineTo(60.5, 94.4)
      ..cubicTo(60.5, 96.2, 59.1, 97.3, 57.4, 96.7)
      ..cubicTo(48.6, 93.7, 36.4, 91.8, 24.5, 91.8)
      ..cubicTo(20.8, 91.8, 18, 89, 18, 85.3)
      ..lineTo(18, 61)
      ..cubicTo(18, 59.6, 19, 58.5, 20.4, 58.6)
      ..close();
  }

  static Path _botRightPiece() {
    return Path()
      ..moveTo(69.9, 60.7)
      ..lineTo(79, 59.9)
      ..cubicTo(80.4, 59.8, 80.9, 60.6, 80.2, 62)
      ..cubicTo(78.2, 65.8, 81.6, 70, 88.8, 70)
      ..cubicTo(96, 70, 99.4, 65.8, 97.4, 62)
      ..cubicTo(96.7, 60.6, 97.2, 59.5, 98.6, 59.4)
      ..lineTo(107.6, 58.6)
      ..cubicTo(109, 58.5, 110, 59.6, 110, 61)
      ..lineTo(110, 85.3)
      ..cubicTo(110, 89, 107.2, 91.8, 103.5, 91.8)
      ..cubicTo(91.6, 91.8, 79.4, 93.7, 70.6, 96.7)
      ..cubicTo(68.9, 97.3, 67.5, 96.2, 67.5, 94.4)
      ..lineTo(67.5, 63.2)
      ..cubicTo(67.5, 61.8, 68.5, 60.8, 69.9, 60.7)
      ..close();
  }

  static Path _topRightBasePiece() {
    // Bayangan tepat keping kanan atas di posisi terkunci (y=22..64.8, cermin dari Top-Left)
    return Path()
      ..moveTo(103, 22)
      ..cubicTo(92, 22, 79, 24.4, 70, 27.4)
      ..cubicTo(68.2, 28, 67.5, 29.3, 67.5, 31.2)
      ..lineTo(67.5, 54.4)
      ..cubicTo(67.5, 55.8, 68.5, 56.7, 69.9, 56.6)
      ..lineTo(82.2, 55.5)
      ..cubicTo(83.7, 55.4, 84.2, 56.5, 83.5, 57.7)
      ..cubicTo(81.7, 60.6, 83.5, 64.8, 88.8, 64.8)
      ..cubicTo(94.1, 64.8, 95.9, 60.6, 94.1, 57.7)
      ..cubicTo(93.4, 56.5, 93.9, 55.2, 95.4, 55.1)
      ..lineTo(107.6, 54)
      ..cubicTo(109, 53.9, 110, 52.9, 110, 51.5)
      ..lineTo(110, 29)
      ..cubicTo(110, 24.8, 107, 22, 103, 22)
      ..close();
  }

  static Path _cradlePath() {
    return Path()
      ..moveTo(16, 95.8)
      ..cubicTo(31, 95.8, 48, 98.2, 61.2, 103.8)
      ..cubicTo(63, 104.5, 65, 104.5, 66.8, 103.8)
      ..cubicTo(80, 98.2, 97, 95.8, 112, 95.8)
      ..cubicTo(113.8, 95.8, 115.2, 97.2, 115.2, 99)
      ..cubicTo(115.2, 100.8, 113.8, 102.2, 112, 102.2)
      ..cubicTo(97.8, 102.2, 81.4, 104.6, 68.4, 110.2)
      ..cubicTo(65.6, 111.4, 62.4, 111.4, 59.6, 110.2)
      ..cubicTo(46.6, 104.6, 30.2, 102.2, 16, 102.2)
      ..cubicTo(14.2, 102.2, 12.8, 100.8, 12.8, 99)
      ..cubicTo(12.8, 97.2, 14.2, 95.8, 16, 95.8)
      ..close();
  }

  @override
  bool shouldRepaint(_PuzzleCodexPainter old) =>
      old.cycle != cycle || old.springSnap != springSnap || old.tilt != tilt;
}
