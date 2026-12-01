import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_expressive.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/scholarly_fonts.dart';
import '../models/agent_model.dart';

/// Kartu unggulan Khazanah Ulama dengan efek 3D pop-out:
/// bingkai kartu monokrom bersudut membulat, sedangkan potongan foto transparan
/// menyembul keluar melewati tepi atas bingkai dan rata di tepi bawah.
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
    final cardBorderColor = isDark
        ? Colors.white.withValues(alpha: _hovered ? 0.24 : 0.14)
        : Colors.black.withValues(alpha: _hovered ? 0.28 : 0.14);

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
          child: Padding(
            // Ruang atas agar bagian imamah dapat menyembul keluar dari kartu tanpa terpotong.
            padding: const EdgeInsets.only(top: 32),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 430;
                final portraitWidth = isCompact ? 130.0 : 160.0;
                final trailingPad = isCompact ? 134.0 : 172.0;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // 1. Bingkai kartu utama bersudut membulat
                    Material(
                      color: cardColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: OTRadius.cardBorder,
                        side: BorderSide(color: cardBorderColor, width: 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: widget.onOpen,
                        child: Stack(
                          children: [
                            // Sorotan radial halus di belakang posisi foto
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      center: const Alignment(0.76, -0.15),
                                      radius: 0.95,
                                      colors: [
                                        ink.withValues(alpha: 0.12),
                                        ink.withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Watermark kaligrafi Arab tipis
                            PositionedDirectional(
                              bottom: -8,
                              end: portraitWidth * 0.55,
                              child: IgnorePointer(
                                child: ExcludeSemantics(
                                  child: Text(
                                    'الحبيب عمر',
                                    textDirection: TextDirection.rtl,
                                    style: TextStyle(
                                      fontFamily: 'NativeArabicUI',
                                      fontSize: 48,
                                      fontWeight: FontWeight.w700,
                                      height: 1.3,
                                      color: ink.withValues(alpha: 0.06),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Konten teks & tombol aksi
                            ConstrainedBox(
                              constraints:
                                  const BoxConstraints(minHeight: 176),
                              child: Padding(
                                padding: EdgeInsetsDirectional.fromSTEB(
                                  isCompact ? 18 : 24,
                                  20,
                                  trailingPad,
                                  20,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: ink.withValues(alpha: 0.13),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            badgeKicker.toUpperCase(),
                                            style: OTTypography.caption(
                                                    color: ink)
                                                .copyWith(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ),
                                        if (widget.isFree)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              border: Border.all(
                                                  color: ink.withValues(
                                                      alpha: 0.35)),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              freeLabel.toUpperCase(),
                                              style: OTTypography.caption(
                                                      color: ink)
                                                  .copyWith(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: 0.5,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      Loc.text(widget.agent.title),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ScholarlyFonts.outfit(
                                        fontSize: isCompact ? 19 : 22,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                        color: ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.agent.titleArabic,
                                      textDirection: TextDirection.rtl,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'NativeArabicUI',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xCCFFFFFF),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      statsText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.caption(color: muted)
                                          .copyWith(fontSize: 12),
                                    ),
                                    const SizedBox(height: 14),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: ink,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 8),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                ctaLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: OTTypography.caption(
                                                  color: OTExpressive.hero,
                                                ).copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Icon(
                                              Loc.isArabic
                                                  ? Icons.arrow_back_rounded
                                                  : Icons.arrow_forward_rounded,
                                              size: 14,
                                              color: OTExpressive.hero,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // 2. Potongan foto transparan menyembul ke atas keluar dari frame kartu
                    PositionedDirectional(
                      end: isCompact ? 6 : 14,
                      top: -32,
                      bottom: 1,
                      width: portraitWidth,
                      child: IgnorePointer(
                        child: ClipRRect(
                          borderRadius: const BorderRadiusDirectional.only(
                            bottomEnd: Radius.circular(OTRadius.card),
                          ),
                          child: AnimatedScale(
                            scale: _hovered ? 1.03 : 1.0,
                            duration: const Duration(milliseconds: 180),
                            alignment: Alignment.bottomCenter,
                            child: Image.asset(
                              widget.imageAsset,
                              fit: BoxFit.contain,
                              alignment: Alignment.bottomCenter,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
