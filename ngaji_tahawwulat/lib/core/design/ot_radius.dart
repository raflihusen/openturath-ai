import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Crisp Minimalist Radius Scale.
/// Hierarki radius tegas (bukan serba kapsul/pill): sampul buku tajam elegan,
/// kontrol input/tombol presisi, dan kartu editorial tenang.
class OTRadius {
  static const double hero = 20.0;
  static const double xs = 6.0; // Sampul kitab, tag kecil, indikator
  static const double input = 10.0; // Kolom input & pencarian
  static const double card = 14.0; // Kartu & panel bento
  static const double sheet = 20.0; // Bottom sheet
  static const double dialog = 16.0; // Dialog
  static const double chip = 8.0; // Segmen filter & lencana ringkas
  static const double button = 10.0; // Tombol aksi bersih
  static const double pill = 999.0; // Kapsul penuh khusus kontrol bundar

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
