import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_expressive.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/scholarly_fonts.dart';
import '../models/agent_model.dart';

/// Kartu unggulan Khazanah Ulama dengan efek 3D pop-out:
/// bingkai kartu monokrom penuh lebar slot bersudut membulat,
/// sedangkan potret ulama menyembul keluar melewati tepi atas bingkai
/// dan membaur halus pada tepi bawah kartu.
class ScholarPopoutCard extends StatefulWidget {
  const ScholarPopoutCard({
    super.key,
    required this.agent,
    required this.onOpen,
    this.imageAsset = 'assets/images/habib_umar_cutout.png',
    this.isFree = true,
  });

  final AgentModel agent;
  final VoidCallback onOpen;
  final String imageAsset;
  final bool isFree;

  @override
  State<ScholarPopoutCard> createState() => _ScholarPopoutCardState();
}

class _ScholarPopoutCardState extends State<ScholarPopoutCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? OTColors.surface(true) : OTExpressive.hero;
    const ink = OTExpressive.white;
    const muted = OTExpressive.whiteMuted;
    final borderColor = isDark
        ? OTColors.border(true).withValues(alpha: _hovered ? 0.92 : 0.65)
        : OTColors.borderStrongLight.withValues(alpha: _hovered ? 0.55 : 0.28);

    final badgeKicker = Loc.isArabic
        ? 'تراث العلماء'
        : (Loc.language == 'en' ? 'Scholar Khazanah' : 'Khazanah Ulama');
    final freeLabel = Loc.isArabic
        ? 'مجاني'
        : (Loc.language == 'en' ? 'Free' : 'Gratis');
    final ctaLabel = Loc.isArabic
        ? 'اسأل الآن'
        : (Loc.language == 'en' ? 'Ask Now' : 'Tanya Sekarang');
    final statsText = widget.agent.subtitleAcademic.isNotEmpty
        ? widget.agent.subtitleAcademic
        : '410 Ceramah · 2,7 Juta Kata';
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
                    : 600.0;
                final isWide = maxW >= 680;
                final isCompact = maxW < 440;

                final popOutTop = isWide ? 44.0 : (isCompact ? 26.0 : 34.0);
                final cardMinHeight =
                    isWide ? 216.0 : (isCompact ? 160.0 : 192.0);
                final portraitWidth =
                    isWide ? 204.0 : (isCompact ? 140.0 : 176.0);
                final portraitEnd = isWide ? 36.0 : (isCompact ? 6.0 : 20.0);
                final trailingPad = portraitWidth + portraitEnd +
                    (isWide ? 28.0 : (isCompact ? 8.0 : 18.0));
                final horizontalStartPad =
                    isWide ? 32.0 : (isCompact ? 16.0 : 24.0);
                final verticalPad = isWide ? 26.0 : (isCompact ? 18.0 : 20.0);

                return Padding(
                  // Ruang atas menyediakan tempat bagi bagian kepala/imamah untuk menyembul.
                  padding: EdgeInsets.only(top: popOutTop),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // 1. Bingkai kartu penuh selebar kontainer
                      SizedBox(
                        width: double.infinity,
                        child: Material(
                          key: const ValueKey('scholar_popout_card_surface'),
                          color: cardColor,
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
                                  // Kurva arsitektural halus & sorotan studio di balik potret
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: ExcludeSemantics(
                                        child: CustomPaint(
                                          painter: _ScholarCardBackdropPainter(
                                            glowFocalX: isWide ? 0.80 : 0.74,
                                            lineColor: ink.withValues(
                                                alpha: 0.045),
                                            glowColor:
                                                ink.withValues(alpha: 0.11),
                                            edgeFadeColor:
                                                OTExpressive.transparent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Kaligrafi Arab utuh di sebelah potret sebagai jembatan visual
                                  if (maxW >= 740 &&
                                      widget.agent.titleArabic.isNotEmpty)
                                    PositionedDirectional(
                                      end: portraitWidth + portraitEnd + 24,
                                      top: 16,
                                      bottom: 16,
                                      child: IgnorePointer(
                                        child: ExcludeSemantics(
                                          child: Center(
                                            child: Text(
                                              'الحبيب عمر',
                                              textDirection: TextDirection.rtl,
                                              maxLines: 1,
                                              overflow: TextOverflow.clip,
                                              style: TextStyle(
                                                fontFamily: 'NativeArabicUI',
                                                fontSize: 44,
                                                fontWeight: FontWeight.w700,
                                                height: 1.5,
                                                color:
                                                    ink.withValues(alpha: 0.055),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  // Konten utama kartu rata kiri
                                  SizedBox(
                                    width: double.infinity,
                                    child: Padding(
                                      padding: EdgeInsetsDirectional.fromSTEB(
                                        horizontalStartPad,
                                        verticalPad,
                                        trailingPad,
                                        verticalPad,
                                      ),
                                      child: Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth:
                                                isWide ? 540 : double.infinity,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 6,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Container(
                                                    padding: EdgeInsets.symmetric(
                                                      horizontal:
                                                          isCompact ? 8 : 10,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: ink.withValues(
                                                          alpha: 0.13),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              999),
                                                    ),
                                                    child: Text(
                                                      badgeKicker.toUpperCase(),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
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
                                                            isCompact ? 0.5 : 0.7,
                                                      ),
                                                    ),
                                                  ),
                                                  if (widget.isFree)
                                                    Container(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                        horizontal:
                                                            isCompact ? 7 : 9,
                                                        vertical: 4,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        border: Border.all(
                                                          color: ink.withValues(
                                                              alpha: 0.36),
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(999),
                                                      ),
                                                      child: Text(
                                                        freeLabel.toUpperCase(),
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
                                                  height: isWide ? 14 : 10),
                                              Text(
                                                Loc.text(widget.agent.title),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: ScholarlyFonts.outfit(
                                                  fontSize: isWide
                                                      ? 26
                                                      : (isCompact ? 19 : 22),
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: -0.4,
                                                  height: 1.15,
                                                  color: ink,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                widget.agent.titleArabic,
                                                textDirection:
                                                    TextDirection.rtl,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'NativeArabicUI',
                                                  fontSize: isWide ? 18 : 15,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.35,
                                                  color: muted,
                                                ),
                                              ),
                                              if (isWide &&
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
                                                    fontSize: 13.5,
                                                    height: 1.45,
                                                  ),
                                                ),
                                              ] else ...[
                                                const SizedBox(height: 6),
                                                Text(
                                                  statsText,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: OTTypography.caption(
                                                    color: muted,
                                                  ).copyWith(fontSize: 12),
                                                ),
                                              ],
                                              SizedBox(
                                                  height: isWide ? 18 : 14),
                                              Wrap(
                                                spacing: 14,
                                                runSpacing: 8,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      color: ink,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              999),
                                                    ),
                                                    child: Padding(
                                                      padding: EdgeInsets
                                                          .symmetric(
                                                        horizontal:
                                                            isWide ? 18 : 14,
                                                        vertical:
                                                            isWide ? 10 : 8,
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
                                                              style: OTTypography
                                                                  .caption(
                                                                color:
                                                                    OTExpressive
                                                                        .hero,
                                                              ).copyWith(
                                                                fontSize: isWide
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
                                                            size: 15,
                                                            color: OTExpressive
                                                                .hero,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  if (isWide)
                                                    Text(
                                                      statsText,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style:
                                                          OTTypography.caption(
                                                        color: muted,
                                                      ).copyWith(
                                                        fontSize: 12.5,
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
                      // 2. Potret transparan 3D pop-out: kepala menyembul di atas kartu,
                      //    bagian paling bawah memudar lembut menyatu dengan dasar kartu.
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
                            child: AnimatedScale(
                              scale: _hovered ? 1.035 : 1.0,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.bottomCenter,
                              child: ShaderMask(
                                shaderCallback: (bounds) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: [0.0, 0.87, 1.0],
                                  colors: [
                                    OTExpressive.white,
                                    OTExpressive.white,
                                    OTExpressive.transparent,
                                  ],
                                ).createShader(bounds),
                                blendMode: BlendMode.dstIn,
                                child: Image.asset(
                                  widget.imageAsset,
                                  key: const ValueKey(
                                      'scholar_popout_card_portrait'),
                                  fit: BoxFit.contain,
                                  alignment: Alignment.bottomCenter,
                                  filterQuality: FilterQuality.high,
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

class _ScholarCardBackdropPainter extends CustomPainter {
  const _ScholarCardBackdropPainter({
    required this.glowFocalX,
    required this.lineColor,
    required this.glowColor,
    required this.edgeFadeColor,
  });

  final double glowFocalX;
  final Color lineColor;
  final Color glowColor;
  final Color edgeFadeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final glowCenter = Offset(size.width * glowFocalX, size.height * 0.45);
    final glowRadius = (size.height * 1.15).clamp(120.0, 280.0);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [glowColor, edgeFadeColor],
      ).createShader(Rect.fromCircle(center: glowCenter, radius: glowRadius));
    canvas.drawCircle(glowCenter, glowRadius, glowPaint);

    final foldPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = lineColor;
    for (var i = 0; i < 3; i++) {
      final path = Path()
        ..moveTo(size.width * (0.28 + i * 0.14), -24)
        ..cubicTo(
          size.width * 0.72,
          size.height * 0.15,
          size.width * 0.32,
          size.height * 0.78,
          size.width * (0.86 + i * 0.10),
          size.height + 24,
        );
      canvas.drawPath(path, foldPaint);
    }
  }

  @override
  bool shouldRepaint(_ScholarCardBackdropPainter oldDelegate) =>
      oldDelegate.glowFocalX != glowFocalX ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.glowColor != glowColor;
}
