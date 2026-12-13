import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../core/app_config.dart';
import '../core/app_copy.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';

class OpenTurathMark extends StatelessWidget {
  const OpenTurathMark({super.key, this.size = 36, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final resolvedColor = color ?? OTColors.textPrimary(dark);
    if (AppConfig.isHasyimianEdition) {
      return Semantics(
        label: AppConfig.appName,
        image: true,
        child: Image.asset(
          'assets/images/hasyimian_logo.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          color: resolvedColor,
          filterQuality: FilterQuality.high,
          excludeFromSemantics: true,
        ),
      );
    }
    return Semantics(
        label: Loc.tr('appName'),
        image: true,
        child: SvgPicture.asset('assets/images/OpenTurath_logo_transparent.svg',
            width: size,
            height: size,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
            colorFilter: ColorFilter.mode(resolvedColor, BlendMode.srcIn)));
  }
}

class OpenTurathBrand extends StatelessWidget {
  const OpenTurathBrand(
      {super.key,
      this.compact = false,
      this.onDark = false,
      this.showSlogan = false});
  final bool compact;
  final bool onDark;
  final bool showSlogan;
  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = onDark || Theme.of(context).brightness == Brightness.dark;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      OpenTurathMark(
          size: compact ? 28 : 36, color: OTColors.textPrimary(dark)),
      const SizedBox(width: 10),
      Flexible(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            // Latin wordmark is a brand asset, independent of interface direction.
            Text(AppConfig.isHasyimianEdition ? AppConfig.appName : 'OpenTurath',
                textDirection: TextDirection.ltr,
                style: OTTypography.brandLogo(color: OTColors.textPrimary(dark))
                    .copyWith(
                        fontSize: compact ? OTFontSize.s18 : OTFontSize.s22)),
            if (showSlogan)
              Text(AppCopy.appTagline,
                  style: OTTypography.caption(
                      color: OTColors.textSecondary(dark))),
          ])),
    ]);
  }
}
