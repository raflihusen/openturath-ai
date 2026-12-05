import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Alabaster Gallery & Tarim Emerald.
/// Terinspirasi Apple Books × Readwise Reader × Aesop:
/// kanvas terang netral yang bersih (#FAFAFA / #FFFFFF) di Mode Terang,
/// obsidian tenang (#111214 / #181A1D) di Mode Gelap, dan SATU aksen merek
/// Hijau Zamrud Tarim (#0E4D38 / #55C496) sehingga sampul kitab menjadi pusat warna.
///
/// KONTRAK: berkas ini adalah SATU-SATUNYA tempat nilai warna mentah boleh ditulis.
/// Seluruh teks >= 4.5:1 (WCAG AA) dan border kontrol >= 3.0:1 (WCAG 1.4.11).
class OTColors {
  // ── 1. Light Mode (Clean Gallery Alabaster & Deep Tarim Emerald) ──
  static const Color canvasLight = Color(0xFFFAFAFA);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceSubtleLight = Color(0xFFF3F2EE);
  static const Color textPrimaryLight = Color(0xFF141517); // 18.2:1 on white
  static const Color textSecondaryLight = Color(0xFF505358); // 7.8:1
  static const Color textTertiaryLight = Color(0xFF63666B); // 5.7:1
  static const Color borderLight = Color(0xFF888A8E); // 3.4:1 kontrol interaktif
  static const Color borderSubtleLight = Color(0xFFE6E4DF); // Hairline 1px
  static const Color borderStrongLight = Color(0xFF52555A); // 7.5:1 fokus
  static const Color accentLight = Color(0xFF0E4D38); // Zamrud Tarim (9.8:1)
  static const Color primaryContainerLight = Color(0xFFE5EFEA);
  static const Color onPrimaryContainerLight = Color(0xFF0B3B2B);

  // ── 2. Dark Mode (Clean Obsidian Slate & Luminous Sage Emerald) ──
  static const Color canvasDark = Color(0xFF111214);
  static const Color surfaceDark = Color(0xFF181A1D);
  static const Color surfaceSubtleDark = Color(0xFF202327);
  static const Color textPrimaryDark = Color(0xFFF3F4F6); // 16.9:1 on canvas
  static const Color textSecondaryDark = Color(0xFFA9AEB5); // 8.1:1
  static const Color textTertiaryDark = Color(0xFF8C929B); // 5.7:1
  static const Color borderDark = Color(0xFF72767D); // 3.5:1
  static const Color borderSubtleDark = Color(0xFF26292F);
  static const Color borderStrongDark = Color(0xFF8F949C); // 5.9:1
  static const Color accentDark = Color(0xFF55C496); // Zamrud Terang (8.3:1)
  static const Color primaryContainerDark = Color(0xFF162B22);
  static const Color onPrimaryContainerDark = Color(0xFFD3F2E4);

  // ── 2b. Desktop Sidebar Rail (Apple Books Light / Obsidian Dark) ──
  static const Color railLight = Color(0xFFF3F2EE);
  static const Color railDark = Color(0xFF0D0E10);
  static const Color railElevatedLight = Color(0xFFE5EFEA);
  static const Color railElevatedDark = Color(0xFF1B2B24);
  static const Color railTextLight = Color(0xFF141517);
  static const Color railTextDark = Color(0xFFF3F4F6);
  static const Color railMutedLight = Color(0xFF505358);
  static const Color railMutedDark = Color(0xFFA0A5AC);
  static const Color railBorderLight = Color(0xFFE4E2DC);
  static const Color railBorderDark = Color(0xFF24272C);
  static const Color railAccentLight = accentLight;
  static const Color railAccentDark = accentDark;

  // ── 3. Tinta Balik (Foreground di atas permukaan ber-accent) ──
  static const Color onAccentLight = Color(0xFFFFFFFF);
  static const Color onAccentDark = Color(0xFF082419);

  // ── 4. Panggung Gelap Login Print Stage (Deep Tarim Emerald) ──
  static const Color brandHero = Color(0xFF0B261C);
  static const Color brandHeroElevated = Color(0xFF123629);
  static const Color onHero = Color(0xFFF7F8F7);
  static const Color onHeroMuted = Color(0xFFB5C7BE);

  // ── 4b. Penanda Terkendali (Fallback Sampul Kitab & Diskon Coret) ──
  static const Color brandGold = Color(0xFFC89B3C);
  static const Color brandGoldBright = Color(0xFFE2BE6F);
  static const Color brandGoldSoft = Color(0xFFF5EFE0);
  static const Color brandGoldInk = Color(0xFF6B4C0E);
  static const Color brandBurgundy = Color(0xFFB42318);
  static const Color rubricDark = Color(0xFFF08A80);
  static const Color brandBurgundySoft = Color(0xFFFEF2F2);
  static const Color rubricContainerDark = Color(0xFF331D1C);
  static const Color brandTeal = Color(0xFF1C4B47);
  static const Color brandIndigo = Color(0xFF1C354D);
  static const Color brandOlive = Color(0xFF2F4736);

  // ── 5. Permukaan Terbalik (Snackbar, tooltip, sorotan aktif) ──
  static const Color inverseSurfaceLight = Color(0xFF141517);
  static const Color inverseSurfaceDark = Color(0xFF202327);
  static const Color onInverseSurface = Color(0xFFF7F8F7);

  // ── 6. Status Kepemilikan, Rujukan & Progres Selesai ──
  static const Color marjaLight = accentLight;
  static const Color marjaDark = accentDark;
  static const Color tahawwulat = accentLight;

  // ── 7. Status Kritis / Galat ──
  static const Color errorLight = Color(0xFFB42318);
  static const Color errorDark = Color(0xFFF87171);
  static const Color errorContainerLight = Color(0xFFFEF2F2);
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
  static Color railAccent(bool isDark) =>
      isDark ? railAccentDark : railAccentLight;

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
      brandHero,
      brandTeal,
      brandOlive,
      brandIndigo,
    ];
    final hash = bookId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return palette[hash % palette.length];
  }
}
