import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Quiet Study & Editorial Paper.
/// Palet kertas hangat dan tinta arang yang tenang, dengan satu aksen zamrud
/// dalam di mode terang dan emas manuskrip lembut di mode gelap.
///
/// KONTRAK: berkas ini adalah SATU-SATUNYA tempat nilai warna mentah boleh ditulis.
/// Seluruh `screens/` dan `widgets/` wajib mengambil warna dari sini.
/// Semua pasangan teks >= 4.5:1 (WCAG AA) dan border kontrol >= 3.0:1 (WCAG 1.4.11).
class OTColors {
  // ── 1. Light Mode (Quiet Warm Paper & Charcoal Ink) ──
  static const Color canvasLight = Color(0xFFF8F6F1); // Kertas hangat bersih
  static const Color surfaceLight = Color(0xFFFFFFFF); // Permukaan baca & kartu
  static const Color surfaceSubtleLight = Color(0xFFEFECE4); // Tonal sekunder tenang
  static const Color textPrimaryLight = Color(0xFF171918); // Tinta arang (16.3:1)
  static const Color textSecondaryLight = Color(0xFF4A524E); // Teks sekunder (7.4:1)
  static const Color textTertiaryLight = Color(0xFF5B645F); // Metadata (5.6:1)
  static const Color borderLight = Color(0xFF888A84); // Kontrol interaktif (>= 3.2:1)
  static const Color borderSubtleLight = Color(0xFFD9D5CC); // Garis pemisah dekoratif
  static const Color borderStrongLight = Color(0xFF59615C); // Fokus & penegasan (5.9:1)
  static const Color accentLight = Color(0xFF163A2E); // Zamrud tenang primer
  static const Color primaryContainerLight = Color(0xFFE4EFEA);
  static const Color onPrimaryContainerLight = Color(0xFF102F25);

  // ── 2. Dark Mode (Quiet Ink & Warm Parchment Text) ──
  static const Color canvasDark = Color(0xFF101312);
  static const Color surfaceDark = Color(0xFF171B19);
  static const Color surfaceSubtleDark = Color(0xFF212724);
  static const Color textPrimaryDark = Color(0xFFF2EFE9);
  static const Color textSecondaryDark = Color(0xFFB4BDB8);
  static const Color textTertiaryDark = Color(0xFF939E98);
  static const Color borderDark = Color(0xFF66716B); // Kontrol interaktif (>= 3.4:1)
  static const Color borderSubtleDark = Color(0xFF2A312D); // Garis pemisah dekoratif
  static const Color borderStrongDark = Color(0xFF8B9690); // Fokus & penegasan (5.6:1)
  static const Color accentDark = Color(0xFFD6B162); // Emas manuskrip lembut
  static const Color primaryContainerDark = Color(0xFF1C3028);
  static const Color onPrimaryContainerDark = Color(0xFFEAE4D4);

  // ── 3. Tinta Balik (Foreground di atas permukaan ber-accent) ──
  static const Color onAccentLight = surfaceLight;
  static const Color onAccentDark = Color(0xFF121815);

  // ── 4. Permukaan Gelap Tenang (Panel sampul login & permukaan kontras) ──
  static const Color brandHero = Color(0xFF111F1A);
  static const Color brandHeroElevated = Color(0xFF1A2D26);
  static const Color onHero = Color(0xFFF7F4ED);
  static const Color onHeroMuted = Color(0xFFBAC6C0);

  // ── 4b. Aksen Manuskrip & Jilid Kitab (Dipakai hanya untuk fallback cover) ──
  static const Color brandGold = Color(0xFFC89B3C);
  static const Color brandGoldBright = Color(0xFFE0BC6E);
  static const Color brandGoldSoft = Color(0xFFF4EBD4);
  static const Color brandGoldInk = Color(0xFF6B4C0E);
  static const Color brandBurgundy = Color(0xFF8B3329);
  static const Color brandBurgundySoft = Color(0xFFF8E7E4);
  static const Color brandTeal = Color(0xFF1F5D55);
  static const Color brandIndigo = Color(0xFF284162);
  static const Color brandOlive = Color(0xFF4F603B);

  // ── 5. Permukaan Terbalik (Snackbar, tooltip, sorotan aktif) ──
  static const Color inverseSurfaceLight = brandHero;
  static const Color inverseSurfaceDark = Color(0xFF222B27);
  static const Color onInverseSurface = Color(0xFFF7F4ED);

  // ── 6. Status Rujukan & Tahawwulat ──
  static const Color marjaLight = Color(0xFF1B523F);
  static const Color marjaDark = Color(0xFF8EC9B0);
  static const Color tahawwulat = brandGold;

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
      isDark ? brandGold.withValues(alpha: 0.16) : brandGoldSoft;
  static Color goldText(bool isDark) =>
      isDark ? brandGoldBright : brandGoldInk;
  static Color promoBadgeBg(bool isDark) =>
      isDark ? brandBurgundy : brandBurgundy;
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
      brandBurgundy,
      brandTeal,
      brandIndigo,
      brandOlive,
    ];
    final hash = bookId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return palette[hash % palette.length];
  }
}
