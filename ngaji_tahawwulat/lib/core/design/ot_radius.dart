import 'package:flutter/material.dart';

/// Ngaji Tahawwulat Design System — Minimalist Modern Rounded Scale.
/// Selaras dengan kelembutan kartu OpenTurath AI: sudut lembut tanpa kotak kaku.
class OTRadius {
  static const double hero = 28.0; // Panel panggung login & hero unggulan
  static const double xs = 8.0; // Sampul kitab, lencana halus, handle lembar
  static const double input = 18.0; // Kolom input form & snackbar lembut
  static const double card = 20.0; // Kartu konten, grup Pengaturan & menu
  static const double sheet = 28.0; // Bottom sheet & kontainer utama
  static const double dialog = 24.0; // Dialog & command palette
  static const double chip = 999.0; // Filter segmen, tag topik & lencana pil
  static const double button = 999.0; // Tombol pil penuh
  static const double pill = 999.0; // Avatar bulat & indikator nav aktif

  static BorderRadius heroBorder = BorderRadius.circular(hero);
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
