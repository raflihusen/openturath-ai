import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Darul Kutub Folio System.
/// Materialitas kertas kafi hangat (#F6F2E9 / #FFFDF8), rail arsip tinta gelap
/// yang tegas (#131C26), aksen tinta Prusia (#163A54), dan penanda rubrikasi
/// naskah klasik (#8E2C24) beserta kuning emas kuningan (#6E4A08 / #E0B966).
///
/// KONTRAK: berkas ini adalah SATU-SATUNYA tempat nilai warna mentah boleh ditulis.
/// Seluruh teks >= 4.5:1 (WCAG AA) dan border kontrol >= 3.0:1 (WCAG 1.4.11).
class OTColors {
  // ── 1. Light Mode (Warm Kafi Cotton Paper & Prussian Archival Ink) ──
  static const Color canvasLight = Color(0xFFF6F2E9);
  static const Color surfaceLight = Color(0xFFFFFDF8);
  static const Color surfaceSubtleLight = Color(0xFFECE6D9);
  static const Color textPrimaryLight = Color(0xFF171512); // 16.3:1 on canvas
  static const Color textSecondaryLight = Color(0xFF4D4942); // 8.0:1 on canvas
  static const Color textTertiaryLight = Color(0xFF5E5950); // 6.2:1 on canvas
  static const Color borderLight = Color(0xFF7A7469); // 4.15:1 on canvas
  static const Color borderSubtleLight = Color(0xFFDDD6C7); // Hairline jadwal
  static const Color borderStrongLight = Color(0xFF4A463F); // 8.39:1
  static const Color accentLight = Color(0xFF163A54); // Tinta Prusia (10.6:1)
  static const Color primaryContainerLight = Color(0xFFE3ECF2);
  static const Color onPrimaryContainerLight = Color(0xFF112D42);

  // ── 2. Dark Mode (Midnight Study Desk & Warm Ivory Ink) ──
  static const Color canvasDark = Color(0xFF101214);
  static const Color surfaceDark = Color(0xFF181B1F);
  static const Color surfaceSubtleDark = Color(0xFF21252B);
  static const Color textPrimaryDark = Color(0xFFF3EFE6); // 16.3:1 on canvas
  static const Color textSecondaryDark = Color(0xFFB8B2A6); // 8.9:1 on canvas
  static const Color textTertiaryDark = Color(0xFF948E84); // 5.78:1 on canvas
  static const Color borderDark = Color(0xFF787570); // 3.36:1 on subtle dark
  static const Color borderSubtleDark = Color(0xFF2B2F37);
  static const Color borderStrongDark = Color(0xFF928D84); // 5.69:1
  static const Color accentDark = Color(0xFF8AB5E3); // 8.76:1 on canvas
  static const Color primaryContainerDark = Color(0xFF1A2B3D);
  static const Color onPrimaryContainerDark = Color(0xFFDCE9F7);

  // ── 2b. Committed Shell Navigation Rail (Archival Deep Ink) ──
  static const Color railLight = Color(0xFF131C26);
  static const Color railDark = Color(0xFF0B0D10);
  static const Color railElevatedLight = Color(0xFF1E2A38);
  static const Color railElevatedDark = Color(0xFF181E27);
  static const Color railTextLight = Color(0xFFF7F3EA);
  static const Color railTextDark = Color(0xFFF3EFE6);
  static const Color railMutedLight = Color(0xFFB8B2A6);
  static const Color railMutedDark = Color(0xFFACA79C);
  static const Color railBorderLight = Color(0xFF283444);
  static const Color railBorderDark = Color(0xFF212630);
  static const Color railAccentColor = Color(0xFFE0B966);

  // ── 3. Tinta Balik (Foreground di atas permukaan ber-accent) ──
  static const Color onAccentLight = Color(0xFFFFFFFF);
  static const Color onAccentDark = Color(0xFF0C1826);

  // ── 4. Panggung Gelap Arsitektural (Login Print Stage & Kontras Tinggi) ──
  static const Color brandHero = Color(0xFF111821);
  static const Color brandHeroElevated = Color(0xFF1A2431);
  static const Color onHero = Color(0xFFF7F4EC);
  static const Color onHeroMuted = Color(0xFFB2ADA2);

  // ── 4b. Rubrikasi Manuskrip & Palet Sampul Kitab ──
  static const Color brandGold = Color(0xFFC89B3C);
  static const Color brandGoldBright = Color(0xFFE2BE6F);
  static const Color brandGoldSoft = Color(0xFFF4ECD8);
  static const Color brandGoldInk = Color(0xFF6E4A08);
  static const Color brandBurgundy = Color(0xFF8E2C24);
  static const Color rubricDark = Color(0xFFE0867E);
  static const Color brandBurgundySoft = Color(0xFFF7E8E5);
  static const Color rubricContainerDark = Color(0xFF331D1C);
  static const Color brandTeal = Color(0xFF214A54);
  static const Color brandIndigo = Color(0xFF163A54);
  static const Color brandOlive = Color(0xFF384C3C);

  // ── 5. Permukaan Terbalik (Snackbar, tooltip, sorotan aktif) ──
  static const Color inverseSurfaceLight = Color(0xFF171512);
  static const Color inverseSurfaceDark = Color(0xFF21252B);
  static const Color onInverseSurface = Color(0xFFF7F4EC);

  // ── 6. Status Kepemilikan, Rujukan & Progres Selesai ──
  static const Color marjaLight = Color(0xFF1A513B);
  static const Color marjaDark = Color(0xFF7CD1A9);
  static const Color tahawwulat = accentLight;

  // ── 7. Status Kritis / Galat ──
  static const Color errorLight = Color(0xFFA8241C);
  static const Color errorDark = Color(0xFFF87171);
  static const Color errorContainerLight = Color(0xFFFBEEED);
  static const Color errorContainerDark = Color(0xFF321818);
  static const Color destructiveLight = errorLight;
  static const Color destructiveDark = errorDark;

  // ── 7b. Dasar bayangan dan scrim; selalu dipakai dengan alpha ──
  static const Color shadow = Color(0xFF000000);

  // ── 8. Context-Aware Adaptive Helpers ──
  static Color canvas(bool isDark) => isDark ? canvasDark : canvasLight;
  static Color surface(bool isDark) => isDark ? surfaceDark : surfaceLight;
  static Color surfaceSubtle(bool isDark) =>
      isDark ? surfaceSubtleDark : surfaceSubtleLight;
  static Color border(bool isDark) => isDark ? borderDark : borderLight;
  static Color borderSubtle(bool isDark) =>
      isDark ? borderSubtleDark : borderSubtleLight;
  static Color borderStrong(bool isDark) =>
      isDark ? borderStrongDark : borderStrongLight;
  static Color textPrimary(bool isDark) =>
      isDark ? textPrimaryDark : textPrimaryLight;
  static Color textSecondary(bool isDark) =>
      isDark ? textSecondaryDark : textSecondaryLight;
  static Color textTertiary(bool isDark) =>
      isDark ? textTertiaryDark : textTertiaryLight;
  static Color accent(bool isDark) => isDark ? accentDark : accentLight;
  static Color onAccent(bool isDark) => isDark ? onAccentDark : onAccentLight;
  static Color primaryContainer(bool isDark) =>
      isDark ? primaryContainerDark : primaryContainerLight;
  static Color onPrimaryContainer(bool isDark) =>
      isDark ? onPrimaryContainerDark : onPrimaryContainerLight;

  // Rail tokens
  static Color railBg(bool isDark) => isDark ? railDark : railLight;
  static Color railElevated(bool isDark) =>
      isDark ? railElevatedDark : railElevatedLight;
  static Color railText(bool isDark) => isDark ? railTextDark : railTextLight;
  static Color railMuted(bool isDark) =>
      isDark ? railMutedDark : railMutedLight;
  static Color railBorder(bool isDark) =>
      isDark ? railBorderDark : railBorderLight;
  static Color railAccent(bool isDark) => railAccentColor;

  // Rubrication & gold semantic helpers
  static Color rubric(bool isDark) => isDark ? rubricDark : brandBurgundy;
  static Color rubricSurface(bool isDark) =>
      isDark ? rubricContainerDark : brandBurgundySoft;
  static Color goldSurface(bool isDark) =>
      isDark ? brandGold.withValues(alpha: 0.18) : brandGoldSoft;
  static Color goldText(bool isDark) =>
      isDark ? brandGoldBright : brandGoldInk;
  static Color promoBadgeBg(bool isDark) => brandBurgundy;
  static Color promoBadgeFg(bool isDark) => onHero;

  static Color inverted(bool isDark) => textPrimary(isDark);
  static Color onInverted(bool isDark) => canvas(isDark);
  static Color onInvertedMuted(bool isDark) =>
      canvas(isDark).withValues(alpha: 0.72);

  static Color inverseSurface(bool isDark) =>
      isDark ? inverseSurfaceDark : inverseSurfaceLight;
  static Color marja(bool isDark) => isDark ? marjaDark : marjaLight;
  static Color destructive(bool isDark) =>
      isDark ? destructiveDark : destructiveLight;
  static Color error(bool isDark) => isDark ? errorDark : errorLight;
  static Color errorContainer(bool isDark) =>
      isDark ? errorContainerDark : errorContainerLight;

  /// Warna sampul fallback deterministik berdasarkan `bookId`.
  static Color spineForBook(String bookId) {
    final palette = [
      brandIndigo,
      brandBurgundy,
      brandTeal,
      brandOlive,
      brandHero,
    ];
    final hash = bookId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return palette[hash % palette.length];
  }
}
