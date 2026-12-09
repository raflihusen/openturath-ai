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

## 3. Arsitektur 5-Tab Fokus Maktabah

- **Beranda (`⌘1`):** Sambutan personal, kartu *Lanjut Baca*, Kalender Hijriah/Masehi ganda, sorotan Maktabah berdesain editorial, dan kolofon adab mutalaah.
- **Maktabah (`⌘2`):** Etalase katalog 44 kitab (43 kitab gratis offline + kitab induk eksklusif berbayar *Syarh al-Usus wa al-Munthalaqat*) dengan saringan judul dan kategori.
- **Cari (`⌘3`):** Pencarian frasa persis ala Maktabah Syamilah lintas 44 kitab (indeks terbutakan offline + FTS5 server).
- **Catatan (`⌘4`):** Markah, Catatan Kajian (dengan **Urungkan** 5 detik & ekspor `.md`), Lembar Majelis, dan Muraja'ah Harian.
- **Pengaturan (`⌘5`):** Profil pembaca, kode akses, Pengenalan Aplikasi, tema/bahasa (ID/EN/AR), perangkat aktif, brankas offline, dokumen hukum, dan penghapusan akun permanen.
