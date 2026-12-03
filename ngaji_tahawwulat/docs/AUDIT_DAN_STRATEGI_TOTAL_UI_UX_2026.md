# Audit Menyeluruh UI/UX & Strategi Desain Total — Ngaji Tahawwulat (2026)

> **Tanggal Audit:** 3 Desember 2026  
> **Cakupan:** Seluruh antarmuka Flutter `ngaji_tahawwulat/` (Shell 4 Tab, Login, Onboarding, Komunitas, Modul & Workspace PDF, Pustaka Kitab, Book Detail, Pro Reader, Markah/Catatan, Akun, Studio Admin, Quick Search `⌘K`, dan Sistem Desain `lib/core/design/` + `DESIGN.md`).  
> **Metode:** `Method: design review only (detector not applicable, native platform)` — Sintesis lintas 4 kerangka skill: **`impeccable`** (`critique` + `audit.native`), **`better-interface`** (7 domain `better-*`), **`ui-ux-pro-max`** (Flutter + Editorial/UX), dan **`antislop-ui`**.  
> **Dokumen Konvensi Ditemukan:** `AGENTS.md`, `ngaji_tahawwulat/DESIGN.md` *(usang/drift dari kode aktual)*, `test/design_token_guard_test.dart`, `test/design_system_test.dart`. `PRODUCT.md` belum tersedia.

---

## 1. Ringkasan Eksekutif & Skor Kesehatan Desain

Aplikasi **Ngaji Tahawwulat** sudah memiliki fondasi rekayasa dan tokenisasi yang sangat kuat: seluruh 15 pasangan teks utama lolos WCAG AA (**5.59:1 hingga 18.74:1**), *zero AI slop* (`EM_DASH=0`, `BRAND_LEAK=0`), arsitektur 3 pilar sudah terhubung, dan *design token guard* aktif di CI lokal.

Namun, audit mendalam berbasis bukti baris kode dari keempat skill menemukan **5 celah berstatus `HIGH` (Blocker)** yang menyentuh aksesibilitas (`Semantics`, `disableAnimations`, kontras kontrol `1.26:1`), keamanan aksi destruktif (hapus langsung tanpa konfirmasi/Undo), serta cerminan tata letak Arab RTL, ditambah **peluang besar menaikkan karakter visual** agar tidak terasa seperti *"sterile default"* yang seragam antar-halaman.

### 1.1 Impeccable — Nielsen's 10 Usability Heuristics

| # | Heuristic | Skor | Temuan Kunci & Jalan ke Poin Berikutnya |
|---|---|:---:|---|
| 1 | Visibility of System Status | **3/4** | Offline banner & skeleton sudah ada di Komunitas/Modul, namun `DashboardScreen` masih memakai spinner biasa dan progres *outbox sync* tertunda tidak terlihat oleh pengguna (`F10 -> 4`). |
| 2 | Match System / Real World | **3/4** | Istilah ilmiah tepat, tetapi 4 layar utama belum mengikuti `Loc` saat bahasa diubah ke Arab/Inggris (`F7 -> 4`). |
| 3 | User Control and Freedom | **2/4** | 7 aksi destruktif (hapus bab/materi, hapus artikel dari feed, lepas perangkat, hapus cache, keluar akun, hapus catatan) mengeksekusi langsung tanpa dialog konfirmasi maupun Undo (`F3 -> 4`). |
| 4 | Consistency and Standards | **2/4** | `DESIGN.md` masih mendokumentasikan tema lama (pil `999`, abu-abu `#F6F6F6`, file mati `motion/src/spec.ts`), sementara 17 posisi memakai margin/border fisik `left/right` yang rusak saat RTL (`F5, F9 -> 4`). |
| 5 | Error Prevention | **2/4** | Tidak ada konfirmasi destruktif untuk operasi berisiko tinggi dan beberapa kontrol klik/sentuh berada di bawah 44pt (`F3, F6 -> 4`). |
| 6 | Recognition Rather Than Recall | **3/4** | Label navigasi, shortcut `⌘K`, dan rujukan terkait jelas; namun saat sidebar diringkas (`68px`) dan pada 11 `IconButton` tanpa `tooltip`, makna ikon hilang bagi pembaca layar (`F1 -> 4`). |
| 7 | Flexibility and Efficiency | **4/4** | `⌘K` lintas 3 pilar, `⌘1–4`, Pro Reader shortcut (`Z`, panah, `+`/`-`), dan 1-klik unduh semua PDF modul sudah sangat matang. |
| 8 | Aesthetic and Minimalist Design | **3/4** | Bebas AI slop dan sangat rapi, namun ritme visual antar-layar terlalu seragam (*header + angka + underline tab* di semua tab) sehingga mendekati *sterile default* (`F9 -> 4`). |
| 9 | Error Recovery | **3/4** | `QuietStateView.error` selalu menyediakan *Coba Lagi*, namun pesan error API di beberapa dialog admin masih generik tanpa menyebut penyebab/langkah perbaikan (`F7 -> 4`). |
| 10 | Help and Documentation | **2/4** | Onboarding 3 pilar tersedia, namun tidak ada pintu untuk memutar ulang pengenalan atau daftar pintasan keyboard (`?`) dari tab Akun/Reader (`F11 -> 3–4`). |
| **Total** | | **27/40** | **Acceptable (Ambang Good)** — Target pasca-strategi: **37–39/40 (Excellent)** |

### 1.2 Impeccable — Native Technical Audit (`/20`)

| # | Dimensi | Skor | Temuan Utama |
|---|---|:---:|---|
| 1 | Accessibility (VoiceOver / TalkBack) | **2/4** | 11 `IconButton` tanpa `tooltip`, 8 `Animated*` mengabaikan `disableAnimationsOf`, 18 kontrol kompak/swatch `20px`, kontras `borderSubtle` `1.26:1` pada tombol interaktif (`F1, F2, F4, F6`). |
| 2 | Performance | **3/4** | Pdf/Vault cepat & offline-first; perlu migrasi `ListView(children: [for ...])` ke `CustomScrollView` + `SliverList.builder` dan *memoized* item (`F10`). |
| 3 | Appearance & Theming | **3/4** | Token `OTColors` sangat disiplin & lulus 15/15 tes kontras teks; hanya `borderSubtle` salah peran pada tombol interaktif dan `DESIGN.md` belum sinkron (`F4, F9`). |
| 4 | Platform Conformance | **3/4** | Adaptasi desktop/mobile baik; namun `main_shell_screen.dart` belum memiliki *predictive back*/riwayat tab, tombol aksi belum memiliki *haptic/focus* konsisten, dan `EdgeInsets` fisik merusak Arab RTL (`F5, F6`). |
| 5 | Adaptivity | **2/4** | Layout desktop vs mobile bagus, namun beberapa baris tombol `Row`/`Wrap` dan `20px` paper swatch di `CourseWorkspaceScreen` berisiko sempit pada 320px/200% *text scaling* (`F6, F12`). |
| **Total** | | **13/20** | **Acceptable** — Target pasca-strategi: **19/20 (Excellent)** |

### 1.3 Better-Interface — Cakupan 7 Domain & Verdict

| Domain | Bukti Diperiksa | Hasil |
|---|---|---|
| Accessibility | `main_shell_screen.dart`, `community_screen.dart`, `courses_screen.dart`, `course_workspace_screen.dart`, `secure_book_reader_screen.dart`, `admin_studio_screen.dart`, `bookstore_surfaces.dart`, `reader_overlays.dart`, `quote_card_dialog.dart`, `quick_search_dialog.dart` | **4 temuan** (`3 HIGH`, `1 MEDIUM`) |
| Layout | Semua layar utama + audit `EdgeInsets`/`Border` fisik untuk RTL + uji batas lebar 320px | **2 temuan** (`1 HIGH`, `1 MEDIUM`) |
| Writing | `community_screen.dart`, `courses_screen.dart`, `profile_screen.dart`, `admin_studio_screen.dart`, `bookmark_screen.dart`, `onboarding_copy.dart` | **2 temuan** (`1 HIGH`, `1 MEDIUM`) |
| Typography | `ot_typography.dart`, `dual_calendar.dart`, `dashboard_screen.dart`, `courses_screen.dart`, `secure_book_reader_screen.dart` | **1 temuan** (`1 MEDIUM`) |
| Colors | Perhitungan matematis WCAG 2.1 seluruh token `ot_colors.dart` (Light & Dark) + pemakaian `borderSubtle` | **1 temuan** (`1 HIGH`) |
| UI Polish | `DESIGN.md`, `book_cover_frame.dart`, `community_screen.dart`, `dashboard_screen.dart`, `login_screen.dart` | **1 temuan** (`1 MEDIUM`) |
| Motion | Audit seluruh `Animated*` & `OTMotion` terhadap `disableAnimations` dan frekuensi interaksi | **1 temuan** (`1 HIGH` tergabung dengan `F2` + `1 LOW`) |

> **Verdict `better-interface`: `Block`** — Terdapat **5 temuan `HIGH`** (aksesibilitas nama kontrol, `disableAnimations`, aksi destruktif tanpa konfirmasi/Undo, kontras border kontrol `1.26:1`, dan RTL mirroring fisik) yang wajib diselesaikan sebelum rilis publik.

---

## 2. Verifikasi Matematis Kontras Warna WCAG 2.1 (`ot_colors.dart`)

Dihitung langsung dari nilai hex di `lib/core/design/ot_colors.dart`:

| Pasangan Warna | Rasio Terukur | Syarat WCAG | Status |
|---|---:|---:|:---:|
| Light `textPrimary` (`#111214`) di atas `canvas` (`#FFFFFF`) | **18.74:1** | 4.5:1 | PASS |
| Light `textSecondary` (`#4B4F55`) di atas `canvas` (`#FFFFFF`) | **8.24:1** | 4.5:1 | PASS |
| Light `textTertiary` (`#5E636B`) di atas `surfaceSubtle` (`#F6F6F4`) | **5.59:1** | 4.5:1 | PASS |
| Light `accent` (`#1E3A5F`) di atas `canvas` (`#FFFFFF`) | **11.50:1** | 4.5:1 | PASS |
| Light `border` (`#8C9097`) di atas `canvas` (`#FFFFFF`) | **3.21:1** | 3.0:1 | PASS |
| Light `borderSubtle` (`#E5E5E1`) di atas `canvas` (`#FFFFFF`) | **1.26:1** | 3.0:1 *(hanya untuk kontrol)* | **FAIL jika dipakai di tombol/chip** |
| Dark `textPrimary` (`#F3F4F6`) di atas `canvas` (`#0B0C0E`) | **17.78:1** | 4.5:1 | PASS |
| Dark `textSecondary` (`#B1B6BE`) di atas `canvas` (`#0B0C0E`) | **9.60:1** | 4.5:1 | PASS |
| Dark `textTertiary` (`#8F96A0`) di atas `surfaceSubtle` (`#1A1D22`) | **5.66:1** | 4.5:1 | PASS |
| Dark `accent` (`#8BB4E7`) di atas `canvas` (`#0B0C0E`) | **9.11:1** | 4.5:1 | PASS |
| Dark `onAccent` (`#0C1624`) di atas `accent` (`#8BB4E7`) | **8.46:1** | 4.5:1 | PASS |
| Dark `border` (`#666C75`) di atas `canvas` (`#0B0C0E`) | **3.70:1** | 3.0:1 | PASS |
| Dark `borderSubtle` (`#242830`) di atas `canvas` (`#0B0C0E`) | **1.32:1** | 3.0:1 *(hanya untuk kontrol)* | **FAIL jika dipakai di tombol/chip** |

---

## 3. Tabel Terkonsolidasi Seluruh Temuan (Berbasis Bukti Kode)

Diurutkan menurut **Severity (`HIGH -> MEDIUM -> LOW`)** lalu **Jangkauan Dampak**:

| ID | Severity | Domain | Lokasi (`file:line`) | Before (Saat Ini) | After (Perbaikan Termurah & Tepat) | Why (Prinsip & Dampak) |
|---|---|---|---|---|---|---|
| **F1** | **HIGH** (P1) | Accessibility | `admin_studio_screen.dart:1442`, `book_catalog_screen.dart:152`, `secure_book_reader_screen.dart:1850`, `legal_document_sheet.dart:99`, `quick_search_dialog.dart:248`, `quote_card_dialog.dart:173`, `reader_overlays.dart:220,279,508,1405`, `redeem_code_sheet.dart:105`, `community_screen.dart:665`, `bookstore_surfaces.dart:331` | 11 `IconButton` tanpa `tooltip` & tombol custom `InkWell` (`_ActionIconCounter`, `_BottomDockButton`) tanpa `Semantics(button: true, selected: ...)` | Tambahkan `tooltip:` bermakna (kata kerja + objek, mis. `'Tutup dialog'`) di semua `IconButton` dan bungkus tombol kustom dengan `Semantics(button: true, selected: active, label: ...)` | **WCAG 4.1.2 / Trigger `HIGH`**: kontrol ikon tanpa nama aksesibel tidak terbaca di VoiceOver/TalkBack. |
| **F2** | **HIGH** (P1) | Accessibility / Motion | `main_shell_screen.dart:186,323,351`, `secure_book_reader_screen.dart:1040,1050`, `book_cover_frame.dart:98,140`, `bookstore_surfaces.dart:244` | `AnimatedContainer` / `AnimatedPositioned` memakai durasi tetap (`160–200ms`) tanpa cek `MediaQuery.disableAnimationsOf(context)` | Buat helper tunggal `OTMotion.resolve(context, OTMotion.fast)` yang mengembalikan `Duration.zero` saat `MediaQuery.disableAnimationsOf(context)` aktif | **WCAG 2.3.3 / Trigger `HIGH`**: animasi mengabaikan preferensi *Reduce Motion* OS. |
| **F3** | **HIGH** (P1) | Writing / Safety | `profile_screen.dart:354,387,405`, `admin_studio_screen.dart:1554,1634`, `community_screen.dart:435`, `bookmark_screen.dart:274,353,425` | Hapus Bab, Hapus Materi, Hapus Artikel (menu feed), Lepas Perangkat, Hapus Cache Offline, Keluar Akun, serta hapus catatan/markah berjalan langsung tanpa konfirmasi atau Undo | Aksi permanen/berat → dialog konfirmasi eksplisit (*verb + object*, mis. `Hapus Bab`, `Batal`); hapus markah/catatan/sorotan → eksekusi instan + `SnackBarAction(label: 'Urungkan')` | **Trigger `HIGH` (`better-interface` & `better-writing`)**: satu salah ketuk menghapus kurikulum/PDF atau seluruh berkas offline permanen. |
| **F4** | **HIGH** (P1) | Colors / Accessibility | `dashboard_screen.dart:272`, `community_screen.dart:535`, `bookstore_surfaces.dart:192` | Tombol pencarian `Cari ⌘K`, `_TopicFilterChip` non-aktif, dan wadah `BookstoreSegmentedTabs` memakai `OTColors.borderSubtle(dark)` (`1.26:1` Light / `1.32:1` Dark) | Ganti garis tepi kontrol interaktif menjadi `OTColors.border(dark)` (`3.21:1` Light / `3.70:1` Dark); pertahankan `borderSubtle` khusus untuk garis pemisah non-interaktif | **WCAG 1.4.11 / Trigger `HIGH`**: batas kontrol interaktif gagal rasio minimum 3:1 sehingga tombol terlihat seperti teks statis. |
| **F5** | **HIGH** (P1) | Layout (RTL) | `main_shell_screen.dart:193,355`, `course_workspace_screen.dart:635,865,995`, `community_screen.dart:445,448,1209,1213,1218`, `secure_book_reader_screen.dart:1508,1974`, `reader_overlays.dart:932,934`, `admin_studio_screen.dart:1080,1439`, `book_detail_screen.dart:323` | Menggunakan `EdgeInsets.only(left:/right:)` dan `Border(left:/right:)` fisik di 17 titik | Ganti dengan `EdgeInsetsDirectional.only(start:/end:)` dan `BorderDirectional(start:/end:)` (kecuali indikator blok kutipan Arab murni yang memang terikat `TextDirection.rtl`) | **Trigger `HIGH` (`better-layout`)**: saat pengguna memilih antarmuka bahasa Arab (`dir="rtl"`), garis sidebar, indikator aktif, dan indentasi balasan komentar berada di sisi yang salah. |
| **F6** | **MEDIUM** (P1) | Accessibility / Touch | `course_workspace_screen.dart:1004` (swatch kertas `20×20px`), 18 titik `VisualDensity.compact` pada `IconButton`, `main_shell_screen.dart:422` (`_EditorialSidebarAction` tanpa focus ring) | Swatch warna kertas `20×20px` tanpa area sentuh minimal, tombol kompak di mobile, dan tombol aksi sidebar tanpa indikator fokus keyboard | Bungkus swatch kertas dengan `SizedBox(width: 40, height: 40)` (visual tetap `20×20` di tengah), gunakan `VisualDensity.standard` di layar touch `< 640px`, dan tambah `Focus` border 2px pada `_EditorialSidebarAction` & `_TopicFilterChip` | **WCAG 2.5.8 & 2.4.7**: rawan salah sentuh di HP dan fokus keyboard menghilang saat menekan Tab. |
| **F7** | **MEDIUM** (P1) | Writing / i18n | `community_screen.dart`, `courses_screen.dart`, `course_workspace_screen.dart`, `admin_studio_screen.dart`, `profile_screen.dart`, `main_shell_screen.dart:106-127` | String UI ditulis langsung dalam bahasa Indonesia (tidak lewat `Loc`) meskipun aplikasi menyediakan `LanguageSwitcher` (ID / EN / AR) | Pindahkan label navigasi, tab, status kosong, dan tombol aksi di 5 layar tersebut ke katalog lokalisasi `Loc` (ID / EN / AR) | **Konsistensi Bahasa (`better-writing`)**: pengguna berbahasa Arab/Inggris melihat antarmuka campur aduk dua bahasa. |
| **F8** | **MEDIUM** (P2) | Typography | `ot_typography.dart`, `dashboard_screen.dart:253`, `community_screen.dart:296`, `courses_screen.dart:207`, `course_workspace_screen.dart:537`, `admin_studio_screen.dart:415`, `login_screen.dart:255` | Angka indeks (`01`), penghitung suka/komentar, harga (`Rp 99.000`), nomor halaman (`Hal. 12/1207`), dan metrik analitik tidak memakai `FontFeature.tabularFigures()` | Tambahkan helper `OTTypography.numeric(...)` / `fontFeatures: [FontFeature.tabularFigures()]` pada semua penghitung, harga, dan halaman | **`better-typography`**: angka bergeser horizontal (*jitter*) saat halaman bergulir atau hitungan berubah. |
| **F9** | **MEDIUM** (P2) | UI Craft / Specificity | `ngaji_tahawwulat/DESIGN.md`, `community_screen.dart:231`, `courses_screen.dart:187`, `dashboard_screen.dart:233`, `login_screen.dart:142` | 1) `DESIGN.md` masih berisi spek lama *OpenTurath Monochrome* (pil `999`, `#F6F6F6`, file mati `motion/src/spec.ts`). 2) Ketiga tab utama memakai cetakan header identik sehingga ritme terasa datar (*sterile default*). | 1) Tulis ulang `DESIGN.md` & buat `PRODUCT.md` agar sinkron 100% dengan Option B 2.0. 2) Berikan **variasi komposisi bermakna per pilar** (lihat Bagian 5 Strategi Desain Total). | **`impeccable` Design Specificity & `antislop-ui` R-05**: mencegah aplikasi terasa seperti templat datar tanpa jiwa *Maktabah*. |
| **F10** | **MEDIUM** (P2) | Performance & Loading | `dashboard_screen.dart`, `community_screen.dart:370`, `courses_screen.dart:272`, `bookmark_screen.dart` | `ListView(children: [for ...])` merender seluruh daftar sekaligus; `DashboardScreen` masih memakai spinner `QuietStateView.loading`; status sinkronisasi *outbox* offline tidak terlihat | Migrasi daftar panjang ke `CustomScrollView` + `SliverList.builder`; ganti spinner `DashboardScreen` ke `ArchitecturalSkeletonList`; tampilkan lencana tenang bila ada progres modul menunggu sinkronisasi | **`ui-ux-pro-max` Flutter Perf & `audit.native.md`**: menjaga 60/120fps saat konten berkembang ke ratusan artikel/catatan. |
| **F11** | **LOW** (P2) | Help & Onboarding | `profile_screen.dart`, `secure_book_reader_screen.dart` | Tidak ada akses cepat memutar ulang pengenalan 3 pilar di tab Akun, maupun lembar pintasan keyboard (`?`) di desktop | Tambahkan baris `Pengenalan Aplikasi` di `ProfileScreen` (`Ruang Belajar`) dan pintasan `?` menampilkan *Keyboard Shortcuts Sheet* di desktop | **Nielsen #10 (Help & Documentation)**: fitur kuat seperti `⌘K`, `⌘1–4`, `Z` (Zen), dan klik hasyiyah jadi mudah ditemukan. |
| **F12** | **LOW** (P3) | Adaptivity / Optical | `course_workspace_screen.dart:960`, `courses_screen.dart:262` (`childAspectRatio: 1.48` tetap pada `GridView`) | `GridView` dengan `childAspectRatio: 1.48` kaku dapat memotong teks kartu modul saat *text scale* > 1.3x atau judul Arab + Latin panjang | Gunakan `LayoutBuilder` + tata letak fleksibel (`Wrap` / *intrinsic height row pairs* di desktop) alih-alih `childAspectRatio` tetap | **`better-layout` & WCAG 1.4.4**: mencegah teks terpotong pada *Dynamic Type* / zoom 200%. |

---

## 4. Persona Red Flags (`impeccable` Assessment A)

1. **Ustadz / Peneliti Desktop (macOS 1440px, pemakai keyboard & Reader intensif):**
   - *Yang bekerja baik:* `⌘K` lintas 3 pilar, *Docked Side Inspector*, *Zen mode (`Z`)*, popover hasyiyah desktop, ekspor `.md`.
   - *Red Flags:* Tidak ada daftar pintasan keyboard (`?`); tombol `Hapus` catatan/sorotan langsung menghapus tanpa *Undo*; pada mode antarmuka Arab (`RTL`), border sidebar dan indentasi masih berada di sisi kiri fisik (`F5`).
2. **Thalibul Ilmi Mobile (HP 375–390px, baca komuter & sinyal tidak stabil):**
   - *Yang bekerja baik:* Cache offline-first, 1-klik unduh semua PDF modul, bottom bar 4 tab yang tenang.
   - *Red Flags:* Swatch tema kertas di `CourseWorkspaceScreen` hanya `20×20px` (terlalu kecil untuk ibu jari, `F6`); kartu modul di grid/baris rawan terpotong bila *System Font Size* dinaikkan (`F12`); tidak ada penanda halus bila progres materi yang diselesaikan offline masih antre di *outbox* (`F10`).
3. **Penulis / Admin Konten (Pengelola Artikel & Kurikulum Modul):**
   - *Yang bekerja baik:* Split-Preview Editor Arab RTL, pemilih PDF macOS native, editor TOC interaktif, pemisahan ketat `isAdmin` vs `VIP`.
   - *Red Flags:* Menekan ikon tempat sampah pada **Bab** atau **Materi** di `_CourseBuilderScreen` atau **Hapus** di menu 3 titik feed Komunitas **langsung menghapus permanen tanpa dialog konfirmasi** (`F3` — risiko kehilangan data tertinggi!).

---

## 5. Strategi Desain Total: *"Quiet Scholarly Architecture 2.0"*

Alih-alih mengubah total tema yang sudah disukai (minimalis, bersih, bebas AI slop), strategi ini **mengangkat Option B (*Quiet Architectural Grid*) dari "rapi & bersih" menjadi "berkarakter, taktil, dan setara Craft × Readwise × Apple Books"** melalui 5 pilar strategis:

### Pilar Strategi 1 — Identitas Visual Berkarakter (Mengatasi *Sterile Default*)
Pertahankan kanvas bersih `#FFFFFF` (Light) / `#0B0C0E` (OLED Dark) + aksen tunggal **Biru Tinta Arsip (`#1E3A5F` / `#8BB4E7`)**, tetapi tambahkan **3 sentuhan khas *Dar al-Kutub Kontemporer*** yang membedakannya dari aplikasi SaaS generik:
1. **Ritme Komposisi Berbeda per Pilar** *(memenuhi `antislop-ui` R-05 — anti-template seragam)*:
   - **Tab 1 — Komunitas (*Editorial Broadsheet*):** Artikel yang **Disematkan (*Pinned*)** atau terbaru tampil sebagai **Lead Story Editorial** penuh lebar di atas dengan tipografi `Newsreader` besar, *drop-meta* nomor terbitan, dan pratinjau kutipan—baru diikuti oleh indeks daftar 1px yang tenang di bawahnya.
   - **Tab 2 — Modul (*Curriculum Spine*):** Menghadirkan **garis tulang belakang kurikulum (*vertical progress spine*)** dengan nomor bab tabular (`01`, `02`, `03`), *Continue Learning Bar* yang bersih, serta tampilan kartu fleksibel tanpa `childAspectRatio` kaku.
   - **Tab 3 — Kitab (*Tactile Library Gallery*):** Sampul kitab fisik dengan *Hero transition* mulus dari rak ke `BookDetailScreen`, rak *"Sedang Dibaca"* yang menonjolkan progres halaman cetak (`ص ٢٤ / ١٢٠٧`), dan *skeleton* arsitektural.
   - **Tab 4 — Akun (*Calm Settings Ledger*):** Daftar *ledger* 1px minimalis untuk profil, ruang belajar (*Markah & Catatan*, *Studio Admin*, *Putar Ulang Pengenalan*), tampilan/bahasa, dan perangkat.
2. **Permukaan & Elevasi Presisi (`better-ui`):**
   - Terapkan rumus *concentric radius* (`outerRadius = innerRadius + padding`) pada kontainer bersarang (mis. `BookstoreSegmentedTabs`: outer `6px` + pad `4px` → inner `2–4px`).
   - Beri *hairline image outline* (`shadow.withValues(alpha: 0.10)` di Light / `canvasLight.withValues(alpha: 0.10)` di Dark) pada gambar sampul artikel & kitab agar gambar berlatar putih tidak "bocor" menyatu dengan kanvas putih.
   - Pisahkan peran garis dengan tegas: `borderSubtle` **hanya** untuk pemisah dekoratif/struktural, sedangkan `border` (`≥ 3.21:1`) untuk **setiap kontrol interaktif** (input, tombol pencarian, filter chip, segmented container).
3. **Tipografi Ilmiah Bilingwal Presisi (`better-typography`):**
   - Aktifkan `FontFeature.tabularFigures()` pada semua nomor indeks, harga, halaman cetak, dan statistik analitik.
   - Kunci lebar baca optimal `640–680px` pada artikel Komunitas, Ringkasan Modul, dan Reflow Kitab.
   - Sinkronkan `DESIGN.md` (menghapus semua spek lama yang kadaluarsa) dan tambahkan `PRODUCT.md` sebagai *Single Source of Truth* baru bagi `impeccable`.

### Pilar Strategi 2 — Panggung Login & Onboarding 3 Pilar yang Mengundang
- **Login Desktop (`_EditorialPrintStage`):** Ganti panggung kitab tunggal menjadi komposisi editorial tenang yang menampilkan **3 pilar nyata** (*Komunitas Kajian · Modul PDF+TOC · Pustaka Kitab Offline*) dengan satu kitab unggulan fisik + pernyataan singkat amanah ilmu—tetap minimalis, 0 *buzzword*, 0 ornamen berlebih.
- **Onboarding & Pengenalan:** Tambahkan akses *"Pengenalan Aplikasi"* di tab Akun (`ProfileScreen`) dan lembar *"Pintasan Keyboard (`?`)"* untuk desktop.

### Pilar Strategi 3 — Aksesibilitas & RTL Kelas Dunia (Menyelesaikan 100% Blocker `HIGH`)
- **RTL Mirroring 100% Logis:** Konversi seluruh 17 titik `EdgeInsets.only(left/right)` dan `Border(left/right)` menjadi `EdgeInsetsDirectional` dan `BorderDirectional`.
- **Reduce Motion Terpusat:** Buat `OTMotion.resolve(context, duration)` di `lib/core/design/ot_motion.dart` dan terapkan di semua `Animated*` pada shell, reader, segmented tab, dan sampul kitab.
- **Semantics & Keyboard:** Lengkapi semua 11 `IconButton` dengan `tooltip`, tambahkan `Semantics` pada tombol kustom, pasang *focus ring* 2px kontras tinggi pada semua item sidebar/chip, dan pastikan minimal sentuh `44×44px` di layar mobile (termasuk swatch warna kertas di `CourseWorkspaceScreen`).
- **Lokalisasi Penuh (`Loc`):** Pindahkan string hardcoded di `MainShellScreen`, `CommunityScreen`, `CoursesScreen`, `CourseWorkspaceScreen`, `ProfileScreen`, dan `AdminStudioScreen` ke `Loc` (ID / EN / AR).

### Pilar Strategi 4 — Keamanan Aksi & Umpan Balik Tanpa Cemas
- **Konfirmasi Eksplisit untuk Aksi Permanen:** Wajib dialog konfirmasi dengan judul menyebut objek & tombol kata kerja spesifik (`Hapus Bab`, `Hapus Materi`, `Hapus Artikel`, `Lepas Perangkat`, `Hapus Cache Offline`, `Keluar Akun`).
- **Undo Instan untuk Aksi Harian:** Menghapus markah, catatan, atau sorotan langsung menghilangkan item secara mulus + menampilkan SnackBar **`Urungkan`** selama 5 detik (memulihkan item jika pengguna salah ketuk).
- **Indikator Outbox Sync Tenang:** Jika ada progres modul tersimpan di antrean offline, tampilkan status halus *"1 progres menunggu sinkronisasi"* dengan tombol *Sinkronkan* begitu koneksi kembali.

### Pilar Strategi 5 — Performa & Arsitektur Jangka Panjang
- Ganti `ListView(children: [for ...])` dengan `CustomScrollView` + `SliverList.builder` pada `CommunityScreen`, `CoursesScreen`, `DashboardScreen`, dan `BookmarkScreen`.
- Tambahkan `Hero(tag: 'book-cover-${book.bookId}')` halus (dengan dukungan `disableAnimations`) dari rak Kitab ke `BookDetailScreen`.
- Ganti *spinner* di `DashboardScreen` menjadi `ArchitecturalSkeletonList`.
- Tambahkan uji regresi otomatis baru di `test/`:
  1. Guard test anti-`EdgeInsets.only(left:/right:)` dan anti-`IconButton` tanpa `tooltip`.
  2. Test konfirmasi destruktif & *Undo* catatan/markah.
  3. Test rendering RTL (`Locale('ar')`) dan *textScaler* `1.6x` tanpa *RenderFlex overflow*.

---

## 6. Peta Jalan Eksekusi 5 Fase (Urutan Dampak Tertinggi)

| Fase | Fokus Utama | Temuan Diselesaikan | Estimasi Cakupan Berkas |
|---|---|---|---|
| **Fase 1 (P0/P1 Blocker)** | Aksesibilitas (`tooltip`, `Semantics`, `OTMotion.resolve`, 44pt touch, focus ring), kontras `OTColors.border` pada kontrol interaktif, & RTL `Directional` penuh | `F1`, `F2`, `F4`, `F5`, `F6` | `ot_motion.dart`, `bookstore_surfaces.dart`, `main_shell_screen.dart`, `dashboard_screen.dart`, `community_screen.dart`, `course_workspace_screen.dart`, `secure_book_reader_screen.dart`, `reader_overlays.dart`, `quote_card_dialog.dart`, `quick_search_dialog.dart` |
| **Fase 2 (P1 Safety & UX)** | Konfirmasi eksplisit pada 7 aksi destruktif + SnackBar **Urungkan** pada hapus markah/catatan/sorotan + indikator *Outbox Sync* | `F3`, `F10` | `profile_screen.dart`, `admin_studio_screen.dart`, `community_screen.dart`, `bookmark_screen.dart`, `course_workspace_screen.dart` |
| **Fase 3 (Visual Craft 2.0)** | **Lead Story Editorial** di Komunitas, **Curriculum Spine** & kartu fleksibel di Modul, **Hero Book Transition** & skeleton di Kitab, **Login 3-Pilar Stage**, `tabularFigures()`, *concentric radius*, *image outline* | `F8`, `F9`, `F12` | `ot_typography.dart`, `community_screen.dart`, `courses_screen.dart`, `dashboard_screen.dart`, `book_detail_screen.dart`, `book_cover_frame.dart`, `login_screen.dart` |
| **Fase 4 (i18n, Help & Perf)** | Lokalisasi penuh 3 bahasa (`Loc`) untuk 5 layar utama, *Pengenalan Aplikasi* di Profil, *Keyboard Shortcuts Sheet (`?`)*, migrasi `SliverList.builder` | `F7`, `F10`, `F11` | `copy_catalog.dart`, `localization.dart`, `profile_screen.dart`, `main_shell_screen.dart`, `community_screen.dart`, `courses_screen.dart` |
| **Fase 5 (Authority & QA)** | Pembaruan total `DESIGN.md` + pembuatan `PRODUCT.md`, penambahan *guard tests* (RTL, tooltip, text-scaling 1.6x, Undo), verifikasi penuh + build macOS lokal | `F9` + Regresi | `DESIGN.md`, `PRODUCT.md`, `test/design_token_guard_test.dart`, `test/ngaji_tahawwulat_screens_test.dart` |
