import 'package:flutter/material.dart';
import '../scholarly_fonts.dart';
import '../localization.dart';

/// OpenTurath Design System — Typography (2-Pilar Arsitektur Resmi)
/// 1. Indonesian / Latin Layer: GoogleSans (Display, Headline, Body, Label, Tabular Figures)
/// 2. Arabic & Turats Layer: IBMPlexSansArabic (Judul kitab, fahras, cuplikan Syamilah, & nash)

/// Skala ukuran huruf tertutup. `screens/` dan `widgets/` tidak boleh menulis
/// angka `fontSize` sendiri; pilih salah satu dari sembilan langkah ini.
abstract final class OTFontSize {
  static const double calendarDay = 32; // Dedicated dual-calendar day role.
  static const double s11 = 11; // Kepala seksi kapital, micro-pill
  static const double s12 = 12; // Keterangan, metadata
  static const double s14 = 14; // Teks antarmuka, tombol
  static const double s16 = 16; // Teks baca Latin, judul kartu
  static const double s18 = 18; // Judul seksi, Arab di daftar
  static const double s20 = 20; // Judul kitab Latin
  static const double s22 = 22; // Arab syarah, wordmark
  static const double s26 = 26; // Judul halaman, Arab matan
  static const double s36 = 36; // Display, satu kali per layar

  static const List<double> scale = [
    s11,
    s12,
    s14,
    s16,
    s18,
    s20,
    s22,
    s26,
    s36
  ];
}

class OTTypography {
  /// Flag to bypass runtime font loading in test and air-gapped environments.
  static bool useSystemFontFallback = false;

  // ── 1. Google Sans (Editorial & Heading) ──
  static TextStyle _newsreader({
    required double fontSize,
    FontWeight? fontWeight,
    double? letterSpacing,
    double? height,
    Color? color,
  }) {
    if (useSystemFontFallback) {
      return TextStyle(
        fontFamily: Loc.isArabic ? 'IBMPlexSansArabic' : 'GoogleSans',
        fontFamilyFallback:
            Loc.isArabic ? const ['GoogleSans'] : const ['IBMPlexSansArabic'],
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: Loc.isArabic ? 0 : letterSpacing,
        height:
            Loc.isArabic && (height == null || height < 1.5) ? 1.55 : height,
        color: color,
      );
    }
    return ScholarlyFonts.newsreader(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      color: color,
    );
  }

  // ── 2. Google Sans (Interface, UI, Metadata & Body) ──
  static TextStyle _outfit({
    required double fontSize,
    FontWeight? fontWeight,
    double? letterSpacing,
    double? height,
    Color? color,
  }) {
    if (useSystemFontFallback) {
      return TextStyle(
        fontFamily: Loc.isArabic ? 'IBMPlexSansArabic' : 'GoogleSans',
        fontFamilyFallback:
            Loc.isArabic ? const ['GoogleSans'] : const ['IBMPlexSansArabic'],
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: Loc.isArabic ? 0 : letterSpacing,
        height:
            Loc.isArabic && (height == null || height < 1.5) ? 1.55 : height,
        color: color,
      );
    }
    return ScholarlyFonts.outfit(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      color: color,
    );
  }

  // ── 3. IBMPlexSansArabic (Arabic Scholarly & UI Layer) ──
  static TextStyle _scheherazadeNew({
    required double fontSize,
    FontWeight? fontWeight,
    double? height,
    Color? color,
  }) {
    if (useSystemFontFallback) {
      return TextStyle(
        fontFamily: 'IBMPlexSansArabic',
        fontFamilyFallback: const ['GoogleSans'],
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: 0,
        height: (height == null || height < 1.45) ? 1.60 : height,
        color: color,
      );
    }
    return ScholarlyFonts.lotusLotfi(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: 0,
      height: (height == null || height < 1.45) ? 1.60 : height,
      color: color,
    );
  }

  // ── Editorial & Heading Styles ──
  static TextStyle brandLogo({Color? color}) => useSystemFontFallback
      ? TextStyle(
          fontFamily: 'GoogleSans',
          fontFamilyFallback: const ['IBMPlexSansArabic'],
          fontSize: OTFontSize.s22,
          fontWeight: FontWeight.w600,
          letterSpacing: -.4,
          color: color)
      : ScholarlyFonts.newsreader(
          fontSize: OTFontSize.s22,
          fontWeight: FontWeight.w600,
          letterSpacing: -.4,
          color: color);

  static TextStyle displayLarge({Color? color}) => _newsreader(
        fontSize: OTFontSize.s36,
        fontWeight: FontWeight.w600,
        letterSpacing: -1.0,
        color: color,
      );

  static TextStyle pageTitle({Color? color}) => _newsreader(
        fontSize: OTFontSize.s26,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
        color: color,
      );

  static TextStyle editorialHero({Color? color}) => _newsreader(
        fontSize: OTFontSize.s26,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        height: 1.25,
        color: color,
      );

  static TextStyle bookTitle({Color? color}) => _newsreader(
        fontSize: OTFontSize.s20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: color,
      );

  static TextStyle screenTitle({Color? color}) => _outfit(
        fontSize: OTFontSize.s20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: color,
      );

  static TextStyle corpusTitle({Color? color}) => _newsreader(
        fontSize: OTFontSize.s18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: color,
      );

  static TextStyle tagline({Color? color}) => _newsreader(
        fontSize: OTFontSize.s14,
        fontWeight: FontWeight.w400,
        letterSpacing: 0.2,
        height: 1.4,
        color: color,
      );

  // ── Interface & Body Styles ──
  static TextStyle sectionTitle({Color? color}) => _newsreader(
        fontSize: OTFontSize.s18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: color,
      );

  static TextStyle sectionHeading({Color? color}) => _outfit(
        fontSize: OTFontSize.s11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: color,
      );

  static TextStyle cardTitle({Color? color}) => _outfit(
        fontSize: OTFontSize.s16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: color,
      );

  static TextStyle body({Color? color}) => _outfit(
        fontSize: OTFontSize.s14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: color,
      );

  static TextStyle bodyMedium({Color? color}) => _outfit(
        fontSize: OTFontSize.s14,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: color,
      );

  static TextStyle caption({Color? color}) => _outfit(
        fontSize: OTFontSize.s12,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: color,
      );

  static TextStyle captionMedium({Color? color}) => _outfit(
        fontSize: OTFontSize.s12,
        fontWeight: FontWeight.w600,
        color: color,
      );

  static TextStyle metadataTag({Color? color}) => _outfit(
        fontSize: OTFontSize.s11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: color,
      );

  static TextStyle button({Color? color}) => _outfit(
        fontSize: OTFontSize.s14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: color,
      );

  static TextStyle price({Color? color}) => _outfit(
        fontSize: OTFontSize.s26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: color,
      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// Menerapkan angka tabular (`tabular-nums`) pada gaya teks apa pun agar
  /// nomor halaman, harga, penghitung, dan metrik tidak bergeser horizontal.
  static TextStyle numeric(TextStyle style) =>
      style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  // ── Arabic Scholarly Layer (IBMPlexSansArabic) ──
  static TextStyle arabicDisplay({Color? color, double height = 1.55}) =>
      _scheherazadeNew(
        fontSize: OTFontSize.s26,
        fontWeight: FontWeight.w700,
        height: height < 1.45 ? 1.55 : height,
        color: color,
      );

  static TextStyle arabicReading({Color? color, double height = 1.65}) =>
      _scheherazadeNew(
        fontSize: OTFontSize.s18,
        fontWeight: FontWeight.w400,
        height: height < 1.45 ? 1.65 : height,
        color: color,
      );

  static TextStyle arabicIbarah({Color? color, double height = 1.60}) =>
      _scheherazadeNew(
        fontSize: OTFontSize.s26,
        fontWeight: FontWeight.w700,
        height: height < 1.45 ? 1.60 : height,
        color: color,
      );

  static TextStyle arabicQuote({Color? color, double height = 1.60}) =>
      _scheherazadeNew(
        fontSize: OTFontSize.s16,
        fontWeight: FontWeight.w400,
        height: height < 1.45 ? 1.60 : height,
        color: color,
      );

  static TextStyle arabicCardTitle({Color? color}) => _scheherazadeNew(
        fontSize: OTFontSize.s18,
        fontWeight: FontWeight.w700,
        height: 1.50,
        color: color,
      );
}
