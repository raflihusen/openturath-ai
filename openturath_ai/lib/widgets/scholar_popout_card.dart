import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_expressive.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/scholarly_fonts.dart';
import '../models/agent_model.dart';

/// Metadata visual (potret cutout, khat Arab latar, label bidang) untuk tokoh Khazanah Ulama.
class ScholarVisualProfile {
  const ScholarVisualProfile({
    required this.assetPath,
    required this.arabicCalligraphy,
    required this.focusTagId,
    required this.focusTagEn,
    required this.focusTagAr,
    required this.aspectRatio,
  });

  final String assetPath;
  final String arabicCalligraphy;
  final String focusTagId;
  final String focusTagEn;
  final String focusTagAr;
  final double aspectRatio;

  String localizedTag() => Loc.isArabic
      ? focusTagAr
      : (Loc.language == 'en' ? focusTagEn : focusTagId);
}

/// Pemetaan visual resmi 7 ulama Khazanah Ulama.
abstract final class ScholarVisualCatalog {
  static const Map<String, ScholarVisualProfile> profiles = {
    'habib_umar': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/habib_umar.png',
      arabicCalligraphy: 'الحبيب عمر',
      focusTagId: 'Tasawuf & Dakwah',
      focusTagEn: 'Sufism & Adab',
      focusTagAr: 'التصوف والدعوة',
      aspectRatio: 0.953,
    ),
    'syaikh_al_buthi': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/syaikh_al_buthi.png',
      arabicCalligraphy: 'البوطي',
      focusTagId: 'Fikih & Pemikiran',
      focusTagEn: 'Fiqh & Thought',
      focusTagAr: 'الفقه والفكر',
      aspectRatio: 1.034,
    ),
    'syaikh_syarawi': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/syaikh_syarawi.png',
      arabicCalligraphy: 'الشعراوي',
      focusTagId: 'Tafsir Al-Qur\'an',
      focusTagEn: 'Qur\'anic Exegesis',
      focusTagAr: 'تفسير القرآن',
      aspectRatio: 1.112,
    ),
    'dr_yousry_gabr': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/dr_yousry_gabr.png',
      arabicCalligraphy: 'يسري جبر',
      focusTagId: 'Hadis & Tazkiyah',
      focusTagEn: 'Hadith & Tazkiyah',
      focusTagAr: 'الحديث والتزكية',
      aspectRatio: 1.025,
    ),
    'prof_ali_gomaa': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/prof_ali_gomaa.png',
      arabicCalligraphy: 'علي جمعة',
      focusTagId: 'Usul & Fatwa',
      focusTagEn: 'Usul & Fatwa',
      focusTagAr: 'الأصول والفتوى',
      aspectRatio: 0.776,
    ),
    'prof_ahmad_mabad': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/prof_ahmad_mabad.png',
      arabicCalligraphy: 'أحمد معبد',
      focusTagId: 'Ilmu Hadis',
      focusTagEn: 'Hadith Sciences',
      focusTagAr: 'علوم الحديث',
      aspectRatio: 0.803,
    ),
    'syaikh_awwamah': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/syaikh_awwamah.png',
      arabicCalligraphy: 'محمد عوامة',
      focusTagId: 'Tahqiq & Sanad',
      focusTagEn: 'Tahqiq & Hadith',
      focusTagAr: 'التحقيق والحديث',
      aspectRatio: 1.094,
    ),
    'hasyim_asyari': ScholarVisualProfile(
      assetPath: 'assets/images/scholars/hasyim_asyari.png',
      arabicCalligraphy: 'هاشم أشعري',
      focusTagId: 'Khazanah Nusantara',
      focusTagEn: 'Archipelago Turath',
      focusTagAr: 'التراث الإندونيسي',
      aspectRatio: 0.953,
    ),
  };

  static ScholarVisualProfile resolve(AgentModel agent) {
    return profiles[agent.id] ??
        ScholarVisualProfile(
          assetPath: agent.portraitAsset ??
              'assets/images/scholars/habib_umar.png',
          arabicCalligraphy: agent.titleArabic,
          focusTagId: 'Khazanah Ulama',
          focusTagEn: 'Scholar Khazanah',
          focusTagAr: 'تراث العلماء',
          aspectRatio: 0.953,
        );
  }
}

/// Kartu unggulan Khazanah Ulama bergaya Editorial Mihrab 3D Pop-Out:
/// - Bingkai monokrom penuh lebar slot dengan lengkung mihrab halus & radial studio halo.
/// - Potret half-body ulama menyembul 3D ke atas melewati frame rounded-corner,
///   dengan efek parallax-lift halus saat di-hover dan pemudaran lembut di tepi bawah.
class ScholarPopoutCard extends StatefulWidget {
  const ScholarPopoutCard({
    super.key,
    required this.agent,
    required this.onOpen,
    this.imageAsset,
    this.isFree = true,
    this.preferCompact = false,
  });

  final AgentModel agent;
  final VoidCallback onOpen;
  final String? imageAsset;
  final bool isFree;
  final bool preferCompact;

  @override
  State<ScholarPopoutCard> createState() => _ScholarPopoutCardState();
}

class _ScholarPopoutCardState extends State<ScholarPopoutCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBase = isDark ? OTColors.surface(true) : OTExpressive.hero;
    const ink = OTExpressive.white;
    const muted = OTExpressive.whiteMuted;
    final borderColor = isDark
        ? OTColors.border(true).withValues(alpha: _hovered ? 0.96 : 0.65)
        : OTColors.borderStrongLight.withValues(alpha: _hovered ? 0.58 : 0.30);

    final profile = ScholarVisualCatalog.resolve(widget.agent);
    final resolvedAsset = widget.imageAsset ?? profile.assetPath;
    final focusTag = profile.localizedTag();
    final freeLabel = Loc.isArabic
        ? 'مجاني'
        : (Loc.language == 'en' ? 'Free' : 'Gratis');
    final ctaLabel = Loc.isArabic
        ? 'اسأل الآن'
        : (Loc.language == 'en' ? 'Ask Now' : 'Tanya Sekarang');
    final statsText = widget.agent.subtitleAcademic.isNotEmpty
        ? widget.agent.subtitleAcademic
        : '';
    final descriptionText = widget.agent.description.trim();

    return Semantics(
      button: true,
      label: Loc.text(widget.agent.title),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: widget.onOpen,
          child: SizedBox(
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : 480.0;
                final isSpotlight = !widget.preferCompact && maxW >= 680;
                final isCompact = maxW < 420;

                final popOutTop = isSpotlight ? 42.0 : (isCompact ? 26.0 : 36.0);
                final cardMinHeight =
                    isSpotlight ? 222.0 : (isCompact ? 168.0 : 196.0);
                final totalPortraitHeight = cardMinHeight + popOutTop;
                final maxAllowedW =
                    isSpotlight ? 295.0 : (isCompact ? 164.0 : 244.0);
                final portraitWidth =
                    (totalPortraitHeight * profile.aspectRatio)
                        .clamp(138.0, maxAllowedW);
                final portraitEnd = isSpotlight ? 32.0 : (isCompact ? 4.0 : 8.0);
                final trailingPad = portraitWidth +
                    portraitEnd +
                    (isSpotlight ? 28.0 : (isCompact ? 8.0 : 10.0));
                final startPad = isSpotlight ? 32.0 : (isCompact ? 16.0 : 22.0);
                final vPad = isSpotlight ? 26.0 : (isCompact ? 18.0 : 20.0);

                return Padding(
                  padding: EdgeInsets.only(top: popOutTop),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // 1. Bingkai kartu monokrom panggung mihrab penuh selebar slot
                      SizedBox(
                        width: double.infinity,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          decoration: BoxDecoration(
                            borderRadius: OTRadius.cardBorder,
                            boxShadow: _hovered
                                ? [
                                    BoxShadow(
                                      color: OTExpressive.black
                                          .withValues(alpha: 0.34),
                                      blurRadius: 24,
                                      offset: const Offset(0, 12),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Material(
                            key: ValueKey(
                                'scholar_popout_card_surface_${widget.agent.id}'),
                            color: cardBase,
                            shape: RoundedRectangleBorder(
                              borderRadius: OTRadius.cardBorder,
                              side: BorderSide(color: borderColor, width: 1),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: widget.onOpen,
                              child: ConstrainedBox(
                                constraints:
                                    BoxConstraints(minHeight: cardMinHeight),
                                child: Stack(
                                  children: [
                                    // Lapisan latar: gradasi kedalaman + lengkung arkade mihrab + halo panggung
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: ExcludeSemantics(
                                          child: CustomPaint(
                                            painter:
                                                _ScholarMihrabStagePainter(
                                              isSpotlight: isSpotlight,
                                              hovered: _hovered,
                                              portraitCenterRatio: Directionality
                                                          .of(context) ==
                                                      TextDirection.rtl
                                                  ? ((portraitEnd +
                                                          portraitWidth *
                                                              0.48) /
                                                      math.max(maxW, 300.0))
                                                  : 1.0 -
                                                      ((portraitEnd +
                                                              portraitWidth *
                                                                  0.48) /
                                                          math.max(
                                                              maxW, 300.0)),
                                              glowColor: ink,
                                              lineColor: ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    // Kaligrafi Arab monumental hanya pada hero/spotlight lebar agar tetap lapang
                                    if (isSpotlight && maxW >= 780)
                                      PositionedDirectional(
                                        end: portraitWidth + portraitEnd + 22,
                                        top: 16,
                                        bottom: 16,
                                        child: IgnorePointer(
                                          child: ExcludeSemantics(
                                            child: Center(
                                              child: Text(
                                                profile.arabicCalligraphy,
                                                textDirection:
                                                    TextDirection.rtl,
                                                maxLines: 1,
                                                overflow: TextOverflow.clip,
                                                style: TextStyle(
                                                  fontFamily: 'NativeArabicUI',
                                                  fontSize: OTFontSize.s36,
                                                  fontWeight: FontWeight.w700,
                                                  height: 1.5,
                                                  color: ink.withValues(
                                                    alpha: _hovered
                                                        ? 0.08
                                                        : 0.055,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    // Konten teks rata kiri
                                    SizedBox(
                                      width: double.infinity,
                                      child: Padding(
                                        padding:
                                            EdgeInsetsDirectional.fromSTEB(
                                          startPad,
                                          vPad,
                                          trailingPad,
                                          vPad,
                                        ),
                                        child: Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: isSpotlight
                                                  ? 520
                                                  : double.infinity,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 6,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment
                                                          .center,
                                                  children: [
                                                    Container(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                        horizontal:
                                                            isCompact ? 8 : 10,
                                                        vertical: 4,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: ink.withValues(
                                                            alpha: 0.13),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(999),
                                                      ),
                                                      child: Text(
                                                        focusTag.toUpperCase(),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: OTTypography
                                                            .caption(
                                                          color: ink,
                                                        ).copyWith(
                                                          fontSize: isCompact
                                                              ? 9.5
                                                              : 10.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          letterSpacing:
                                                              isCompact
                                                                  ? 0.4
                                                                  : 0.65,
                                                        ),
                                                      ),
                                                    ),
                                                    if (widget.agent.isPrivateExclusive ||
                                                        widget.isFree)
                                                      Container(
                                                        padding: EdgeInsets
                                                            .symmetric(
                                                          horizontal:
                                                              isCompact ? 7 : 9,
                                                          vertical: 4,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: widget.agent
                                                                  .isPrivateExclusive
                                                              ? ink.withValues(
                                                                  alpha: 0.16)
                                                              : null,
                                                          border: Border.all(
                                                            color: ink
                                                                .withValues(
                                                              alpha: widget.agent
                                                                      .isPrivateExclusive
                                                                  ? 0.55
                                                                  : 0.36,
                                                            ),
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                      999),
                                                        ),
                                                        child: Text(
                                                          widget.agent
                                                                  .isPrivateExclusive
                                                              ? (Loc.isArabic
                                                                  ? 'خاص'
                                                                  : (Loc.language ==
                                                                          'en'
                                                                      ? 'EXCLUSIVE'
                                                                      : (widget.agent.badgeLabel ??
                                                                          'EKSKLUSIF')))
                                                              : freeLabel
                                                                  .toUpperCase(),
                                                          maxLines: 1,
                                                          style: OTTypography
                                                              .caption(
                                                            color: ink,
                                                          ).copyWith(
                                                            fontSize: isCompact
                                                                ? 9.5
                                                                : 10,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            letterSpacing: 0.5,
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                SizedBox(
                                                    height:
                                                        isSpotlight ? 14 : 10),
                                                Text(
                                                  Loc.text(widget.agent.title),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: ScholarlyFonts.outfit(
                                                    fontSize: isSpotlight
                                                        ? 26
                                                        : (isCompact
                                                            ? 18
                                                            : 20),
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -0.35,
                                                    height: 1.15,
                                                    color: ink,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  widget.agent.titleArabic,
                                                  textDirection:
                                                      TextDirection.rtl,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'NativeArabicUI',
                                                    fontSize: isSpotlight
                                                        ? 17.5
                                                        : (isCompact ? 14 : 15),
                                                    fontWeight: FontWeight.w600,
                                                    height: 1.35,
                                                    color: muted,
                                                  ),
                                                ),
                                                if (isSpotlight &&
                                                    descriptionText
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    descriptionText,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: OTTypography.body(
                                                      color: muted,
                                                    ).copyWith(
                                                      fontSize: OTFontSize.s14,
                                                      height: 1.45,
                                                    ),
                                                  ),
                                                ] else if (statsText
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    statsText,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: OTTypography.caption(
                                                      color: muted,
                                                    ).copyWith(
                                                      fontSize: isCompact
                                                          ? OTFontSize.s11
                                                          : OTFontSize.s12,
                                                    ),
                                                  ),
                                                ],
                                                SizedBox(
                                                    height:
                                                        isSpotlight ? 18 : 14),
                                                Wrap(
                                                  spacing: 14,
                                                  runSpacing: 8,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment
                                                          .center,
                                                  children: [
                                                    DecoratedBox(
                                                      decoration: BoxDecoration(
                                                        color: ink,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(999),
                                                      ),
                                                      child: Padding(
                                                        padding: EdgeInsets
                                                            .symmetric(
                                                          horizontal:
                                                              isSpotlight
                                                                  ? 18
                                                                  : 14,
                                                          vertical: isSpotlight
                                                              ? 10
                                                              : 8,
                                                        ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Flexible(
                                                              child: Text(
                                                                ctaLabel,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    OTTypography
                                                                        .caption(
                                                                  color:
                                                                      OTExpressive
                                                                          .hero,
                                                                ).copyWith(
                                                                  fontSize:
                                                                      isSpotlight
                                                                          ? 13
                                                                          : 12,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                width: 6),
                                                            Icon(
                                                              Loc.isArabic
                                                                  ? Icons
                                                                      .arrow_back_rounded
                                                                  : Icons
                                                                      .arrow_forward_rounded,
                                                              size: 14.5,
                                                              color:
                                                                  OTExpressive
                                                                      .hero,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    if (isSpotlight &&
                                                        statsText.isNotEmpty)
                                                      Text(
                                                        statsText,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: OTTypography
                                                            .caption(
                                                          color: muted,
                                                        ).copyWith(
                                                          fontSize: OTFontSize.s12,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // 2. Potret setengah badan 3D pop-out dengan lift halus saat hover
                      PositionedDirectional(
                        end: portraitEnd,
                        top: -popOutTop,
                        bottom: 0,
                        width: portraitWidth,
                        child: IgnorePointer(
                          child: ClipRRect(
                            borderRadius: const BorderRadiusDirectional.only(
                              bottomEnd: Radius.circular(OTRadius.card),
                            ),
                            child: AnimatedSlide(
                              offset: _hovered
                                  ? const Offset(0, -0.02)
                                  : Offset.zero,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: AnimatedScale(
                                scale: _hovered ? 1.04 : 1.0,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.bottomCenter,
                                child: ShaderMask(
                                  shaderCallback: (bounds) =>
                                      const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: [0.0, 0.89, 1.0],
                                    colors: [
                                      OTExpressive.white,
                                      OTExpressive.white,
                                      OTExpressive.transparent,
                                    ],
                                  ).createShader(bounds),
                                  blendMode: BlendMode.dstIn,
                                  child: Image.asset(
                                    resolvedAsset,
                                    key: ValueKey(
                                        'scholar_popout_card_portrait_${widget.agent.id}'),
                                    fit: BoxFit.contain,
                                    alignment: Alignment.bottomCenter,
                                    filterQuality: FilterQuality.high,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ScholarMihrabStagePainter extends CustomPainter {
  const _ScholarMihrabStagePainter({
    required this.isSpotlight,
    required this.hovered,
    required this.portraitCenterRatio,
    required this.glowColor,
    required this.lineColor,
  });

  final bool isSpotlight;
  final bool hovered;
  final double portraitCenterRatio;
  final Color glowColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * portraitCenterRatio.clamp(0.55, 0.86);
    final cy = size.height * 0.46;
    final radius = (size.height * (isSpotlight ? 1.12 : 1.05))
        .clamp(110.0, 270.0);

    // 1. Halo studio lembut di balik bahu & kepala potret
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          glowColor.withValues(alpha: hovered ? 0.19 : 0.12),
          glowColor.withValues(alpha: hovered ? 0.07 : 0.04),
          glowColor.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: radius));
    canvas.drawCircle(Offset(cx, cy), radius, glowPaint);

    // 2. Arkade mihrab ganda tipis tepat di belakang potret ulama
    final archPaintOuter = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = lineColor.withValues(alpha: hovered ? 0.13 : 0.075);
    final archPaintInner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = lineColor.withValues(alpha: hovered ? 0.09 : 0.045);

    void drawMihrabArch(double halfW, double topY, Paint paint) {
      final archLeft = cx - halfW;
      final archRight = cx + halfW;
      final path = Path()
        ..moveTo(archLeft, size.height + 4)
        ..lineTo(archLeft, topY + halfW * 0.9)
        ..quadraticBezierTo(cx, topY - halfW * 0.35, archRight, topY + halfW * 0.9)
        ..lineTo(archRight, size.height + 4);
      canvas.drawPath(path, paint);
    }

    final baseHalfW = isSpotlight ? 116.0 : 86.0;
    drawMihrabArch(baseHalfW, isSpotlight ? 18.0 : 14.0, archPaintOuter);
    drawMihrabArch(
        baseHalfW - 14.0, isSpotlight ? 32.0 : 26.0, archPaintInner);

    // 3. Kurva mengalir dari kiri ke kanan menghubungkan teks dan relung ulama
    final wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = lineColor.withValues(alpha: 0.038);
    for (var i = 0; i < 2; i++) {
      final path = Path()
        ..moveTo(size.width * (0.18 + i * 0.14), -18)
        ..cubicTo(
          size.width * 0.55,
          size.height * 0.22,
          size.width * 0.36,
          size.height * 0.80,
          cx - baseHalfW + i * 24,
          size.height + 16,
        );
      canvas.drawPath(path, wavePaint);
    }
  }

  @override
  bool shouldRepaint(_ScholarMihrabStagePainter old) =>
      old.isSpotlight != isSpotlight ||
      old.hovered != hovered ||
      old.portraitCenterRatio != portraitCenterRatio;
}
