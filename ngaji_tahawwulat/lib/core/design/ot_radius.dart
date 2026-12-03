import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Option B: Quiet Architectural Radius Scale.
/// Sudut tajam presisi ala Swiss Editorial / Are.na / Cosmos.so (bebas gelembung pill).
class OTRadius {
  static const double hero = 12.0;
  static const double xs = 4.0; // Sampul kitab, tag indeks monospasi, highlight
  static const double input = 6.0; // Kolom input & pencarian arsitektural
  static const double card = 8.0; // Sel grid & panel 1px
  static const double sheet = 14.0; // Bottom sheet
  static const double dialog = 10.0; // Dialog & command palette
  static const double chip = 4.0; // Tag topik & segmen tajam
  static const double button = 6.0; // Tombol persegi tegas
  static const double pill = 999.0; // Khusus avatar bulat

  static BorderRadius xsBorder = BorderRadius.circular(xs);
  static BorderRadius inputBorder = BorderRadius.circular(input);
  static BorderRadius cardBorder = BorderRadius.circular(card);
  static BorderRadius sheetBorder =
      const BorderRadius.vertical(top: Radius.circular(sheet));
  static BorderRadius dialogBorder = BorderRadius.circular(dialog);
  static BorderRadius chipBorder = BorderRadius.circular(chip);
  static BorderRadius buttonBorder = BorderRadius.circular(button);
  static BorderRadius pillBorder = BorderRadius.circular(pill);
}
