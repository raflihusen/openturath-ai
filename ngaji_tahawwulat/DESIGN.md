# Ngaji Tahawwulat — Pedoman Desain (Quiet Scholarly Architecture 2.0)

> Konten ilmiah adalah tokoh utama. Antarmuka mundur satu langkah dengan presisi arsitektural.

Dokumen ini adalah *Single Source of Truth* untuk sistem desain **Ngaji Tahawwulat** (**Option B — Quiet Architectural Grid**). Bila dokumen dan kode berbeda, kode di `lib/core/design/` adalah acuan kebenaran dan dokumen ini wajib segera disinkronkan.

## 1. Satu Sumber Token

| Domain | Berkas | Kontrak |
|---|---|---|
| Warna | `lib/core/design/ot_colors.dart` → `OTColors` | Satu-satunya tempat nilai hex ditulis; seluruh teks ≥ 4.5:1 (WCAG AA) dan batas kontrol interaktif ≥ 3.0:1 (WCAG 1.4.11) |
| Tipografi | `lib/core/design/ot_typography.dart` → `OTFontSize`, `OTTypography` | 9 langkah ukuran tertutup, 3 bobot (`w400`, `w600`, `w700`), `OTTypography.numeric(...)` untuk `tabular-nums` |
| Jarak | `lib/core/design/ot_spacing.dart` → `OTSpacing` | Kelipatan 4 (`0, 2, 4, 8, 12, 16, 20, 24, 32, 40, 48, 56, 64, 72, 96`) |
| Radius | `lib/core/design/ot_radius.dart` → `OTRadius` | Sudut tajam arsitektural Swiss (`xs: 4`, `chip: 4`, `input: 6`, `button: 6`, `card: 8`, `dialog: 10`, `sheet: 14`) |
| Gerak | `lib/core/design/ot_motion.dart` → `OTMotion` | `180 / 220 / 280 / 320 ms` + `OTMotion.resolve(context, d)` wajib menghormati *Reduce Motion* |
| Tombol | `lib/core/design/ot_buttons.dart` → `OTButtons` | Varian tombol standar & destruktif; layar dilarang memanggil `.styleFrom(` sendiri |

`test/design_token_guard_test.dart` dan `test/design_system_test.dart` mengunci seluruh kontrak di atas secara otomatis.

## 2. Warna (Option B — Quiet Architectural Grid)

| Token | Terang (Light) | Gelap (OLED Dark) | Peran |
|---|---|---|---|
| `canvas` | `#FFFFFF` | `#0B0C0E` | Kanvas murni layar |
| `surface` | `#FFFFFF` | `#131518` | Kartu, dialog, lembar, input |
| `surfaceSubtle` | `#F6F6F4` | `#1A1D22` | Rail samping, wadah tonal, lead story |
| `textPrimary` | `#111214` (18.7:1) | `#F3F4F6` (17.8:1) | Teks utama & seluruh naskah Arab |
| `textSecondary` | `#4B4F55` (8.2:1) | `#B1B6BE` (9.6:1) | Metadata, label, subjudul |
| `textTertiary` | `#5E636B` (6.0:1) | `#8F96A0` (6.5:1) | Placeholder, nomor indeks halus |
| `border` | `#8C9097` (3.21:1) | `#666C75` (3.70:1) | **Wajib** untuk batas kontrol interaktif (input, chip, tombol pencarian, segmented bar) |
| `borderSubtle` | `#E5E5E1` | `#242830` | Khusus garis rambut pemisah struktural non-interaktif (`Divider`, tepi rail) |
| `borderStrong` | `#565A61` (6.9:1) | `#8E95A0` (6.1:1) | Batas tegas & fokus sekunder |
| `accent` / `onAccent` | `#1E3A5F` / `#FFFFFF` | `#8BB4E7` / `#0C1624` | Satu-satunya aksen merek (*Biru Tinta Arsip*) untuk CTA utama & status aktif |
| `marja` | `#1E5641` | `#7FD1AE` | Progres selesai & rujukan ilmiah |
| `error` / `destructive` | `#B91C1C` | `#F87171` | Galat & aksi destruktif permanen |

## 3. Tipografi 3-Lapis

1. **Editorial & Display:** `Newsreader` (judul layar, lead story Komunitas, judul kitab Latin).
2. **Antarmuka & Numerik:** `Outfit` (navigasi, tombol, metadata, plus `OTTypography.numeric` / `tabular-nums` untuk indeks `01`, harga, halaman, dan statistik).
3. **Arab & Turats:** `Scheherazade New` (`TextDirection.rtl`, `height >= 1.85` agar harakat sempurna tidak terpotong).

## 4. Variasi Komposisi per Pilar (Anti-Template Seragam)

- **Komunitas (`⌘1`):** *Editorial Broadsheet* — tulisan unggulan tampil sebagai *Lead Story* di atas, diikuti indeks 1px + rail samping desktop.
- **Modul (`⌘2`):** *Curriculum Spine* — garis tulang belakang progres vertikal bernomor tabular (`01`, `02`, `03`) + kartu tinggi intrinsik tahan zoom.
- **Kitab (`⌘3`):** *Tactile Gallery* — sampul kitab fisik berlipatan punggung + transisi *Hero* ke detail kitab & Pro Reader.
- **Akun (`⌘4`):** *Calm Settings Ledger* — daftar arsitektural 1px untuk profil, Markah & Catatan, Pengenalan Aplikasi, Studio Admin (khusus `isAdmin`), tema/bahasa, dan perangkat.

## 5. Aksesibilitas, RTL & Keamanan Aksi

- Setiap `IconButton` wajib memiliki `tooltip:` deskriptif; tombol kustom `InkWell` wajib membawa `Semantics(button: true, selected: ...)`.
- Semua margin/padding/border arah horizontal wajib memakai `EdgeInsetsDirectional` dan `BorderDirectional` agar cerminan antarmuka Arab (`dir="rtl"`) sempurna.
- Semua animasi wajib melalui `OTMotion.resolve(context, duration)` agar menghormati *Reduce Motion*.
- Aksi permanen wajib melalui `showDestructiveConfirmDialog`; hapus markah/catatan/sorotan wajib menyediakan SnackBar **Urungkan (Undo)**.
