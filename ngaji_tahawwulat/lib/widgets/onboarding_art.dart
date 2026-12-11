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
import '../models/maktabah_book.dart';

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
/// BAB 1 (Interaktif): Panggung Koleksi 44 Kitab Maktabah Fikih Tahawwulat
/// ───────────────────────────────────────────────────────────────────────────
class OnboardingMaktabahCollectionArt extends StatefulWidget {
  const OnboardingMaktabahCollectionArt({super.key, required this.dark});
  final bool dark;

  @override
  State<OnboardingMaktabahCollectionArt> createState() =>
      _OnboardingMaktabahCollectionArtState();
}

class _OnboardingMaktabahCollectionArtState
    extends State<OnboardingMaktabahCollectionArt>
    with TickerProviderStateMixin {
  late final AnimationController _spring;
  late final AnimationController _pulse;

  static const _springDesc = SpringDescription(
    mass: 1.0,
    stiffness: 170,
    damping: 15,
  );

  @override
  void initState() {
    super.initState();
    _spring = AnimationController.unbounded(vsync: this);
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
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
    _spring.animateWith(SpringSimulation(_springDesc, 0.0, 1.0, 1.4));
  }

  @override
  void dispose() {
    _spring.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Widget _coverCard(String assetId, double w, double h, bool dark) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          borderRadius: OTRadius.xsBorder,
          border: Border.all(color: OTColors.border(dark)),
          boxShadow: [
            BoxShadow(
              color: OTColors.shadow.withValues(alpha: dark ? 0.36 : 0.16),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: OTRadius.xsBorder,
          child: Image.asset(
            'assets/covers/$assetId.webp',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => ColoredBox(
              color: OTColors.surfaceSubtle(dark),
              child: Icon(
                Icons.menu_book_rounded,
                color: OTColors.textSecondary(dark),
              ),
            ),
          ),
        ),
      );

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
              final lock = _spring.value.clamp(0.0, 1.15);
              final spread = 56.0 * lock;
              final breathe = math.sin(_pulse.value * 2 * math.pi) * 2.5;
              final bookCount = lock >= 0.85 ? 44 : (12 + (lock * 32).round());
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
                      width: 280,
                      height: 220,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(240, 220),
                            painter: _MaktabahArchStagePainter(
                              ink: ink,
                              subtle: OTColors.borderSubtle(dark),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset(-spread, 12),
                            child: Transform.rotate(
                              angle: -0.14 * lock,
                              child: _coverCard(
                                'al_usus_wal_munthalaqat',
                                92,
                                132,
                                dark,
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset(spread, 12),
                            child: Transform.rotate(
                              angle: 0.14 * lock,
                              child: _coverCard(
                                'an_nubdzah_as_sughra',
                                92,
                                132,
                                dark,
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset(0, -6 + breathe),
                            child: _coverCard(
                              'syarh_al_usus',
                              108,
                              154,
                              dark,
                            ),
                          ),
                        ],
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
                            Loc.isArabic
                                ? '${toArabicIndicDigits(bookCount)} كتابًا'
                                : Loc.pick(
                                    '$bookCount Kitab',
                                    '$bookCount Books',
                                    '${toArabicIndicDigits(bookCount)} كتابًا',
                                  ),
                            style: OTTypography.numeric(
                              OTTypography.button(color: ink),
                            ),
                          ),
                          Text(
                            Loc.pick(
                              '· 43 Offline',
                              '· 43 Offline Ready',
                              '· ٤٣ كتابًا أوفلاين',
                            ),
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

class _MaktabahArchStagePainter extends CustomPainter {
  const _MaktabahArchStagePainter({
    required this.ink,
    required this.subtle,
  });

  final Color ink;
  final Color subtle;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / 128.0;
    canvas.save();
    canvas.translate((size.width - 128 * s) / 2, (size.height - 128 * s) / 2);
    canvas.scale(s);

    canvas.drawCircle(
      const Offset(64, 64),
      56,
      Paint()
        ..color = subtle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final archPath = Path()
      ..moveTo(22, 108)
      ..lineTo(22, 42)
      ..quadraticBezierTo(22, 24, 64, 14)
      ..quadraticBezierTo(106, 24, 106, 42)
      ..lineTo(106, 108);
    canvas.drawPath(
      archPath,
      Paint()
        ..color = ink.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MaktabahArchStagePainter old) =>
      old.ink != ink || old.subtle != subtle;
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
      (
        ReaderPaperPreset.pureWhite,
        Loc.pick('Putih', 'White', 'أبيض'),
        ReaderPaperTheme.pureWhite,
      ),
      (
        ReaderPaperPreset.shamwaCream,
        Loc.pick('Krem', 'Cream', 'دافئ'),
        ReaderPaperTheme.shamwaCream,
      ),
      (
        ReaderPaperPreset.smartDark,
        Loc.pick('Malam', 'Night', 'ليلي'),
        ReaderPaperTheme.smartDark,
      ),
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
                        textAlign: TextAlign.start,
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
                              Loc.pick('Semua Kitab', 'All Books', 'جميع الكتب'),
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
