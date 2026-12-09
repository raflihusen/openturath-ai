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

---

## 3. Status Terverifikasi Saat Ini
- **Analisis & Unit Test Flutter (`ngaji_tahawwulat`):**
  - `flutter analyze`: **No issues found!**
  - `flutter test`: **96 passed** (dijalankan setelah seluruh perubahan `.dart` selesai).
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
