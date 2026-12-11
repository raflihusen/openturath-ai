# PROGRESS.md — Maktabah Fikih Tahawwulat (`ngaji_tahawwulat`)

> **Aturan Wajib (Mandatory AI Memory & Brain Protocol):**
> Setiap AI atau pengembang yang melakukan perubahan kode, aset, konfigurasi, build, atau keputusan arsitektur **WAJIB langsung memperbarui `ngaji_tahawwulat/PROGRESS.md` ini** pada bagian *Log Pembaruan Terakhir* dan *Status Saat Ini* sebelum membuat commit checkpoint (`git commit`). Jangan pernah membiarkan perubahan selesai tanpa memperbarui dokumen ini.

---

## 1. Ringkasan Eksekutif & Konteks Proyek
- **Aplikasi:** Maktabah Fikih Tahawwulat (`ngaji_tahawwulat`) — pembaca kitab offline-first berisi **44 kitab** (43 kitab gratis bawaan + 1 edisi eksklusif berbayar *Syarh al-Usus wa al-Munthalaqat*).
- **Model Bisnis & Rilis Aktif:** **Direct Release (Website)** menggunakan **Midtrans** untuk pembelian permanen *Syarh al-Usus* + aktivasi **Kode Akses**. **Semua fitur langganan (Pro/subscription) dan Google Play Billing telah dihapus secara menyeluruh.**
- **Branch Git Aktif:** `feature/rekonstruksi-arsitektur-sederhana` (commit terbaru sebelum dokumen ini: `79258134`).
- **Catatan Penting Remote Git:** Remote `origin` di `/Users/apple/Downloads/ramadhan` saat ini masih mengarah ke `git@github.com:raflihusen/openturath-ai.git`. Repo GitHub khusus untuk `ngaji_tahawwulat` **belum dibuat** (`gh` CLI di mesin lokal belum login).

---

## 2. Log Pembaruan Terakhir (Kronologis)

1. **`c8b3479e` — Pemulihan 13 Sampul Berlatar Putih**
   - Memulihkan 13 aset sampul `.webp` berlatar putih yang sebelumnya terpotong (`dawair_al_iadah`, `al_ihathah_wal_ihtiyath`, `al_istiqdad_al_hatsitsah`, `al_abniyah_al_fikriyah`, `al_masfufah_al_umm`, `al_marsad_an_nabawi_3`, `al_marsad_an_nabawi_4`, `al_mustasyriqun_wat_tanwiriyyun`, `al_wishaj_al_masruj`, `an_nubdzah_as_sughra`, `inqadz_ma_yumkin`, `nafkh_ar_ruh`, `salamah_ad_darain`).
2. **`c75d365e` — Ekstraksi Sampul dari PDF & Perbaikan Bingkai Tipografi**
   - Mengekstrak sampul asli dari `/Users/apple/Documents/KITAB TAHAWWULAT` untuk `risalah_syakhshiyah.webp` (`رسالة شخصية.pdf`) dan `syurut_al_ittishaf.webp` (`شروط_الاتصاف_لمن_يريد_مطالعة_كتب_الأسلاف.pdf`).
   - Merapikan bingkai sisi kanan yang terpotong pada 9 sampul tipografi klasik (`al_hujaj_al_bayyinat`, `al_idhah_wal_isyarah`, `al_iqlid`, `al_munasharah_wal_muazarah`, `al_muwajahah_as_safirah`, `al_utruhah`, `ash_shiddiq_al_akbar`, `at_tanshis_al_matsbut`, `fash_al_aqiq`).
3. **`0fbef82d` & `6ec96550` — Penghapusan Total Langganan & Play Store Flavor**
   - Menghapus `pro_plans.py` serta seluruh endpoint langganan/Play Billing/RTDN di `ecosystem/openturath_maktabah/` (`pytest`: 18 passed).
   - Menghapus `channel_policy.dart`, `play_billing_service.dart`, `verify_playstore_manifest.sh`, `pro_channel_policy_test.dart`, serta pemisahan flavor `direct`/`playstore` di Android (`79258134` menuntaskan penghapusan sisa file flavor di `git`).
4. **`be38dad5` — Desain Ulang Banner Beranda, Penghapusan Widget & Bahasa Alami**
   - **Banner Beranda (`lib/screens/home_screen.dart`):** Desain ulang `_HomeHighlightsCarousel`, `_BannerEditorialSlide`, dan `_BannerArtworkStage` (stage `ClipRRect` terpadu, `Syarh al-Usus` dengan bayangan `al_usus_wal_munthalaqat` di belakangnya, kontrol geser & penomoran `01 / 03`, bebas overflow di mobile `390x844`).
   - **Widget Dihapus:** `ReadingAchievementBar` (Pencapaian Mutala'ah) dan `_PrivateWirdCard` (Wird Mutala'ah Privat) dihapus dari `HomeScreen` dan `BookCatalogScreen` (`lib/widgets/reading_achievement_bar.dart` tetap disimpan karena diuji terpisah di `test/ngaji_tahawwulat_screens_test.dart`).
   - **Footer & Bahasa Alami:** Menghapus `· الحبيب أبو بكر العدني` di footer Beranda, menyederhanakan ringkasan khazanah *Syarh al-Usus*, serta mengganti istilah sistem (`Brankas Terenkripsi AES-256`, `Kursi/3 Perangkat`, `OTA`, `Sanad Digital Resmi`) di `home_screen.dart`, `book_catalog_screen.dart`, `subscription_screen.dart`, `profile_screen.dart`, dan `onboarding_copy.dart`.
5. **`07719e4e` & `180245f0` — Kesiapan Rilis Multi-Platform (APK, DMG, Linux, Windows)**
   - **Linux:** `linux/CMakeLists.txt` (`BINARY_NAME = ngaji_tahawwulat`, `APPLICATION_ID = id.openturath.ngajitahawwulat`, ikon 512px), `linux/runner/my_application.cc`, `tool/package_linux.sh`, dan `tool/linux/*` (`.desktop`, `.apparmor`, `.metainfo.xml`).
   - **Windows:** `windows/CMakeLists.txt`, `windows/runner/main.cpp`, `windows/runner/Runner.rc`, `windows/installer_core.iss`, `windows/installer_stub.iss`, `tool/package_windows.ps1`, dan `tool/build_windows_installer.ps1`.
   - **macOS & Lokal:** `tool/package_macos.sh` dan `scripts/build_release.sh` (membangun ke `ngaji_tahawwulat/dist/` secara lokal tanpa upload/broadcast OTA).
   - **GitHub Actions:** `.github/workflows/release_maktabah_all.yml` untuk membangun Android APK, macOS DMG, Linux (DEB/TAR.GZ), dan Windows (ZIP/Setup EXE).
   - **Android Build Fix:** `android/build.gradle.kts` menetapkan `ndkVersion = "28.2.13676358"` untuk seluruh subproyek `com.android.library` (mengatasi NDK stub `27.0.12077973` yang kosong untuk `:pdfrx`), dan `android/app/proguard-rules.pro` menambahkan `-dontwarn com.google.android.play.core.**` untuk R8.
6. **Audit Menyeluruh UI/UX, Reader, Scholar Workspace, i18n/RTL, Backend & Build Security (2026-12-09)**
   - **UI/UX & Anti-Slop:** Menghapus `ReadingAchievementBar` dan menyelaraskan radius input cari (`OTRadius.inputBorder`) di `dashboard_screen.dart`; menghapus nested card-in-card pada kartu kitab eksklusif di `centered_catalog_grid.dart` dan `subscription_screen.dart`; menyelaraskan label pintasan `Tahawwulat` -> `Maktabah` di `main_shell_screen.dart`; menghentikan timer carousel saat tab Beranda tidak aktif (`TickerMode.of(context)`) di `home_screen.dart`; memperbarui arsitektur 5-Tab di `DESIGN.md`.
   - **Reader & Tema Kertas (`reader_paper_theme.dart`, `secure_book_reader_screen.dart`):** Menambahkan `labelEn` pada 6 preset kertas; memperbaiki matriks kontras mode gelap (`composePdfMatrix`) agar latar arang `smartDark` (`#151515`) tidak tergerus ke `#000000` saat tinta ditebalkan; menyelaraskan chrome top bar, bottom scrubber, dan desktop inspector dengan `paperStyle`; menaikkan breakpoint `canvasWide` ke `960px`; memperbesar target sentuh swatch kertas (`36x36`) dan memperbaiki preset tombol cepat `shamwaCream`; menambahkan cek VIP di `_openMatanSyarhLinkSheet`; melokalisasi tahap loader (ID/EN/AR) serta memperjelas klaim perlindungan layar *best-effort*.
   - **Scholar Workspace (`bookmark_screen.dart`):** Menambahkan pemilih folder Lembar Majelis saat lebih dari 1 dossier, dialog konfirmasi sebelum menghapus dossier, serta lokalisasi label halaman dan angka Arab-Indic pada kartu Muraja'ah.
   - **Copywriting, Legal & RTL:** Memperbaiki klaim lisensi offline (`subscription_screen.dart`) agar akurat dengan TTL 45 hari per sinkronisasi; menghapus sisa teks `Full Bundle` di `global_search_screen.dart`; mengganti `TextAlign.right` hardcoded ke `TextAlign.start` di `subscription_screen.dart`, `book_detail_screen.dart`, `home_screen.dart`, dan `onboarding_art.dart`; menyelaraskan Klausa 9 Privasi (`legal_copy.dart`) tentang dukungan TLS Certificate Pinning; membersihkan 11 konstanta legacy tak terpakai di `constants.dart`.
   - **Backend, Deploy & TLS Pinning Wiring:** Mengeraskan `_client_ip` di `ecosystem/openturath_maktabah/app/api.py` (memprioritaskan `X-Real-IP` lalu hop non-lokal terakhir `X-Forwarded-For`); menambahkan `--proxy-headers --forwarded-allow-ips=127.0.0.1` pada `deploy/openturath-maktabah.service`; menambahkan dukungan bahasa `id`/`en`/`ar` (dengan `dir="rtl"`) pada email OTP di `app/mailer.py`; menghubungkan `--dart-define=MAKTABAH_TLS_SHA256_PINS` secara opsional di `scripts/build_release.sh` dan `.github/workflows/release_maktabah_all.yml`.
7. **Pemulihan Lencana Eksklusif & Perombakan Banner Beranda *Alabaster Gallery* (2026-12-10)**
   - **Kartu *Syarh al-Usus* (`centered_catalog_grid.dart`):** Mengembalikan segel editorial `◆ EKSKLUSIF` / `◆ EXCLUSIVE` / `◆ خاص` bergaris tipis kiri-kanan di atas sampul kitab eksklusif (yang sebelumnya terhapus di commit `2b553336`).
   - **Banner Beranda (`ot_colors.dart`, `home_screen.dart`):** Menghapus palet gradien hijau/navy/merah dan `_BannerBackdropPainter` generik; menyelaraskan `OTColors.bannerPalette` ke monokrom editorial adaptif Light (*Alabaster Gallery*) & Dark (*Obsidian Studio*); menata ulang panggung sampul asli (`syarh_al_usus.webp`, `al_usus_wal_munthalaqat.webp`, `al_marsad_an_nabawi_1..3.webp`) serta menghubungkan 3 aset latar panggung lokal (`assets/images/banner_syarh_al_usus.jpg`, `assets/images/banner_syamilah_search.jpg`, `assets/images/banner_marsad_collection.jpg`) dengan *scrim* kiri adaptif.
8. **Pembaruan Nuskah Final *Syarh al-Usus wa al-Munthalaqat* & Sinkronisasi Pencarian (2026-12-10)**
   - **Pipeline Packaging (`ecosystem/openturath_maktabah/cli/pack_all_tahawwulat.py`):** Memprioritaskan nuskah Markdown tahqiq final (`شرح_الأسس_والمنطلقات_محقق.md`, 1.245.788 karakter & 778 catatan kaki) untuk ekstraksi indeks pencarian (menggantikan nuskah lama 721 catatan kaki), merender sampul langsung dari `غلاف_أمامي_شرح_الأسس_والمنطلقات_300DPI.png` (bukan v1 lama), serta menambahkan mode merge non-destruktif pada `books_catalog.json` dan sinkronisasi Flutter khusus kitab tunggal (`--book-id`).
   - **Artefak Backend & Klien:** Membangun ulang `syarh_al_usus_v2.otbook` (`22.543.408` bytes, SHA-256 `032e30faed1a1bb8450fef51be43a0334c91202ca17d32ac353c6a5098bcb99f`, 1.207 hal, 1.109 entri TOC, 26.385 token HMAC-SSE + KWIC shards), memperbarui `data/fts_vault.db` & `data/maktabah.db`, dan menyinkronkan sampul (`assets/covers/syarh_al_usus.webp`), sampel 30 halaman (`assets/samples/syarh_al_usus_v2_sample.pdf`), TOC (`assets/tocs/syarh_al_usus.json`), serta `assets/data/books_catalog.json` (44 kitab utuh; kitab berbayar tetap tidak pernah masuk `assets/books/`).
   - **Penyelarasan Model & Tautan Matan–Syarah:** Memperbarui fallback `MaktabahBook.syarhAlUsusFallback` (`lib/models/maktabah_book.dart`) dan memperbarui anchor halaman `MatanSyarhLinker` (`lib/services/scholar_workspace_service.dart`) dari skala lama `667` halaman ke edisi final `1.207` halaman (`al_usus_wal_munthalaqat` 469 hal ↔ `syarh_al_usus` 1.207 hal).
9. **Pemasangan 3 Ilustrasi Banner Beranda & Perbaikan Suite Tes Pra-Rilis (2026-12-10)**
   - **Aset Banner Beranda (`assets/images/`):** Memasang `banner_syarh_al_usus.jpg` (dari `11.jpeg`), `banner_syamilah_search.jpg` (dari `12.jpeg`), dan `banner_marsad_collection.jpg` (dari `13.jpeg`).
   - **Perbaikan & Penguatan Tes CI (`test/`):** Menyelaraskan ekspektasi `MatanSyarhLinker` di `test/scholar_workspace_test.dart` ke skala 469 ↔ 1.207 halaman; memperbaiki kompatibilitas versi `v1` serta menambahkan tes dekripsi penuh `syarh_al_usus_v2.otbook` (TOC + Blinded SSE/KWIC, zero plaintext Word) di `test/otbook_vault_and_security_test.dart`; menambahkan penjaga keberadaan 3 aset banner & kontras WCAG `OTColors.bannerPalette` (Light/Dark) di `test/design_system_test.dart`.

10. **Penutupan Blocker Audit Forensik v2 — Batch 1 (2026-12-11)**
   - **P0-01 (Loop Lisensi Edisi Forensik `syarh_al_usus`):** `/license` (`ecosystem/openturath_maktabah/app/api.py`) kini menandatangani `"edition"` (`"forensic"` / `"master"`) dan `"master_sha256"`; `OfflineLicenseService.resolveBookLicense` (`lib/services/offline_license_service.dart`) membandingkan `masterSha256` dengan katalog agar lisensi forensik sah tidak terhapus.
   - **P1-01 & P1-02 (Fail-Closed & Race Condition Forensik):** `/license` kini menggunakan `_get_forensic_lock(email, book_id)`, berkas sementara unik, serta **fail-closed HTTP 503** untuk kitab berbayar jika storage bukan lokal atau pembuatan edisi forensik gagal (tidak pernah jatuh ke `master_cek`).
   - **P1-04, P1-05, P2-04, P3-05 (Tombstone Akun, `/catalog` Refresh `tv`, Indeks SQLite, Pseudonim Deterministik):** `db.py` menambah tabel `deleted_accounts`, indeks `otp_challenges`/`license_audit_log`/`orders`, pseudonim `orders` berbasis HMAC/SHA-256 deterministik, serta membersihkan `license_audit_log` dan berkas `.otbook` forensik di disk saat `/delete_me`. `api.py` memakai pola *read-first* sebelum `ensure_user`, memblokir token sebelum penghapusan akun (serta menaikkan `next_token_version` bila daftar ulang), dan memperbaiki `/catalog` agar meneruskan `token_version` DB ke `_extract_refreshed_token`.
   - **P2-06, P2-01, P2-07, P2-11, P1-08 (Privasi Komentar, Refresh 15 Hari, Linker Matan–Syarah, Jam Monotonik, Obfuscation):** `community_courses.py` menghapus `user_email` dari serializer komentar publik; `MaktabahApiService.silentRefreshLicenseIfNeeded` menurunkan ambang refresh dari `< 45` ke `< 15` hari; `MatanSyarhLinker.resolvePair` memakai interpolasi linear per segmen antar-jangkar (Matan 68 → Syarah 112 tepat, tanpa loncatan +63 hal); `OfflineLicenseService.saveLicense` mendukung pemulihan `_monotonicClockKey` dari `server_now` bertanda tangan Ed25519; `scripts/build_release.sh` dan `.github/workflows/release_maktabah_all.yml` mengaktifkan `--obfuscate --split-debug-info`.
   - **Regresi Tes (P2-10):** Memperbaiki prefix key usang di `test/otbook_vault_and_security_test.dart`, menambah tes lisensi forensik & pemulihan `clockRollback`, memperketat `test/scholar_workspace_test.dart`, dan menambah tes backend P0-01/P1-01/P1-02/P1-04/P1-05/P2-06 di `tests/test_maktabah_api.py` & `tests/test_community_courses.py`.

11. **Pembaruan Nuskah Final Revisi *Syarh al-Usus* (`Dec 10 20:43`) ke Lokal & VPS (2026-12-11)**
   - **Packaging Ulang (`pack_all_tahawwulat.py --book-id syarh_al_usus --force --overwrite-covers --register-db --sync-flutter`):** Mengemas ulang dari `/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/شرح_الأسس_والمنطلقات_كامل_مع_الغلاف.pdf` (`Dec 10 20:43`), `شرح_الأسس_والمنطلقات_محقق.md` (`Dec 10 20:43`), dan `غلاف_أمامي_شرح_الأسس_والمنطلقات_300DPI.png` menjadi `syarh_al_usus_v2.otbook` (`22.109.868` bytes, SHA-256 `a15060ae99ee907b74b85decac32b2a0486b2e9ea990719b85676c75fb151763`, `1.207` hal, `1.109` TOC, `1.198` halaman terindeks FTS).
   - **Sinkronisasi VPS (`43.156.83.60`):** Mengunggah `syarh_al_usus_v2.*`, memperbarui `maktabah.db` (termasuk pembungkusan ulang `wrapped_cek_b64` dengan KEK produksi VPS dan menghapus cache `user_forensic_editions` lama), memperbarui `1.198` baris `pages_fts` di `fts_vault.db`, men-deploy perbaikan backend Batch 1 (`api.py`, `db.py`, `community_courses.py`), serta menyetel harga uji coba sementara `syarh_al_usus` ke `1000` IDR.
12. **Pembaruan Sampul *Al-Iqlid* (`al_iqlid`, 2026-12-11)**
   - Mengganti sampul `al_iqlid` dari gambar yang diunggah (`722×1024`, berlatar putih penuh dengan ilustrasi kunci antik) ke `ngaji_tahawwulat/assets/covers/al_iqlid.webp`, `ecosystem/openturath_maktabah/storage/books/al_iqlid/al_iqlid_v2_cover.webp`, dan VPS `/opt/openturath_maktabah/storage/books/al_iqlid/al_iqlid_v2_cover.webp`.
13. **Perbaikan Fatal Pembayaran Midtrans, Desain Ulang Banner/RTL, Slider PDF, Login Animasi Maktabah & Audit Bahasa Alami (2026-12-11)**
   - **Pembayaran Midtrans (`ecosystem/openturath_maktabah/app/config.py`, `app/midtrans.py`, `app/api.py`, `lib/widgets/payment_checkout_sheet.dart`):**
     - Mengidentifikasi akar masalah *403 Forbidden* pada webhook Midtrans produksi (Midtrans MAP menandatangani webhook dengan `MIDTRANS_WEBHOOK_SERVER_KEY` berbeda dari `MIDTRANS_SERVER_KEY`). Menambahkan verifikasi multi-kunci (`verify_midtrans_signature_any`), menyalin `MIDTRANS_WEBHOOK_SERVER_KEY` ke `/opt/openturath_maktabah/.env` di VPS, serta menambahkan rekonsiliasi aktif ke API Status Midtrans (`/v2/{order_id}/status`) di `/api/v1/maktabah/payment/status` saat order masih `pending`.
     - Merekoniliasi pesanan lunas `OTB-SYARHALUSU-FE632260` (`chenhuha135@gmail.com`) secara langsung di VPS sehingga `status = paid` dan hak akses `syarh_al_usus` aktif.
     - Memperbaiki CSS checkout Snap (`payment_checkout_sheet.dart`) agar tidak lagi menggeser kartu ke kanan, menambahkan umpan balik `AppSnackBar` saat cek status manual, serta cek status akhir singkat saat tombol tutup (`X`) ditekan.
   - **Banner Beranda & Simetri RTL Arab (`lib/screens/home_screen.dart`):**
     - Memperbaiki arah gradien scrim (`AlignmentDirectional.centerStart` → `centerEnd`), membalik foto latar pencarian (`Transform.flip(flipX: isRtl)`), dan menyelaraskan panah korsel untuk bahasa Arab RTL (tidak ada lagi ruang kosong atau teks menimpa foto).
     - Merombak panggung sampul kitab (`_EditorialStagePainter` + `_BannerArtworkStage`) dengan rak & lengkung arsitektural halus serta bayangan alas fisik yang membumi (bukan gambar sampul mengambang di atas foto latar).
   - **Slider Bawah Pembaca PDF (`lib/screens/secure_book_reader_screen.dart`):**
     - Merancang ulang bilah geser bawah: selalu menampilkan nama bab aktif, lencana halaman ringkas yang bisa diketuk untuk lompat halaman, gelembung pratinjau langsung (*floating scrub preview*) di atas slider saat digeser, angka batas awal/akhir (`1` di kanan, `$totalPages` di kiri), serta memperbaiki arah panah sebelumnya/berikutnya agar selaras penuh dengan arah baca kitab Arab (RTL).
   - **Halaman Masuk & Animasi Maktabah (`lib/widgets/maktabah_showcase_canvas.dart`, `lib/screens/login_screen.dart`):**
     - Mengganti kanvas statis dengan `MaktabahShowcaseCanvas` — dinding galeri 3 kolom (desktop) / 2 baris (mobile) berisi 18 sampul kitab asli yang mengalir berlawanan arah secara halus dengan cahaya ambient dan partikel lembut, serta mengganti metrik `AES-256 Brankas Aman` menjadi `3 Bahasa`.
     - Menghapus `SegmentedButton` (`Masuk | Daftar`) dan tautan `"Punya Kode Akses?"`. Halaman default langsung ke **Masuk** dengan logo aplikasi, tautan natural 3 bahasa di bawah tombol (*"Belum punya akun? Buat akun"* / *"Don't have an account? Create account"* / *"ليس لديك حساب؟ إنشاء حساب"*), dan tombol *"Jelajahi tanpa akun"*.
   - **Audit Bahasa Alami & Penghapusan "Shamwa" (`onboarding_copy.dart`, `onboarding_art.dart`, `reader_paper_theme.dart`, `reader_overlays.dart`, `secure_book_reader_screen.dart`, `global_search_screen.dart`, `profile_screen.dart`, `subscription_screen.dart`, `book_detail_screen.dart`, `dashboard_screen.dart`, `bookmark_screen.dart`, `app_loader.dart`, `copy_catalog.dart`):**
     - Menghapus seluruh kata `"Shamwa"`, `"Malam Cerdas"`, `"Putih Asli"`, `"FTS Vault + HMAC Offline"`, `"Pencarian Terenkripsi Siap"`, `"Brankas Terenkripsi"`, `"terkurasi"`, `"terkalibrasi"`, `"ala Apple Books"`, dan jargon sistem lainnya ke bahasa Indonesia, Inggris, dan Arab yang hangat serta alami.

---

## 3. Status Terverifikasi Saat Ini
- **Backend Python (`ecosystem/openturath_maktabah` — 2026-12-11):**
  - `uv run --with pytest pytest -v`: **20 passed** (0 failed), termasuk `test_midtrans_webhook_secondary_signer_key_and_active_reconcile`.
  - **VPS Produksi (`43.156.83.60`):** `openturath-maktabah.service` aktif (`2` kunci webhook termuat, `/api/v1/maktabah/health` OK, pesanan `OTB-SYARHALUSU-FE632260` lunas & `syarh_al_usus` aktif). *Catatan: harga `syarh_al_usus` di VPS masih disetel ke Rp 1.000 untuk pengujian — wajib dikembalikan ke Rp 99.000 sebelum rilis publik.*
- **Analisis Statis & Uji Flutter (`ngaji_tahawwulat` — 2026-12-11):**
  - `flutter analyze`: **No issues found!**
  - `design_token_guard_test.dart`, `onboarding_screen_test.dart`, `otbook_vault_and_security_test.dart`, `scholar_workspace_test.dart`, `design_system_test.dart`, serta tes `LoginScreen` & `ReaderSettingsSheet`: **seluruhnya LULUS (0 gagal)**.
  - *Catatan 2 test screen pra-ada di `test/ngaji_tahawwulat_screens_test.dart` (`BookCatalogScreen` baris 69 & `BookDetailScreen` baris 90):* masih pra-ada sejak sebelum Batch 1.
- **Build Lokal Berhasil (Tersimpan di `ngaji_tahawwulat/dist/`):**
  - `Maktabah_Tahawwulat_Android.apk` (`259M`, SHA-256: `a802a7366c09b448ed246e7cb51e1417ecc5ceb83f510893d81471507c63131a`)
  - `Maktabah_Tahawwulat_macOS.dmg` (`215M`, SHA-256: `0a5e8bc37a09ce1664c5f5e77067d6b2eac766790d03f30f870d698c9ce6b787`)
  - `SHA256SUMS.txt`
- **Aplikasi macOS Terpasang:** `/Applications/Maktabah Fikih Tahawwulat.app` sudah diperbarui (`272.6 MB`).

---

## 4. Aturan Teknis Penting untuk AI Berikutnya
1. **Design Token Guard (`test/design_token_guard_test.dart`):** Dilarang menggunakan `fontSize:`, `BorderRadius.circular(...)`, atau `Color(0x...)` mentah di `lib/screens/` dan `lib/widgets/`. Selalu gunakan `OTColors`, `OTTypography`, `OTRadius`, dan `OTSpacing`.
2. **Checkpoint Git Wajib (`AGENTS.md` Rule 1):** Setiap perubahan sekecil apa pun wajib langsung di-commit dengan pesan deskriptif, hanya men-stage file yang relevan.
3. **Pemisahan Build Lokal & Rilis Publik (`AGENTS.md` Rule 3):** Dilarang mengunggah biner ke CDN atau menyiarkan pembaruan OTA secara otomatis tanpa instruksi eksplisit pengguna.

---

## 5. Langkah Berikutnya (Pending)
1. **Buat Repositori GitHub Baru untuk `ngaji_tahawwulat`:**
   - Pengguna perlu menjalankan `gh auth login` atau membuat repo kosong baru di GitHub, lalu mengarahkan remote baru dan mem-push kode ke sana.
   - Bersihkan branch `feature/rekonstruksi-arsitektur-sederhana` yang sempat ter-push ke `github.com/raflihusen/openturath-ai` bila diperlukan.
2. **Jalankan GitHub Actions (`release_maktabah_all.yml`):**
   - Picu workflow di repositori baru untuk menghasilkan artefak **Windows** (`.zip` & `Setup.exe`) dan **Linux** (`.deb` & `.tar.gz`).
