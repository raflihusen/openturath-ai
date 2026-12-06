import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/onboarding_copy.dart';
import '../core/reader_paper_theme.dart';

double _obPhase(double ms, double start, double end) =>
    Curves.easeOutCubic.transform(
      ((ms - start) / math.max(1.0, end - start)).clamp(0.0, 1.0),
    );

/// Pengontrol garis waktu animasi bersih dan bebas kebocoran saat animasi sistem dimatikan.
class OnboardingTimeline extends StatefulWidget {
  const OnboardingTimeline({
    super.key,
    required this.introMs,
    this.cycleMs = 4800,
    required this.builder,
  });

  final int introMs;
  final int cycleMs;
  final Widget Function(BuildContext context, double ms, double loop) builder;

  @override
  State<OnboardingTimeline> createState() => _OnboardingTimelineState();
}

class _OnboardingTimelineState extends State<OnboardingTimeline>
    with TickerProviderStateMixin {
  late final AnimationController _intro;
  late final AnimationController _loop;
  bool _settled = false;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.introMs),
    );
    _loop = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.cycleMs),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settled) return;
    _settled = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _intro.value = 1;
      _loop.value = 0.2;
    } else {
      _intro.forward().then((_) {
        if (mounted) _loop.repeat();
      });
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_intro, _loop]),
        builder: (c, _) =>
            widget.builder(c, _intro.value * widget.introMs, _loop.value),
      );
}

/// ───────────────────────────────────────────────────────────────────────────
/// BAB 1 (Interaktif): Kepingan Puzzle Kodeks 44 Kitab dengan Fisika Spring
/// ───────────────────────────────────────────────────────────────────────────
class OnboardingPuzzleMorphArt extends StatefulWidget {
  const OnboardingPuzzleMorphArt({super.key, required this.dark});
  final bool dark;

  @override
  State<OnboardingPuzzleMorphArt> createState() =>
      _OnboardingPuzzleMorphArtState();
}

class _OnboardingPuzzleMorphArtState extends State<OnboardingPuzzleMorphArt>
    with TickerProviderStateMixin {
  late final AnimationController _spring;
  late final AnimationController _pulse;

  static const _springDesc = SpringDescription(
    mass: 1.0,
    stiffness: 170,
    damping: 14,
  );

  @override
  void initState() {
    super.initState();
    _spring = AnimationController.unbounded(vsync: this);
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _spring.value = 1.0;
      _pulse.value = 0.0;
    } else {
      _replaySnap();
      _pulse.repeat();
    }
  }

  void _replaySnap() {
    _spring.animateWith(SpringSimulation(_springDesc, 0.0, 1.0, 1.8));
  }

  @override
  void dispose() {
    _spring.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);

    return GestureDetector(
      onTap: _replaySnap,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 460),
          child: AnimatedBuilder(
            animation: Listenable.merge([_spring, _pulse]),
            builder: (context, _) {
              final lock = _spring.value.clamp(0.0, 1.3);
              final lockedCount = lock >= 0.85 ? 44 : (12 + (lock * 32).round());
              return Container(
                padding: const EdgeInsets.all(OTSpacing.xl),
                decoration: BoxDecoration(
                  color: OTColors.surface(dark),
                  borderRadius: OTRadius.heroBorder,
                  border: Border.all(color: OTColors.border(dark)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 240,
                      height: 220,
                      child: CustomPaint(
                        painter: _OnboardingPuzzlePainter(
                          ink: ink,
                          surface: OTColors.surface(dark),
                          subtle: OTColors.borderSubtle(dark),
                          lock: lock,
                          pulse: _pulse.value,
                        ),
                      ),
                    ),
                    const SizedBox(height: OTSpacing.base),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.base,
                        vertical: OTSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: OTColors.surfaceSubtle(dark),
                        borderRadius: OTRadius.chipBorder,
                        border: Border.all(color: OTColors.border(dark)),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: OTSpacing.sm,
                        runSpacing: OTSpacing.xs,
                        children: [
                          Text(
                            '$lockedCount Kitab',
                            style: OTTypography.numeric(
                              OTTypography.button(color: ink),
                            ),
                          ),
                          Text(
                            '· 43 Offline',
                            style: OTTypography.caption(color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _OnboardingPuzzlePainter extends CustomPainter {
  const _OnboardingPuzzlePainter({
    required this.ink,
    required this.surface,
    required this.subtle,
    required this.lock,
    required this.pulse,
  });

  final Color ink;
  final Color surface;
  final Color subtle;
  final double lock;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / 128.0;
    canvas.save();
    canvas.translate((size.width - 128 * s) / 2, (size.height - 128 * s) / 2);
    canvas.scale(s);

    // Kisi arka halus
    canvas.drawCircle(
      const Offset(64, 62),
      56,
      Paint()
        ..color = subtle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final fillBase = Paint()..color = ink.withValues(alpha: 0.16);
    final strokeBase = Paint()
      ..color = ink.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final pTL = Path()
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

    final pBL = Path()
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

    final pBR = Path()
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

    for (final path in [pTL, pBL, pBR]) {
      canvas.drawPath(path, fillBase);
      canvas.drawPath(path, strokeBase);
    }

    // Keping ke-4 (Tahawwulat) bergerak oleh simulasi SpringSimulation
    final pTR = Path()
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

    final displacement = (1.0 - lock);
    final floatHover = math.sin(pulse * 2 * math.pi) * 2.5;
    canvas.save();
    canvas.translate(displacement * 14.0, -displacement * 16.0 + floatHover);
    canvas.rotate(displacement * 0.12);
    canvas.drawPath(pTR, Paint()..color = ink);
    canvas.restore();

    // Buaian tulang kitab
    final pCradle = Path()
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
    canvas.drawPath(pCradle, Paint()..color = ink);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_OnboardingPuzzlePainter old) =>
      old.lock != lock || old.pulse != pulse || old.ink != ink;
}

/// ───────────────────────────────────────────────────────────────────────────
/// BAB 2 (Try-Before-Enter INTERAKTIF): Uji Kertas & Tinta LotusHusenApp
/// ───────────────────────────────────────────────────────────────────────────
class OnboardingLivePaperArt extends StatefulWidget {
  const OnboardingLivePaperArt({super.key, required this.dark});
  final bool dark;

  @override
  State<OnboardingLivePaperArt> createState() => _OnboardingLivePaperArtState();
}

class _OnboardingLivePaperArtState extends State<OnboardingLivePaperArt> {
  ReaderPaperPreset _selected = ReaderPaperPreset.shamwaCream;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final paper = ReaderPaperTheme.of(_selected);
    final muted = OTColors.textSecondary(dark);

    final options = [
      (ReaderPaperPreset.pureWhite, 'Murni', ReaderPaperTheme.pureWhite),
      (ReaderPaperPreset.shamwaCream, 'Shamwa', ReaderPaperTheme.shamwaCream),
      (ReaderPaperPreset.smartDark, 'Malam', ReaderPaperTheme.smartDark),
    ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: const EdgeInsets.all(OTSpacing.xl),
          decoration: BoxDecoration(
            color: OTColors.surface(dark),
            borderRadius: OTRadius.heroBorder,
            border: Border.all(color: OTColors.border(dark)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pemilih tema kertas interaktif langsung di layar onboarding
              Wrap(
                alignment: WrapAlignment.center,
                spacing: OTSpacing.sm,
                runSpacing: OTSpacing.xs,
                children: [
                  for (var i = 0; i < options.length; i++)
                    _PaperChip(
                      label: options[i].$2,
                      previewBg: options[i].$3.background,
                      previewInk: options[i].$3.ink,
                      selected: _selected == options[i].$1,
                      dark: dark,
                      onTap: () => setState(() => _selected = options[i].$1),
                    ),
                ],
              ),
              const SizedBox(height: OTSpacing.lg),
              // Halaman kitab simulasi dengan transisi kertas & tinta halus
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.all(OTSpacing.xl),
                decoration: BoxDecoration(
                  color: paper.background,
                  borderRadius: OTRadius.cardBorder,
                  border: Border.all(color: paper.secondaryInk.withValues(alpha: 0.28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'فقه التحولات · ص ٢٤',
                            textDirection: TextDirection.rtl,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.arabicQuote(color: paper.secondaryInk),
                          ),
                        ),
                        const SizedBox(width: OTSpacing.sm),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.menu_book_outlined,
                                size: 16, color: paper.secondaryInk),
                            const SizedBox(width: OTSpacing.xs),
                            Icon(Icons.fit_screen_outlined,
                                size: 16, color: paper.secondaryInk),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: OTSpacing.md),
                    Divider(
                      height: 1,
                      color: paper.secondaryInk.withValues(alpha: 0.2),
                    ),
                    const SizedBox(height: OTSpacing.base),
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(
                        OnboardingCopy.p2SampleArabic,
                        textAlign: TextAlign.right,
                        style: OTTypography.arabicReading(color: paper.ink),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              Text(
                OnboardingCopy.p2SampleCaption,
                textAlign: TextAlign.center,
                style: OTTypography.caption(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaperChip extends StatelessWidget {
  const _PaperChip({
    required this.label,
    required this.previewBg,
    required this.previewInk,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final String label;
  final Color previewBg;
  final Color previewInk;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = selected
        ? OTColors.accent(dark)
        : OTColors.border(dark);
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.chipBorder,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.md,
          vertical: OTSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: selected
              ? OTColors.accent(dark)
              : OTColors.surfaceSubtle(dark),
          borderRadius: OTRadius.chipBorder,
          border: Border.all(color: border, width: selected ? 1.5 : 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: previewBg,
                shape: BoxShape.circle,
                border: Border.all(color: previewInk.withValues(alpha: 0.5)),
              ),
            ),
            const SizedBox(width: OTSpacing.xs),
            Text(
              label,
              style: OTTypography.captionMedium(
                color: selected
                    ? OTColors.onAccent(dark)
                    : OTColors.textPrimary(dark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ───────────────────────────────────────────────────────────────────────────
/// BAB 3: Demonstrasi Pencarian Kilat Maktabah Syamilah (2 Kata & Semantik)
/// ───────────────────────────────────────────────────────────────────────────
class OnboardingSyamilahSearchArt extends StatelessWidget {
  const OnboardingSyamilahSearchArt({super.key, required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: OnboardingTimeline(
          introMs: 1400,
          cycleMs: 4200,
          builder: (context, ms, loop) {
            final qPhase = _obPhase(ms, 0, 500);
            final r1Phase = _obPhase(ms, 380, 900);
            final r2Phase = _obPhase(ms, 620, 1180);

            return Container(
              padding: const EdgeInsets.all(OTSpacing.xl),
              decoration: BoxDecoration(
                color: OTColors.surface(dark),
                borderRadius: OTRadius.heroBorder,
                border: Border.all(color: OTColors.border(dark)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Opacity(
                    opacity: qPhase,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.base,
                        vertical: OTSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: OTColors.surfaceSubtle(dark),
                        borderRadius: OTRadius.pillBorder,
                        border: Border.all(color: OTColors.borderStrong(dark)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded, size: 18, color: muted),
                          const SizedBox(width: OTSpacing.sm),
                          Expanded(
                            child: Text(
                              'فقه التحولات · علامات الساعة',
                              textDirection: TextDirection.rtl,
                              style: OTTypography.arabicQuote(color: ink),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OTSpacing.sm,
                              vertical: OTSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: ink,
                              borderRadius: OTRadius.chipBorder,
                            ),
                            child: Text(
                              Loc.pick('44 Kitab', '44 Books', '٤٤ كتابًا'),
                              style: OTTypography.numeric(
                                OTTypography.metadataTag(
                                  color: OTColors.onAccent(dark),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.base),
                  _SyamilahDemoHitCard(
                    opacity: r1Phase,
                    dark: dark,
                    bookAr: 'الأسس والمنطلقات',
                    pageAr: 'ص ١٥',
                    before: '... فالعلم بأصول ',
                    hit: 'فقه التحولات',
                    after: ' يعصم الداعية من التخبط ...',
                  ),
                  const SizedBox(height: OTSpacing.sm),
                  _SyamilahDemoHitCard(
                    opacity: r2Phase,
                    dark: dark,
                    bookAr: 'النبذة الصغرى',
                    pageAr: 'ص ٤٣',
                    before: '... في بيان مراتب ',
                    hit: 'علامات الساعة',
                    after: ' الكبرى والوسطى والصغرى ...',
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SyamilahDemoHitCard extends StatelessWidget {
  const _SyamilahDemoHitCard({
    required this.opacity,
    required this.dark,
    required this.bookAr,
    required this.pageAr,
    required this.before,
    required this.hit,
    required this.after,
  });

  final double opacity;
  final bool dark;
  final String bookAr;
  final String pageAr;
  final String before;
  final String hit;
  final String after;

  @override
  Widget build(BuildContext context) {
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);
    return Opacity(
      opacity: opacity,
      child: Container(
        padding: const EdgeInsets.all(OTSpacing.md),
        decoration: BoxDecoration(
          color: OTColors.surfaceSubtle(dark),
          borderRadius: OTRadius.cardBorder,
          border: Border.all(color: OTColors.border(dark)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  pageAr,
                  textDirection: TextDirection.rtl,
                  style: OTTypography.arabicQuote(color: muted),
                ),
                const SizedBox(width: OTSpacing.sm),
                Flexible(
                  child: Text(
                    bookAr,
                    textDirection: TextDirection.rtl,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.arabicCardTitle(color: ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.xs),
            Directionality(
              textDirection: TextDirection.rtl,
              child: RichText(
                textDirection: TextDirection.rtl,
                text: TextSpan(
                  style: OTTypography.arabicQuote(color: ink),
                  children: [
                    TextSpan(text: before),
                    TextSpan(
                      text: hit,
                      style: OTTypography.arabicQuote(color: ink).copyWith(
                        fontWeight: FontWeight.w700,
                        backgroundColor: OTColors.primaryContainer(dark),
                      ),
                    ),
                    TextSpan(text: after),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ───────────────────────────────────────────────────────────────────────────
/// BAB 4: Daftar Isi (Fahras) Bersih, Posisi Tersimpan & Brankas AES-256
/// ───────────────────────────────────────────────────────────────────────────
class OnboardingVaultResumeArt extends StatelessWidget {
  const OnboardingVaultResumeArt({
    super.key,
    required this.dark,
    required this.checklist,
  });

  final bool dark;
  final List<String> checklist;

  @override
  Widget build(BuildContext context) {
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: OnboardingTimeline(
          introMs: 1300,
          builder: (context, ms, loop) {
            return Container(
              padding: const EdgeInsets.all(OTSpacing.xl),
              decoration: BoxDecoration(
                color: OTColors.surface(dark),
                borderRadius: OTRadius.heroBorder,
                border: Border.all(color: OTColors.border(dark)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(OTSpacing.md),
                    decoration: BoxDecoration(
                      color: OTColors.surfaceSubtle(dark),
                      borderRadius: OTRadius.cardBorder,
                      border: Border.all(color: OTColors.borderStrong(dark)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.bookmark_rounded, size: 20, color: ink),
                        const SizedBox(width: OTSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'الإقليد · باب الأركان الأربعة',
                                textDirection: TextDirection.rtl,
                                style: OTTypography.arabicCardTitle(color: ink),
                              ),
                              Text(
                                Loc.pick(
                                  'Lanjutkan otomatis dari titik baca terakhir',
                                  'Resume automatically from exact checkpoint',
                                  'متابعة تلقائية من آخر موضع للقراءة',
                                ),
                                style: OTTypography.caption(color: muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: OTSpacing.base),
                  for (var i = 0; i < checklist.length; i++) ...[
                    Opacity(
                      opacity: _obPhase(ms, i * 240.0, i * 240.0 + 420),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: OTSpacing.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.verified_outlined, size: 18, color: ink),
                            const SizedBox(width: OTSpacing.sm),
                            Expanded(
                              child: Text(
                                checklist[i],
                                style: OTTypography.body(color: ink),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
