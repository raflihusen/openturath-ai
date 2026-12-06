# Audit Mendalam & Rencana Rekonstruksi Total — Ngaji Tahawwulat

> **Tanggal Audit:** 6 Desember 2026 · **Status:** Siap Eksekusi (Menunggu Konfirmasi 3 Keputusan Desain & Operasional)  
> **Cakupan:** Klien Flutter (`ngaji_tahawwulat/`) & Backend Produksi (`ecosystem/openturath_maktabah/` + VPS `maktabah.openturath.id`)

Dokumen ini mengonsolidasikan seluruh temuan **Audit Putaran 1** dan **Audit Putaran 2** (inspeksi kriptografi disk vault lokal vs aset bundel, probe API & log produksi VPS, inspeksi piksel 44 sampul `.webp`, verifikasi kriptografi indeks `free_search_v3.otidx`, uji kontras WCAG 2.2, serta audit kode sumber lintas domain UX, tipografi, gerak, dan keamanan).

---

## Bagian I — Daftar Lengkap Kecacatan & Blind Spot Terverifikasi

### A. Temuan Kritis (`CRITICAL`)

#### C-1. Seluruh 43 Kitab Gratis Gagal Dibuka (`InvalidTag` / Galat Dekripsi AEAD)
- **Berkas:** `lib/services/otbook_vault_service.dart` (`ensureBookAvailable`)
- **Bukti & Akar Penyebab:**
  - `ensureBookAvailable()` hanya memeriksa `target.exists() && target.length() > 64` tanpa memverifikasi checksum `otbook_sha256`.
  - Ketika 43 kitab di-repack dengan CEK baru pada `book_version: 2`, salinan lama di disk lokal pengguna (`~/Library/Application Support/id.openturath.ngajitahawwulat/vault/*_v2.otbook`) tidak pernah ditimpa.
  - Uji dekripsi langsung membuktikan: **`assets/books/` baru = 43/43 OK**, sedangkan **`vault/` disk lokal pengguna = 0/43 OK (43/43 gagal dengan `InvalidTag`)**.
- **Mengapa Lolos Tes Sebelumnya:** Semua tes berjalan di direktori sementara bersih, tidak pernah menyimulasikan *upgrade* di atas folder `vault/` berisi `.otbook` lama berversi sama.

#### C-2. Server Produksi Mengembalikan Katalog `v1` & Menurunkan Versi `syarh_al_usus`
- **Berkas:** `lib/services/maktabah_api_service.dart` (`_mergeSnapshots`) & server `/api/v1/maktabah/catalog`
- **Bukti & Akar Penyebab:**
  - Server produksi masih mengembalikan 1 kitab saja (`syarh_al_usus`, `book_version: 1`, tanpa `short_title_ar`/`short_title_id`, `has_reflow: true`).
  - `_mergeSnapshots()` menimpa langsung metadata bundel lokal `v2`, sehingga sampel offline `assets/samples/syarh_al_usus_v2_sample.pdf` tidak cocok versinya dan metadata terbaru terhapus.

#### C-3. OTP Verifikasi Email Tidak Pernah Terkirim di Produksi (`200 OK` Palsu)
- **Berkas:** `ecosystem/openturath_maktabah/app/mailer.py`, `app/api.py`, dan `.env` VPS produksi
- **Bukti Live VPS:**
  - `GET /api/v1/maktabah/health` masih belum memiliki field `mail_ready`.
  - Log `openturath-maktabah.service` mencatat nyata:
    `MAIL_PROVIDER=console pada mode production: OTP ... tidak dikirim via email.` -> tetap membalas `HTTP 200 OK`.
  - Pada `.env` VPS, `MAIL_PROVIDER=console`, `RESEND_API_KEY` kosong (`0` karakter), dan `SMTP_HOST`/`SMTP_USER`/`SMTP_PASS` kosong.
  - Selain itu, endpoint `/api/v1/maktabah/search` dan `/api/v1/maktabah/banners` masih mengembalikan `404 Not Found` karena backend terbaru belum dideploy ke VPS.

#### C-4. Sampul Kitab Kecil (`112×158`), Gagal Muat Lokal, & 18 Sampul Putih Kosong
- **Berkas & Aset:** `lib/widgets/book_cover_thumb.dart`, `lib/widgets/centered_catalog_grid.dart`, `lib/screens/home_screen.dart`, `assets/covers/*.webp`
- **Bukti Audit:**
  1. `BookCoverThumb` hanya memanggil `Image.network(book.coverUrl)` (menghasilkan puluhan `404` di log VPS dan kotak kosong di UI), tidak membaca `assets/covers/<bookId>.webp` seperti `BookCoverFrame`.
  2. Ukuran sampul di `CenteredCatalogGrid` dipaksa kecil `112×158 px`.
  3. **Audit piksel 44 `.webp`:** seluruh 44 berkas hanya beresolusi rendah (`280×396 px`), dan **18 dari 44 kitab halaman 1 PDF-nya putih kosong/nyaris kosong (`96.3%–100.0%` piksel putih)** — termasuk `al_hujaj_al_bayyinat.webp` (100% putih) dan `al_rumuz_wal_ashabi.webp` (100% putih). Memperbesar tanpa memperbaiki sumber `.webp` hanya akan menghasilkan 18 kotak putih raksasa.

#### C-5. Asimetri Fallback Penyimpanan Kunci Perangkat X25519
- **Berkas:** `lib/services/device_key_service.dart` (`getOrCreateDeviceKeyPair`)
- **Bukti & Akar Penyebab:** Bila macOS Keychain / Keystore gagal saat `write`, kunci privat/publik disimpan sebagai cadangan di `SharedPreferences`, namun saat `read` kode hanya membaca `_store.read(...)` tanpa memeriksa `SharedPreferences`. Restart aplikasi berisiko menghasilkan keypair baru yang membuat lisensi terikat perangkat gagal dibuka.

---

### B. Temuan Berat (`HIGH`)

- **H-1. Logo Puzzle Terlihat Murahan & Filosofi Lambang Tidak Sinkron:**
  `assets/images/ngaji_tahawwulat_logo.svg` & `app_icon_512.png` menampilkan 4 blok kotak bertonjolan tumpul di atas garis lengkung tipis yang kurang berkarakter ilmiah. Sementara `copy_catalog.dart` (`logoPhilosophyLead`, `logoPart1..4`) masih mendeskripsikan diagram 4 kuadran lengkung versi lama.
- **H-2. Lencana Eksklusif `EKSKLUSIF · ٣٩ درسًا` Cacat & Hardcoded:**
  `centered_catalog_grid.dart` menempelkan pil `EKSKLUSIF · ٣٩ درسًا` campur-bahasa dengan angka pelajaran hardcode, bertumpuk dengan bingkai ganda dan pil harga (`antislop` R-09/R-14).
- **H-3. Korsel Beranda Otomatis Tanpa Tombol Jeda (WCAG 2.2.2 Escalation Trigger):**
  `HomeScreen` menggeser spanduk setiap 5 detik tanpa tombol kontrol Jeda/Putar yang terjangkau keyboard/sentuhan.
- **H-4. Tombol "Lanjutkan" di Beranda Membuang Posisi Gulir (`lastScrollRatio`):**
  `HomeScreen` mengirim `initialPdfPage` non-null saat membuka Reader, sedangkan `SecureBookReaderScreen` hanya memulihkan `_pendingInitialScrollRatio` bila `widget.initialPdfPage == null`.
- **H-5. Kotak OTP 6 Digit Tidak Mengikuti Fokus & Terpotong Saat Paste:**
  `_OtpSixBoxField` tidak mendengarkan `FocusNode` sehingga border fokus mati, dan `maxLength: 6` memotong kode dengan spasi saat ditempel (`"123 456"` menjadi `"123 45"`).
- **H-6. Layar Login Mengabaikan Pilihan Bahasa (`ID/EN/AR`):**
  Seluruh teks form pada `LoginScreen` masih hardcoded bahasa Indonesia walau `LanguageSwitcher` ada di pojok kanan atas.
- **H-7. Layar Galat Pembaca Kitab Buntu & Menampilkan Error Kriptografi Mentah:**
  Bila dekripsi gagal (`InvalidTag` / `SecretBoxAuthenticationError`), layar hanya memunculkan string teknis tanpa tombol pemulihan otomatis (*"Muat Ulang & Perbaiki Berkas"*).
- **H-8. Tab Fitur Mati (`Sorotan`), Klaim Palsu (`5 tab baca`, `14 ms`), & `RedeemCodeSheet` Tidak Mengembalikan `true`:**
  - `BookmarkScreen` menampilkan tab `Sorotan` untuk mode Teks Reflow yang sudah dinonaktifkan (`hasReflow: false`).
  - `OnboardingCopy.p4Checklist` masih mengklaim `dukungan hingga 5 tab baca`, dan `OnboardingSyamilahSearchArt` memajang angka statis palsu `14 ms`.
  - `RedeemCodeSheet` menutup sheet dengan `pop()` tanpa `true`, sehingga `BookDetailScreen` tidak menyegarkan status kepemilikan otomatis seusai aktivasi kode.

---

### C. Temuan Menengah (`MEDIUM`)

- **M-1. Animasi Spring Login Mati Setelah Siklus Pertama:** `_cycleCtrl.repeat()` di `TahawwulatPuzzleCodexCanvas` tidak memicu `AnimationStatus.completed`, sehingga `_fireSpringSnap()` berhenti setelah render awal.
- **M-2. Flash Awal di Beranda & Urutan Muat Lambat di Pencarian/Detail TOC:** `HomeScreen` dan `GlobalSearchScreen` menunggu jaringan sebelum membaca `loadBundledCatalog()`, dan `MaktabahApiService.fetchBookToc()` memanggil jaringan (404/timeout 8s untuk 43 kitab) sebelum membaca `assets/tocs/<bookId>.json`.
- **M-3. Ketidakkonsistenan `fitWidth` Default & Pencarian Dalam Kitab:** `BookReadingProgress.fitWidth` default `true`, sedangkan state awal Reader `false`; `_ensureSearchIndexLoaded()` menelan error diam-diam dan belum memanfaatkan cache RAM `free_search_v3.otidx`.
- **M-4. Kontras `borderSubtleLight` (`1.25:1`) & Warna Emas/Pelangi Tersisa:** Garis halus terang `1.25:1` aman sebagai pemisah dekoratif namun tidak boleh dipakai pada batas kontrol (`>= 3.0:1`); `BookCoverFrame` masih membawa `brandGoldBright`, `brandTeal`, `brandIndigo`, dan `brandOlive` di luar bahasa monokrom (`AGENTS.md §9`).
- **M-5. Ketidakkonsistenan Filter & Arah Teks Tab `Cari`:** Filter tab `Cari` masih memakai 4 seri lama; `TextField` memaksa `TextDirection.rtl` meski pengguna mengetik query Latin (`dajjal`, `ghutsa`).
- **M-6. Aset Lama Tak Terpakai (`2.48 MB`) & Em-Dash (`—`):** `assets/images/` masih menyimpan 7 berkas sisa proyek lama (`habib_umar_cutout.png`, `tahawwulat-sculpture-v2.png`, `OpenTurath_logo_transparent.svg`, `logo_part_*.svg`); `OTSplashIntro` memakai viewbox lama `616×674`; `OnboardingCopy` dan `HomeScreen` masih mengandung em-dash (`—`), hitungan `'43 Kitab Offline'` statis, dan `BookmarkScreen` belum memakai fallback `loadBundledCatalog()`.

---

## Bagian II — Rencana Eksekusi 5 Gelombang

### Gelombang 1 — Perbaikan Kritis Pembukaan Kitab, Posisi Baca, Keychain & Redeem
1. **Auto-Heal & Verifikasi Integritas `.otbook` (`C-1`):**
   - Pada `OtbookVaultService.ensureBookAvailable(MaktabahBook book)`: hitung SHA-256 berkas lokal di `vault/`. Jika `book.otbookSha256` terisi dan hash disk tidak cocok (usang/korup) — atau saat uji header/dekripsi gagal untuk kitab gratis — timpa ulang otomatis dari `assets/books/<bookId>_v<bookVersion>.otbook`.
   - Tambahkan metode `repairLocalBook(MaktabahBook book)` yang menghapus file lama/rusak dan menyalin ulang / mengunduh ulang secara bersih.
   - Pada `SecureBookReaderScreen`, bungkus pembukaan dokumen agar galat `SecretBoxAuthenticationError` / `InvalidTag` untuk kitab gratis terbundel langsung melakukan 1x auto-heal otomatis sebelum menampilkan error, serta ubah layar galat menjadi ramah pengguna dengan tombol **"Perbaiki & Buka Ulang"**.
2. **Proteksi Versi & Metadata Katalog (`C-2`, `M-2`, `M-6`):**
   - Pada `_mergeSnapshots()`, pertahankan `shortTitleAr`, `shortTitleId`, `samplePages`, dan jangan turunkan `bookVersion` bila bundel lokal lebih tinggi (hanya perbarui status kepemilikan/harga dari server bila server mengembalikan versi lebih lama atau field parsial).
   - Muat `loadBundledCatalog()` seketika sebagai data awal di `HomeScreen`, `GlobalSearchScreen`, dan `BookmarkScreen`.
   - Pada `fetchBookToc(bookId)`: cek `assets/tocs/$bookId.json` lokal terlebih dahulu (`< 2 ms`), lalu fallback ke server bila lokal tidak ada.
3. **Keychain Fallback Simetris, Redeem Result, & Scroll Resume (`C-5`, `H-4`, `B-5`):**
   - `DeviceKeyService`: baca cadangan dari `SharedPreferences` bila Keychain kosong/gagal sebelum membuat keypair baru.
   - `RedeemCodeSheet`: ubah `Navigator.of(context).pop(true)` saat aktivasi sukses.
   - `HomeScreen` & `SecureBookReaderScreen`: tambahkan parameter opsional `bool restoreExactPosition = true` (dipakai saat menekan **Lanjutkan** di Beranda) sehingga `lastScrollRatio` ikut dipulihkan meskipun `pdfPage` dipassing eksplisit; samakan default `BookReadingProgress.fitWidth = false` dengan `SecureBookReaderScreen`.
   - Optimalkan `_ensureSearchIndexLoaded()`: jika buku termasuk bundel gratis dan `_FreeSearchBundleCache` sudah siap, pakai cache RAM tanpa mendekripsi ulang disk; bila gagal, tampilkan pesan error pemulihan di `ReaderSearchSheet`.

### Gelombang 2 — Sampul Tajam Beresolusi Tinggi, Katalog Lega & Eksklusif Berkelas
1. **Peningkatan Aset Sampul (`B-1`, `B-7`):**
   - Buat/perbarui skrip generator sampul untuk merender ulang **26 sampul asli bergambar** langsung dari sumber PDF pada resolusi tajam (`width: 560 px`, `@2x` Retina).
   - Untuk **18 kitab dengan halaman 1 PDF putih/kosong**, generate sampul jilid editorial monokrom resmi berukuran `560×792 px` berdesain tipografi Arab `LotusHusenApp` yang proporsional (bingkai garis ganda halus di atas kanvas gading/obsidian hangat, judul singkat & penuh, nama penulis `Al-Habib Abu Bakr al-'Adni`) dan bersihkan warna emas/warna-warni pada fallback `BookCoverFrame`.
2. **Sampul Besar & Satukan Komponen (`C-4`):**
   - Hapus ketergantungan jaringan dari `BookCoverThumb` dengan mengutamakan `assets/covers/<bookId>.webp` (atau migrasikan seluruh penggunaan ke `BookCoverFrame`).
   - Tingkatkan ukuran kartu dan sampul di `CenteredCatalogGrid` (kolom grid adaptif `maxCrossAxisExtent: 280`, tinggi sampul besar proporsional `~172×244 px` di kartu `256px` lebar, rasio gambar 2:3 sejati tanpa bingkai berlapis yang memperkecil gambar) dan perbesar thumbnail di `_ContinueReadingCard` Beranda menjadi `104×148 px`.
3. **Kartu Eksklusif Monokrom Tanpa Teks `٣٩ درسًا` (`H-2`):**
   - Hapus total pil `EKSKLUSIF · ٣٩ درسًا` dari kartu `syarh_al_usus`.
   - Menonjolkan kesan eksklusif melalui skala kontras monokrom editorial: permukaan berbingkai presisi, tipografi judul berjarak lega, garis aksen halus atas/bawah, serta status harga / kepemilikan yang tenang.

### Gelombang 3 — Redesain Logo Berkarakter, Splash Screen Baru & Pembersihan Aset Lama
1. **Desain Ulang Logo & Ikon Aplikasi (`H-1`, `B-6`):**
   - Siapkan 3 konsep SVG logo orisinal untuk dipilih pengguna sebelum diterapkan ke `assets/images/ngaji_tahawwulat_logo.svg`, Android adaptive/mipmap icons, dan macOS `AppIcon.appiconset`.
   - Perbarui `OTSplashIntro` di `lib/widgets/ot_arch_motion.dart` agar sesuai animasi logo baru (tanpa viewBox `616×674` dan `otArchPath` lama).
   - Sinkronkan narasi **Filosofi Lambang** di `lib/core/copy_catalog.dart`.
   - Hapus berkas gambar sisa proyek lama (`~2.48 MB`: `habib_umar_cutout.png`, `tahawwulat-sculpture-v2.png`, `OpenTurath_logo_transparent.svg`, `logo_part_*.svg`).

### Gelombang 4 — Deploy Backend Terbaru & Aktivasi Pengirim Email OTP di VPS Live
1. **Keamanan Data Produksi Sebelum Deploy (`B-8`):**
   - Backup `/opt/openturath_maktabah/data/maktabah.db` di VPS sebelum menyalin file baru.
2. **Deploy Backend Terbaru & Katalog Lengkap (`C-3`, `B-2`):**
   - Deploy kode terbaru `ecosystem/openturath_maktabah/app/` (`api.py`, `db.py`, `mailer.py`, `security.py`, `arabic_text.py`, `fts_vault.py`, `otbook_crypto.py`) serta katalog/TOC/indeks FTS 44 kitab ke `/opt/openturath_maktabah`.
   - Restart `openturath-maktabah.service` dan verifikasi `/api/v1/maktabah/health` (`mail_ready: true`), `/banners` (`200`), `/search` (`200`), dan `/catalog` (`200`).
3. **Aktivasi Pengiriman Email Nyata di `.env` VPS (`C-3`):**
   - Konfigurasikan `MAIL_PROVIDER` (`resend` atau `smtp`) serta kredensial resmi di `/opt/openturath_maktabah/.env` dan verifikasi OTP benar-benar terkirim melalui endpoint live (tanpa menyimpan rahasia di repositori).
   - Pengingat keamanan operasional: rotasi kata sandi SSH `ubuntu` VPS setelah seluruh proses selesai.

### Gelombang 5 — Polish UX, Aksesibilitas, Copywriting & Verifikasi Menyeluruh
1. **Login & Animasi (`M-1`, `H-5`, `H-6`):**
   - Ubah `_OtpSixBoxField` menjadi `StatefulWidget` yang mendengarkan `FocusNode` agar kotak aktif menyala jelas; hapus `maxLength: 6` di `TextField` tersembunyi agar paste angka dengan spasi/tanda hubung tidak terpotong sebelum dinormalisasi.
   - Bungkus seluruh string `LoginScreen` dengan `Loc.pick(...)` untuk dukungan penuh ID / EN / AR.
   - Perbaiki siklus animasi `TahawwulatPuzzleCodexCanvas` dengan `addListener` / timer berulang agar gerakan `SpringSimulation` hidup secara berkala (tetap patuh `disableAnimations` & `_underTest`).
2. **Beranda, Tab `Catatan`, & Tab `Cari` (`H-3`, `H-8`, `M-4`, `M-5`):**
   - Tambahkan tombol kontrol **Jeda / Putar** pada header korsel Beranda (WCAG 2.2.2) yang dapat diakses keyboard & pointer.
   - Hitung jumlah kitab offline aktual secara dinamis pada chip statistik Beranda (bukan teks statis `'43 Kitab Offline'`).
   - Hapus tab mati `Sorotan` di `BookmarkScreen` (sisakan `Markah` & `Catatan` yang aktif).
   - Selaraskan filter scope di `GlobalSearchScreen` (`Semua | Offline | Eksklusif`) serta buat `textDirection` input pencarian menyesuaikan teks ketikan (otomatis LTR untuk Latin, RTL untuk huruf Arab).
   - Bersihkan seluruh karakter em-dash (`—`), angka `14 ms` fiktif di `OnboardingSyamilahSearchArt`, klaim `5 tab baca` di `OnboardingCopy`, dan lokalisasi seluruh label mock onboarding (`Lanjutkan otomatis...`).
3. **Tes Regresi Tambahan & Audit Rilis Lokal:**
   - Tambahkan unit test **skenario upgrade disk vault usang** (menempatkan `.otbook` korup/lama di temp dir lalu memverifikasi `ensureBookAvailable()` memperbaikinya via SHA-256 menjadi valid dan dapat didekripsi).
   - Tambahkan unit test **merge katalog `v1` server vs bundel `v2`** dan **device key fallback persistence**.
   - Verifikasi piksel seluruh 44 `.webp` baru (0% gambar kosong >95% putih, semua resolusi `>= 500px`).
   - Kompilasi & pasang lokal ke `/Applications/Ngaji Tahawwulat.app` tanpa unggah CDN atau siaran OTA (`AGENTS.md §3`).
