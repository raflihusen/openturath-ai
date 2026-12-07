import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Minimalist Monochrome Editorial.
/// Terinspirasi OpenTurath AI × Craft × Maktabah Syamilah Modern:
/// kanvas terang murni (#FAFAFA / #FFFFFF) di Mode Terang,
/// arang obsidian tenang (#111214 / #1B1C1F) di Mode Gelap,
/// tinta arang murni (#141517 / #F4F5F7) sebagai kontrol aksen primer sehingga
/// sampul kitab dan teks Arab menjadi fokus utama tanpa gangguan warna berlebih.
///
/// KONTRAK: berkas ini adalah SATU-SATUNYA tempat nilai warna mentah boleh ditulis.
/// Seluruh teks >= 4.5:1 (WCAG AA) dan border kontrol >= 3.0:1 (WCAG 1.4.11).
class OTColors {
  // ── 1. Light Mode (Clean Gallery Alabaster & Charcoal Ink) ──
  static const Color canvasLight = Color(0xFFFAFAFA);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceSubtleLight = Color(0xFFF0F0ED);
  static const Color textPrimaryLight = Color(0xFF141517); // 18.2:1 on white
  static const Color textSecondaryLight = Color(0xFF52555A); // 7.5:1
  static const Color textTertiaryLight = Color(0xFF606369); // 5.1:1 on subtle
  static const Color borderLight = Color(0xFF82858B); // 3.3:1 kontrol interaktif
  static const Color borderSubtleLight = Color(0xFFE6E6E1); // Hairline 1px
  static const Color borderStrongLight = Color(0xFF4F5258); // 7.8:1 fokus
  static const Color accentLight = Color(0xFF141517); // Tinta Arang Primer
  static const Color primaryContainerLight = Color(0xFFE8E8E4);
  static const Color onPrimaryContainerLight = Color(0xFF141517);

  // ── 2. Dark Mode (OpenTurath AI Obsidian Slate & Crisp Ink) ──
  static const Color canvasDark = Color(0xFF111214);
  static const Color surfaceDark = Color(0xFF1B1C1F);
  static const Color surfaceSubtleDark = Color(0xFF25272B);
  static const Color textPrimaryDark = Color(0xFFF3F4F6); // 16.9:1 on canvas
  static const Color textSecondaryDark = Color(0xFFA9AEB5); // 8.1:1
  static const Color textTertiaryDark = Color(0xFF90959E); // 5.2:1 on subtle
  static const Color borderDark = Color(0xFF767A82); // 3.2:1 on subtle
  static const Color borderSubtleDark = Color(0xFF2A2C31);
  static const Color borderStrongDark = Color(0xFF9398A1); // 5.6:1
  static const Color accentDark = Color(0xFFF4F5F7); // Putih Gading Primer
  static const Color primaryContainerDark = Color(0xFF282A2E);
  static const Color onPrimaryContainerDark = Color(0xFFF3F4F6);

  // ── 2b. Desktop Slim Left Rail (Minimalist Monochrome Rail) ──
  static const Color railLight = Color(0xFFF5F5F3);
  static const Color railDark = Color(0xFF131416);
  static const Color railElevatedLight = Color(0xFFE6E6E2);
  static const Color railElevatedDark = Color(0xFF27292D);
  static const Color railTextLight = Color(0xFF141517);
  static const Color railTextDark = Color(0xFFF3F4F6);
  static const Color railMutedLight = Color(0xFF52555A);
  static const Color railMutedDark = Color(0xFFA0A5AC);
  static const Color railBorderLight = Color(0xFFE5E5E0);
  static const Color railBorderDark = Color(0xFF24262A);
  static const Color railAccentLight = accentLight;
  static const Color railAccentDark = accentDark;

  // ── 3. Tinta Balik (Foreground di atas permukaan ber-accent) ──
  static const Color onAccentLight = Color(0xFFFFFFFF);
  static const Color onAccentDark = Color(0xFF141517);

  // ── 4. Panggung Gelap Monokrom (Splash, Logo Mark, Login Stage) ──
  static const Color brandHero = Color(0xFF111214);
  static const Color brandHeroElevated = Color(0xFF1B1C1F);
  static const Color onHero = Color(0xFFF5F5F4);
  static const Color onHeroMuted = Color(0xFFA6A9B0);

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

  /// Palet editorial kaya warna untuk kartu sorotan promosi di Beranda.
  static ({
    Color start,
    Color end,
    Color accent,
    Color ink,
    Color mutedInk,
    Color ctaBg,
    Color ctaFg,
    Color badgeBg,
    Color badgeFg,
  }) bannerPalette({required int index, required String visualPreset}) {
    final key = visualPreset == 'marsad_fan'
        ? 1
        : visualPreset == 'syamilah_quote'
            ? 2
            : index % 3;
    return switch (key) {
      1 => (
          start: const Color(0xFF13263E),
          end: const Color(0xFF203D61),
          accent: brandGoldBright,
          ink: const Color(0xFFF9F6EF),
          mutedInk: const Color(0xFFD2DCE8),
          ctaBg: brandGoldSoft,
          ctaFg: const Color(0xFF13263E),
          badgeBg: brandGold.withValues(alpha: 0.24),
          badgeFg: brandGoldBright,
        ),
      2 => (
          start: const Color(0xFF3A1D1B),
          end: const Color(0xFF5A2C27),
          accent: brandGoldBright,
          ink: const Color(0xFFFBF6EE),
          mutedInk: const Color(0xFFE7D2CE),
          ctaBg: brandGoldSoft,
          ctaFg: const Color(0xFF3A1D1B),
          badgeBg: brandGold.withValues(alpha: 0.24),
          badgeFg: brandGoldBright,
        ),
      _ => (
          start: const Color(0xFF0F352E),
          end: const Color(0xFF1B5248),
          accent: brandGoldBright,
          ink: const Color(0xFFF9F6EE),
          mutedInk: const Color(0xFFCDE1DC),
          ctaBg: brandGoldSoft,
          ctaFg: const Color(0xFF0F352E),
          badgeBg: brandGold.withValues(alpha: 0.24),
          badgeFg: brandGoldBright,
        ),
    };
  }
}
