import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/design/ot_motion.dart';
import '../core/design/ot_spacing.dart';
import '../core/localization.dart';
import '../core/design/ot_typography.dart';
import 'openturath_brand.dart';

/// Lengkung runcing logo: dua busur bertemu di puncak. Versi [open] tidak
/// menggambar garis lantai. Bentuk yang sama dipakai `motion/src/spec.ts`.
Path otArchPath(Rect rect, {bool open = false}) {
  final shoulder = rect.top + rect.height * 0.40;
  final path = Path()
    ..moveTo(rect.left, rect.bottom)
    ..lineTo(rect.left, shoulder)
    ..cubicTo(
        rect.left,
        rect.top + rect.height * 0.19,
        rect.center.dx - rect.width * 0.2,
        rect.top + rect.height * 0.075,
        rect.center.dx,
        rect.top)
    ..cubicTo(rect.center.dx + rect.width * 0.2, rect.top + rect.height * 0.075,
        rect.right, rect.top + rect.height * 0.19, rect.right, shoulder)
    ..lineTo(rect.right, rect.bottom);
  if (!open) path.close();
  return path;
}

/// Bagian 0..1 dari rentang [from]..[to] milidetik, dilunakkan [curve].
double _phase(double ms, int from, int to, Curve curve) =>
    curve.transform(((ms - from) / (to - from)).clamp(0.0, 1.0));

Path _segment(Path path, double from, double to) {
  final metric = path.computeMetrics().first;
  return metric.extractPath((from * metric.length).clamp(0.0, metric.length),
      (to * metric.length).clamp(0.0, metric.length));
}

/// Pembuka aplikasi: lengkung logo digambar, terisi, kubah naik, dua halaman terbuka, lalu wordmark
/// ditulis huruf demi huruf dan semboyan menyusul. Diputar sekali; ketuk atau
/// [skip] melompat ke bingkai akhir. Gerak dikurangi: langsung bingkai akhir.
class OTSplashIntro extends StatefulWidget {
  const OTSplashIntro({super.key, required this.ink, this.skip});

  final Color ink;
  final ValueListenable<bool>? skip;

  @override
  State<OTSplashIntro> createState() => _OTSplashIntroState();
}

class _OTSplashIntroState extends State<OTSplashIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: OTMotion.splashTotal)
        ..forward();

  void _onSkip() {
    if (widget.skip?.value == true) _controller.value = 1;
  }

  bool _feltFill = false, _feltEnd = false;

  /// Dua sentuhan halus: saat logo selesai terbentuk dan saat semboyan tuntas.
  void _haptics() {
    final ms = _controller.value * OTMotion.splashTotalMs;
    if (!_feltFill && ms >= OTMotion.splashPagesEndMs) {
      _feltFill = true;
      OTMotion.light();
    }
    if (!_feltEnd && _controller.isCompleted && widget.skip?.value != true) {
      _feltEnd = true;
      OTMotion.selection();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.skip?.addListener(_onSkip);
    if (!WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _controller.addListener(_haptics);
    }
  }

  @override
  void dispose() {
    widget.skip?.removeListener(_onSkip);
    _controller.dispose();
    super.dispose();
  }

  static const _markH = 120.0;
  static const _vbW = 128.0, _vbH = 128.0;

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final ink = widget.ink;
    const total = OTMotion.splashTotalMs;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final ms = still ? total.toDouble() : _controller.value * total;
        const s = _markH / _vbH;
        const markW = _vbW * s;
        final fill = _phase(ms, OTMotion.splashFillStartMs,
            OTMotion.splashFillEndMs, Curves.easeInOutCubic);
        final dome = _phase(ms, OTMotion.splashDomeStartMs,
            OTMotion.splashDomeEndMs, OTMotion.curve);
        final tag = _phase(ms, OTMotion.splashTagStartMs,
            OTMotion.splashTagEndMs, OTMotion.curve);
        final line1 = Loc.isArabic ? 'مكتبة' : 'Maktabah';
        final line2 = Loc.isArabic ? 'فقه التحوّلات' : 'Fikih Tahawwulat';
        final tagStyle = Loc.isArabic
            ? OTTypography.arabicReading(color: ink.withValues(alpha: 0.72))
                .copyWith(fontSize: OTFontSize.s16, fontWeight: FontWeight.w400)
            : OTTypography.tagline(color: ink.withValues(alpha: 0.72));
        const canvasW = markW * 3.0, canvasH = _markH;
        final shortest = MediaQuery.sizeOf(context).shortestSide;
        final scale = (shortest / 390).clamp(0.82, 1.12);
        return Semantics(
            label: '${Loc.tr('appName')}. ${Loc.tr('splashTagline')}',
            container: true,
            child: Transform.scale(
                scale: scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: canvasW,
                      height: canvasH,
                      child: Center(
                        child: Opacity(
                          opacity: fill,
                          child: Transform.scale(
                            scale: 0.90 + 0.10 * dome,
                            child: SvgPicture.asset(
                              'assets/images/ngaji_tahawwulat_logo.svg',
                              width: _markH * 0.94,
                              height: _markH * 0.94,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                              colorFilter:
                                  ColorFilter.mode(ink, BlendMode.srcIn),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: OTSpacing.md),
                    if (Loc.isArabic)
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Opacity(
                          opacity: _phase(
                            ms,
                            OTMotion.splashWordStartMs,
                            OTMotion.splashTagStartMs,
                            OTMotion.curve,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                line1,
                                style: OTTypography.arabicCardTitle(color: ink)
                                    .copyWith(fontSize: OTFontSize.s26),
                              ),
                              Text(
                                line2,
                                style: OTTypography.arabicCardTitle(color: ink)
                                    .copyWith(fontSize: OTFontSize.s22),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < line1.length; i++)
                                    _letter(
                                      line1[i],
                                      i,
                                      ms,
                                      ink,
                                      fontSize: OTFontSize.s36,
                                      staggerMs: 20,
                                    ),
                                ],
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < line2.length; i++)
                                    _letter(
                                      line2[i],
                                      line1.length + i,
                                      ms,
                                      ink.withValues(alpha: 0.88),
                                      fontSize: OTFontSize.s22,
                                      staggerMs: 16,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: OTSpacing.sm),
                    Opacity(
                      opacity: tag,
                      child: Transform.translate(
                        offset: Offset(0, (1 - tag) * 8),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: canvasW),
                          child: Text(
                            Loc.tr('splashTagline'),
                            textAlign: TextAlign.center,
                            style: tagStyle,
                          ),
                        ),
                      ),
                    ),
                  ],
                )));
      },
    );
  }

  Widget _letter(
    String ch,
    int i,
    double ms,
    Color ink, {
    double fontSize = OTFontSize.s36,
    int staggerMs = 18,
  }) {
    final start = OTMotion.splashWordStartMs + i * staggerMs;
    final t =
        _phase(ms, start, start + OTMotion.splashWordLetterMs, OTMotion.curve);
    return Opacity(
      opacity: t,
      child: Transform.translate(
        offset: Offset(0, (1 - t) * 8),
        child: Text(ch,
            style: OTTypography.brandLogo(color: ink)
                .copyWith(fontSize: fontSize, letterSpacing: -0.5)),
      ),
    );
  }
}

/// Tanda memuat layar penuh: logo diam, satu cahaya menyusuri garis lengkung.
/// [progress] 0..1 untuk satu putaran.
class OTArchLoader extends StatelessWidget {
  const OTArchLoader({super.key, required this.progress, required this.ink});

  final double progress;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 88,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
                painter: _LoaderArchPainter(progress: progress, ink: ink)),
          ),
          Positioned(
              left: 17, top: 36, child: OpenTurathMark(size: 38, color: ink)),
        ],
      ),
    );
  }
}

class _LoaderArchPainter extends CustomPainter {
  _LoaderArchPainter({required this.progress, required this.ink});

  final double progress;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = otArchPath(Offset.zero & size, open: true);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(outline, stroke..color = ink.withValues(alpha: 0.12));
    const sweep = OTMotion.loaderSweep;
    final head = progress * (1 + sweep);
    canvas.drawPath(_segment(outline, head - sweep, head), stroke..color = ink);
  }

  @override
  bool shouldRepaint(_LoaderArchPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.ink != ink;
}
