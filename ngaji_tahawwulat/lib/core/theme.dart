import 'package:flutter/material.dart';
import 'scholarly_fonts.dart';
import 'design/ot_colors.dart';
import 'design/ot_radius.dart';
import 'design/ot_typography.dart';

// OpenTurath AI: Monochrome Editorial Theme (Quiet Scholar Adaptive)
class AppTheme {
  // ── 1. Light Mode Tokens (Warm Archival Paper) ───────────────────────────
  static const Color canvasLight = OTColors.canvasLight;
  static const Color surfaceCardLight = OTColors.surfaceLight;
  static const Color surfaceHeaderLight = OTColors.surfaceLight;
  static const Color borderLight = OTColors.borderLight;
  static const Color borderSubtleLight = OTColors.borderSubtleLight;
  static const Color textPrimaryLight = OTColors.textPrimaryLight;
  static const Color textSecondaryLight = OTColors.textSecondaryLight;
  static const Color textTertiaryLight = OTColors.textTertiaryLight;
  static const Color accentLight = OTColors.accentLight;
  static const Color pillActionBgLight = OTColors.accentLight;
  static const Color pillActionTextLight = OTColors.onAccentLight;
  static const Color pillSecondaryBgLight = OTColors.surfaceSubtleLight;
  static const Color citationBgLight = OTColors.surfaceSubtleLight;
  static const Color citationTextLight = OTColors.textPrimaryLight;
  static const Color queryBoxBgLight = OTColors.surfaceLight;

  // ── 1b. Token Navigasi & Status ───────────────────────────────────────────
  // Status kritis memakai ikon dan pesan eksplisit di atas palet monokrom.

  // ── 2. Dark Mode Tokens (Quiet Obsidian Scholar) ─────────────────────────
  static const Color canvasDark = OTColors.canvasDark;
  static const Color surfaceCardDark = OTColors.surfaceDark;
  static const Color surfaceHeaderDark = OTColors.surfaceDark;
  static const Color borderDark = OTColors.borderDark;
  static const Color borderSubtleDark = OTColors.borderSubtleDark;
  static const Color textPrimaryDark = OTColors.textPrimaryDark;
  static const Color textSecondaryDark = OTColors.textSecondaryDark;
  static const Color textTertiaryDark = OTColors.textTertiaryDark;
  static const Color accentDark = OTColors.accentDark;
  static const Color pillActionBgDark = OTColors.accentDark;
  static const Color pillActionTextDark = OTColors.onAccentDark;
  static const Color pillSecondaryBgDark = OTColors.surfaceSubtleDark;
  static const Color citationBgDark = OTColors.surfaceSubtleDark;
  static const Color citationTextDark = OTColors.textPrimaryDark;
  static const Color queryBoxBgDark = OTColors.surfaceDark;
  static const Color surfaceElevated = OTColors.surfaceSubtleDark;
  static const Color readingCanvasParchmentLight = Color(0xFFFAF7F0);
  static const Color readingCanvasParchmentDark = Color(0xFF17191C);

  // ── 3. Backwards Compatibility Aliases ────────────────────────────────────
  static const Color lmLightCanvas = canvasLight;
  static const Color lmLightSurface = surfaceCardLight;
  static const Color lmLightBorder = borderLight;
  static const Color lmLightAccent = accentLight;

  static const Color lmDarkCanvas = canvasDark;
  static const Color lmDarkSurface = surfaceCardDark;
  static const Color lmDarkBorder = borderDark;
  static const Color lmDarkAccent = accentDark;

  // ── 4. Geometri & Radius Apple HIG (3 Nilai Baku: 8, 16, 100) ───────────────
  static const double radiusXS = OTRadius.xs; // Kecil: tag, tooltip
  static const double radiusCard = OTRadius.card; // Kartu
  static const double radiusM = OTRadius.card; // Alias untuk kompatibilitas
  static const double radiusS = OTRadius.xs;
  static const double radiusL = OTRadius.card;
  static const double radiusFull = OTRadius.chip; // Pil: chip, avatar
  static const double radiusPill = OTRadius.button; // Tombol pil

  // ── 5. Gradients ──────────────────────────────────────────────────────────

  // Dark Theme
  // Satu transisi halaman untuk semua rute Material: pudar-maju yang singkat.
  // iOS tetap memakai transisi Cupertino agar gestur geser-kembali bekerja.
  static const PageTransitionsTheme _pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    },
  );

  static ThemeData get darkTheme => _withComponents(_darkBase, true);

  static ThemeData get _darkBase {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme(
        brightness: Brightness.dark,
        primary: accentDark,
        onPrimary: OTColors.onAccentDark,
        primaryContainer: OTColors.primaryContainerDark,
        onPrimaryContainer: OTColors.onPrimaryContainerDark,
        secondary: pillActionBgDark,
        onSecondary: canvasDark,
        secondaryContainer: pillSecondaryBgDark,
        onSecondaryContainer: textPrimaryDark,
        tertiary: textSecondaryDark,
        onTertiary: canvasDark,
        tertiaryContainer: pillSecondaryBgDark,
        onTertiaryContainer: textPrimaryDark,
        error: OTColors.destructiveDark,
        onError: OTColors.onAccentDark,
        errorContainer: OTColors.errorContainerDark,
        onErrorContainer: OTColors.destructiveDark,
        surface: canvasDark,
        onSurface: textPrimaryDark,
        surfaceContainerLowest: canvasDark,
        surfaceContainerLow: canvasDark,
        surfaceContainer: surfaceCardDark,
        surfaceContainerHigh: surfaceElevated,
        surfaceContainerHighest: pillSecondaryBgDark,
        outline: borderDark,
        outlineVariant: borderSubtleDark,
        inverseSurface: surfaceCardLight,
        inversePrimary: accentLight,
        scrim: Colors.black,
        shadow: Colors.black,
      ),
      scaffoldBackgroundColor: canvasDark,
      textTheme: _buildTextTheme(Brightness.dark),
      // Satu ikon kembali di semua platform: panah, bukan chevron iOS.
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            const Icon(Icons.arrow_back_rounded, size: 22),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvasDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: ScholarlyFonts.outfit(
          fontSize: OTFontSize.s18,
          fontWeight: FontWeight.w600,
          color: textPrimaryDark,
          letterSpacing: -0.3,
        ),
        iconTheme: const IconThemeData(color: textPrimaryDark, size: 22),
        actionsIconTheme:
            const IconThemeData(color: textSecondaryDark, size: 22),
      ),
      cardTheme: CardThemeData(
        color: surfaceCardDark,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusL),
          side: const BorderSide(color: borderDark, width: 1),
        ),
      ),
      pageTransitionsTheme: _pageTransitions,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: pillActionBgDark,
          foregroundColor: pillActionTextDark,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OTRadius.button)),
          textStyle: ScholarlyFonts.outfit(
            fontSize: OTFontSize.s14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimaryDark,
          side: const BorderSide(color: borderDark, width: 1),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OTRadius.button)),
          textStyle: ScholarlyFonts.outfit(
            fontSize: OTFontSize.s14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtleDark,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceCardDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(OTRadius.sheet)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: ScholarlyFonts.outfit(
          color: textPrimaryDark,
          fontSize: OTFontSize.s14,
          fontWeight: FontWeight.w400,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
          side: const BorderSide(color: borderDark, width: 1),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: queryBoxBgDark,
        hintStyle: ScholarlyFonts.outfit(
          color: textTertiaryDark,
          fontSize: OTFontSize.s14,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
          borderSide:
              const BorderSide(color: OTColors.borderDark, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
          borderSide:
              const BorderSide(color: OTColors.borderDark, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
          borderSide: const BorderSide(color: accentDark, width: 1.5),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: surfaceElevated,
          borderRadius: BorderRadius.circular(radiusXS),
          border: Border.all(color: borderDark, width: 1),
        ),
        textStyle: ScholarlyFonts.outfit(
          color: textPrimaryDark,
          fontSize: OTFontSize.s12,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: OTColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: const Color(0x66000000),
        menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.card),
          side: const BorderSide(color: OTColors.borderDark, width: 0.8),
        ),
      ),
      dialogTheme: DialogThemeData(
        constraints: const BoxConstraints(maxWidth: 560),
        backgroundColor: surfaceCardDark,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: ScholarlyFonts.outfit(
          fontSize: OTFontSize.s18,
          fontWeight: FontWeight.w600,
          color: textPrimaryDark,
        ),
        contentTextStyle: ScholarlyFonts.outfit(
          fontSize: OTFontSize.s14,
          color: textSecondaryDark,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(OTRadius.dialog)),
          side: BorderSide(color: borderDark, width: 1),
        ),
      ),
    );
  }

  // Light Theme
  static ThemeData get lightTheme => _withComponents(_lightBase, false);

  static ThemeData get _lightBase {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: accentLight,
        onPrimary: OTColors.onAccentLight,
        primaryContainer: OTColors.primaryContainerLight,
        onPrimaryContainer: OTColors.onPrimaryContainerLight,
        secondary: pillActionBgLight,
        onSecondary: Colors.white,
        secondaryContainer: pillSecondaryBgLight,
        onSecondaryContainer: textPrimaryLight,
        tertiary: textSecondaryLight,
        onTertiary: surfaceCardLight,
        tertiaryContainer: pillSecondaryBgLight,
        onTertiaryContainer: textPrimaryLight,
        error: OTColors.destructiveLight,
        onError: OTColors.surfaceLight,
        errorContainer: OTColors.errorContainerLight,
        onErrorContainer: OTColors.destructiveLight,
        surface: canvasLight,
        onSurface: textPrimaryLight,
        surfaceContainerLowest: surfaceCardLight,
        surfaceContainerLow: canvasLight,
        surfaceContainer: surfaceCardLight,
        surfaceContainerHigh: pillSecondaryBgLight,
        surfaceContainerHighest: pillSecondaryBgLight,
        outline: borderLight,
        outlineVariant: borderSubtleLight,
        inverseSurface: surfaceCardDark,
        inversePrimary: accentDark,
        scrim: Colors.black,
        shadow: Colors.black,
      ),
      scaffoldBackgroundColor: canvasLight,
      textTheme: _buildTextTheme(Brightness.light),
      // Satu ikon kembali di semua platform: panah, bukan chevron iOS.
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            const Icon(Icons.arrow_back_rounded, size: 22),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvasLight,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: ScholarlyFonts.outfit(
          fontSize: OTFontSize.s18,
          fontWeight: FontWeight.w600,
          color: textPrimaryLight,
          letterSpacing: -0.3,
        ),
        iconTheme: const IconThemeData(color: textPrimaryLight, size: 22),
        actionsIconTheme:
            const IconThemeData(color: textSecondaryLight, size: 22),
      ),
      cardTheme: CardThemeData(
        color: surfaceCardLight,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusL),
          side: const BorderSide(color: borderLight, width: 1),
        ),
      ),
      pageTransitionsTheme: _pageTransitions,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: pillActionBgLight,
          foregroundColor: pillActionTextLight,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OTRadius.button)),
          textStyle: ScholarlyFonts.outfit(
            fontSize: OTFontSize.s14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimaryLight,
          side: const BorderSide(color: borderLight, width: 1),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OTRadius.button)),
          textStyle: ScholarlyFonts.outfit(
            fontSize: OTFontSize.s14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtleLight,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceCardLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(OTRadius.sheet)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: textPrimaryLight,
        contentTextStyle: ScholarlyFonts.outfit(
          color: Colors.white,
          fontSize: OTFontSize.s14,
          fontWeight: FontWeight.w400,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: queryBoxBgLight,
        hintStyle: ScholarlyFonts.outfit(
          color: textTertiaryLight,
          fontSize: OTFontSize.s14,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
          borderSide:
              const BorderSide(color: OTColors.borderLight, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
          borderSide:
              const BorderSide(color: OTColors.borderLight, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OTRadius.input),
          borderSide: const BorderSide(color: accentLight, width: 1.5),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: textPrimaryLight,
          borderRadius: BorderRadius.circular(radiusXS),
        ),
        textStyle: ScholarlyFonts.outfit(
          color: Colors.white,
          fontSize: OTFontSize.s12,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: OTColors.surfaceLight,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: const Color(0x1F000000),
        menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.card),
          side: const BorderSide(color: OTColors.borderLight, width: 0.8),
        ),
      ),
      dialogTheme: DialogThemeData(
        constraints: const BoxConstraints(maxWidth: 560),
        backgroundColor: surfaceCardLight,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: ScholarlyFonts.outfit(
          fontSize: OTFontSize.s18,
          fontWeight: FontWeight.w600,
          color: textPrimaryLight,
        ),
        contentTextStyle: ScholarlyFonts.outfit(
          fontSize: OTFontSize.s14,
          color: textSecondaryLight,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(OTRadius.dialog)),
          side: BorderSide(color: borderLight, width: 1),
        ),
      ),
    );
  }

  static TextStyle _fontNewsreader({
    required double fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    if (OTTypography.useSystemFontFallback) {
      return TextStyle(
        fontFamily: 'GoogleSans',
        fontFamilyFallback: const ['IBMPlexSansArabic'],
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      );
    }
    return ScholarlyFonts.newsreader(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextStyle _fontOutfit({
    required double fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    if (OTTypography.useSystemFontFallback) {
      return TextStyle(
        fontFamily: 'GoogleSans',
        fontFamilyFallback: const ['IBMPlexSansArabic'],
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      );
    }
    return ScholarlyFonts.outfit(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  // ── Text Theme Generator ──────────────────────────────────────────────────
  /// Satu lapis komponen untuk kedua tema: tombol tegas beradius arsitektural
  /// (`OTRadius.button`), chip tajam, pilihan teks berpalet arsip, dan bilah
  /// gulir terintegrasi tanpa bentuk kapsul generik.
  static ThemeData _withComponents(ThemeData base, bool dark) {
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(OTRadius.button),
    );
    final chipShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(OTRadius.chip),
    );
    const size = Size(0, 44);
    const padding = EdgeInsets.symmetric(horizontal: 20);
    final label = OTTypography.button();
    final filled = FilledButton.styleFrom(
      backgroundColor: OTColors.accent(dark),
      foregroundColor: OTColors.onAccent(dark),
      disabledBackgroundColor: OTColors.surfaceSubtle(dark),
      disabledForegroundColor: muted,
      elevation: 0,
      minimumSize: size,
      padding: padding,
      shape: buttonShape,
      textStyle: label,
    );
    TextStyle navLabel(Set<WidgetState> states) => OTTypography.caption(
          color: states.contains(WidgetState.selected) ? ink : muted,
        ).copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w400);
    IconThemeData navIcon(Set<WidgetState> states) => IconThemeData(
        size: 24, color: states.contains(WidgetState.selected) ? ink : muted);
    return base.copyWith(
      appBarTheme: base.appBarTheme
          .copyWith(titleTextStyle: OTTypography.screenTitle(color: ink)),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: OTColors.accent(dark),
        selectionColor: OTColors.accent(dark).withValues(alpha: 0.22),
        selectionHandleColor: OTColors.accent(dark),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return OTColors.borderStrong(dark);
          }
          return OTColors.border(dark).withValues(alpha: 0.45);
        }),
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(3),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filled),
      elevatedButtonTheme: ElevatedButtonThemeData(style: filled),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: BorderSide(color: OTColors.borderStrong(dark)),
          minimumSize: size,
          padding: padding,
          shape: buttonShape,
          textStyle: label,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: OTColors.accent(dark),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: buttonShape,
          textStyle: label,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: OTColors.surfaceSubtle(dark),
        selectedColor: OTColors.accent(dark),
        disabledColor: OTColors.surfaceSubtle(dark),
        side: BorderSide(color: OTColors.borderSubtle(dark)),
        shape: chipShape,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        labelStyle: OTTypography.captionMedium(
          color: WidgetStateColor.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? OTColors.onAccent(dark)
                  : ink),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: OTColors.surface(dark),
        indicatorColor: OTColors.primaryContainer(dark),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(navLabel),
        iconTheme: WidgetStateProperty.resolveWith(navIcon),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: OTColors.surface(dark),
        indicatorColor: OTColors.primaryContainer(dark),
        selectedIconTheme: IconThemeData(size: 24, color: ink),
        unselectedIconTheme: IconThemeData(size: 24, color: muted),
        selectedLabelTextStyle: OTTypography.bodyMedium(color: ink),
        unselectedLabelTextStyle: OTTypography.body(color: muted),
      ),
    );
  }

  static TextTheme _buildTextTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primary = isDark ? textPrimaryDark : textPrimaryLight;
    final secondary = isDark ? textSecondaryDark : textSecondaryLight;
    final tertiary = isDark ? textTertiaryDark : textTertiaryLight;

    return TextTheme(
      displayLarge: _fontNewsreader(
          fontSize: OTFontSize.s36,
          fontWeight: FontWeight.w700,
          color: primary,
          letterSpacing: -0.6),
      displayMedium: _fontNewsreader(
          fontSize: OTFontSize.s26,
          fontWeight: FontWeight.w600,
          color: primary,
          letterSpacing: -0.4),
      headlineLarge: _fontNewsreader(
          fontSize: OTFontSize.s26,
          fontWeight: FontWeight.w600,
          color: primary,
          letterSpacing: -0.3),
      headlineMedium: _fontNewsreader(
          fontSize: OTFontSize.s20,
          fontWeight: FontWeight.w600,
          color: primary,
          letterSpacing: -0.2),
      titleLarge: _fontNewsreader(
          fontSize: OTFontSize.s16,
          fontWeight: FontWeight.w600,
          color: primary,
          letterSpacing: -0.1),
      titleMedium: _fontOutfit(
          fontSize: OTFontSize.s16,
          fontWeight: FontWeight.w600,
          color: primary),
      titleSmall: _fontOutfit(
          fontSize: OTFontSize.s14,
          fontWeight: FontWeight.w600,
          color: secondary),
      bodyLarge: _fontOutfit(
          fontSize: OTFontSize.s16,
          fontWeight: FontWeight.w400,
          color: primary,
          height: 1.55),
      bodyMedium: _fontOutfit(
          fontSize: OTFontSize.s14,
          fontWeight: FontWeight.w400,
          color: secondary,
          height: 1.45),
      bodySmall: _fontOutfit(
          fontSize: OTFontSize.s12,
          fontWeight: FontWeight.w400,
          color: tertiary,
          height: 1.4),
      labelLarge: _fontOutfit(
          fontSize: OTFontSize.s14,
          fontWeight: FontWeight.w600,
          color: primary),
      labelSmall: _fontOutfit(
          fontSize: OTFontSize.s11,
          fontWeight: FontWeight.w500,
          color: tertiary,
          letterSpacing: 0.2),
    );
  }
}
