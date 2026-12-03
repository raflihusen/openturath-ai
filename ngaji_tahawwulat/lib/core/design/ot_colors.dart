import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Option B: Quiet Architectural Grid.
/// Terinspirasi Are.na × Cosmos.so × Swiss Editorial:
/// kanvas putih murni (#FFFFFF) / hitam OLED (#0B0C0E), garis rambut 1px presisi,
/// dan satu aksen intelektual Biru Tinta Arsip (#1E3A5F / #8BB4E7).
///
/// KONTRAK: berkas ini adalah SATU-SATUNYA tempat nilai warna mentah boleh ditulis.
/// Seluruh teks >= 4.5:1 (WCAG AA) dan border kontrol >= 3.0:1 (WCAG 1.4.11).
class OTColors {
  // ── 1. Light Mode (Pure Architectural White & Archival Ink Blue) ──
  static const Color canvasLight = Color(0xFFFFFFFF);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceSubtleLight = Color(0xFFF6F6F4);
  static const Color textPrimaryLight = Color(0xFF111214); // 18.7:1
  static const Color textSecondaryLight = Color(0xFF4B4F55); // 8.2:1
  static const Color textTertiaryLight = Color(0xFF5E636B); // 6.0:1
  static const Color borderLight = Color(0xFF8C9097); // 3.21:1 kontrol interaktif
  static const Color borderSubtleLight = Color(0xFFE5E5E1); // 1px kisi arsitektural
  static const Color borderStrongLight = Color(0xFF565A61); // 6.93:1 fokus & garis tegas
  static const Color accentLight = Color(0xFF1E3A5F); // Biru Tinta Arsip (11.5:1)
  static const Color primaryContainerLight = Color(0xFFEBF1F8);
  static const Color onPrimaryContainerLight = Color(0xFF152B47);

  // ── 2. Dark Mode (True OLED Obsidian & Luminous Ice-Slate Blue) ──
  static const Color canvasDark = Color(0xFF0B0C0E);
  static const Color surfaceDark = Color(0xFF131518);
  static const Color surfaceSubtleDark = Color(0xFF1A1D22);
  static const Color textPrimaryDark = Color(0xFFF3F4F6); // 17.7:1
  static const Color textSecondaryDark = Color(0xFFB1B6BE); // 9.6:1
  static const Color textTertiaryDark = Color(0xFF8F96A0); // 6.5:1
  static const Color borderDark = Color(0xFF666C75); // 3.46:1 kontrol interaktif
  static const Color borderSubtleDark = Color(0xFF242830); // 1px kisi arsitektural
  static const Color borderStrongDark = Color(0xFF8E95A0); // 6.06:1 fokus & garis tegas
  static const Color accentDark = Color(0xFF8BB4E7); // Biru Arsip Terang (8.46:1)
  static const Color primaryContainerDark = Color(0xFF18263A);
  static const Color onPrimaryContainerDark = Color(0xFFDCE9F9);

  // ── 3. Tinta Balik (Foreground di atas permukaan ber-accent) ──
  static const Color onAccentLight = Color(0xFFFFFFFF);
  static const Color onAccentDark = Color(0xFF0C1624);

  // ── 4. Panggung Gelap Arsitektural (Login Print Stage & Kontras Tinggi) ──
  static const Color brandHero = Color(0xFF0F1722);
  static const Color brandHeroElevated = Color(0xFF182436);
  static const Color onHero = Color(0xFFF7F8FA);
  static const Color onHeroMuted = Color(0xFFA9B5C4);

  // ── 4b. Palet Sekunder Terkendali (Sorotan Pencarian & Fallback Sampul) ──
  static const Color brandGold = Color(0xFFC89B3C);
  static const Color brandGoldBright = Color(0xFFE0BC6E);
  static const Color brandGoldSoft = Color(0xFFF5EFE0);
  static const Color brandGoldInk = Color(0xFF6B4C0E);
  static const Color brandBurgundy = Color(0xFF8F342A);
  static const Color brandBurgundySoft = Color(0xFFF9EAE8);
  static const Color brandTeal = Color(0xFF244F5A);
  static const Color brandIndigo = Color(0xFF1E3A5F);
  static const Color brandOlive = Color(0xFF3E5241);

  // ── 5. Permukaan Terbalik (Snackbar, tooltip, sorotan aktif) ──
  static const Color inverseSurfaceLight = Color(0xFF111214);
  static const Color inverseSurfaceDark = Color(0xFF20242B);
  static const Color onInverseSurface = Color(0xFFF7F8FA);

  // ── 6. Status Rujukan & Progres Selesai ──
  static const Color marjaLight = Color(0xFF1E5641);
  static const Color marjaDark = Color(0xFF7FD1AE);
  static const Color tahawwulat = accentLight;

  // ── 7. Status Kritis / Galat ──
  static const Color errorLight = Color(0xFFB91C1C);
  static const Color errorDark = Color(0xFFF87171);
  static const Color errorContainerLight = Color(0xFFFEF2F2);
  static const Color errorContainerDark = Color(0xFF2F1616);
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
      brandHero,
      brandTeal,
      brandOlive,
      brandBurgundy,
    ];
    final hash = bookId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return palette[hash % palette.length];
  }
}
