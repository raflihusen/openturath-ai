import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_platform.dart';
import '../core/design/ot_motion.dart';

/// Kanvas animasi pembuka khas Ngaji Tahawwulat:
/// "Cakrawala Empat Kuadran & Lembaran Kitab".
/// Menggambar kitab terbuka berbilah cahaya di dasar panggung, disusul
/// tiga lintasan kuadran tetap (Islam, Iman, Ihsan) dan satu sektor keempat
/// Fikih Tahawwulat ('Alamat as-Sa'ah) yang melangkah keluar dengan denyut
/// cahaya serta debu bintang lembut yang tenang.
class TahawwulatAstrolabeCanvas extends StatefulWidget {
  const TahawwulatAstrolabeCanvas({super.key, this.compact = false});

  final bool compact;

  @override
  State<TahawwulatAstrolabeCanvas> createState() =>
      _TahawwulatAstrolabeCanvasState();
}

class _TahawwulatAstrolabeCanvasState extends State<TahawwulatAstrolabeCanvas>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _AstrolabePainter.introTotalMs),
  );
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(hours: 1),
  );
  late final AppLifecycleListener _lifecycle;
  bool _still = false;

  bool get _underTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context) || _underTest;
    if (_still) {
      _intro.value = 1;
    } else if (_intro.status == AnimationStatus.dismissed) {
      _intro.forward();
    }
    _sync();
  }

  void _sync() {
    final state = WidgetsBinding.instance.lifecycleState;
    final active = AppPlatform.isDesktop ||
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_still || !active) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _intro.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_clock, _intro]),
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _AstrolabePainter(
            seconds: _still ? 4.2 : _clock.value * 3600,
            introMs: _intro.value * _AstrolabePainter.introTotalMs,
            compact: widget.compact,
          ),
        ),
      ),
    );
  }
}

class _AstrolabePainter extends CustomPainter {
  _AstrolabePainter({
    required this.seconds,
    required this.introMs,
    required this.compact,
  });

  final double seconds;
  final double introMs;
  final bool compact;

  static const int introTotalMs = 2800;
  static const double _breathPeriod = 11.0;

  static Color _white(double alpha) =>
      Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0));

  static double _ease(double v) => OTMotion.curve.transform(v.clamp(0.0, 1.0));

  static double _wave(double phase) {
    final s = 0.5 + 0.5 * math.sin(phase * 2 * math.pi);
    return s * s * (3 - 2 * s);
  }

  Path _annularSector(
    Offset center,
    double rIn,
    double rOut,
    double startRad,
    double sweepRad,
  ) {
    return Path()
      ..moveTo(
        center.dx + rOut * math.cos(startRad),
        center.dy + rOut * math.sin(startRad),
      )
      ..arcTo(
        Rect.fromCircle(center: center, radius: rOut),
        startRad,
        sweepRad,
        false,
      )
      ..lineTo(
        center.dx + rIn * math.cos(startRad + sweepRad),
        center.dy + rIn * math.sin(startRad + sweepRad),
      )
      ..arcTo(
        Rect.fromCircle(center: center, radius: rIn),
        startRad + sweepRad,
        -sweepRad,
        false,
      )
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }

    final t = seconds / _breathPeriod;
    final breathe = _wave(t);
    final settled = introMs >= introTotalMs - 1;

    final cx = size.width * 0.5;
    final cy = size.height * (compact ? 0.36 : 0.27);
    final scaleBase = math.min(size.width, size.height);
    final outerR = scaleBase * (compact ? 0.21 : 0.185);
    final innerR = outerR * 0.40;
    final bookY = cy + outerR * 1.42;

    // 1. Pendar cahaya lembut pusat cakrawala
    final glowIn = _ease((introMs - 300) / 1400);
    if (glowIn > 0) {
      final glowRadius = outerR * 2.1;
      canvas.drawCircle(
        Offset(cx, cy),
        glowRadius,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(cx, cy),
            glowRadius,
            [_white((0.09 + 0.05 * breathe) * glowIn), _white(0)],
          ),
      );
    }

    // 2. Lintasan luar astrolabe (berputar super tenang setelah settled)
    final orbitIn = _ease((introMs - 200) / 1100);
    if (orbitIn > 0) {
      final ringR = outerR * 1.36;
      final rotOffset = settled ? seconds * 0.035 : 0.0;
      canvas.drawCircle(
        Offset(cx, cy),
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = _white(0.11 * orbitIn),
      );
      const tickCount = 36;
      for (var i = 0; i < tickCount; i++) {
        final threshold = i / tickCount;
        if (orbitIn < threshold) continue;
        final a = rotOffset + (i * 2 * math.pi / tickCount);
        final isMajor = i % 9 == 0;
        final r0 = ringR - (isMajor ? 6.0 : 3.0);
        final r1 = ringR + (isMajor ? 6.0 : 3.0);
        canvas.drawLine(
          Offset(cx + r0 * math.cos(a), cy + r0 * math.sin(a)),
          Offset(cx + r1 * math.cos(a), cy + r1 * math.sin(a)),
          Paint()
            ..strokeWidth = isMajor ? 1.4 : 0.9
            ..color = _white((isMajor ? 0.28 : 0.14) * orbitIn),
        );
      }
    }

    // 3. Tiga kuadran rukun tetap (Iman, Islam, Ihsan) tergambar bertahap
    final fixedStartsDeg = [192.0, 102.0, 12.0];
    const sweepDeg = 66.0;
    for (var i = 0; i < fixedStartsDeg.length; i++) {
      final p = _ease((introMs - (350 + i * 240)) / 850);
      if (p <= 0) continue;
      final startRad = fixedStartsDeg[i] * math.pi / 180;
      final sweepRad = (sweepDeg * p) * math.pi / 180;
      final path = _annularSector(
        Offset(cx, cy),
        innerR,
        outerR,
        startRad,
        sweepRad,
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.fill
          ..color = _white(0.035 * p),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round
          ..color = _white((0.36 + 0.10 * breathe) * p),
      );
    }

    // 4. Kuadran keempat Fikih Tahawwulat: bergeser keluar di kuadran kanan-atas
    final q4Progress = _ease((introMs - 950) / 1050);
    if (q4Progress > 0) {
      final shift = Offset(
        outerR * 0.22 * q4Progress,
        -outerR * 0.19 * q4Progress,
      );
      final q4Center = Offset(cx, cy) + shift;
      const q4Start = 282.0 * math.pi / 180;
      final q4Sweep = (66.0 * q4Progress) * math.pi / 180;
      final q4Path = _annularSector(
        q4Center,
        innerR * 0.96,
        outerR * 1.04,
        q4Start,
        q4Sweep,
      );

      canvas.drawPath(
        q4Path,
        Paint()
          ..style = PaintingStyle.fill
          ..shader = ui.Gradient.radial(
            q4Center,
            outerR * 1.1,
            [
              _white((0.20 + 0.10 * breathe) * q4Progress),
              _white((0.08 + 0.05 * breathe) * q4Progress),
            ],
          ),
      );
      canvas.drawPath(
        q4Path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeJoin = StrokeJoin.round
          ..color = _white((0.76 + 0.18 * breathe) * q4Progress),
      );

      // Titik komet cahaya berjalan halus di tepi luar kuadran Tahawwulat
      if (settled) {
        final metric = q4Path.computeMetrics().first;
        final pos = ((seconds / 8.5) % 1.0);
        final tan = metric.getTangentForOffset(metric.length * pos);
        if (tan != null) {
          canvas.drawCircle(tan.position, 2.4, Paint()..color = _white(0.92));
          canvas.drawCircle(
            tan.position,
            10.0,
            Paint()
              ..shader = ui.Gradient.radial(
                tan.position,
                10.0,
                [_white(0.35), _white(0)],
              ),
          );
        }
      }
    }

    // 5. Alas Kitab Maktabah Terbuka yang mekar dari punggung tengah
    final bookIn = _ease((introMs - 550) / 1100);
    if (bookIn > 0) {
      final span = outerR * 1.65 * bookIn;
      final spine = Offset(cx, bookY + outerR * 0.16);
      final lift = outerR * 0.24;

      // Lembaran bertumpuk (3 lapisan halaman terbuka kiri-kanan)
      for (var layer = 0; layer < 3; layer++) {
        final factor = 1.0 - layer * 0.14;
        final dy = -layer * 6.0;
        final pagePath = Path()
          ..moveTo(spine.dx - span * factor, spine.dy - lift * 0.72 + dy)
          ..quadraticBezierTo(
            spine.dx - span * 0.45 * factor,
            spine.dy - lift * 1.25 + dy,
            spine.dx,
            spine.dy + dy,
          )
          ..quadraticBezierTo(
            spine.dx + span * 0.45 * factor,
            spine.dy - lift * 1.25 + dy,
            spine.dx + span * factor,
            spine.dy - lift * 0.72 + dy,
          );
        canvas.drawPath(
          pagePath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = layer == 0 ? 1.8 : 1.1
            ..strokeCap = StrokeCap.round
            ..color = _white((0.52 - layer * 0.14) * bookIn),
        );
      }

      // Garis ufuk lantai di bawah punggung kitab
      final horizonW = outerR * 2.1 * bookIn;
      canvas.drawLine(
        Offset(cx - horizonW, spine.dy + 16),
        Offset(cx + horizonW, spine.dy + 16),
        Paint()
          ..strokeWidth = 1
          ..shader = ui.Gradient.linear(
            Offset(cx - horizonW, spine.dy + 16),
            Offset(cx + horizonW, spine.dy + 16),
            [_white(0), _white(0.28 * bookIn), _white(0)],
            const [0.0, 0.5, 1.0],
          ),
      );
    }

    // 6. Debu bintang ilmu halus yang naik perlahan di latar gelap
    final moteIn = _ease((introMs - 1300) / 1100);
    if (moteIn > 0) {
      for (var i = 0; i < 18; i++) {
        final r1 = _hash(i * 3 + 1);
        final r2 = _hash(i * 3 + 2);
        final r3 = _hash(i * 3 + 3);
        final rise = (r2 + seconds * (0.014 + 0.018 * r3)) % 1.0;
        final y = size.height * (0.85 - rise * 0.75);
        final x = cx +
            (r1 - 0.5) * size.width * 0.75 +
            math.sin(seconds * 0.55 + i) * 6;
        final twinkle = 0.5 + 0.5 * math.sin(seconds * (0.9 + r3) + i * 2.0);
        final alpha =
            (0.08 + 0.28 * twinkle) * math.sin(rise * math.pi) * moteIn;
        canvas.drawCircle(
          Offset(x, y),
          0.9 + 0.8 * r3,
          Paint()..color = _white(alpha),
        );
      }
    }
  }

  static double _hash(int n) {
    final v = math.sin(n * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  @override
  bool shouldRepaint(_AstrolabePainter oldDelegate) =>
      oldDelegate.seconds != seconds ||
      oldDelegate.introMs != introMs ||
      oldDelegate.compact != compact;
}
