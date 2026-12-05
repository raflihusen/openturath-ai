# Ngaji Tahawwulat - Pedoman Desain (Alabaster Gallery & Tarim Emerald)

> Konten kitab adalah tokoh utama. Antarmuka bersih bergaya Apple Books × Readwise dengan palet netral tenang dan satu aksen Hijau Zamrud Tarim.

Dokumen ini adalah acuan tunggal (*Single Source of Truth*) untuk sistem desain **Ngaji Tahawwulat**. Bila dokumen dan kode berbeda, berkas di `lib/core/design/` adalah acuan kebenaran dan dokumen ini wajib disinkronkan.

## 1. Satu Sumber Token

| Domain | Berkas | Kontrak |
|---|---|---|
| Warna | `lib/core/design/ot_colors.dart` -> `OTColors` | Satu-satunya tempat nilai hex ditulis; seluruh teks >= 4.5:1 (WCAG AA) dan batas kontrol >= 3.0:1 (WCAG 1.4.11) |
| Tipografi | `lib/core/design/ot_typography.dart` -> `OTFontSize`, `OTTypography` | 9 langkah ukuran tertutup, 3 bobot (`w400`, `w600`, `w700`), `OTTypography.numeric(...)` untuk `tabular-nums` |
| Jarak | `lib/core/design/ot_spacing.dart` -> `OTSpacing` | Kelipatan 4 (`0, 2, 4, 8, 12, 16, 20, 24, 32, 40, 48, 56, 64, 72, 96`) |
| Radius | `lib/core/design/ot_radius.dart` -> `OTRadius` | Sudut arsitektural tegas (`xs: 4`, `chip: 4`, `input: 6`, `button: 6`, `card: 8`, `dialog: 10`, `sheet: 14`) |
| Gerak | `lib/core/design/ot_motion.dart` -> `OTMotion` | `180 / 220 / 280 / 320 ms` + `OTMotion.resolve(context, d)` wajib menghormati *Reduce Motion* |
| Tombol | `lib/core/design/ot_buttons.dart` -> `OTButtons` | Varian tombol destruktif, tonal, dan panggung gelap; layar dilarang memanggil `.styleFrom(` sendiri |

`test/design_token_guard_test.dart` dan `test/design_system_test.dart` mengunci seluruh kontrak di atas secara otomatis.

## 2. Warna (Alabaster Gallery & Tarim Emerald)

| Token | Terang (Alabaster) | Gelap (Obsidian) | Peran |
|---|---|---|---|
| `canvas` | `#FAFAFA` | `#111214` | Kanvas utama ruang Maktabah agar sampul kitab menonjol alami |
| `surface` | `#FFFFFF` | `#181A1D` | Kartu folio, dialog, panel baca |
| `surfaceSubtle` | `#F3F2EE` | `#202327` | Sidebar desktop terang, wadah tonal ringan |
| `railBg` / `railText` | `#F3F2EE` / `#141517` | `#0D0E10` / `#F3F4F6` | Sidebar navigasi desktop selaras Apple Books & Readwise |
| `textPrimary` | `#141517` (18.2:1) | `#F3F4F6` (16.9:1) | Judul, teks utama, dan naskah Arab |
| `textSecondary` | `#505358` (7.8:1) | `#A9AEB5` (8.1:1) | Metadata, subjudul, pengarang |
| `accent` / `onAccent` | `#0E4D38` / `#FFFFFF` | `#55C496` / `#082419` | Satu aksen utama Hijau Zamrud Tarim untuk CTA & status aktif |
| `destructive` | `#B42318` | `#F87171` | Galat dan aksi destruktif permanen |

## 3. Arsitektur 3-Tab Fokus Maktabah

- **Maktabah (`⌘1`):** Menampilkan pita *Lanjutkan Membaca* (bila ada progres), *Flagship Edition Spread* yang utuh saat 1 kitab (tanpa duplikasi kartu ganda), atau *Bookstore Gallery Grid* saat >= 2 kitab, beserta penawaran bundel dan catatan terakhir.
- **Catatan (`⌘2`):** Markah, Catatan Kajian, dan Sorotan Reflow per kitab dengan **Urungkan** 5 detik dan ekspor `.md`.
- **Akun (`⌘3`):** Profil pembaca, kode akses, Pengenalan Aplikasi, tema/bahasa, perangkat aktif, dan cache brankas offline.
