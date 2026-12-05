# Ngaji Tahawwulat - Pedoman Desain (Darul Kutub Folio System)

> Konten ilmiah kitab adalah tokoh utama. Antarmuka berakar pada materialitas kertas kafi, tinta arsip, dan rubrikasi manuskrip klasik.

Dokumen ini adalah acuan tunggal (*Single Source of Truth*) untuk sistem desain **Ngaji Tahawwulat** (**Darul Kutub Folio System**). Bila dokumen dan kode berbeda, berkas di `lib/core/design/` adalah acuan kebenaran dan dokumen ini wajib disinkronkan.

## 1. Satu Sumber Token

| Domain | Berkas | Kontrak |
|---|---|---|
| Warna | `lib/core/design/ot_colors.dart` -> `OTColors` | Satu-satunya tempat nilai hex ditulis; seluruh teks >= 4.5:1 (WCAG AA) dan batas kontrol >= 3.0:1 (WCAG 1.4.11) |
| Tipografi | `lib/core/design/ot_typography.dart` -> `OTFontSize`, `OTTypography` | 9 langkah ukuran tertutup, 3 bobot (`w400`, `w600`, `w700`), `OTTypography.numeric(...)` untuk `tabular-nums` |
| Jarak | `lib/core/design/ot_spacing.dart` -> `OTSpacing` | Kelipatan 4 (`0, 2, 4, 8, 12, 16, 20, 24, 32, 40, 48, 56, 64, 72, 96`) |
| Radius | `lib/core/design/ot_radius.dart` -> `OTRadius` | Sudut arsitektural tegas (`xs: 4`, `chip: 4`, `input: 6`, `button: 6`, `card: 8`, `dialog: 10`, `sheet: 14`) tanpa tombol kapsul |
| Gerak | `lib/core/design/ot_motion.dart` -> `OTMotion` | `180 / 220 / 280 / 320 ms` + `OTMotion.resolve(context, d)` wajib menghormati *Reduce Motion* |
| Tombol | `lib/core/design/ot_buttons.dart` -> `OTButtons` | Varian tombol destruktif, tonal, dan panggung gelap; layar dilarang memanggil `.styleFrom(` sendiri |

`test/design_token_guard_test.dart` dan `test/design_system_test.dart` mengunci seluruh kontrak di atas secara otomatis.

## 2. Warna (Darul Kutub Folio System)

| Token | Terang (Kertas Kafi) | Gelap (Meja Studi) | Peran |
|---|---|---|---|
| `canvas` | `#F6F2E9` | `#101214` | Kanvas kertas kapas hangat / obsidian tenang |
| `surface` | `#FFFDF8` | `#181B1F` | Lembaran folio kitab, kartu katalog, dialog |
| `surfaceSubtle` | `#ECE6D9` | `#21252B` | Relung meja baca, latar sampul fisik, spesifikasi kolofon |
| `railBg` / `railText` | `#131C26` / `#F7F3EA` | `#0B0D10` / `#F3EFE6` | Rail navigasi desktop tinta gelap berkomitmen dengan penanda kuningan `#E0B966` |
| `textPrimary` | `#171512` (16.3:1) | `#F3EFE6` (16.3:1) | Judul, teks utama, dan seluruh naskah Arab |
| `textSecondary` | `#4D4942` (8.0:1) | `#B8B2A6` (8.9:1) | Metadata, subjudul, pengarang |
| `textTertiary` | `#5E5950` (6.2:1) | `#948E84` (5.78:1) | Placeholder, harga coret, penanda kecil |
| `border` | `#7A7469` (4.15:1) | `#787570` (3.36:1) | Batas kontrol interaktif (input, tombol cari, segmented bar) |
| `borderSubtle` | `#DDD6C7` | `#2B2F37` | Garis rambut *jadwal* pemisah non-interaktif |
| `accent` / `onAccent` | `#163A54` / `#FFFFFF` | `#8AB5E3` / `#0C1826` | Tinta Prusia arsip untuk CTA utama dan tautan |
| `rubric` | `#8E2C24` | `#E0867E` | Rubrikasi naskah untuk label hemat, indeks halaman, dan marka sorotan |
| `marja` | `#1A513B` | `#7CD1A9` | Status kepemilikan kitab, siap offline, dan progres selesai |
| `destructive` | `#A8241C` | `#F87171` | Galat dan aksi destruktif permanen |

## 3. Tipografi 3-Lapis

1. **Editorial & Press Display:** `NativeNewsreader` (`displayLarge`, `pageTitle`, `editorialHero`, `bookTitle`, `sectionTitle`).
2. **Antarmuka & Numerik:** `NativeOutfit` (navigasi, tombol, metadata, plus `OTTypography.numeric` / `tabular-nums` untuk harga, halaman, dan indeks).
3. **Arab & Turats:** `Scheherazade New` (`NativeArabic`, `TextDirection.rtl`, `height >= 1.85` agar harakat sempurna tidak terpotong).

## 4. Arsitektur 3-Tab Fokus Maktabah

- **Maktabah (`⌘1`):** *Curated Folio Plinth* asimetris di kiri-kanan, *Shelf Grid* responsif seluruh kitab (dengan harga, diskon coret, dan status offline), panggung *Collector's Slipcase* gelap untuk bundel seri, dan ringkasan catatan terbaru.
- **Catatan (`⌘2`):** Markah, Catatan Kajian, dan Sorotan Reflow per kitab dengan **Urungkan** 5 detik dan ekspor `.md`.
- **Akun (`⌘3`):** Profil pembaca, kode akses, Pengenalan Aplikasi, tema/bahasa, perangkat aktif, dan cache brankas offline.

## 5. Aksesibilitas, RTL & Keamanan Aksi

- Setiap `IconButton` wajib memiliki `tooltip:` deskriptif; tombol kustom `InkWell` wajib membawa `Semantics(button: true, selected: ...)` dan indikator fokus keyboard jelas.
- Semua margin/padding/border arah horizontal wajib memakai `EdgeInsetsDirectional` dan `BorderDirectional` untuk antarmuka Arab RTL.
- Semua animasi melalui `OTMotion.resolve(context, duration)` untuk menghormati *Reduce Motion*.
- Aksi permanen memakai `showDestructiveConfirmDialog`; hapus markah/catatan/sorotan wajib menyediakan SnackBar **Urungkan**.
