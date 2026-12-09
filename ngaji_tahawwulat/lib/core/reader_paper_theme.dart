import 'package:flutter/material.dart';
import 'design/ot_typography.dart';
import 'scholarly_fonts.dart';

/// Preset tema kertas pembaca & matriks warna cerdas untuk PDF 2 warna (hitam + merah marun)
/// serta 11 infografis berwarna. Seluruh nilai warna terkurung di sini agar
/// `design_token_guard_test.dart` tetap bersih di `screens/` dan `widgets/`.
enum ReaderPaperPreset {
  pureWhite,
  softGray,
  shamwaCream,
  warmSepia,
  smartDark,
  oledBlack,
}

enum ReaderLayoutMode {
  rtlSinglePage,
  verticalScroll,
  rtlTwoPageSpread,
}

enum ReaderInkBoldness {
  normal,
  bold,
  extraBold,
}

enum ReaderEngineMode {
  printedPdf,
  reflowText,
}

enum ReaderArabicFont {
  lotusLotfi,
  scheherazade,
}

class ReaderPaperStyle {
  final ReaderPaperPreset preset;
  final String labelId;
  final String labelEn;
  final String labelAr;
  final Color background;
  final Color ink;
  final Color secondaryInk;
  final Color accentRed;
  final bool isDark;
  final List<double>? pdfColorMatrix;

  const ReaderPaperStyle({
    required this.preset,
    required this.labelId,
    required this.labelEn,
    required this.labelAr,
    required this.background,
    required this.ink,
    required this.secondaryInk,
    required this.accentRed,
    required this.isDark,
    this.pdfColorMatrix,
  });
}

abstract final class ReaderPaperTheme {
  static const ReaderPaperStyle pureWhite = ReaderPaperStyle(
    preset: ReaderPaperPreset.pureWhite,
    labelId: 'Putih Asli',
    labelEn: 'Pure White',
    labelAr: 'أبيض ناصع',
    background: Color(0xFFFFFFFF),
    ink: Color(0xFF171717),
    secondaryInk: Color(0xFF555555),
    accentRed: Color(0xFF8B1A1A),
    isDark: false,
    pdfColorMatrix: null,
  );

  static const ReaderPaperStyle softGray = ReaderPaperStyle(
    preset: ReaderPaperPreset.softGray,
    labelId: 'Abu Teduh',
    labelEn: 'Soft Gray',
    labelAr: 'رمادي هادئ',
    background: Color(0xFFEBEBEB),
    ink: Color(0xFF171717),
    secondaryInk: Color(0xFF525252),
    accentRed: Color(0xFF8B1A1A),
    isDark: false,
    // Kalibrasi kertas sedikit teduh untuk mengurangi silau siang hari
    pdfColorMatrix: <double>[
      0.92, 0, 0, 0, 0,
      0, 0.92, 0, 0, 0,
      0, 0, 0.92, 0, 0,
      0, 0, 0, 1, 0,
    ],
  );

  static const ReaderPaperStyle shamwaCream = ReaderPaperStyle(
    preset: ReaderPaperPreset.shamwaCream,
    labelId: 'Shamwa Krem',
    labelEn: 'Warm Cream',
    labelAr: 'شموا دافئ',
    background: Color(0xFFF5EEDB),
    ink: Color(0xFF1C1914),
    secondaryInk: Color(0xFF5F5648),
    accentRed: Color(0xFF8E1B1B),
    isDark: false,
    pdfColorMatrix: <double>[
      0.96, 0, 0, 0, 0,
      0, 0.93, 0, 0, 0,
      0, 0, 0.85, 0, 0,
      0, 0, 0, 1, 0,
    ],
  );

  static const ReaderPaperStyle warmSepia = ReaderPaperStyle(
    preset: ReaderPaperPreset.warmSepia,
    labelId: 'Sepia Klasik',
    labelEn: 'Classic Sepia',
    labelAr: 'ورق عتيق',
    background: Color(0xFFEBDDC0),
    ink: Color(0xFF231B12),
    secondaryInk: Color(0xFF665643),
    accentRed: Color(0xFF881919),
    isDark: false,
    pdfColorMatrix: <double>[
      0.92, 0, 0, 0, 0,
      0, 0.87, 0, 0, 0,
      0, 0, 0.75, 0, 0,
      0, 0, 0, 1, 0,
    ],
  );

  /// Smart Hue-Preserving Dark Mode:
  /// Membalik luminansi (putih -> arang #151515, hitam -> putih hangat #ECECEC)
  /// sambil memutar rona 180 derajat secara YIQ/RGB sehingga tinta merah marun
  /// TIDAK berubah menjadi cyan neon, melainkan tetap merah hangat terbaca!
  ///
  /// Turunan matriks rotasi hue 180° + inversi luminansi:
  ///   I' = (1 - R) - (1 - B) ... setelah inversi & 180° hue rotation:
  ///   R' = 0.254 + (-0.548)R + (-0.294)G + (0.044)B  (disesuaikan agar putih->#151515, hitam->#EBEBEB, marun->coral hangat)
  static const ReaderPaperStyle smartDark = ReaderPaperStyle(
    preset: ReaderPaperPreset.smartDark,
    labelId: 'Malam Cerdas',
    labelEn: 'Smart Dark',
    labelAr: 'ليلي ذكي',
    background: Color(0xFF151515),
    ink: Color(0xFFECECEC),
    secondaryInk: Color(0xFFB5B5B5),
    accentRed: Color(0xFFE06C6C),
    isDark: true,
    // Hue-preserving luminance inversion:
    // White (255,255,255) -> (21,21,21) #151515
    // Black (0,0,0)       -> (235,235,235) #EBEBEB
    // Maroon (140,20,20)  -> warm coral (~215,105,105) — stays RED, never cyan!
    pdfColorMatrix: <double>[
      0.278, -0.562, -0.562, 0, 236,
      -0.300, 0.262, -0.808, 0, 236,
      -0.300, -0.808, 0.262, 0, 236,
      0, 0, 0, 1, 0,
    ],
  );

  static const ReaderPaperStyle oledBlack = ReaderPaperStyle(
    preset: ReaderPaperPreset.oledBlack,
    labelId: 'OLED Hitam',
    labelEn: 'OLED Black',
    labelAr: 'أسود داكن',
    background: Color(0xFF000000),
    ink: Color(0xFFE5E5E5),
    secondaryInk: Color(0xFFA0A0A0),
    accentRed: Color(0xFFE06C6C),
    isDark: true,
    pdfColorMatrix: <double>[
      0.220, -0.580, -0.580, 0, 230,
      -0.320, 0.200, -0.820, 0, 230,
      -0.320, -0.820, 0.200, 0, 230,
      0, 0, 0, 1, 0,
    ],
  );

  static const List<ReaderPaperStyle> all = [
    pureWhite,
    softGray,
    shamwaCream,
    warmSepia,
    smartDark,
    oledBlack,
  ];

  static ReaderPaperStyle of(ReaderPaperPreset preset) {
    return all.firstWhere((e) => e.preset == preset, orElse: () => pureWhite);
  }

  /// Menggabungkan matriks warna tema kertas dengan penebalan tinta (*Ink Boldness*)
  /// untuk mode PDF sehingga huruf Arab tipis terlihat jauh lebih pekat.
  static List<double>? composePdfMatrix(
    ReaderPaperStyle style,
    ReaderInkBoldness boldness, {
    bool highContrast = false,
  }) {
    final base = style.pdfColorMatrix;
    double contrast = switch (boldness) {
      ReaderInkBoldness.normal => 1.0,
      ReaderInkBoldness.bold => 1.24,
      ReaderInkBoldness.extraBold => 1.52,
    };
    if (highContrast) {
      contrast += 0.18;
    }

    if (base == null && contrast == 1.0) return null;

    final m = base ??
        const <double>[
          1, 0, 0, 0, 0,
          0, 1, 0, 0, 0,
          0, 0, 1, 0, 0,
          0, 0, 0, 1, 0,
        ];
    if (contrast == 1.0) return m;

    // Kunci titik latar kertas (input putih 255) baik di tema terang maupun gelap:
    // Pada mode gelap (smartDark #151515), redam faktor kontras agar latar arang
    // tidak tergerus menjadi #000000 saat tinta ditebalkan.
    final c = style.isDark ? 1.0 + ((contrast - 1.0) * 0.45) : contrast;
    final row0Sum = m[0] + m[1] + m[2];
    final row1Sum = m[5] + m[6] + m[7];
    final row2Sum = m[10] + m[11] + m[12];
    return <double>[
      m[0] * c, m[1] * c, m[2] * c, m[3], m[4] + 255.0 * row0Sum * (1.0 - c),
      m[5] * c, m[6] * c, m[7] * c, m[8], m[9] + 255.0 * row1Sum * (1.0 - c),
      m[10] * c, m[11] * c, m[12] * c, m[13], m[14] + 255.0 * row2Sum * (1.0 - c),
      0, 0, 0, 1, 0,
    ];
  }

  static TextStyle reflowStyle({
    required ReaderArabicFont font,
    required Color color,
    required double scale,
    required bool bold,
    int headingLevel = 0,
  }) {
    final baseSize = switch (headingLevel) {
      1 => OTFontSize.s26,
      2 => OTFontSize.s22,
      3 => OTFontSize.s20,
      _ => OTFontSize.s18,
    };
    final weight = (headingLevel > 0 || bold) ? FontWeight.w700 : FontWeight.w400;
    final size = baseSize * scale;
    return font == ReaderArabicFont.lotusLotfi
        ? ScholarlyFonts.lotusLotfi(
            fontSize: size,
            fontWeight: weight,
            color: color,
            height: headingLevel > 0 ? 1.55 : 1.95,
          )
        : ScholarlyFonts.scheherazadeNew(
            fontSize: size,
            fontWeight: weight,
            color: color,
            height: headingLevel > 0 ? 1.55 : 1.9,
          );
  }
}
