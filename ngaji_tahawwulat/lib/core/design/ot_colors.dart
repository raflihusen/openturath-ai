import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Tarim Emerald, Antique Gold & Warm Parchment.
/// Identitas visual toko kitab & maktabah ilmiah yang hangat, berwibawa, dan khas:
/// memadukan hijau zamrud gelap (Hadramaut Emerald), emas antik manuskrip, merah
/// rubrikasi klasik, dan kertas alabaster hangat (Light) / obsidian pinus (Dark).
///
/// KONTRAK: berkas ini adalah SATU-SATUNYA tempat nilai warna mentah boleh ditulis.
/// Seluruh `screens/` dan `widgets/` wajib mengambil warna dari sini.
class OTColors {
  // ── 1. Light Mode (Warm Alabaster Paper & Hadramaut Emerald) ──
  static const Color canvasLight = Color(0xFFFAF7F1); // Kertas alabaster hangat
  static const Color surfaceLight = Color(0xFFFFFFFF); // Kartu kitab & panel utama
  static const Color surfaceSubtleLight = Color(0xFFF1EBE0); // Pasir hangat sekunder
  static const Color textPrimaryLight = Color(0xFF14221C); // Tinta zamrud gelap
  static const Color textSecondaryLight = Color(0xFF475951); // Teks sekunder terbaca
  static const Color textTertiaryLight = Color(0xFF56675F); // Metadata & placeholder
  static const Color borderLight = Color(0xFFDDD4C5);
  static const Color borderSubtleLight = Color(0xFFEAE2D4);
  static const Color borderStrongLight = Color(0xFF6A7B73);
  static const Color accentLight = Color(0xFF0F3D2E); // Zamrud Hadramaut primer
  static const Color primaryContainerLight = Color(0xFFE2EFE9);
  static const Color onPrimaryContainerLight = Color(0xFF0E3327);

  // ── 2. Dark Mode (Midnight Pine Library & Luminous Antique Gold) ──
  static const Color canvasDark = Color(0xFF0C1512);
  static const Color surfaceDark = Color(0xFF13221D);
  static const Color surfaceSubtleDark = Color(0xFF1B2F28);
  static const Color textPrimaryDark = Color(0xFFF6F2E9);
  static const Color textSecondaryDark = Color(0xFFB4C2BA);
  static const Color textTertiaryDark = Color(0xFF8FA197);
  static const Color borderDark = Color(0xFF284238);
  static const Color borderSubtleDark = Color(0xFF1D312A);
  static const Color borderStrongDark = Color(0xFF6E867C);
  static const Color accentDark = Color(0xFFD9B25F); // Emas antik bercahaya di mode gelap
  static const Color primaryContainerDark = Color(0xFF18352B);
  static const Color onPrimaryContainerDark = Color(0xFFEFE6D0);

  // ── 3. Tinta Balik (Foreground di atas permukaan ber-accent) ──
  static const Color onAccentLight = surfaceLight;
  static const Color onAccentDark = Color(0xFF0E1C17);

  // ── 4. Permukaan Hero Toko Kitab & Navigasi Zamrud Gelap ──
  static const Color brandHero = Color(0xFF0E261F); // Header melengkung & sidebar zamrud
  static const Color brandHeroElevated = Color(0xFF173A2F);
  static const Color onHero = Color(0xFFFAF6EC);
  static const Color onHeroMuted = Color(0xFFB8C9C1);

  // ── 4b. Aksen Manuskrip & Jilid Kitab (Hardcover Spine Palette) ──
  static const Color brandGold = Color(0xFFC89B3C); // Emas antik
  static const Color brandGoldBright = Color(0xFFE0BC6E);
  static const Color brandGoldSoft = Color(0xFFF5EBD2);
  static const Color brandGoldInk = Color(0xFF6B4C0E);
  static const Color brandBurgundy = Color(0xFF8E342A); // Rubrikasi marun klasik
  static const Color brandBurgundySoft = Color(0xFFF8E7E4);
  static const Color brandTeal = Color(0xFF1F665E); // Punggung jilid 2
  static const Color brandIndigo = Color(0xFF284366); // Punggung jilid 3
  static const Color brandOlive = Color(0xFF55683F); // Punggung jilid 4

  // ── 5. Permukaan Terbalik (Snackbar, tooltip, pil gelap) ──
  static const Color inverseSurfaceLight = brandHero;
  static const Color inverseSurfaceDark = Color(0xFF1C322A);
  static const Color onInverseSurface = Color(0xFFFAF6EC);

  // ── 6. Status Rujukan & Tahawwulat ──
  static const Color marjaLight = Color(0xFF1E5643);
  static const Color marjaDark = Color(0xFF8FD0B5);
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

  /// Warna punggung kitab (*spine accent*) deterministik berdasarkan `bookId`.
  static Color spineForBook(String bookId) {
    final palette = [
      brandGold,
      brandBurgundy,
      brandTeal,
      brandIndigo,
      brandOlive,
    ];
    final hash = bookId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return palette[hash % palette.length];
  }
}
