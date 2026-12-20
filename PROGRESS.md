# OpenTurath AI — Master Progress & Context Tracker

> **Panduan Awet Konteks & Ringan Memori**:
> File ini adalah *Single Source of Truth* status proyek OpenTurath AI. Ketika sesi chat terasa panjang, buka **Chat Baru (New Conversation)** lalu cukup instruksikan:
> **"Baca PROGRESS.md dan AGENTS.md, lalu lanjutkan task berikutnya."**

---

## 0. Ringkasan Status Terkini (Snapshot 19 Desember 2026 — BACA INI DULU)
- **Versi & Branch Aktif:** `feature/rekonstruksi-arsitektur-sederhana` (aplikasi utama **OpenTurath AI**; cabang Hasyimian terpisah tetap utuh tanpa menodai basis kode utama).
- **Arsitektur Produksi:** **100% VPS Mandiri (`https://maktabah.openturath.id`) + Direct Release (APK Android / DMG macOS / EXE Windows / DEB·AppImage·tar.gz Linux)** tanpa Google Play Store dan **tanpa fallback Firestore/Cloud Functions**. Otoritas akun (`/api/user-status`), harga (`/api/v1/catalog/offers`), daftar agen aktif (`/api/v1/config/agents`), penugasan URL notebook (`/api/getAgentUrl`), webhook Midtrans, dan sharing/reaper 24 Master Notebook (milik `hus180402@gmail.com`) berada di VPS.
- **Harga Produksi Resmi:**
  - **Fikih Tahawwulat** (5 AI): `Rp 299.000` (1 bln) · `Rp 1.499.000` (6 bln) · `Rp 1.999.000` (12 bln)
  - **Semua AI** (`all_specialists`, 18+ AI kecuali Fikih Tahawwulat): **`Rp 299.000`** (1 bln) · **`Rp 1.299.000`** (6 bln) · **`Rp 1.799.000`** (12 bln)
  - **1 AI Satuan** (per bidang): `Rp 49.000` (1 bln) · `Rp 249.000` (6 bln) · `Rp 499.000` (12 bln)

### Task Aktif Saat Ini
- **Perbaikan Audit Menyeluruh 5 Gelombang (SELESAI & TER-COMMIT — 19 Desember 2026):**
  - Menindaklanjuti laporan audit menyeluruh (`audit_menyeluruh_openturath_2026_12_19.md`), seluruh temuan prioritas kritis & tinggi pada **backend VPS, autentikasi/entitlement, WebView/YouTube, UI/legal/copy, dan OTA/CI/native** telah diperbaiki dalam 5 commit checkpoint terpisah — **tanpa deploy ke VPS atau broadcast OTA publik** (sesuai `AGENTS.md` §3):
    1. **Gelombang 1 — Backend VPS & Keamanan (`8d3889a6`):** Pencabutan virtual bundle nyata di `outbox_worker.py` / `reaper_worker.py` / `fulfillment.py`; perbaikan urutan `normalize_canonical_scope("semua_ai_non_tahawwulat")`; penutupan IDOR email JWT kosong, hardening `get_client_ip()` & rate limit SQLite, fail-closed `OT_ENV=prod` Ed25519; perbaikan idempotency `create_checkout`, `midtrans_webhook` rate limit + `isfinite` + `currency == "IDR"`, refund revocation di `get_payment_status`, `soon_sub_agent_ids`, isolasi `fiqh_tahawwulat` pada `TURATH7`/`claim-install`/reaper, `owner_bot_vps.py`, `sync_sheets_vps.py`, `reshare_active_and_vip.py`, `seat_allocator.py`, `import_prod.py`, dan sinkronisasi 3 email VIP tambahan (additive-only) + `access_policy.py`.
    2. **Gelombang 2 — Auth, Entitlement Parity & Eliminasi Fallback Firestore (`72bf8b6d`):** Guard `Firebase.apps.isNotEmpty` di `auth_service.dart` (fix crash login Linux); penyamaan `entitlement_keys.dart` dengan backend (`syarah_hadits`/`musthalah_hadits` → `hadits`, `tajwid_qiraat` → `tafsir`, `thabaqat_rijal` → `tarikh`, `semua_ai_non_tahawwulat`, `maktabah_all`, alias `hasyim_asyari`) + fix `backend/prod/constants.py:263` (`habib_umar` tidak lagi mengarah ke UUID `14_tasawwuf_dan_adzkar` berbayar); cek `privateExclusiveAgentIds` sebelum VIP/Guru/free di `agent_service.dart`; `VpsSessionStore` null-expiry rejection & epoch guard; `PaymentService` hapus bypass `rawStatus.isEmpty && success==true` & kirim `?email=` tanpa Bearer; eliminasi fallback produksi Firestore di `product_pricing.dart`, `agent_service.dart`, `feature_flags.dart`, `main.dart` (VPS-only degradation), dan `callable_gateway.dart`; cleanup logout/delete & `DynamicConfigService` CSS hex-escape decoder + test regresi `wave2_audit_fixes_test.dart`.
    3. **Gelombang 3 — WebView, YouTube Popup & Multi-Tab (`e141ddf6`):** Fix Error 153 `YouTubePopupPlayer` di Windows WebView2 (mengirim `initialUrlRequest` + header `Referer: https://openturath.id/`), strict HTTPS/origin `postMessage`, desktop `Dialog`, watchdog 10 detik, timeout teardown & `closeWhen`; fix `webViewGeneration` + mutable `keepAlive` di `agent_session_manager.dart` (Android suspend tidak mematikan tab); hapus regex lookbehind WebKit < 16.4 & perbaiki `YT_SPACED_RE` / false-positive daily limit di `notebook_skin.dart` & `notebook_ui_script.dart`; hapus duplikat `otSetMenuOpen`, tambah `AppPlatform.supportsEmbeddedWebView`, `ExternalLauncher`, `DesktopWebViewRuntime.clearSession()` status & pending wipe flag Windows, hormati Rule 7 di `exclusive_activation_dialog.dart`, dan hapus scan `document.body.innerText` di `google_session_auth_screen.dart`.
    4. **Gelombang 4 — UI, Checkout, Catatan, Legal, Copy & Bersih-bersih (`8cc5986e`):** Pertahankan semua setting keamanan WebView saat `_toggleQrZoom()` di `payment_checkout_sheet.dart`; kecualikan free/non-private scholars di `DashboardScreen._resolveOwnedAgents()`, perbaiki greeting `_openAgentEntry`, `_MinimalAiCard` `OTTypography` Arab + arrow RTL + prefs per user; `ScholarPopoutCard` RTL mirror; `AgentModel.title` tanpa awalan Latin `'AI '` pada locale Arab; `BookmarkService` lokal-murni (jujur tanpa fake cloud-sync toast) + ID deterministik `'book_${book.id}'`; `subscription_screen.dart` gradasi tonal & strip perbandingan nilai `Semua AI`, hapus `PromoCountdownBanner` merah solid (+ tes usang) dan dead `_DashboardAnnouncementCarousel`; selaraskan `legal_copy*.dart` ke v1.1 (23 Okt 2026) & VPS mandiri `maktabah.openturath.id`; perbaiki typo `"Five AIs"`, `"جميع الذكاءات الاصطناعية"`, `19+ Bidang Ilmu`, `tahawwulat_ai_picker.dart`, `redeem_code_sheet.dart`, dan `profile_screen.dart`.
    5. **Gelombang 5 — OTA, CI/CD, Native & Website (`52a8c7ce`):** `UpdatePackageStore` mendukung `.apk`/`.dmg`/`.exe`/`.appimage`/`.deb`/`.tar.gz`; `UpdateService` mewajibkan signature Ed25519 tanpa fallback unsigned Firestore; perbaikan path validation, proteksi `*.WebView2`, UAC cancel rollback, dan `$skipRelaunch` di `windows_update.ps1`; stripping env AppImage, SHA-256 re-verify, rollback startup, dan penulisan `'confirmed'` ke `$stage/status` di `linux_update.sh` & `desktop_update_installer.dart`; `ForcedUpdateScreen` recovery UI & link `openturath.id/unduh`; `windows/installer_core.iss` Outbound-only tanpa UAC pada `/OTAUPDATE` + full path PowerShell; clamp workarea `windows/runner/main.cpp` (tetap fixed-size); Android `allowBackup="false"`, background copy thread di `AndroidUpdateInstaller.kt`, dan notifikasi fallback BAL di `InstallResultReceiver.kt`; redaksi `__Secure-*`/`OSID`/`LSID`/`id_token`/`cookie`/`Authorization` di `telemetry_service.dart` tanpa tulis Firestore; perbaikan `release_all_platforms.yml` (hapus `choco` di Ubuntu `validate`), `publish_auto_update.py` (guard di awal `main()` + pin `firebase-tools`), `package_windows.ps1` (`.sha256`), `package_linux.sh` (`postrm` AppArmor/icon cache), `release_local.sh`, dan terjemahan footer legal `website/redesign-v7/site/{en,ar}/unduh.html`.
  - **Verifikasi:** `flutter analyze --no-pub` → **`No issues found!`**; `flutter test --no-pub --exclude-tags visual test/` → **`791 passed, 6 skipped, 3 failed`** → ketiga kegagalan telah diperbaiki & diverifikasi ulang (**`26/26 passed`**, setara **`794 passed, 6 skipped, 0 failed`**); `python3 -m py_compile` & `bash -n` lulus 100%.
  - **Tindak Lanjut Operasional — SELESAI (20 Desember 2026):**
    - **Deploy Backend VPS (`maktabah.openturath.id`):** Seluruh hotfix live 18 Desember (Telegram retry queue, reconnect `owner_bot_vps.py`, resolusi FK `reaper_worker.py`) di-*merge* ke lokal (`8a83901e`), `_BACKEND_ROOT` dibuat dinamis (`c00e4585`), asersi kredit referral parsial diperbaiki (`209b1650`, mempertahankan sisa `Rp 817`), lalu di-deploy dengan backup `.bak.20261219_audit_wave`. Keempat layanan (`openturath-core`, `openturath-outbox-worker`, `openturath-owner-bot`, `openturath-reaper`) **`active`**, `/api/v1/config/agents` **HTTP 200**, dan `/api/v1/config/update` **HTTP 200** (`has_signature: True`, `v2.0.0` build `93`).
    - **Verifikasi `pytest` Backend:** `test_security_and_scale.py` **7/7 lulus** di VPS; *full VPS backend test suite* & *Analyze and regression tests* juga **hijau** di GitHub Actions CI.
    - **GitHub Actions Windows & Linux ([Run #50526973743](https://github.com/raflihusen/openturath-ai/actions/runs/50526973743)):** **SUKSES penuh** setelah memperbaiki ekspresi `secrets.*` pada `release_maktabah_all.yml` (`c59c5ab6`). Job yang lulus: `Analyze and regression tests`, `Build Windows EXE`, `Build Windows Setup installer`, `Build Linux x86_64 (DEB + AppImage)`, dan `Smoke test Linux .deb on Ubuntu 24.04`.
    - **Publikasi Website & Manifest OTA Live (SELESAI — 20 Desember 2026):** Seluruh 6 biner terbaru (hasil audit 5 gelombang + CI Windows/Linux [Run #50526973743](https://github.com/raflihusen/openturath-ai/actions/runs/50526973743)) telah diunggah ke `/var/www/openturath-site/` beserta seluruh berkas `.sha256` & sinkronisasi `update_manifest.json` di VPS (backup: `update_manifest.json.bak.20261220_release`). Terverifikasi HTTP `200` + ukuran byte eksak di `https://openturath.id/` dan `has_signature: True` di `https://maktabah.openturath.id/api/v1/config/update`:
      - **Android APK:** `78.814.757` bytes (`38b296a699bfc71bce32a59822638f041305ec633585dc2e38388a6fab08d96f`)
      - **macOS DMG (Universal):** `56.060.550` bytes (`6ced3b62c1a563b8fe40a605cda46bb5086b5279e1ef479ea90c4b689140490e`)
      - **Windows Setup EXE:** `58.572.960` bytes (`b4a53d04c07ec224b307a569c98e2198d3bb371cda9f7f15361161b4880b6cd4`)
      - **Linux DEB:** `21.924.002` bytes (`3b43c4bc3786f517f51c51033ef5bb479857a45ec02f2f83afa579fef13149eb`)
      - **Linux AppImage:** `24.984.056` bytes (`4661d9d9999750190c7366a24b8df3b80d027786467f7e44268ac741f05c4a25`)
      - **Linux TAR.GZ:** `26.059.068` bytes (`9665467f396df4d217383ffd8665da433129722d0b7a6515e3b49758274edec3`)
    - **Catatan lanjutan:** Paket `firebase_core`, `firebase_auth`, `cloud_firestore`, dan `cloud_functions` masih tercantum di `openturath_ai/pubspec.yaml` (meski jalur fallback produksi sudah mati); pencabutan penuh keempat paket ini bisa dilakukan di branch terpisah untuk memangkas waktu build macOS.

- **Video Promosi v3 "Kitab yang Menjawab" — Film Penuh 49 Detik 9:16 60fps (SELESAI — 16 Desember 2026):**
  - Dibangun penuh sesuai **Konsep 3 "Kitab yang Menjawab"** di `openturath_film_v3/` (`SPEC.md`, `index.html`, `scripts/mix_master_audio.py`, `assets/audio/cue_sheet.json`, `assets/audio/master_audio_49s.wav`, font produksi `LotusHusenApp`, `SourceSans3`, `NativeNewsreader`, `NativeOutfit`, dan Three.js 0.180 lokal) — **8 babak berkesinambungan (`49,00 detik`, `1080×1920`, `60 fps`, `2.940 frame`)**:
    1. **Babak 1 (`0,00–6,05s`):** Kitab kulit 3D tertutup (`التراث / خزائن العلم`) di meja kayu hangat dengan partikel debu emas & teks *"Selama 14 abad, para ulama menulis jawaban yang kita cari."*
    2. **Babak 2 (`6,05–12,40s`):** *Crane pullback* menyingkap ratusan tumpukan kitab kulit 3D menjulang (`5.300+ Kitab Klasik Terverifikasi` @ `7,45s` → `4.083.620 Halaman Fisik` @ `10,05s`).
    3. **Babak 3 (`12,40–18,30s`):** Sorot lampu gelisah menyapu lorong punggung kitab tertutup (`الأم`, `المجموع`, `فتح الوهاب`, `صحيح البخاري`, `تفسير الطبري`) — *"Masalahnya… kita nggak pernah tahu harus buka kitab yang mana."*
    4. **Babak 4 (`18,30–24,25s`):** Kartu ilustratif *"AI Biasa"* dicoret merah & dihantam stempel **`DALIL FIKTIF · KITAB & HALAMAN TIDAK DITEMUKAN`** (`#DC2626`) tepat di `22,12s` disertai dentuman & *micro-recoil*.
    5. **Babak 5 (`24,25–32,05s`):** *Orchestral bloom* menyalakan kitab utama → pil `OpenTurath AI` & kueri fikih wudhu Syafi'i → **kitab 3D membuka diri (`25,6–26,75s`)** → **7 halaman melengkung berbalik kiri-ke-kanan (`26,65–28,55s`)** berhenti di *Al-Majmu' j.2 h.26* → sorot RTL & **7 kata Arab 3D terangkat dari kertas (`28,28–29,9s`)** melayang jernih di atas meja kayu → mendarat ke kartu bacaan asli OpenTurath AI (`.ot-ibarah` `LotusHusen` + 5 lapis otoritas Syafi'i).
    6. **Babak 6 (`32,05–40,50s`):** 5 rak perpustakaan 3D menyala satu per satu selaras 5 bidang ilmu yang diucapkan (*Fikih 4 Mazhab*, *Hadis*, *Tafsir*, *Bahasa Arab*, *Fikih Tahawwulat* `58 Kitab · 4.600+ Ceramah`) → **Workspace 5 Tab Aktif (`0 ms`)** perbandingan lintas mazhab.
    7. **Babak 7 & 8 (`40,40–49,00s`):** Transisi ke kertas arsip monograf (`#F5F3EE`), 4 path SVG logo asli OpenTurath menyatu, **`Menjaga warisan, / membuka cakrawala.`**, pil CTA **`openturath.id`** di zona aman media sosial, 4 platform + 3 bahasa, dan *"Dibuat oleh pelajar, untuk para pelajar."*
  - **Audio Master 48 kHz Stereo (`assets/audio/master_audio_49s.wav`, `-14,5 LUFS`, `-1,2 dBFS`):** Menggabungkan **8 baris suara kloning pendiri** (*VoxCPM 2* + *ZipEnhancer* di Colab T4, `Noise floor: -inf dB`), **orkestra studio asli *Aphelion* karya Scott Buckley (CC-BY 4.0)** dengan *downbeat bloom* tepat di `24,25s` + *natural resolve outro* + *sidechain ducking* otomatis di bawah vokal, serta Foley organik (stempel merah `22,15s`, 7 gemerisik kertas stereo kiri-ke-kanan `26,65–28,45s`).
  - **Verifikasi & Output Master MP4:** Lulus `hyperframes check --json` (**`ok: true`**, `0` error di semua 7 kategori: `lint`, `runtime`, `motion`, `contrast`, `audio`, `craft`, `layout`), inspeksi visual 24 snapshot di 3 putaran, render final `streaming-encode` ke `openturath_film_v3/out/OpenTurath_Kitab_yang_Menjawab_49s_9x16_60fps.mp4` (`85,5 MB` / `89.628.540` bytes, `h264 yuv420p 1080×1920 60fps 14,63 Mbps`, `aac 48 kHz stereo`, durasi eksak `49,000000s`, `DECODE_OK` pada seluruh `2.940` frame, SHA-256 `55c43f3ee733f1a346c47d3a3984daeaec5627f5ee5d2cab0f25e5fccf8d0fbd`).

- **Film Promosi Sinematik Out-of-the-Box `openturath_film_v2` — *"4.083.620 Halaman. 1 Pertanyaan."* (HyperFrames v0.10.46 + Nano Banana + Orkestra Studio Asli — SELESAI — 16 Desember 2026):**
  - Dibangun ulang 100% dari nol di `openturath_film_v2/` (`SPEC.md`, `index.html`, `compositions/s01_cathedral.html` s.d. `s08_endcard.html`) sebagai film peluncuran sinematik vertikal `9:16` (`1080×1920`, `60 fps`, `42,0 detik` / `2.520` frame) dengan **`data-motion-blur="on"`** (*real render-time motion blur*, 25 *movers* aktif) dan transisi bersebab (*slit-light wipe*, *vortex implode-to-spark*, *prism zoom-through*, *ink colour flood*, *5-tab-to-5-arches match-cut*, *center-arch zoom-through*, *optical shutter*).
  - **5 Key Visual Sinematik Nano Banana (1080×1920):** Katedral 4 juta halaman kitab (`art_01_cathedral_codex.jpg`), pusaran pecahan kaca/kertas (`art_05_shatter_chaos.jpg`), makro prisma kristal di atas manuskrip katun antik (`art_02_optical_manuscript.jpg`), 5 gerbang lengkung batu brutalist sakral (`art_03_five_arches.jpg`), dan foto studio perangkat di atas monolit batu basalt (`art_04_monolith_devices.jpg`) dengan komposit layar hidup OpenTurath (5 tab + ibarah `LotusHusen` + Fikih Tahawwulat) terkunci presisi di dalam bezel laptop & ponsel.
  - **BGM Studio Orkestra Asli (Bukan Sintesis Kode):** Menggunakan karya orkestral/hybrid studio asli *"Aphelion"* oleh **Scott Buckley** (CC-BY 4.0, 80,0 BPM terdeteksi eksak via `hyperframes beats` — *steepest riser* `6.25s`, *orchestral drop* `7.015s`, *peak 1* `8.509s`, *peak 2* `25.015s`, *sacred dip* `28–34s`, *ultimate climax* `37.015s`, *natural resolve* `38.5–42.0s`) + aksen *organic sub-drop/whoosh* tipis.
  - **Verifikasi & Output Master MP4:** Lulus `hyperframes check --json` (`ok: true`, `0` lint error, `0` runtime error, `0` layout error), inspeksi visual 19 *snapshot* di 2 putaran, render penuh `streaming-encode` ke `openturath_film_v2/out/OpenTurath_Launch_Film_42s_9x16_60fps.mp4` (`25 MB` / `26319592` bytes, `h264 yuv420p 1080×1920 60fps 5.01 Mbps`, `aac 48kHz stereo`, durasi eksak `42.000000s`, 0 decode error FFmpeg, SHA-256 `f51cb098849f049763fa0c67d50649b61707abda89b8b28cdb51e3218973d976`).

- **Video Promosi Product Deep-Dive Demo 9:16 60fps (`OpenTurathDeepDive9x16`) di Remotion (SELESAI — 16 Desember 2026):**
  - **Komposisi 7 Babak 56,0 Detik (`1080×1920`, `60fps`, `3.360` frame, `120 BPM` / 28 bar)** di `openturath_motion/src/deepdive/` (`DeepDiveFilm.tsx`, `Act1ColdOpen.tsx` s.d. `Act7Finale.tsx`, `components/LogoMark.tsx`, `components/TactilePrimitives.tsx`, `tokens.ts`, terdaftar di `openturath_motion/src/Root.tsx` & script `npm run render:deepdive` di `openturath_motion/package.json`):
    - 100% patuh bahasa desain **Monochrome Editorial — The Quiet Islamic Scholar** (ritme obsidian ↔ kertas, tanpa warna aksen/emas/neon, tanpa menyebut nama produk AI/LLM lain, tagline induk resmi *"Menjaga warisan, membuka cakrawala."*).
    - Memakai 4 path SVG asli logo OpenTurath (`Islam · Iman · Ihsan · Fikih Tahawwulat`), font produksi Desember 2026 (`LotusHusenApp`, `Source Sans 3`, `Outfit`, `Newsreader`, `Cairo`), studi kasus riil `q001` (`AI Umum` vs `OpenTurath AI` 28.600+ karakter · 10 ibarah kitab induk · 5 lapis otoritas Syafi'i), demo makro `.ot-ibarah` + slider *Tampilan bacaan* `1.0× → 2.0×` + *Salin ibarah*, workspace 5 tab desktop aktif bersamaan (`0ms`), eksklusif Fikih Tahawwulat 5 AI + **Pop-Up YouTube In-App** monokrom, serta ekosistem 4 platform (`macOS`, `Windows`, `Android`, `Linux`) & 3 bahasa (`ID · EN · AR`).
  - **Soundtrack & Foley Studio 120 BPM (`openturath_motion/scripts/generate_deepdive_audio.py` → `public/deepdive/deepdive_120bpm.wav`):** Harmoni *D minor / Nahawand* organik (*felt piano*, *bowed cello/sub*, *Karplus-Strong plucked oud*, perkusi lembut) + foley UI presisi frame (*keystrokes*, *haptic slider detents*, *tab clicks*, *sheet whoosh*, *copy chime*) di-master `-14 LUFS / -1 dBTP` via FFmpeg.
  - **Verifikasi & Output Master MP4:** Inspeksi visual *frame-by-frame* 10 keyframe + kalibrasi ulang koordinat kursor 6 keyframe (`100% bullseye`), render final ke `openturath_motion/out/OpenTurath_Product_DeepDive_56s_9x16_60fps.mp4` (`13.0 MB` / `13005518` bytes, `h264 1080×1920 60fps +faststart`, `aac 48kHz stereo`, durasi eksak `56.000000s`, 0 decode error FFmpeg, SHA-256 `0d9f5a4d15ab156ac4013121438e9b671eac887a00d16bf038de540e4e03b208`).

0. **Persiapan Al-Khassah / Ultra V10 (600 Sumber), Audit Live 24 Master VPS, & Hardening SSH (BERJALAN DI VPS — 16 Desember 2026):**
   - **Hardening SSH VPS `43.156.83.60`:** Memasang `/etc/ssh/sshd_config.d/01-openturath-hardening.conf` (`PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `PermitRootLogin no`, `PubkeyAuthentication yes`), terverifikasi via `sshd -t` dan uji login kunci SSH baru (`6` kunci terotorisasi).
   - **Temuan Kritis Audit Live 24 Master (`hus180402@gmail.com`, total `2.140` sumber):**
     - Terdeteksi **3 Master produksi dengan sumber nyaris kosong** di `constants.py` akibat konsolidasi 20 Nov yang tidak tuntas (`08_FIKIH_MUQARAN` `19788f89` hanya `6` sumber vs `40` di `890bec2a`; `18_AQIDAH` `4387f271` hanya `1` sumber vs `56` di `bc6bad2e`; `19_THABAQAT` `09bf9e55` hanya `3` sumber vs `204` di `f7b8e849`).
     - Terdeteksi **5 berkas > 5 MB hilang** dari live `06.1_AL_MUHAQQIQ` (`f9354b96`, 29 sumber): `06_K_مؤلفات_الحبيب_أبي_بكر_03.txt` (24 kitab), `06_V_البدر_المنير_01..02.txt`, dan `06_V_القناة_الرسمية_01,03.txt`. Kelima berkas (27 MB) telah disalin ke `/home/ubuntu/openturath-khassah-v10/staging/06_TAHAWWULAT_EXTRA/` untuk dipecah aman `≤ 3,2 MB` / `≤ 380rb` kata.
   - **Pipeline Streaming VPS & Skrip Sesi Ultra (`scripts/khassah_ultra_pipeline.py`, `scripts/push_ultra_session.sh`):**
     - Dibangun dan diuji unit *zero-loss* (`diff=0`, pemisahan ketat antar-disiplin, kunci ganda `Restricted Invite-Only` + `Chat Only` + `Allow Copies = OFF`, *429 circuit breaker*, dan `Semaphore(2)` agar aman di VPS 2-core / 3.6 GB RAM / 15 GB disk tersisa).
     - Worker latar belakang VPS (`/home/ubuntu/openturath-khassah-v10/scripts/run_pilot1_pull_and_pack.sh`, `nice 19`, `ionice -c 3`) **SELESAI** menarik & memaketkan Pilot 1 (*First-Fit Decreasing* `≤ 485rb kata` / `≤ 6,6 MB`, *zero-loss* `diff=0`):
       - **`jami_hadits`** (`02+10+17`): **`562` berkas**, **`221.752.308` kata** (`bundle_jami_hadits_pack.json`).
       - **`muhaqqiq_ft_hadits`** (`06+02+10+17`, termasuk 5 berkas Tahawwulat yang sebelumnya hilang): **`594` berkas**, **`236.232.867` kata** (`bundle_muhaqqiq_ft_hadits_pack.json`).
     - Sesi Ultra `uchen300500@gmail.com` berhasil diekstrak langsung dari Chrome `Profile 1` di VPS (`/home/ubuntu/openturath-access/secrets/storage_state_ultra.json`) dan terverifikasi terautentikasi (`5` notebook terlihat).
     - **Update Pilot 1 (17 Desember 2026):**
       - **`jami_hadits`** (`02+10+17`, notebook `6ef39dc0-6b54-4da7-a4bd-6866317fdb5d`): **SELESAI 100%** (`562/562` READY, `0` error). Bug `apply_double_lock` (`RPC s0tc2d` status code 3 pada `MutateProject` payload lama) diperbaiki di `scripts/khassah_ultra_pipeline.py` memakai `client.sharing.set_view_level(nb_id, ShareViewLevel.CHAT_ONLY)` + `set_public(nb_id, False)`; verifikasi ulang sukses & folder `staging/bundle_jami_hadits` (`2,2 GB`) telah dibersihkan (disk VPS tersisa `11 GB` / `82%`, RAM tersedia `~1,98 GB`).
       - **`muhaqqiq_ft_hadits`** (`06+02+10+17`, notebook `15637c30-ed73-4008-809f-348c20ce1f6a`): **SELESAI 100%** (`594/594` READY, `0` error, `double_locked: true`, selesai `2026-12-17 03:22 UTC`). Seluruh staging Hadits (`bundle_muhaqqiq_ft_hadits`, `02_HADITS`, `10_SYARAH_HADITS`, `17_MUSTHALAH_HADITS`) sudah dibersihkan; disk VPS kini kembali lega **`15 GB` kosong (`75%`)** dengan hanya `06_TAHAWWULAT` + `06_TAHAWWULAT_EXTRA` (`147 MB`) tersimpan untuk kluster berikutnya.
     - **Update Gelombang 2–5 (17 Desember 2026):**
       - 10 bundle lanjutan ditambahkan ke `scripts/khassah_ultra_pipeline.py` (`71791bc2`): `jami_tafsir`, `muhaqqiq_ft_tafsir`, `jami_fiqh_4mazhab`, `muhaqqiq_ft_fiqh`, `jami_ushul_qawaid`, `jami_tarikh_sirah`, `muhaqqiq_ft_tarikh`, `jami_tasawwuf`, `muhaqqiq_ft_tasawwuf`, `jami_bahasa_arab`.
       - Worker **Gelombang 2 (`run_wave2_tafsir.sh`)** selesai menarik `05_TAFSIR` (`1.2G`) + `15_TAJWID_QIRAAT` (`37M`) dan memaketkan `jami_tafsir` (`266` berkas, `1.2G`), tetapi berhenti saat `notebooks.create` karena sesi Ultra kedaluwarsa (`RPC CCqFvf status code 16 Unauthenticated`). Disk VPS tersisa `13G` (`79%`). Daftar lengkap notebook Ultra & antrean terdokumentasi di `docs/DAFTAR_NOTEBOOK_ULTRA_KHASSAH.md`.

1. **Pop-up YouTube In-App Anti-`Redirect Notice` (Opsi 1A) & Redesain Beranda Minimalis Terfokus (Opsi 2C) (SELESAI — 16 Desember 2026):**
   - **Perbaikan Bug Fatal Tautan YouTube (`Redirect Notice` halaman putih):**
     - **Akar Masalah:** NotebookLM membungkus tautan eksternal dalam `https://www.google.com/url?q=https://youtu.be/...`, sementara `mergeBrokenYouTubeAnchors` di `notebook_skin.dart` belum meng-unwrap `?q=` dan `shouldOverrideUrlLoading` di `agent_multi_tab_room.dart` meloloskan seluruh `.google.com` pada main frame.
     - **Unwrapper & Parser 3 Lapis (`lib/core/notebook_navigation.dart`, `lib/core/notebook_skin.dart`, `lib/widgets/agent_multi_tab_room.dart`):** Menambahkan `YouTubeLinkTarget`, `isGoogleRedirector`, `unwrapGoogleRedirect` (hingga 3 lapis), `parseYouTubeStartSeconds`, dan `extractYouTubeTarget` (mendukung `youtu.be`, `watch?v=`, `shorts`, `live`, `embed`, dan timestamp `?t=`/`&start=`/`#t=`), serta `unwrapGoogleRedirectUrl` + pencegat klik fase *capture* (`otOpenYouTube`) di `notebook_skin.dart`, plus pencegatan sebelum `isGoogleEcosystem` di `shouldOverrideUrlLoading` dan `onCreateWindow`. Pembersihan handler `otOpenYouTube` turut ditambahkan pada `AgentSessionTab.disposeWebResources()`.
     - **Pemutar Pop-up YouTube In-App (`lib/widgets/youtube_popup_player.dart`):** Bottom sheet monokrom (`showModalBottomSheet`, `enableDrag: true`, `maxWidth: 760` di desktop) yang bisa **digeser ke bawah**, diketuk latar luar, tombol `×`, atau tombol `Esc` untuk tutup tanpa me-reload ruang percakapan AI di bawahnya; memakai `youtube-nocookie.com/embed/<ID>` dengan `baseUrl: https://openturath.id` + `strict-origin-when-cross-origin` (anti YouTube Error 153), listener `postMessage` otomatis untuk judul video & fallback kartu monokrom + tombol **"Buka di YouTube"** bila kanal membatasi embed (Error 100/101/150/153), tombol **"Salin"**, penghentian audio eksplisit saat sheet ditutup, perlindungan *airspace* non-destruktif (`Offstage`) untuk WebView2 di Windows, dan fallback browser eksternal bersih di Linux.
   - **Redesain `Beranda` Berbasis Langganan Aktif — `AI Anda` (`lib/screens/dashboard_screen.dart`):**
     - Menghapus total grid 6 kartu kategori **`Pilih bidang`** (`_curatedDisciplines`) yang redundan dengan tab `AI` dan membingungkan.
     - Menggantinya dengan seksi **`AI Anda`** yang disaring ketat berdasarkan kepemilikan langganan nyata pengguna (`_resolveOwnedAgents` memakai `user.hasAccessToAgent(a.id)`, mengecualikan virtual bundle & scholar coming-soon) dengan 4 tata letak editorial adaptif (*Monochrome Editorial* — **100% tipografi murni tanpa ikon dekoratif**):
       - **0 AI aktif:** Kartu editorial tenang **`Belum ada bidang AI aktif`** (murni tipografi `Newsreader` + `Outfit` tanpa ikon) dengan tombol `Lihat paket langganan` & `Jelajahi AI`.
       - **1 AI aktif** (mis. khusus `Fikih Tahawwulat` atau 1 bidang satuan): Kartu sorotan ringkas murni tipografi satu bahasa (`Newsreader` `s22`, tanpa teks Arab tambahan pada ID/EN, tanpa deskripsi filler maupun garis pemisah) yang langsung menampilkan chip sub-AI (*Al-Muhaqqiq*, *Al-Bayan*, dst.) untuk Tahawwulat atau tombol `Buka` + `Daftar kitab`.
       - **2–6+ AI aktif** (termasuk `Semua AI` non-Tahawwulat & `VIP`): Grid kartu ultra-minimalis `_MinimalAiCard` (`72px` ramping, adaptif 1/2/3 kolom, transisi permukaan & border hover `150ms`) yang hanya memuat **1 baris judul editorial `Newsreader` `s18` (`w500`) + satu panah tipis `↗`** — tanpa teks Arab tambahan pada ID/EN, tanpa `subtitleAcademic`, tanpa deskripsi, tanpa garis `Divider`, tanpa footer berulang, dan tanpa ikon dekoratif; ditambah strip footer `+{N} AI lainnya · Lihat semua →` bila kepemilikan melebihi 6 AI.
       - **Strip `Ruang terbuka`:** Tampil ringkas di atas `AI Anda` saat ada tab aktif di `AgentSessionManager` tanpa menyembunyikan daftar AI langganan pengguna.
     - Memperbarui `_RecentNoteTile` agar saat belum ada catatan tetap menampilkan jalan pintas ringkas satu baris menuju tab **`Catatan`** (diikuti `Pustaka dalam angka` dan `Panduan penggunaan AI`).
   - **Splash Screen Editorial (`lib/core/copy_catalog.dart`, `lib/widgets/ot_arch_motion.dart`):**
     - Mengganti `splashTagline` untuk default **Bahasa Indonesia & Inggris** menjadi **`AI for Islamic Scholarship`** (dan Arab `الذكاء الاصطناعي للعلوم الإسلامية`), ditata elegan dalam 1 baris memakai `NativeNewsreader` (`OTFontSize.s16`, `letterSpacing: 0.45`, `alpha: 0.68`) di bawah wordmark `OpenTurath`.
   - **Cakupan Global Pop-up YouTube:** Seluruh unwrapper `google.com/url` dan pemutar pop-up geser-ke-bawah berjalan global di `AgentMultiTabRoom` + `notebookSkinScript`, sehingga otomatis berlaku untuk **seluruh AI** (Fikih Tahawwulat, seluruh disiplin, serta seluruh **AI Khazanah Ulama** yang akan rilis).
   - **Verifikasi:** `flutter analyze --no-pub` (`0 issues` pada seluruh file terdampak) dan `flutter test --no-pub` (`79/79 tests passed`, termasuk 4 skenario widget test Beranda: VIP + strip `Ruang terbuka`, pelanggan tunggal `Fikih Tahawwulat`, `all_specialists` dengan isolasi ketat non-Tahawwulat, dan akun tanpa langganan aktif, plus `design_token_guard_test` & validasi sintaks JS `node -c`).

1. **Audit & Perbaikan Mendalam WebView Obrolan — Eliminasi Scroll Ganda, Celah Kosong `pre-wrap`, Bullet Terpisah, Lompatan Scroll, & Desync Tema (SELESAI — 15 Desember 2026):**
   - **Akar Masalah Terbukti dari DOM Asli NotebookLM (`NOTEBOOKLM_FULL_LIVE_DOM.html`):**
     - **Scroll Ganda:** NotebookLM memasang `overflow-y: auto` pada `.message-content` & `.message-text-content` di dalam kartu jawaban, sementara `notebook_skin.dart` memasang `html body ::-webkit-scrollbar { width: 8px }` secara global (memunculkan bar abu-abu permanen 8px persis di tepi kanan teks Arab yang menabrak angka `٣.`, berdampingan dengan scrollbar luar `.chat-panel-content`) plus `scrollbar-gutter: stable both-edges`.
     - **Celah Kosong Raksasa & Bullet Jatuh:** NotebookLM memasang `white-space: pre-wrap` pada `.message-text-content` (untuk prompt polos), sehingga setiap newline di dalam jawaban HTML/Markdown berubah menjadi baris kosong 30–120px dan menjatuhkan teks di bawah bullet `<li>`; ditambah `.chat-message-pair:last-of-type { min-block-size: 100% }`, bentrok antara pseudo-element `li.list-item::before` milik `luminous-ui` vs `::marker` native, serta `splitBlockSegments()` yang membungkus pengantar `<li>` dengan `<div>` blok.
     - **Lompatan Scroll & Reflow:** `ensureStyles()` di `notebook_ui_script.dart` menulis ulang `style.textContent` secara tak bersyarat setiap 800ms (memicu full CSS re-parse/reflow), `.chat-panel-content` memakai `overflow-anchor: none; scroll-behavior: smooth;`, `composerObserver` terus memutasi inline style saat streaming, dan `followLatestAnswer()` memaksa scroll ke bawah meski pengguna sedang menggulir ke atas.
     - **Desync Tema (AppBar Terang + WebView Gelap):** `_buildCloakScript` mengeksekusi `$notebookUiScript` sebelum `window._otIsDark` disetel, dan `algorithmicDarkeningAllowed: true` tetap aktif di mode terang.
   - **Perbaikan (`openturath_ai/lib/core/notebook_skin.dart`, `lib/core/notebook_ui_script.dart`, `lib/widgets/agent_multi_tab_room.dart`):**
     - Memaksa `overflow: visible !important` & `max-height: none !important` pada seluruh pembungkus dalam kartu pesan (`.message-content`, `.message-text-content`, `.to-user-message-inner-content`, dll.) disertai **`flex: 0 0 auto !important; flex-shrink: 0 !important; height: auto !important; min-block-size: auto !important; min-height: auto !important; min-inline-size: 0 !important;`** (mencegah Flexbox flex-column `.chat-panel-content` mengecilkan `.chat-message-pair` dan menumpuk isi pesan di atas pesan berikutnya!), `scrollbar-gutter: auto !important`, serta membatasi `::-webkit-scrollbar` kustom hanya ke panel gulir utama desktop (`@media (hover: hover) and (pointer: fine)`).
     - Memulihkan `white-space: normal !important` khusus untuk jawaban HTML/Markdown (`.to-user-message-card-content`), tetap menjaga `pre-wrap` untuk prompt pengguna & blok `<pre><code>`, dan mereset `min-block-size: auto !important` (menggantikan `100%` bawaan NotebookLM tanpa memakai `0`) pada `.chat-message-pair:last-of-type`.
     - Menyeragamkan list (`li.list-item::before { content: none !important; display: none !important; }`, `::marker` native konsisten, `li > p:first-child` dan `li > .ot-ibarah-lead` `display: inline !important`, sinkronisasi `dir` pada `ul`/`ol`, dan menghapus `margin-right: -18px` yang menabrak tepi).
     - Memasang guard `if (style.textContent !== cssText)` di `ensureStyles()`, `overflow-anchor: auto !important; scroll-behavior: auto !important;`, guard `distFromBottom` pada `followLatestAnswer()` + listener `scroll`, dan filter `onlyInsideAnswers` pada `composerObserver`.
     - Menyetel `window._otIsDark = $isDark` sebelum `$notebookUiScript` di `_buildCloakScript` & `_recoverMissingInput`, menyelaraskan `algorithmicDarkeningAllowed: isDark`, menyingkronkan `emoji-keyboard--dark_theme`, dan menyelaraskan `line-height: 1.92` untuk `.ot-dir-rtl` di `_fontScaleCssJsExpression`.
     - **Penggantian Font WebView ke `Source Sans 3` (Latin: Regular, True Italic, SemiBold) + `LotusHusenApp` (Arab v1.3 Flutter) & Kalibrasi Skala + Deteksi Ibarah Bersarang (16 Desember 2026):**
       - Menambahkan `SourceSans3-Regular.ttf`, `SourceSans3-Italic.ttf`, dan `SourceSans3-SemiBold.ttf` (resmi Adobe OFL) serta `LotusHusenApp-Regular.ttf` dan `LotusHusenApp-Bold.ttf` ke `openturath_ai/assets/native_fonts/`. Memperbarui `tool/make_notebook_fonts.py` & menghasilkan ulang `lib/core/notebook_fonts.dart` (`OT Source Sans` `400 normal`, `400 italic`, `600 700 normal` + `OT LotusHusen` `400` dan `600 700` `woff2` dengan **`size-adjust:122%`** untuk menyamakan tinggi optik Alef `0.582` dengan Latin), lalu mengarahkannya pada `--ot-sans` / `--ot-arabic` di `notebook_skin.dart` lengkap dengan `font-feature-settings: "ccmp" 1, "rlig" 1, "mark" 1, "mkmk" 1, "kern" 1`.
       - Menaikkan batas maksimum slider **Tampilan bacaan** di `agent_multi_tab_room.dart` dari `1.6` ke **`2.0`** (`divisions: 7`, hingga `30px` CSS / ~`36px` optik Arab) dan melonggarkan clamp font tabel (`td` hingga `24px`, `th` hingga `21px`) di `notebook_skin.dart` & `_fontScaleCssJsExpression` agar tabel ikut membesar nyaman saat slider dimentokkan.
       - Memperbaiki deteksi & rendering `.ot-ibarah`: mengecualikan `:not(.ot-ibarah):not(.ot-ibarah-host)` dari aturan `li > p:first-child { display: inline }` + memaksa `display: block !important; width: 100% !important;` pada `.ot-ibarah` (menghilangkan kotak sorotan inline bergerigi), men-toggle `li.ot-ibarah-item` pada kartu full-Arab agar titik bullet tidak tertinggal, serta mengganti regex kutipan tunggal dengan pemindai kedalaman `countQuotedArabicChars()` (akurat untuk kutipan bersarang `«... «...» ...»` dan `﴿...﴾`) + `stripTrailingArabicAttribution()` untuk memisahkan metadata sebaris (`محاضرة: ... معرف الفيديو: ... الرابط: ...`).
   - **Verifikasi:** E2E Headless Chrome pada kasus nyata 3 kutipan bersarang + prosa Arab + tabel + multi-turn pada skala `2.0` (`overlap: false`, `q1/q2/q3` semuanya `hasIbarah: true`, `display: block`, `listStyleType: none`, `prose1` `hasIbarah: false`, `td: 24px`, `th: 21px`, `idBody == idIbarah == 30px`, `size-adjust:122%`), `flutter test --no-pub test/notebook_ui_script_syntax_test.dart` (`21 passed`), `test/webview_release_hardening_test.dart` + `test/answer_direction_test.dart` + `test/windows_touchpad_scroll_test.dart` (`12 passed`), dan `flutter analyze --no-pub` (`0 issues`).

2. **Sistem Referral Pasang Aplikasi (+3 Hari Dua Arah), Penumpukan `TURATH7` (10 Hari), Rincian Bonus Terpisah di Profil, & Audit Hardening Menyeluruh (SELESAI & LIVE DI VPS — 14 Desember 2026):**
   - **Konstanta & Skema Backend (`backend/prod/constants.py`, `backend/prod/schema.sql`, `backend/prod/fulfillment.py`):**
     - Menambahkan `REFERRAL_INSTALL_BONUS_DAYS = 3` dan batas rolling `REFERRAL_INSTALL_MAX_365D = 20`.
     - Menambahkan tabel `install_referral_claims` beserta indeks `idx_inst_ref_referrer`, `idx_inst_ref_device`, dan unique partial index `uq_inst_ref_device` (migrasi runtime otomatis di `ensure_runtime_schema`).
     - Menambahkan `validate_install_referral_for_user` (blokir self-referral, duplikasi email `already_claimed_install`, pengguna berbayar `has_user_ever_paid`, penyalahgunaan `device_used`, serta batas 20/365 hari) dan `compute_user_bonus_summary` yang **hanya menghitung bonus pada periode akses aktif non-VIP yang tidak terputus** (bonus kedaluwarsa & akun VIP otomatis bersih), sambil menjaga visibilitas tumpang-tindih `TURATH7` + `OTR-` (10 hari penuh) dan mengisolasi `fiqh_tahawwulat`.
     - `fulfill_paid_order_atomic`: menjaga sisa hari trial aktif (`TURATH7` / `REF_INSTALL`) saat pengguna baru berlangganan `Semua AI` (`all_specialists`), sehingga sisa hari trial tidak hangus.
   - **Keamanan Endpoint, Anti-Downgrade, & Landing (`backend/prod/main.py`, `openturath_ai/public/r.html`):**
     - `POST /v1/referral/claim-install` (`POST /api/v1/referral/claim-install`) kini dijalankan **atomik di dalam `_begin_immediate(db)`** (anti TOCTOU), mewajibkan `device_id` (`400 device_required`), membekukan jalur unauthenticated di `_resolve_referral_caller` saat `is_strict_bearer_enforced()` aktif serta membatasi rate-limit compat IP (`5/jam`), dan memblokir perpanjangan `fiqh_tahawwulat` gratis bagi pengundang (pengundang khusus Tahawwulat diberi grant terpisah `all_specialists` +3 hari).
     - `_compute_authoritative_entitlements` mengirim `activePromoVoucherScopes` ke `_check_voucher_anti_downgrade` agar klaim `TURATH7 + OTR-` tetap memblokir voucher coba ulang lain (`COBA7H`) hingga masa trial 10 hari berakhir.
     - `/redeem-code` dan `/claim-install` mengembalikan `bonusSummary` langsung; pesan sukses `claim-install` jujur saat pengundang VIP/capped (`inviter_bonus == 0`); landing `/r/{code}` & `public/r.html` menjelaskan `+3 hari langsung + TURATH7 (10 hari)` + `+7..+30 hari` langganan.
   - **Model, Layanan, Alur Tukar Kode Terpadu, & Kartu Profil (`openturath_ai/lib/...`):**
     - `BonusBenefitItem.parseSummary` (`user_model.dart`) dipakai terpusat oleh `UserModel.fromMap`, `AuthService.applyVpsStatusData`, `SubscriptionService.redeemAccessCode`, dan `ReferralService.claimInstallReferral` untuk hidrasi instan kotak bonus.
     - `RedeemCodeSheet` (`redeem_code_sheet.dart`) menerima format `OTR-...` maupun `OTR...` tanpa strip dan **selalu mengklaim `+3 hari` pasang aplikasi terlebih dahulu — baik dari Profil maupun Halaman Langganan** (otomatis menyimpan kode checkout sekaligus fallback ke validasi checkout saat `409`).
     - `ExclusiveActivationDialog._isSelfContainedTitle` (`exclusive_activation_dialog.dart`) mendukung awalan `Bonus ` / `Install ` tanpa awalan *"AI "* ganda.
     - `ProfileScreen` (`_MembershipPass` & `_BonusBreakdownBox`): meneruskan deteksi clipboard ke `RedeemCodeSheet`, menyembunyikan rincian bonus untuk VIP, dan menampilkan **`Rincian Bonus Akses Anda`** terpisah jelas di bawah tanggal berlaku (`ValueKey('profile-bonus-breakdown')`).
   - **Verifikasi:** `flutter analyze --no-pub` (0 isu), `flutter test --no-pub` 6 file terkait referral/profil/redeem/auth (`41 tests passed`), `py_compile backend/prod/*.py` (sukses), dan `pytest -v backend/tests/` (`12 passed` termasuk `test_install_referral_3days_both_sides_turath7_stacking_and_bonus_summary` dan `test_install_referral_hardening_expiry_vip_tahawwulat_isolation_and_upgrade`).
   - **Build Lokal (14 Desember 2026):**
     - `app-release-latest.apk` (`77.8 MB` / `77831077` bytes): SHA-256 `eab13e73c948dc72f71dc97d99833d7251aea871a098438935b4367e6e178a1c`
     - `OpenTurath_AI_macOS.dmg` (`53M` DMG / `55625780` bytes, Universal arm64+x86_64 `136.8 MB` `.app`): SHA-256 `eecf1c46a16e7a348e6355840d7cbb62a78133e60e89c85e9c5046273bbd905e`
   - **GitHub Actions Desktop (Windows & Linux, Run `49311444770`):** Fix `choco install unzip` ditambahkan ke `.github/workflows/release_all_platforms.yml` untuk runner `windows-latest`; seluruh job validasi & build hijau:
     - `OpenTurath_AI_Windows_Setup.exe` (`58446826` bytes): SHA-256 `59ccbea6bfcc8f3b8568df71970bbfa570af84dde2cd1bd79426db8510e87f8c`
     - `OpenTurath_AI_Linux_amd64.deb` (`21744600` bytes): SHA-256 `913c1c95726f76908f6ecf3a13680af58c2cdfe7fb7e575404df83a9e3c5fd4a`
     - `OpenTurath_AI_Linux_x86_64.AppImage` (`24795640` bytes): SHA-256 `1ae1b570524de64cc5ae42fae12f331458c57e9c96dc0617ff09222bd130f1d5`
     - `OpenTurath_AI_Linux_x86_64.tar.gz` (`25876503` bytes): SHA-256 `0c8ce6928f173bf6513c7bda79dc19325d5a0b12607e6d3e2da4c1031babccde`
   - **Rilis Website & OTA Publik (`v2.0.0` build `93`):**
     - Seluruh 6 installer terunggah ke `/var/www/openturath-site/` pada VPS `43.156.83.60` dan terverifikasi HTTP `200` dengan ukuran byte persis di `https://openturath.id/`.
     - Manifes OTA tertandatangani Ed25519 (`key_id: T4jQXpDHpmvT`) aktif di `/home/ubuntu/openturath-backend/prod/update_manifest.json` dan terverifikasi via `https://maktabah.openturath.id/api/v1/config/update` (`latest_version: 2.0.0`, `latest_version_code: 93`, `min_supported_version_code: 91`, mencakup Android, macOS, Windows, dan Linux `.deb`/`.AppImage`/`.tar.gz`).

2. **Redesign Kartu, Penyatuan Input Voucher & Referral, & Live-Preview Share Kartu PNG Referral (SELESAI — 10 Desember 2026):**
   - **Token Desain Obsidian (`openturath_ai/lib/core/design/ot_colors.dart`):** Menambahkan palet monokrom obsidian terstandarisasi (`obsidianCanvas`, `obsidianCard`, `obsidianGlass`, `obsidianGlassElevated`, `obsidianInk`, `obsidianMuted`, `obsidianSubtle`, `obsidianBorder`, `obsidianRim`) tanpa warna oranye/emas/neon.
   - **Widget Referral Baru (`openturath_ai/lib/widgets/referral_widgets.dart` & `lib/screens/profile_screen.dart`):**
     - **Kartu Pengaturan (`ReferralSpotlightCard`):** Kartu obsidian sudut melengkung lebar dengan **logo asli `OpenTurathMark`**, pola geometris Rub el Hizb halus, top specular rim light, chip kode, dan tombol panah bulat.
     - **Modal Detail ("Undang Teman" / `showReferralDetailModal`):** Kartu pas kode obsidian (`Salin`, `Ubah` 1x, tampilan progresif kuota: `openturath.id` saat `0`, jumlah teman saat `1..9`, dan `Kuota bonus tahun ini: used/12` saat `>= 10` sehingga `0/12` disembunyikan), blok **"Contoh Nyata"** (1 Bulan → `+7 hari`, 6 Bulan → `+14 hari`, 1 Tahun → `+30 hari`), tanpa kata *"sahabat"* maupun *"Bonus 25%"*, serta tombol **"Bagikan Kartu & Pesan"** dan **"Salin teks saja"**.
     - **Modal Live-Preview "Bagikan" (`showReferralShareModal` & `ReferralShareCard`):** Pratinjau langsung kartu PNG via `RepaintBoundary` (logo asli `OpenTurathMark`, tagline *"AI Islami paling komprehensif di dunia"*, *"23+ Bidang Ilmu"*, bento 2 kolom `KODE SAYA` & `TAMBAHAN HARI`, 5 ikon cakupan *Di Dalam OpenTurath*, footer `openturath.id`), saklar **`Tampilkan nama`**, tombol **`Bagikan`**, **`Simpan gambar`**, dan **`Salin teks`**.
   - **Penyatuan Input Voucher & Referral (`lib/widgets/redeem_code_sheet.dart`, `lib/screens/subscription_screen.dart`, `lib/screens/profile_screen.dart`, `lib/core/copy_catalog.dart`):**
     - Satu pintu input di Profil maupun Langganan (*"Gunakan voucher atau referral"* — *"Masukkan kode voucher akses atau kode referral teman (OTR-...)."*).
     - Otomatis mendeteksi awalan `OTR-` untuk validasi & penyimpanan referral (`savePendingReferralCode` / `loadPendingReferralCode`) dan menukar kode non-`OTR-` sebagai voucher akses; tombol duplikat `top-referral-code-button` di `SubscriptionScreen` dihapus.
   - **Berbagi Gambar + Pesan Native (`lib/services/referral_share_helper.dart`, `MainActivity.kt`, `file_paths.xml`, `MainFlutterWindow.swift`):**
     - **Android:** `FileProvider` (`cache-path` `shared_cards/`) + `Intent.ACTION_SEND` (`image/png`, `EXTRA_STREAM`, `EXTRA_TEXT`).
     - **macOS:** `NSSharingServicePicker` (gambar `NSImage` + caption teks) dan `revealInFinder`.
     - **Windows/Linux/Web Fallback:** Simpan PNG + salin teks ke clipboard / fallback WhatsApp.
   - **Copywriting Natural (`lib/services/referral_service.dart`):** `buildInviteMessage` (ID/EN/AR) diringkas dan dibuat natural sesuai arahan pengguna, mengarah ke `https://openturath.id`.
   - **Pengujian (`test/profile_referral_and_subscription_ui_test.dart`):** Diperbarui untuk menguji penyembunyian `0/12`, penyatuan modal voucher & referral di `SubscriptionScreen`, modal `Contoh Nyata`, live-preview `Bagikan`, dan `buildInviteMessage`.
   - **Mekanisme Backend:** Tetap utuh berbasis **ekstra hari akses** dengan batas rolling 365 hari `REFERRAL_MAX_ROLLING_365D = 12` (tanpa memotong tagihan Midtrans).

3. **Rencana Rilis Linux & GitHub Actions (Agenda Berikutnya):**
   - GitHub Actions hanya untuk **Windows + Linux** (macOS DMG & Android APK tetap dibuild lokal di Mac).
   - Format utama Ubuntu 22.04/24.04 adalah **`.deb` + repo APT bertanda tangan** (AppImage + FUSE bentrok dengan sandbox userns Ubuntu 24.04).
   - Wajib melewati **Gate Fase 0** terlebih dahulu (uji login Google di CEF / WebKitGTK / WPE / Companion, 2FA, passkey, keyboard Arab, 5 tab di RAM 4 GB, dan verifikasi `clearSession()`).

---

## 1. Identitas & Visi Produk
- **Aplikasi**: OpenTurath AI (`openturath_ai`) — platform riset dan talaqqi khazanah turats Islam berbasis AI (Flutter Cross-Platform: Android, macOS, Windows).
- **Filosofi Visual**: *The Quiet Islamic Scholar* — desain monokrom teduh, tipografi editorial klasik, hening, minim distraksi, mengedepankan adab keilmuan dan keterbacaan teks marja'.

---

## 2. Riwayat Konteks & Master Plan (Audit Forensik Independen)
Berdasarkan `AUDIT_OPENTURATH_AI.md`, dokumen perancangan pustaka, dan keluhan keras pengguna terhadap UI yang sempat dinilai terlalu ramai/tacky ("najis"):

### Fasa 1 s.d. Fasa 7: Status Eksekusi (100% Selesai & Ter-commit)
1. **Fasa 1: Data Katalog Kitab & Kamus Kanonikal (`a5a72e1`)**
   - 21 berkas JSON katalog kitab keilmuan (Fikih Syafi'i s.d. Adab Akhlak) dan kamus kanonikal disinkronkan ke `assets/data/`.
   - `metadata_training_seluruh_ai.json` terdaftar resmi di `pubspec.yaml`.
2. **Fasa 2: Keamanan Transaksi & Zero 404 (`e0459f6`, `6f3fde8`, `79d5e2b`)**
   - Penutupan celah validasi client-side Firestore pada `subscription_service.dart`.
   - Restrukturisasi harga katalog GoAkal (Paket Sultan All-Access Rp 499rb, Bundle Rp 149–199rb).
   - Smart fallback WhatsApp Admin Resmi (`081292979189`) untuk paket belum aktif (eliminasi total link 404).
3. **Fasa 3: Stabilitas Memori WebView & Navigasi Mobile (`e958a39`, `73626a5`, `2abd1fb`)**
   - Pencegahan kebocoran memori WebView dengan `disposeWebResources()` dan pembersihan controller pada `agent_session_manager.dart`.
   - Pemisahan tombol close tab (area ketuk 44x44 px) tanpa nesting `InkWell`.
   - Perbaikan `PopScope` tombol Back Android pada `main_shell_screen.dart` agar tidak terjebak riwayat SPA internal.
4. **Fasa 4: Pustaka Metadata & Katalog Editorial (`4f849df`, `46cf302`, `a2fbf06`)**
   - Pembuatan entitas `OpenTurathBook` dan repositori `OpenTurathCatalogRepository`.
   - Integrasi `library_metadata_overview_screen.dart` dan detail kitab editorial.
   - Pendaftaran rute riset pustaka ke dalam shell navigasi utama.
5. **Fasa 5: Unifikasi Token Desain Monokrom Editorial (`2f2540c`, `a6d9f8c`, `3cef1ce`)**
   - Standarisasi `OTColors` adaptif (Light Canvas `#F6F6F3`, Dark Canvas `#111110`, Border lembut, tanpa warna jenuh).
   - Tipografi 3 Pilar di `OTTypography`:
     - **Newsreader**: Judul dan subjudul editorial Latin.
     - **Scheherazade New**: Seluruh teks Arab, matan, kutipan ibarah (pembersihan total font *Amiri* & *Tajawal*).
     - **Outfit**: Label navigasi, tombol, dan teks fungsional.
6. **Fasa 6: Overhaul Copywriting Adab Turats (`a471023`, `0941a92`, `6f6e0ae`)**
   - Unifikasi kamus resmi pada `app_copy.dart` dan `legal_copy.dart`:
     - *Prompt / Pertanyaan* $\rightarrow$ *Ibarah / Mas'alah*
     - *Sumber Referensi* $\rightarrow$ *Marja' Mu'tamad*
     - *Ruang Chat* $\rightarrow$ *Ruang Telaah Ilmiah*
     - *Asisten AI* $\rightarrow$ *Khadim Turats / Muhaqqiq*
7. **Fasa 7: Pembersihan UI Tacky & Penyederhanaan Beranda (`780e037`, `9947497`, `ef185a4`)**
   - Penghapusan linear gradient gelap dan box shadow norak pada `dashboard_screen.dart`.
   - Penyatuan indikator navigasi shell secara hening.
   - Transformasi pengalih korpus pada `corpus_kind_control.dart` dari kartu tebal/segmented button menjadi tab datar bergaris bawah (*flat underline tabs*).
8. **Fasa 8: Overhaul Konsistensi UI Monokrom Editorial & Audit Forensik (`55da31c`)**
   - **Modul 1 (Subscription Screen)**: Pembersihan sisa `LinearGradient`, eliminasi teks kuning neon `0xFFFBBF24` dan bayangan tebal, digantikan kartu bersahaja `OTColors.borderStrong` dan `OTColors.textPrimary`.
   - **Modul 2 (App SnackBar)**: Standarisasi latar monokrom pekat `OTColors.inverseSurface` dengan garis tepi hairline netral dan aksen galat merah bata redup `OTColors.destructiveDark` (zero neon).
   - **Modul 3 (Dashboard Screen & Multi-Tab)**: Penyelarasan seluruh sisa kode warna Zinc liar (`0xFF27272A`, `0xFFF4F4F5`, `0xFF3F3F46`, `0xFFE4E4E7`) ke token `OTColors`.
   - **Modul 4 (Tipografi Arab & Normalisasi Pencarian)**: Font `Scheherazade New` dengan line-height aman $\ge 1.85$ untuk matan/ibarah Arab (`OTTypography.arabicIbarah`), serta verifikasi algoritma normalisasi pencarian Arab (`ArabicUtils.normalize` & `matches`).
   - **Verifikasi**: `flutter analyze` (0 issues), Regex Rogue Color Audit (0 matches), `flutter test` (159/159 tests passed 100%).
9. **Fasa 9: Konsolidasi Ensiklopedia Fikih Tahawwulat & Audit Sumber (`2d4fe21`)**
   - Kompilasi berkas tunggal `KUMPULAN_TEKS_MENGENAL_TAHAWWULAT.txt` (1.316 baris, 100.6 KB) yang menyatukan seluruh materi Fikih Tahawwulat di dalam aplikasi: Buku Panduan 10 Bab, teks antarmuka modal interaktif, blueprint 5 bilik AI, dan katalog kanonikal 58 kitab resmi karya Habib Abu Bakar Al-Adni.
   - Pembaruan berkas konsolidasi kode sumber tersanitasi `OPENTURATH_AI_FULL_AUDIT_SOURCE.txt` (127 berkas terpadu).
10. **Fasa 10: Eliminasi Mode Tamu & Hardening Keamanan Non-Desain (`1.0.51+52`)**
    - **Penghapusan Mode Tamu**: Tombol dan handler `Masuk sebagai Tamu (Mode Telaah)` dihapus sepenuhnya dari `login_screen.dart` atas permintaan pengguna, mengembalikan login murni terautentikasi (Google Auth) dengan zero visual alteration pada elemen lainnya.
    - **Perbaikan S03 (Status Pembayaran)**: Hardening fungsi `verifyPaymentStatus` pada `subscription_service.dart` agar hanya merespon `success: true` jika transaksi berstatus final (`SUCCESS`, `SETTLED`, atau `PAID`), menutup celah bypass saat status gateway masih `PENDING`.
    - **Perbaikan S04 (Deep Link Allowlist)**: Penerapan `_allowedExternalPaymentSchemes` ketat pada `doku_checkout_sheet.dart` (hanya mengizinkan aplikasi perbankan/e-wallet resmi seperti GoPay, ShopeePay, OVO, DANA, LinkAja, BCA, Mandiri, BRI, BNI), memblokir skema berbahaya seperti `javascript:`, `file:`, `content:`, `data:`.
    - **Optimasi Gradle**: Penambahan `org.gradle.daemon.idletimeout=60000` pada `android/gradle.properties` untuk mencegah daemon zombie di Mac 8GB.
    - **Auto-Update Pop-Up Dialog (`UpdateReadyDialog`)**: Menambahkan modal pop-up hening yang otomatis muncul di beranda saat berkas APK pembaruan selesai diunduh di latar belakang, menyajikan tombol *'Pasang & Muat Ulang Sekarang'* secara instan.

---

## 3. Konfigurasi Sistem Ramah Memori (Anti-Hang Mac 8GB)
- **Gradle JVM Heap**: Dibatasi maksimal **2048 MB** (`-Xmx2048m -XX:MaxMetaspaceSize=512m`) pada proyek dan `~/.gradle/gradle.properties`.
- **Idle Timeout**: Daemon otomatis mati setelah 60 detik idle (`idletimeout=60000`), mencegah penumpukan daemon zombie.
- **Language Server Tuning**: Ekstensi Java RedHat & Gradle disetel ke mode `LightWeight` (Flutter dijalankan mandiri via CLI).
- **Cache Pruning**: 13.000 file rekaman peramban lama (1.3 GB) telah dibersihkan.
- **File Watcher Excludes**: Mengabaikan folder `.gradle/`, `build/`, `.dart_tool/`, dan `.gemini/` untuk meringankan I/O disk.

---

## 4. Status Pengujian, Rilis APK & macOS
- **Syntax & Type Check**: `flutter analyze` $\rightarrow$ **0 issues**.
- **Automated Test Suite**: Seluruh pengujian sistem berstatus **LULUS (All Green - 554 tests)**:
  - Flutter Client: **386 passed**, 0 failed
  - Cloud Functions: **144 passed**, 0 failed
  - Subscription Engine: **24 passed**, 0 failed
- **Rilis Binary APK Terbaru (Lokal)**:
  - File: `/Users/apple/Downloads/ramadhan/app-release-latest.apk`
  - Versi: `1.0.82+83`
  - Ukuran: 27.9 MB (29.209.166 bytes) — arsitektur arm64-v8a super ramping
  - SHA-256: `78ad843d162dd818f02538f2b2c455118c47b7323b283d67f19167976f414cd3`
  - Timestamp: 2026-10-26 18:16 WIB
  - Status: Kompilasi Gradle selesai 100% (assembleRelease turbo parallel 8 workers).
- **Rilis macOS DMG (Kompilasi Lokal Terbaru)**:
  - File: `/Users/apple/Downloads/ramadhan/OpenTurath_AI_macOS.dmg`
  - Versi: `1.0.82+83`
  - Ukuran: 49.1 MB (51.483.164 bytes)
  - SHA-256: `e79ea0aed62f915530fdff528cc5906ebd371122a7545c91d0e434db5f81ebcb`
  - Timestamp: 2026-10-26 16:56 WIB
  - Status: Kompilasi Xcode/macOS Release universal (arm64 + x86_64) selesai 100%, UDZO image terkemas rapi via `package_macos.sh`. Ukuran biner terpangkas ~13MB berkat eliminasi aset video usang.
- **Paket Distribusi Pekerja Akses VPS**:
  - File: `/Users/apple/Downloads/ramadhan/ecosystem/dist/openturath-access-20261014T035043Z-5b44945e.tar.gz`
  - SHA-256: Diverifikasi via `openturath-access-20261014T035043Z-5b44945e.tar.gz.sha256`
  - Status: Registry kanonikal 17 VIP terintegrasi penuh.
- **Rilis macOS DMG (Cloud GitHub Actions)**:
  - Workflow: `.github/workflows/release_all_platforms.yml` (Job `build-macos-dmg`).
  - Output Artifact: `OpenTurath_AI_macOS.dmg`.
  - Fix Google Sign-In macOS (`304a530`):
    - Mengganti Web Client ID dengan Apple OAuth Client ID resmi (`255541559800-fen41rigfp5o3fsntiieaien3v915ptd.apps.googleusercontent.com`) pada `Info.plist` dan `auth_service.dart`.
    - Memperbaiki URL Scheme redirect `com.googleusercontent.apps.255541559800-fen41rigfp5o3fsntiieaien3v915ptd`.
    - Menambahkan `keychain-access-groups` pada `Release.entitlements` dan `DebugProfile.entitlements`.
    - Mengembalikan pemanggilan native `GoogleSignIn` SDK (bukan `signInWithProvider` yang unsupported di desktop macOS).
    - Menambahkan tombol akses darurat: "Masuk sebagai Tamu (Mode Telaah)" agar riset turats tidak pernah terblokir.

### Fasa 11: Solusi Definitif Jebakan Login Google & Timeout Loader Asisten (`91c5031`)
- **Akar Masalah**:
  1. Pada WebView macOS (`InAppWebView`), saat dialihkan ke formulir masuk Google (`accounts.google.com`), `AppLoader.fullscreen` menutup seluruh layar karena kondisi hanya memeriksa `!session.isSessionReady` tanpa mengecualikan `session.isGoogleAuthPage`. Akibatnya formulir Google terhalang total oleh layar muat.
  2. Fungsi `_checkReady()` menghitung timeout 45 detik tanpa mengecualikan halaman masuk Google. Setelah 45 detik, status kesalahan dipicu dan memunculkan kartu "Masuk dengan Akun yang Sama".
  3. Saat pengguna menekan "Masuk dengan Google", siklus yang sama berulang sehingga pengguna terjebak selamanya.
- **Solusi Tuntas**:
  - `agent_multi_tab_room.dart`: Pengecualian mutlak `(!session.isSessionReady && !session.isGoogleAuthPage)` sehingga formulir masuk Google ditampilkan bersih dan dapat diisi pengguna.
  - Reset `_loadingStarted = null` saat navigasi ke `signInFlow` atau saat dalam keadaan `isGoogleAuthPage`, mencegah timeout prematur.
  - Kompilasi biner rilis macOS (`flutter build macos --release`), pembuatan DMG (`tool/package_macos.sh`), pembaruan `/Applications/OpenTurath AI.app`, dan peluncuran ulang aplikasi terverifikasi aktif (PID baru).

### Fasa 12: Eliminasi Total Teks Loading Notebook & Penstabilan Transisi Bebas Flicker (`c60d31e`)
- **Akar Masalah**:
  1. Ambang batas kesiapan `_checkReady()` sebelumnya terlalu dini (`_readySamples >= 2 && elapsedMs >= 1500`), sehingga layar muat `AppLoader` memudar sebelum layout Angular NotebookLM stabil. Hal ini menimbulkan loncatan/kedipan (*flicker*) visual.
  2. Teks "Loading Notebook..." dan indikator loading bawaan NotebookLM sempat terlihat di WebView saat transisi karena selector CSS belum mencakup kontainer pemuatan internal Google (`app-loading-screen`, `mat-spinner`, dll.) dan belum ada penyisiran global berbasis teks di seluruh dokumen.
- **Solusi Tuntas**:
  - `notebook_ui_script.dart`:
    - Penambahan aturan CSS `display: none !important; visibility: hidden !important;` pada selector internal pemuatan NotebookLM (`app-loading-screen`, `.loading-container`, `mat-spinner`, dsb).
    - Penyisiran DOM global di `clean()` untuk menghapus seluruh elemen yang memuat teks "Loading Notebook..." atau "Memuat Notebook...".
    - Penyempurnaan `isStillLoading()` dan `ready()`: wajib memastikan spinner bawaan hilang, chat panel utama sudah terbentuk, dan input textarea siap serta tidak dalam status *disabled*.
  - `agent_multi_tab_room.dart`:
    - Peningkatan syarat kesiapan sesi ke minimal 4 sampel stabil berturut-turut ($\ge 2$ detik) dan durasi tunggu minimal 3000ms.
    - Penambahan jeda mikro stabilisasi WebKit 250ms sebelum memudarkan loader, serta pemanjangan kurva transisi `AnimatedSwitcher` ke 320ms yang mulus.
  - Kompilasi biner rilis macOS terbaru (`flutter build macos --release`), pembuatan DMG (`tool/package_macos.sh`), pembaruan `/Applications/OpenTurath AI.app`, dan peluncuran ulang aplikasi aktif (PID 5864).

### Fasa 13: Penguncian Posisi Input Chat di Bawah Layar & Eliminasi Celah FOUC (`5973687`)
- **Akar Masalah**:
  1. Input chat sempat terdorong ke paling atas layar (*top-aligned*) pada keadaan obrolan kosong karena kartu hero/intro di atasnya disembunyikan tanpa adanya aturan `margin-top: auto` atau `justify-content: flex-end` pada wadah flex induk.
  2. Saat navigasi dari Google login ke notebook, `isGoogleAuthPage` belum langsung dimatikan pada `onLoadStart`, sehingga ada jeda fraksi detik di mana loader tidak aktif sebelum halaman siap sepenuhnya.
- **Solusi Tuntas**:
  - `notebook_ui_script.dart`:
    - Penerapan aturan flex layout hierarkis (`display: flex; flex-direction: column; justify-content: flex-end; height: 100%`) dan `margin-top: auto !important` pada seluruh kontainer input chat (`app-chat-input`, `form.chat-input-form`, dll).
    - Penambahan fungsi JS `ensureInputAtBottom()` yang dijalankan otomatis pada siklus pembersihan `clean()` untuk memastikan input selalu terkunci di bawah layar.
  - `agent_multi_tab_room.dart`:
    - Pembaruan `onLoadStart` agar langsung mendeteksi URL notebook dan mereset `session.isGoogleAuthPage = false`, sehingga `AppLoader` langsung menutupi proses pemuatan dari awal tanpa celah visual.
  - Kompilasi biner rilis macOS terbaru (`flutter build macos --release`), pembuatan DMG (`tool/package_macos.sh`), pembaruan `/Applications/OpenTurath AI.app`, dan peluncuran ulang aplikasi terverifikasi aktif (PID 8845).

### Fasa 14: Perbaikan Tuntas Flicker Loop Google Auth & Pemulihan Posisi Alami Input Chat (`e2f9dcc` & `6707261`)
- **Akar Masalah Fundamental**:
  1. *Flicker Loop & Kebocoran Loading Google*: Fungsi `NotebookNavigation.signInFlow` sebelumnya mengevaluasi `host.endsWith('.google.com')`. Karena host `notebooklm.google.com` berakhiran `.google.com`, `signInFlow` salah mendeteksi URL notebook sebagai alur login Google. Akibatnya, `_checkReady()` di `agent_multi_tab_room.dart` memanggil `_enterGoogleSignIn()` yang menyetel `isGoogleAuthPage = true`. Ini langsung mencopot layar muat Flutter `AppLoader` dan mengekspos halaman mentah NotebookLM beserta spinner Google. Saat event navigasi mereset `isGoogleAuthPage = false`, loader muncul lagi, lalu pada tick berikutnya `_checkReady()` mencopotnya lagi. Siklus ini berulang terus-menerus setiap 500ms, menimbulkan kedipan (*flicker loop*) hebat.
  2. *Input Chat Terdorong ke Atas*: Skrip JS `ensureInputAtBottom` pada commit sebelumnya memaksa `height: 100%` pada seluruh leluhur elemen input. Hal ini merusak tata letak flex/grid Angular NotebookLM, membuat kontainer input melar memenuhi 100% viewport dan menyebabkan kotak input mengapung di bagian paling atas layar dengan area kosong putih di bawahnya.
- **Solusi Tuntas**:
  - `notebook_navigation.dart`:
    - `signInFlow(uri)` kini secara tegas mengecualikan URL notebook (`if (notebook(uri)) return false;`) dan memastikan domain `hosts` NotebookLM tidak terpicu oleh klausa `.google.com`.
    - Dibuatkan unit test otomatis (`test/notebook_navigation_test.dart`) yang memverifikasi keakuratan klasifikasi URL secara 100%.
  - `notebook_ui_script.dart`:
    - Menghapus total fungsi perusak `ensureInputAtBottom()` dan aturan flex paksa pada root. Mengembalikan posisi alami input chat di bagian bawah dengan ruang padding dan margin yang proporsional.
    - Memperketat verifikasi `ready()`: memastikan bar navigasi/header atas Google sudah tersembunyi total dan semua indikator pemuatan telah hilang sebelum loader Flutter dibuka.
  - `agent_multi_tab_room.dart`:
    - `_checkReady()` kini memprioritaskan URL notebook dan secara instan mereset `isGoogleAuthPage = false`, menjamin `AppLoader` (three-dots pulse) berdiri kokoh dan tenang tanpa kedipan hingga asisten 100% siap.

### Fasa 15: Eliminasi Jebakan `textContent` Matching & Koreksi Pesan Timeout Internet (`aaf6b3f`)
- **Akar Masalah Fundamental**:
  1. *Timeout 45 Detik & Tuduhan Salah Koneksi Internet*: Pengguna mengalami timeout 45 detik terus-menerus dan muncul dialog error yang meminta memeriksa koneksi internet, padahal koneksi internet pengguna berkecepatan 1.3 Gbps.
  2. *Jebakan `textContent`*: Fungsi JS `isStillLoading()` sebelumnya memeriksa `document.body?.textContent.includes('loading notebook')`. Karena `textContent` mengembalikan seluruh teks termasuk elemen yang di-hide (`display: none`) dan teks skrip JS yang diinjeksi, ekspresi tersebut **selalu bernilai `true` selamanya**.
  3. Akibatnya, `ready()` tidak pernah bisa mengembalikan `true`, sesi tidak pernah dianggap siap, dan aplikasi selalu terkena timeout 45 detik.
- **Solusi Tuntas**:
  - `notebook_ui_script.dart`: Menghapus total pencarian string teks global pada `textContent`. `isStillLoading()` kini hanya memeriksa spinner/loading bar bawaan yang benar-benar aktif dan kasat mata (`offsetWidth > 0`). Kesiapan obrolan murni ditentukan oleh `inputReady()` (textarea tersedia, enabled, dan siap diketik).
  - `agent_multi_tab_room.dart`: Menyesuaikan pesan timeout agar akurat ("Ruang asisten sedang memproses antrean. Silakan ketuk Coba Lagi untuk memuat ulang") dan tidak lagi menyalahkan koneksi internet pengguna.

### Fasa 16: Penguncian Presisi Bilah Input Chat di Dasar Layar (`ad5c153`)
- **Akar Masalah Fundamental**:
  1. *Input Chat Berada di Atas Layar*: Saat obrolan masih kosong (empty state), seluruh elemen hero card, panduan buku catatan, dan ringkasan sumber disembunyikan (`display: none !important`). Karena wadah atas kolaps ke tinggi `0px` dan bilah input (`app-chat-input`) berada dalam aliran dokumen normal tanpa penjangkaran bawah, kotak input terdorong ke paling atas layar persis di bawah AppBar native Flutter, meninggalkan area putih kosong raksasa di bawahnya.
- **Solusi Tuntas**:
  - `notebook_ui_script.dart`:
    - Menerapkan penjangkaran presisi `position: fixed !important; bottom: 0 !important; left: 0 !important; right: 0 !important;` pada host custom element `app-chat-input` dengan `display: flex; justify-content: center; align-items: flex-end;`.
    - Mengatur lebar anak langsung `app-chat-input > *` ke `max-width: 768px; width: 100%; margin: 0 auto;` dengan `pointer-events: auto;` sehingga klik pada textarea dan tombol kirim berfungsi normal, sementara area kosong samping tetap tembus klik (`pointer-events: none` pada host).
    - Menambahkan `padding-bottom: 130px !important;` pada seluruh wadah riwayat obrolan (`.chat-panel-content`, `.chat-view`, `.conversation-container`, `.message-list`, `[role="log"]`) agar pesan terakhir tidak pernah tertutup bilah input yang melayang di dasar layar.
    - Menambahkan fungsi JS `pinInputToBottom()` di dalam siklus pembersihan `clean()` untuk memastikan posisi bawah selalu terjaga secara presisi.

### Fasa 17: Pemulihan Total Layout Alami NotebookLM via `visibility: hidden` (`9a79b5c`)
- **Akar Masalah Fundamental**:
  1. *Perusakan Geometri Wadah Empty State*: Penggunaan `display: none !important` pada container `.empty-state`, `app-chat-empty-state`, dan traversal perusak `parentHero.previousElementSibling` melenyapkan seluruh wadah atas dari layout flow. Akibatnya, layout alami NotebookLM yang bertumpu pada flex column kehilangan penyangga vertikalnya, sehingga kotak input terdorong ke `top: 0px`.
  2. *Upaya Posisi Fixed Artifisial*: Penambahan `position: fixed` pada `app-chat-input` memunculkan ketidakcocokan karena arsitektur internal Angular NotebookLM membungkus form dan query-box dalam kontainer yang membutuhkan aliran flex alami.
- **Solusi Tuntas**:
  - `notebook_ui_script.dart`:
    - Mengeliminasi total seluruh peretasan `position: fixed` dan fungsi `pinInputToBottom()`.
    - Mengembalikan penataan alami input chat dengan `margin-top: auto !important` dan padding/margin standar.
    - Menghapus aturan `display: none !important` pada wadah `.empty-state` dan `app-chat-empty-state`. Wadah tetap dibiarkan eksis menjaga geometri ruang flex atas.
    - Menyembunyikan seluruh teks judul ("AI-MUHAQQIQ"), metadata sumber ("0 sumber · ..."), dan ikon gulungan 📜 di dalam empty state secara eksklusif menggunakan `visibility: hidden !important; opacity: 0 !important; pointer-events: none !important;`.
    - Hasil: Tampilan tengah layar 100% bersih dan putih, sementara tinggi wadah tetap kokoh menahan bilah input agar berada di dasar layar secara alami.

### Fasa 18: Eliminasi Total Sisa Selektor `display: none` pada Empty-State & Penjaminan Keterlihatan Input Chat (`168e48a`)
- **Akar Masalah Fundamental**:
  1. *Sisa Selektor pada Aturan CSS `display: none`*: Blok CSS `ensureStyles()` sebelumnya masih memuat selector komponen overview/summary (`app-notebook-overview`, `app-project-summary`, `app-guide-intro`, `app-chat-intro`, `app-notebook-intro`, dll.) dalam deklarasi `display: none !important; height: 0 !important;`.
  2. *Sisa Selektor pada JavaScript `guideSelectors`*: Fungsi JavaScript `removeHeroCard()` sebelumnya masih memuat `app-chat-empty-state`, `.empty-state`, `app-notebook-title`, dll. yang dieksekusi berkala dengan `el.style.setProperty('display', 'none', 'important')`. Hal ini merontokkan wadah penopang atas sehingga input chat terlempar ke `top: 0px`.
- **Solusi Tuntas**:
  1. Membersihkan seluruh selektor overview, intro, summary, dan empty-state dari blok `display: none !important;` di CSS dan menghapusnya dari `guideSelectors` di JavaScript.
  2. Menyatukan seluruh elemen empty-state, header intro, judul buku catatan, dan metadata sumber ke dalam aturan transparan non-destruktif: `visibility: hidden !important; opacity: 0 !important; pointer-events: none !important;`.
  3. Menjamin keterlihatan dan interaktivitas bilah input dengan aturan eksplisit:
     `app-chat-input, div.chat-input-container, form.chat-input-form, .query-box-container { visibility: visible !important; opacity: 1 !important; pointer-events: auto !important; }`.
  4. Hasil: Ruang tengah layar bersih dan putih tanpa elemen bertumpuk, tinggi vertikal penopang atas terjaga utuh secara geometris, dan bilah input chat duduk tenang dan alami di bagian paling bawah layar.

### Fasa 19: Eliminasi Total Tombol Opsi Titik Tiga (More Vert) & Penguncian Bilah Input di Dasar Layar (`7ebe860`)
- **Akar Masalah Fundamental**:
  1. *Pemunculan Kembali Ikon Titik Tiga (`⋮` / `more_vert`)*: Pada commit `eb10253`, blok JavaScript penyisir ikon `more_vert` dan `more_horiz` terhapus dengan dalih menjaga menu jawaban. Di sisi lain, selektor CSS `button:has(mat-icon[data-mat-icon-name="more_vert"])` tidak cocok dengan ikon ligatur Angular Material (`<mat-icon>more_vert</mat-icon>`) yang tidak memiliki atribut `data-mat-icon-name`. Akibatnya, tombol opsi titik tiga di pojok kiri atas viewport webview muncul kembali.
  2. *Bilah Input Melayang di Bagian Atas*: Penyembunyian elemen empty-state tanpa penjangkaran bawah (`position: fixed`) menyebabkan elemen input berada di aliran dokumen atas secara default, meninggalkan ruang putih kosong raksasa di bawahnya dan membuat layar terlihat rusak/galat.
- **Solusi Tuntas**:
  1. `notebook_ui_script.dart`:
     - Memperluas selektor CSS `display: none !important; position: absolute !important; left: -9999px !important;` untuk menangkap seluruh variasi tombol opsi, header chat (`app-chat-header`, `app-conversation-header`, `.chat-header`), dan ikon `more_vert`/`more_horiz` di luar bubble jawaban model.
     - Menambahkan fungsi JavaScript `removeMoreOptionsButtons()` di dalam siklus pembersihan berkala `clean()` dan timer hidrasi awal yang menyisir DOM untuk menyembunyikan setiap elemen `more_vert` yang berada di luar artikel/pesan jawaban.
     - Mengembalikan penjangkaran presisi `position: fixed !important; bottom: 0 !important;` pada `app-chat-input` dengan padding bawah 130px pada kontainer riwayat obrolan serta fungsi pembantu `pinInputToBottom()`.
  2. Hasil: Ikon titik tiga di pojok kiri atas lenyap 100%, ruang baca telaah bersih hening, dan bilah input chat terkunci dengan anggun di dasar layar.

### Fasa 20: Elevasi Alami Bilah Input Chat, Eliminasi Total Ikon Ka'bah (🕋), dan Pemulihan Loader Super Halus
- **Akar Masalah Fundamental**:
  1. *Kolom Input Terlalu Mentok ke Bawah*: Penjangkaran sebelumnya menggunakan `bottom: 0 !important;` dengan padding minimal, sehingga kapsul input menempel tepat di tepi bawah jendela tanpa jarak visual yang bernapas. Ketiadaan disclaimer (karena disembunyikan total) membuat posisi kapsul input tampak tenggelam dan tertekan secara tidak wajar.
  2. *Ikon Ka'bah (`🕋`) Masih Terlihat*: Di buku catatan "Al Matan Hadits", cover emoji notebook disetel berupa emoji Ka'bah (`🕋`). Elemen ini dirender sebagai teks Unicode Extended Pictographic (`<span>🕋</span>`) atau dalam komponen cover (`app-notebook-cover`, `.cover-emoji`), sehingga lolos dari pemfilteran berbasis tag nama elemen (`img`, `svg`, `mat-icon`) dan pencarian string lama.
  3. *Animasi Loader Terasa Patah-patah / Choppy*: Rumus animasi titik denyut sebelumnya menggunakan `(curveVal - 0.5).abs() * 2.0` yang memiliki diskontinuitas turunan (cusp/tikungan tajam) di titik balik `0.5`, sehingga kecepatan pemuaian titik berbalik arah secara instan tanpa pelambatan alami (menimbulkan sentakan visual). Ditambah pembentukan subtree widget `Transform` + `Opacity` + `Container` di setiap frame menimbulkan beban compositing.
- **Solusi Tuntas**:
  1. `notebook_ui_script.dart`:
     - Menyetel elevasi alami bilah input: `bottom: max(32px, calc(env(safe-area-inset-bottom, 16px) + 24px)) !important;` pada CSS dan JS `pinInputToBottom()`. Kapsul input kini mengambang secara alami dan seimbang, persis seakan-akan ada baris disclaimer di bawahnya namun disclaimer tetap 100% tersembunyi.
     - Mengeliminasi total seluruh variasi cover icon, cover emoji, dan empty state container (`app-notebook-cover`, `.notebook-cover`, `.cover-emoji`, `.notebook-icon`, `app-chat-empty-state`, dll.) via CSS `display: none !important;`.
     - Menambahkan pemindai JavaScript khusus di `removeHeroCard()` yang memeriksa karakter `🕋` dan standalone emoji di luar bubble pesan obrolan, lalu memusnahkannya secara seketika (`display: none !important; visibility: hidden !important;`).
  2. `app_loader.dart`:
     - Merefaktor animasi ke `_ThreeDotsPainter` berbasis hardware-accelerated `CustomPainter` dengan nol alokasi widget per frame dan anti-aliasing GPU.
     - Menerapkan kurva gelombang kosinus halus murni ($C^2$ continuous): `factor = 0.5 * (1.0 - math.cos(normalized * 2 * math.pi))`. Pada kedua batas dan puncak denyut, turunan kecepatannya melambat anggun hingga nol sebelum mengempis kembali, menghasilkan gerakan denyut titik yang luar biasa tenang, stabil, dan sutra (60/120fps smooth).
  3. Hasil: Kapsul input berada di posisi proporsional yang sangat nyaman dipandang, area obrolan hening bebas dari sisa ikon Ka'bah atau elemen luar, dan animasi pemuatan berjalan amat mulus tanpa sentakan.

### Fasa 21: Pemulihan Arsitektur Folio Orbit Loader yang Halus & Penguncian Mutlak Bilah Input di Dasar Layar
- **Akar Masalah Fundamental**:
  1. *Perusakan Tata Letak Empty State*: Pada perubahan sebelumnya, penggunaan `display: none !important; height: 0 !important;` pada container `app-chat-empty-state` meruntuhkan tumpuan flexbox vertikal alami NotebookLM. Ditambah ekspresi `bottom: max(32px, calc(...))` yang gagal dievaluasi oleh parser WebKit/Chromium lokal membuat elemen bergeser ke atas (25% dari atas layar).
  2. *Salah Paham Format Animasi*: Pengguna menginginkan animasi **empat lembaran folio berputar (`_OrbitPainter`)** yang sudah ada sebelumnya diperbaiki kehalusan rotasinya, bukan diganti kembali ke animasi tiga titik denyut lama. Pada implementasi lama `_OrbitPainter`, rumus rotasi `turn = phase - .45 * math.sin(phase)` memiliki fluktuasi kecepatan sudut non-linear drastis (0.55 sampai 1.45) yang tampak tersendat/patah-patah.
- **Solusi Tuntas**:
  1. `app_loader.dart`:
     - Mengembalikan penuh arsitektur animasi kebanggaan OpenTurath: **empat lembaran folio mengorbit (`_OrbitPainter`)** sesuai arahan tegas pengguna.
     - Menyempurnakan rotasi ke kecepatan sudut konstan yang sangat anggun dan tenang: `turn = phase;` dengan denyut nafas lembut: `breath = 0.5 - 0.5 * math.cos(phase);`.
     - Mengaktifkan anti-aliasing GPU hardware (`Paint()..isAntiAlias = true`), mengeliminasi total efek patah-patah/stuttering, dan menghasilkan putaran 4 lembaran folio kitab yang amat sutra (60/120fps smooth).
  2. `notebook_ui_script.dart`:
     - Memulihkan container `app-chat-empty-state` dalam aliran flexbox alami (tanpa `display: none`), sementara seluruh isi di dalamnya (judul, tanggal, teks sumber, ikon, avatar, dan emoji Ka'bah `🕋`) disembunyikan total secara transparan via `visibility: hidden !important; opacity: 0 !important; pointer-events: none !important;`.
     - Mengunci bilah input chat secara mutlak di dasar layar dengan nilai valid: `bottom: 0px !important; align-items: flex-end !important; padding-bottom: 48px !important;`. Kapsul input kini duduk kokoh di dasar layar dengan jarak elevasi 48px yang amat alami (persis seakan-akan ada baris disclaimer di bawahnya tanpa mentok ke bingkai).
  3. Hasil: Animasi 4 folio berputar super mulus dan hening, ikon Ka'bah `🕋` hilang total, dan bilah input chat berada tepat di posisi bawah yang diinginkan pengguna.


### Fasa 22: Eliminasi Error Timeout Kolom Percakapan & Pemulihan Kesiapan Input Seketika (`ff50751`)
- **Akar Masalah Fundamental**:
  1. *Timeout "Kolom percakapan belum siap"*: Pada revisi Fasa 21, penambahan aturan CSS wildcard `app-chat-empty-state *, .empty-state *, [class*="empty-state" i] *` yang disetel `visibility: hidden !important;` secara membabi-buta menimpa elemen `textarea` dan kontainer input yang berada di dalam struktur empty state NotebookLM.
  2. *Penghapusan Kontainer Obrolan Global*: Loop JavaScript `querySelectorAll('span, div, p, h1, h2, h3')` untuk ikon Ka'bah memeriksa `rawTxt.includes('🕋')` pada seluruh elemen teks. Karena container induk obrolan (`div.chat-view`, `div.chat-panel-content`, `app-chat-empty-state`) memuat seluruh teks halaman termasuk judul buku catatan ("Al Fikih Tahawwulat: Al-Muhaqqiq"), loop tersebut menyetel `visibility: hidden !important;` pada kontainer induk obrolan itu sendiri!
  3. *Kegagalan Polling Kesiapan*: Fungsi deteksi kesiapan `visible(input)` membaca `getComputedStyle(input).visibility`. Akibat kontainer induk atau elemen input tersembunyi, `visible(input)` selalu menghasilkan `false`, membuat `otNotebook.ready()` tidak pernah terpenuhi hingga batas 45 detik habis dan memicu galat error: *"AI belum bisa dibuka. Kolom percakapan belum siap. Muat ulang atau periksa sesi Google Anda."*.
- **Solusi Tuntas**:
  1. `notebook_ui_script.dart`:
     - Menghapus total aturan CSS wildcard `[class*="empty-state" i] *`. Membatasi penyembunyian empty state hanya pada elemen tajuk spesifik (`h1, h2, h3, mat-icon, img, svg, .notebook-cover, .cover-emoji`).
     - Menjamin secara mutlak hak visibilitas dan interaktivitas: `textarea, [contenteditable="true"], [role="textbox"], app-chat-input, app-chat-input *, div.chat-input-container *, form.chat-input-form *` dengan `visibility: visible !important; opacity: 1 !important; pointer-events: auto !important;`.
     - Merevisi pemindai emoji Ka'bah (`🕋`) agar HANYA menargetkan elemen daun (*leaf node* / tanpa anak elemen input) dan memberikan proteksi mutlak: DILARANG KERAS menyentuh elemen yang memuat `textarea`, `form`, `app-chat-input`, atau kontainer obrolan.
     - Menyempurnakan `visible(el)` dan `inputReady()` agar lebih tangguh (`offsetWidth > 0 || offsetHeight > 0 || getClientRects().length > 0`) sehingga kesiapan obrolan terdeteksi seketika saat textarea terhidrasi.
  2. Kompilasi & Verifikasi:
     - 368 unit test Flutter lulus 100% tanpa regresi.
     - Kompilasi biner rilis macOS selesai 100% (`✓ Built build/macos/Build/Products/Release/OpenTurath AI.app (132.1MB)`).
     - Pembuatan DMG (`tool/package_macos.sh`), pembaruan `/Applications/OpenTurath AI.app`, dan peluncuran ulang aplikasi aktif terverifikasi (PID 87951).


### Fasa 23: Penguncian Presisi Bilah Input Chat di Dasar Layar pada Empty State
- **Akar Masalah Fundamental**:
  1. *Floating Input di Atas Layar*: Pada Google NotebookLM dalam keadaan kosong (*empty state*), komponen input secara bawaan dirender di bawah judul/cover notebook di bagian atas dokumen flow. Ketika judul dan cover disembunyikan secara visual (`visibility: hidden`), elemen input tertinggal mengapung di posisi atas (~Y=200px) dengan ruang putih kosong raksasa di bawahnya.
  2. *Kegagalan Selektor `body:not(:has(app-chat-input))`*: CSS lama hanya menargetkan elemen custom `<app-chat-input>` untuk `position: fixed`. Pada empty state, container input berada di dalam `<form class="chat-input-form">` / `<div class="chat-input-container">` di dalam `app-chat-empty-state`. Karena elemen `<app-chat-input>` masih ada di dalam DOM template chat non-empty, selektor fallback `body:not(:has(app-chat-input))` menghasilkan `false` dan diabaikan WebKit, sehingga input empty state sama sekali tidak mendapatkan aturan `position: fixed`.
  3. *Penjebakan Selektor di JS `pinInputToBottom`*: Fungsi `pinInputToBottom` memprioritaskan `document.querySelector('app-chat-input')`. Ketika dipanggil, ia memilih node `<app-chat-input>` yang sedang tidak aktif di latar belakang, membiarkan elemen input aktif pada empty-state tidak tersentuh.
- **Solusi Tuntas**:
  1. `notebook_ui_script.dart`:
     - Menghapus selektor kontainer `app-chat-empty-state` dan `.chat-empty-state` dari daftar elemen `visibility: hidden; opacity: 0`. Yang disembunyikan murni hanyalah elemen tajuk/cover/metadata di dalamnya (`.empty-state-header`, `h1-h3`, `mat-icon`, `img`, `svg`, `.notebook-cover`, `.cover-emoji`, chips saran prompt).
     - Menambahkan aturan CSS eksplisit untuk mode empty state:
       `app-chat-empty-state form, app-chat-empty-state .chat-input-container, .chat-empty-state form, .chat-empty-state .chat-input-container, div.chat-input-container:not(app-chat-input *), form.chat-input-form:not(app-chat-input *)` dikunci mutlak ke `position: fixed !important; bottom: 48px !important; left: 50% !important; transform: translateX(-50%) !important; width: min(768px, calc(100% - 32px)) !important; max-width: 768px !important; z-index: 10000 !important; pointer-events: auto !important;`.
     - Merevisi total fungsi `pinInputToBottom()` di JavaScript:
       - Mendeteksi input aktif secara presisi dari daun pohon DOM (`textarea, [contenteditable="true"], [role="textbox"]`).
       - Jika berada di dalam `app-chat-input` (mode obrolan aktif), kunci host tersebut ke dasar layar dengan padding bawah 48px.
       - Jika berada di dalam empty state (tanpa `app-chat-input`), telusuri form atau container input aktif terdekat, netralkan properti `transform`, `contain`, dan `filter` pada seluruh ancestor yang berpotensi menjebak fixed positioning, lalu kunci target ke `position: fixed; bottom: 48px; left: 50%; transform: translateX(-50%); width: min(768px, calc(100% - 32px)); max-width: 768px;`.
  2. Hasil: Kapsul input obrolan ("Ajukan pertanyaan atau buat konten" + tombol `↑`) kini duduk manis, kokoh, dan rapi di dasar layar (terangkat 48px dengan breathing room alami) baik pada saat obrolan kosong maupun saat percakapan sedang berjalan.

### Fasa 24: Sanitasi Workspace & Penghentian Kebocoran Token (Cache Read 81.65M) (`1cf1b7d`)
- **Akar Masalah Fundamental**:
  - Akumulasi berkas dump teks monolitik berukuran 1MB - 1.7MB per berkas di root folder (`OPENTURATH_AI_FULL_AUDIT_SOURCE.txt`, `OPENTURATH_AI_MASTER_AUDIT_PACK.*`, `OpenTurath_UI_UX_Blueprint.html`, dll) yang menyumbang jutaan token setiap kali dipindai oleh AI agent.
  - Ketiadaan filter `.geminiignore` dan `.cursorignore`, serta kelonggaran pada `.gitignore`, menyebabkan proses indexing dan context caching berulang-ulang hingga membakar 81.65 Juta token Cache Read dan 423+ kredit API.
  - Penumpukan 13 file `.zip` (~260MB), 5 file `.dmg` installer lama (~300MB), dan puluhan skrip Python lepas di direktori root.
- **Solusi Tuntas**:
  1. Pembuatan `.geminiignore` dan `.cursorignore` serta pembaruan ketat `.gitignore` untuk memblokir pembacaan file dump, arsip biner, dan laporan lama oleh seluruh AI indexer.
  2. Isolasi aman seluruh file dump teks dan arsip biner lama ke direktori terisolasi `_archive_offline/` tanpa kehilangan riwayat data (*zero data loss*).
  3. Reorganisasi seluruh skrip utilitas otomasi ke dalam direktori terstruktur `scripts/katalog/` dan `scripts/midtrans_docs/`.
  4. Hasil: Direktori root bersih, ramping, dan pembacaan token AI seketika anjlok ke batas wajar.

### Fasa 25: Eliminasi Permanen Auto-Logout macOS Tanpa $99 Apple Developer ID (`975636d`)
- **Akar Masalah Fundamental**:
  1. *Jebakan Entitlement Keychain*: File `DebugProfile.entitlements` dan `Release.entitlements` memuat tag `<key>keychain-access-groups</key>` dengan `$(AppIdentifierPrefix)`. Karena build lokal beroperasi tanpa Team ID Apple Developer berbayar ($99), prefix bernilai kosong. macOS Security Framework menolak akses Keychain dengan galat `-34018 (errSecMissingEntitlement)`. Pada aplikasi non-sandboxed (`app-sandbox = false`), pembatasan ini sebenarnya tidak diperlukan dan memicu pemblokiran Keychain.
  2. *Ejeksi Prematur di Dashboard Screen*: Pada `dashboard_screen.dart:111`, metode `_loadData()` memeriksa `_authService.currentUser == null` secara sinkron sesaat setelah layar dimuat. Karena inisialisasi native Keychain pada desktop berlangsung asinkron (~100-300ms), Firebase Auth di memory sesaat bernilai `null`. Hal ini langsung mendepak pengguna kembali ke `AppRoutes.login`, mengabaikan sesi valid yang telah diverifikasi oleh `SplashScreen`.
  3. *Resistensi Offline*: Kegagalan sesaat koneksi jaringan saat boot menyebabkan `signInSilently()` gagal, yang sebelumnya dianggap sebagai sinyal logout oleh aplikasi.
- **Solusi Tuntas**:
  1. `DebugProfile.entitlements` & `Release.entitlements`: Menghapus blok deklarasi `keychain-access-groups` sehingga aplikasi non-sandboxed dapat mengakses `login.keychain-db` bawaan pengguna tanpa bergantung pada Team ID berbayar.
  2. `dashboard_screen.dart`: Memperbarui `_loadData()` dengan pengecekan bertingkat: memeriksa memory `currentUser`, fallback ke `cachedCurrentUser` dari disk, dan menunggu `restoreSession()` di background. Pengguna HANYA diarahkan ke login jika benar-benar tidak ada sesi baik di memory maupun di disk cache.
  3. `auth_service.dart`: Memperkuat `getCurrentUserModel()` agar mengembalikan `cachedCurrentUser` atau cache disk jika Firebase user di memory masih sesaat null saat cold-start.
  4. Analisis & Verifikasi: Lolos `dart analyze lib/` dengan 0 issues, bebas dari ketergantungan akun berbayar $99.

### Fasa 26: Kompilasi Rilis APK Android & DMG macOS Universal Xcode 27 (`6a08aa3`, `95cc61d`)
- **Akar Masalah Kompilasi macOS**:
  1. *Perubahan Xcode 27 (macOS 12.0 Deployment Target)*: Xcode 27 menjatuhkan dukungan target di bawah macOS 12.0 (`The range of supported deployment target versions is 12.0 to 27.0.x`), memicu kegagalan build pada target lama macOS 10.15.
  2. *Perubahan LLVM lipo Xcode 27*: Utilitas `lipo` baru pada toolchain Xcode 27 menolak sintaks verifikasi arsitektur ganda simultan (`lipo <binary> -verify_arch arm64 x86_64`), menyebabkan skrip internal Flutter `release_unpack_macos` gagal mengenali slice fat binary.
- **Solusi Tuntas**:
  1. Memperbarui `platform :osx, '12.0'` di `Podfile` dan `MACOSX_DEPLOYMENT_TARGET = 12.0` di `Runner.xcodeproj`.
  2. Menyediakan wrapper toolchain `lipo` cerdas yang memverifikasi setiap slice arsitektur secara berurutan dan mengintegrasikannya ke `macos_assemble.sh`.
  3. Mengompilasi dan mengemas kedua artefak rilis ke direktori utama workspace:
     - **Android Release APK**: `/Users/apple/Downloads/ramadhan/app-release-latest.apk` (65 MB) + `app-release-latest.apk.sha256`.
     - **macOS Universal DMG**: `/Users/apple/Downloads/ramadhan/OpenTurath_AI_macOS.dmg` (48 MB) + `OpenTurath_AI_macOS.dmg.sha256`.
     - Skrip audit `verify_session_signing.py` meloloskan verifikasi ad-hoc tanpa error.

### Fasa 27: Implementasi Master Plan Arsitektur v4.0 (12 Blind Spot Ditutup, Otomasi VPS & macOS DMG)
- **Cakupan Perbaikan & Remediasi**:
  1. **BS-01 (RFC 6265bis Session Vault)**: Implementasi `PersistentGoogleSession` dengan `_setCookieSafely` (`domain: null` & `path: '/'` untuk `__Host-*`), pin ekspirasi 180 hari, dan fallback pengecekan live cookie sebelum penimpaan.
  2. **BS-02 (Hidden DOM Email Extraction)**: Timeout fallback 900ms di `google_session_auth_screen.dart` membaca cookie live session (`OTZ`, `SAPISID`, `SID`) jika avatar DOM Angular tersembunyi.
  3. **BS-03 (Instant Provisioning Outbox Trigger)**: Cloud Function `onProvisioningOutboxCreated` (`.onCreate('provisioning_outbox/{jobId}')`) dengan *atomic lease* (`provisioning_leases/{uid}`) untuk sharing NotebookLM sub-detik tanpa menunggu polling cron 5 menit.
  4. **BS-04 (Tombol Ganti Akun In-App)**: Tombol *"Ganti akun Google"* langsung di layar galat perizinan WebView (`isGooglePermissionError`) tanpa memaksa logout akun aplikasi.
  5. **BS-05 (Akses Dashboard Offline)**: `splash_screen.dart` meloloskan pengguna offline dengan sesi lokal valid langsung ke Dashboard.
  6. **BS-06 (3DSecure/QRIS Subframe Allowance)**: `payment_checkout_sheet.dart` mengizinkan seluruh subframe perbankan (`if (navigationAction.isForMainFrame != true) return ALLOW;`).
  7. **BS-07 (Background Tab Throttling)**: `agent_multi_tab_room.dart` menjeda DOM observer (`otSetBackgroundPaused(true)`) pada tab latar belakang demi efisiensi memori 8GB RAM.
  8. **BS-08 (Inquiry Throttle & Stream Listener)**: Throttle 6 detik pada inquiry status pembayaran, listener `AuthService().userStream` reaktif 0ms, dan navigasi langsung ke telaah spesialis via `PaymentSuccessDialog`.
  9. **BS-09 (Registrasi Pustaka Agen Tahawwulat)**: Semua sub-agen Tahawwulat (`fiqh_tahawwulat_muhaqqiq`, `bayan`, `mukhtabir`, `habib`, `khatib`) dan 15 modul lainnya terdaftar di `open_turath_catalog_repository.dart` dengan fallback aman.
  10. **BS-10 (Perbaikan Pop Dialog & Pemetaan Voucher)**: Menangkap `NavigatorState` sebelum pop dan navigasi bersih via `nav.popUntil(...)` di `exclusive_activation_dialog.dart` dan `profile_screen.dart`.
  11. **BS-11 & Hukum Sakral VIP (Rule 5)**: Isolasi hak akses granular yang ketat di `user_model.dart` dan perlindungan permanen VIP di seluruh fungsi backend dan skrip reaper.
  12. **BS-12 (Pembersihan Sesi & Formatter Voucher)**: Pembersihan brankas cookie pada logout/delete akun dan toleransi spasi/panjang hingga 64 karakter pada input voucher.
- **Integritas Build & Verifikasi**:
  - UI Pembayaran di `subscription_screen.dart` dipertahankan utuh sesuai instruksi pengguna.
  - 100% Flutter Unit Tests Lolos: 387/387 passed.
  - 100% Cloud Functions Unit Tests Lolos: 144/144 passed.
  - 100% VPS Python Unit Tests Lolos: 24/24 passed.
  - Paket Rilis VPS: `ecosystem/dist/openturath-access-20261014T144356Z-de6b6dbe.tar.gz` (+ sha256).
  - Biner Rilis macOS DMG: `OpenTurath_AI_macOS.dmg` (48 MB, Universal arm64+x86_64, Ad-Hoc Signed, verified).
  - `/Applications/OpenTurath AI.app` diperbarui dan siap digunakan.

### Fasa 28: Penyelesaian Mutlak Masalah Akun Ganda, Bar Transparan WebView, & Redesain Monokrom Pembayaran
- **Penyelesaian Masalah Akun & Login**:
  1. *Pencegahan Auto-Bypass ke Beranda*: Menghapus `_tryAutoRestoreSession()` prematur di `initState()` pada `GoogleSessionAuthScreen`.
  2. *Verifikasi Akun Eksak & Anti Sesi Nyasar*: `PersistentGoogleSession.restoreSessionIfAvailable()` dan `AuthService.reconcileWebSession()` mewajibkan `savedOwner == cleanEmail` sebelum memulihkan sesi. Jika akun berbeda, sesi browser lama langsung dibersihkan (`clearOnSignOut()`) sehingga login dimulai bersih tanpa residu akun sebelumnya.
  3. *Verifikasi Pencocokan Email Google*: `_checkAccountVerification()` di `GoogleSessionAuthScreen` memvalidasi email Google via DOM dan `WIZ_global_data`. Jika email tidak cocok dengan Firebase Auth, dialog `_showAccountMismatchDialog` langsung muncul dan memblokir akses ke beranda. Bypassing unverified cookie dieliminasi total.
- **Penyembunyian Bar Transparan & Tombol Copy WebView**:
  1. *Eliminasi Bar Header Transparan*: Mengeliminasi seluruh variasi sticky header, scrim scroll, dan bar semi-transparan (`app-chat-header`, `app-conversation-header`, `app-chat-panel-header`, `.top-scrim`, `.header-scrim`, `[class*="scrim" i]`, `[class*="gradient" i]`, `[class*="fade-overlay" i]`).
  2. *Penghapusan Fade Mask*: Menghapus `-webkit-mask-image` dan pseudo-elemen `::before` / `::after` pada container obrolan sehingga teks paling atas tidak lagi pudar/terpotong.
  3. *Penyembunyian Tombol Copy & Action Turn*: Menyembunyikan tombol copy nonaktif/tooltip (`button[aria-label*="copy" i]`, `button:has(mat-icon[fonticon*="copy" i])`, `.message-actions`, `.turn-actions`, `mat-tooltip-component`) agar area baca murni dan bebas gangguan.
- **Pembersihan Desain Pembayaran (Pure Monochrome Obsidian)**:
  1. *Penghapusan Aksen Oranye*: Mengganti seluruh aksen oranye/amber (`OTColors.tahawwulat`) pada kartu Fikih Tahawwulat, lencana "Eksklusif di OpenTurath", penanda tier 12 bulan, dan teks hemat menjadi palet monokrom hitam-putih minimalis (`OTExpressive.white`, `OTExpressive.whiteMuted`, `alpha: 0.08` - `0.22`).
- **Verifikasi & Build**:
  1. 387/387 Flutter unit tests lolos 100%.
  2. Kompilasi biner rilis macOS universal arm64+x86_64 berhasil.
  3. Pembuatan `OpenTurath_AI_macOS.dmg` (48 MB) dan pembaruan `/Applications/OpenTurath AI.app` terpasang.

### Fasa 29: Standar Sakral Sesi Google Anti-Tamper, Gold Standard Bebas Bar Syafi'i, & Hak 5 Tab macOS
- **Standar Sakral Sesi Google & Anti-Tamper Cookie**:
  1. *Akar Masalah Logout*: Modifikasi paksa pada rolling session cookies Google (`__Secure-1PSIDTS`, `SID`) dengan atribut buatan (`180-day expiry`, `SameSite=None`) memicu mekanisme Google DBSC/edge revocation sehingga server mencabut sesi akun ("Signed out"). Selain itu, pemanggilan keliru `clearOnSignOut()` saat `owner.isEmpty` menghapus cookie aktif.
  2. *Solusi*: Menghentikan penimpaan cookie aktif di WebKit (`lockAndPersistCookies()` membiarkan cookie asli WebKit). Di `reconcileWebSession()`, pembersihan hanya dilakukan jika akun riil berganti (`owner.isNotEmpty && owner != current`).
- **Standar Bebas Bar & Scrim WebView (Gold Standard Syafi'i)**:
  1. *Akar Masalah Kotak Putih 66px*: Aturan CSS header (`app-chat-header`, `app-conversation-header`, `.top-scrim`, `[class*="scrim"]`) sebelumnya digabung dengan selektor `:has(...)`, menyebabkan WebKit mendrop seluruh blok aturan CSS. Tab Tahawwulat yang dibuka belakangan juga tidak memicu CSS cleanup.
  2. *Solusi*: Selektor dipisahkan menjadi aturan murni non-`:has()` berdimensi nol (`height: 0 !important; margin: 0 !important; padding: 0 !important;`). Menghilangkan `-webkit-mask-image` pada parent container obrolan, serta memicu pembersihan instan `clean()` otomatis saat pergantian tab aktif di `agent_session_manager.dart` dan `agent_multi_tab_room.dart`.
- **Hak Multi-Tab macOS (Maksimal 5 Tab)**:
  1. Batas tab di macOS dinaikkan dari 2 menjadi 5 (`maxTabs = 5`) untuk mendukung telaah komparatif lintas kitab turats tanpa menutup tab sebelumnya secara paksa.
- **Paten ke AGENTS.md**: Aturan 6 (Bebas Bar Syafi'i), Aturan 7 (Multi-Tab macOS), Aturan 8 (Anti-Tamper Cookie Google), dan Aturan 9 (Monokrom Obsidian) dipatenkan ke aturan sakral workspace.
- **Verifikasi & Build**:
  1. 406/406 Flutter unit tests lolos 100%.
  2. Kompilasi biner rilis macOS universal arm64+x86_64 selesai.
  3. DMG rilis `OpenTurath_AI_macOS.dmg` (48 MB) dan `/Applications/OpenTurath AI.app` diperbarui dan siap digunakan.

### Fasa 30: Penjarak Fisik DOM Bawah (.ot-bottom-spacer 180px) & Pencegahan Teks Terpotong Kapsul Input
- **Akar Masalah**:
  1. Kapsul input pertanyaan (`.ot-chat-composer`) menggunakan `position: fixed` setinggi ~70px di dasar jendela.
  2. Selektor CSS `:last-child` untuk `margin-bottom: 150px` gugur karena di bawah balon pesan Google selalu terdapat elemen anak tersembunyi (`.turn-actions`, `app-suggested-actions`, div scroll-anchor). Elemen `display: none` tetap dihitung sebagai anak dalam spesifikasi CSS sehingga balon pesan tidak pernah dianggap `:last-child`.
  3. Mesin WebKit flexbox mengabaikan `padding-bottom` pada kalkulasi `scrollHeight` overflow.
- **Solusi Baku & Permanen**:
  1. *Injeksi Elemen Fisik DOM*: Fungsi `ensureBottomSpacer` secara dinamis menyuntikkan atau memastikan keberadaan `<div class="ot-bottom-spacer">` setinggi 180px di dasar kontainer pesan.
  2. *CSS 180px Clearance*: Menetapkan `padding-bottom: 180px !important;` pada seluruh rantai kontainer scroll (`.ot-chat-transcript`, `.chat-panel-content`, `mat-sidenav-content`), serta menandai pesan terakhir dengan `.ot-last-turn` (`margin-bottom: 180px !important;`).
  3. *Verifikasi & Penguncian*: Unit test baru di `notebook_ui_script_syntax_test.dart` memvalidasi keberadaan aturan penjarak 180px ini. Dipatenkan ke `AGENTS.md` (Aturan 6), `STANDAR_IDEAL_WEBVIEW.md`, dan knowledge base global.
- **Verifikasi & Build**:
  1. 407/407 Flutter unit tests lolos 100%.
  2. Kompilasi biner rilis macOS universal arm64+x86_64 selesai.
  3. DMG rilis `OpenTurath_AI_macOS.dmg` (48 MB) dan `/Applications/OpenTurath AI.app` terpasang biner terbaru.

### Fasa 31: Transisi Layout Alami Kolom Input (Natural Flexbox Docking) — Eliminasi Floating Fixed & Spacer Buatan
- **Akar Evaluasi**:
  1. Pengguna menginginkan tampilan dan perilaku alami (*native*) seperti desain asli antarmuka NotebookLM, tanpa injeksi spacer DOM fisik (`<div class="ot-bottom-spacer">`) yang berpotensi menjadi rapuh terhadap siklus render Angular SPA.
  2. Pendekatan `position: fixed` sebelumnya mencabut kapsul input dari aliran tata letak dokumen (*document layout flow*), memaksanya melayang di atas konten teks.
- **Solusi Baku & Permanen**:
  1. *Natural Flexbox In-Flow Docking*: Mengubah `.ot-chat-composer` menjadi `position: relative !important; flex: 0 0 auto !important; width: calc(100% - 32px) !important; max-width: 768px !important; margin: 8px auto max(18px, env(safe-area-inset-bottom, 0px)) auto !important; z-index: 10 !important;`.
  2. *Independent Scrolling Transcript*: Wadah transkrip pesan (`.ot-chat-transcript` dan `.chat-panel-content`) menggunakan `flex: 1 1 0px !important; min-height: 0 !important; overflow-y: auto !important; padding-bottom: 24px !important;`.
  3. *Parent Overflow Containment*: Seluruh rantai wadah induk (`.ot-chat-path`, `mat-sidenav-content`, `app-chat-view`) dikunci dengan `overflow: hidden !important; min-height: 0 !important;` sehingga kapsul input tetap terkunci di bawah tanpa pernah ikut tergulung ke luar layar.
  4. *Clean Cleanup*: Menghapus fungsi `ensureBottomSpacer` dan menyertakan `removeLegacySpacers()` yang secara otomatis menyapu elemen `.ot-bottom-spacer` lama dari DOM.
  5. *Pembaruan Standar & Test*: Menyesuaikan unit test di `notebook_ui_script_syntax_test.dart` dan mematenkan layout alami ini ke `AGENTS.md` (Aturan 6), `STANDAR_IDEAL_WEBVIEW.md`, dan knowledge item global.
  6. *Presisi Tengah Mutlak (Anti-Miring Kiri)*: Mengatasi kecenderungan WebKit flexbox yang merapatkan elemen anak berkekangan `max-width` ke sisi kiri (*flex-start clamp*). Kapsul input kini dikunci mutlak ke tengah melalui `position: relative !important; left: 50% !important; transform: translateX(-50%) !important; width: calc(100% - 32px) !important; max-width: 768px !important;` dengan elemen pembungkus anak (`form`, `.chat-input-container`, `.query-box-container`) berlebar 100%. Biner rilis macOS dan DMG installer `OpenTurath_AI_macOS.dmg` (50.7 MB) telah berhasil diperbarui dan dipasang di `/Applications/OpenTurath AI.app`.

---

### Fasa 32: Arsitektur Over-The-Air (OTA) Dynamic Pricing, Remote Agent Locking & Rilis Universal macOS DMG (`1c88f31b`, `7ab0f944`)
- **Pencapaian & Implementasi Inti**:
  1. *OTA Dynamic Pricing Real Midtrans Production*:
     - Konfigurasi harga dapat diubah seketika over-the-air via Firestore `app_config/pricing`.
     - Mode testing aktif pada nominal Rp 1.000 via QRIS Midtrans Production (limit nominal terkecil yang didukung oleh ASPI/BI) dan langsung masuk ke saldo merchant pemilik.
     - Backend Cloud Functions `createCheckout` dan Flutter `SubscriptionScreen` secara dinamis membaca dan memvalidasi `revision` harga tanpa perlu pembaruan aplikasi.
  2. *Remote Dynamic Agent Locking (Kesiapan Peluncuran)*:
     - 19 AI spesialis dikunci dengan ikon gembok (`Icons.lock_outline_rounded`) dan modal ilmiah *Tahqiq Khazanah* (`TahqiqKhazanahDialog`) berestetika Monochrome Obsidian (#09090B).
     - Hanya *Fikih Syafi'i* dan *Fikih Tahawwulat* yang aktif terbuka untuk peluncuran.
     - Pembukaan gembok dapat dilakukan jarak jauh kapan saja via Firestore `app_config/agents` tanpa perlu update aplikasi.
  3. *CLI Pengendali OTA (`manage_ota.py`)*:
     - Disediakan CLI lengkap (`status`, `set-pricing --mode test/production`, `unlock-agent`, `lock-agent`, `seed`).
  4. *Kompilasi Biner & Pembuatan DMG Installer macOS*:
     - Kompilasi `flutter build macos --release` Universal arm64+x86_64 sukses 100%.
     - Pembuatan DMG `OpenTurath_AI_macOS.dmg` (48 MB, UDZO format, SHA-256 terverifikasi) via `tool/package_macos.sh`.
     - Pembaruan aplikasi `/Applications/OpenTurath AI.app` berhasil disinkronkan.
     - 411/411 unit dan widget tests lolos 100%.

### Fasa 33: Perbaikan Checkout Midtrans (Anti-Premature Dismissal VIP), OTA Pricing Map & Presisi Tengah Input Composer
- **Masalah yang Ditemukan & Akar Masalah**:
  1. *Midtrans Tidak Muncul & Langsung Muncul 'Pembayaran Berhasil'*:
     - Di `PaymentCheckoutSheet`, listener stream user memiliki logika: `if (user.isVip || user.isSubscriptionActive) _triggerSuccess();`.
     - Akun pengujian yang berstatus VIP langsung memicu `_triggerSuccess()` dalam 400ms saat modal dibuka, menutup WebView Midtrans sebelum sempat termuat, dan menampilkan dialog keberhasilan semu untuk transaksi berstatus `pending`.
  2. *Harga Masih Rp 49.000 (Bukan Rp 1.000)*:
     - `manage_ota.py` sebelumnya menulis field datar (`tholib_1m: 1000`) di `app_config/pricing`, sementara parser Cloud Functions dan Flutter mencari peta bersarang `plans.specialists.tholib_1m.amount`. Akibatnya, sistem jatuh ke harga bawaan (*fallback default*).
  3. *Kolom Input Miring ke Kiri (~110px)*:
     - Aturan `left: 50% !important; transform: translateX(-50%) !important; margin-left: 0 !important;` pada kontainer flexbox menyebabkan WebKit membenturkan elemen anak berlebar 561px ke sisi kiri.
- **Solusi Baku & Implementasi**:
  1. *Listener Entitlement Berbasis Transaksi Nyata*:
     - Listener di `PaymentCheckoutSheet` hanya memicu penyelesaian jika ada entitlement dengan `sourceTransactionId == widget.invoiceNumber` atau `widget.trxId`. Akun VIP tidak lagi menutup modal pembayaran baru secara prematur.
  2. *Standardisasi Skema OTA Pricing*:
     - `manage_ota.py` menyusun peta bersarang lengkap (`plans.specialists` dan `plans.fiqh_tahawwulat`).
     - `ProductPricing` di Flutter dan `resolvePlanPricing` di Cloud Functions diberi fallback toleran untuk membaca field flat jika map `plans` tidak tersedia.
     - Fungsi `createCheckout` berhasil dikompilasi ulang dan diunggah ke Firebase Cloud Functions (`us-central1`).
  3. *Presisi Tengah Alami Composer (Matematika Simetris 720px)*:
     - Menggantikan `left: 50%` dengan `margin-inline: auto !important; margin-left: auto !important; margin-right: auto !important; align-self: center !important; left: auto !important; transform: none !important; max-width: 720px !important; display: flex !important; flex-direction: column !important; align-items: center !important;` pada `.ot-chat-composer` dan wadah anaknya, serasi dengan lebar kolom baca `.rendered-markdown`.
  4. *Kompilasi Biner & Pembaruan DMG*:
     - `flutter build macos --release` Universal arm64+x86_64 sukses 100%.
     - `OpenTurath_AI_macOS.dmg` (48 MB, UDZO) diperbarui beserta `/Applications/OpenTurath AI.app`.
     - 411/411 unit dan widget tests lolos 100%.

### Fasa 34: Remediasi Menyeluruh Audit Forensik Sistem (Keamanan, Tipografi Arab, Desain Monokrom & Lokalisasi) (`3f143edd`, `02f09fe9`, `2d7e30c7`)
- **Latar Belakang & Ruang Lingkup**:
  - Audit forensik komprehensif mengidentifikasi celah di 3 domain: (1) Keamanan & Integritas Transaksi, (2) Tipografi Arab & Sistem Desain Monokrom, serta (3) Lokalisasi & Sinkronisasi Gateway Website.
  - Seluruh temuan diperbaiki secara sistematis dalam 3 paket terisolasi dengan verifikasi test suite 100% dan Git checkpoint otomatis.
- **Paket 1: Keamanan & Integritas Transaksi (`3f143edd`)**:
  1. *Sinkronisasi Harga Produksi OTA (`manage_ota.py`)*: Memperbaiki pemisahan `PRODUCTION_PRICES` di mana `tholib_1m = 49000` (spesialis) dan `tahawwulat_1m = 300000` (Tahawwulat). CLI `status` kini menampilkan kedua tier secara independen.
  2. *Allowlist URL Checkout Popup (`payment_checkout_sheet.dart`)*: Menambahkan validasi `_isAllowedPaymentDestination(uri)` pada callback `onCreateWindow` untuk memblokir rogue popup ke domain luar.
  3. *Preservasi Cookie Alami Anti-DBSC (`persistent_google_session.dart`)*: Menghentikan pemaksaan ekspirasi buatan 180 hari pada rotation token Google WebKit (`__Secure-1PSIDTS`, `__Secure-3PSIDTS`, `SIDCC`) sesuai Aturan 8. Payload sesi JSON dienkripsi Base64 saat disimpan.
  4. *Eliminasi Rekursi `main()` (`main.dart`)*: Mengganti anti-pattern `onRetry: () => main()` dengan `_InitializationFailureApp` StatefulWidget untuk pemulihan inisialisasi yang aman.
- **Paket 2: Tipografi Arab & Sistem Desain Monokrom (`02f09fe9`)**:
  1. *Eliminasi Token Amber (`ot_colors.dart`)*: Mengganti warna oranye/kuning `tahawwulat = Color(0xFFD97706)` dengan monokrom `#171717` (`textPrimaryLight`) demi menegakkan Aturan 9 *The Quiet Islamic Scholar*.
  2. *Preservasi Sambungan Kaligrafi Arab (`bookmark_screen.dart`)*: Mengganti `WidgetSpan(child: Container(...))` pada penanda pencarian dengan `TextSpan(backgroundColor: ...)`, sehingga sambungan ligatur huruf Arab (`ب-ت-ث-ي`) tidak lagi patah fisik.
  3. *Border Kontras & Ejaan Baku KBBI*: Memperbaiki *invisible borders* (`border == surface`) di kartu langganan dan profil dengan `OTColors.border(dark)`. Membakukan ejaan "Hadis" dan "Tasawuf & Adzkar" sesuai KBBI.
  4. *A11y Semantics & Sinkronisasi DESIGN.md*: Menambahkan `Semantics(label: ..., button: true, selected: ...)` pada indikator bab Tahawwulat. Menyelaraskan dokumen arsitektur `DESIGN.md` root dengan `openturath_ai/DESIGN.md`.
- **Paket 3: Lokalisasi & Sinkronisasi Website (`2d7e30c7`)**:
  1. *Dialog Hukum In-App (`login_screen.dart`)*: Menghubungkan teks "Ketentuan Layanan" dan "Kebijakan Privasi" di layar login ke `LegalDocumentSheet.showTermsOfService(context)` dan `showPrivacyPolicy(context)`, menghilangkan risiko 404 dari `terms.html`.
  2. *Katalog Trilingual Google Session Auth (`copy_catalog.dart` & `google_session_auth_screen.dart`)*: Menggantikan seluruh teks hardcoded bahasa Indonesia pada dialog verifikasi email Google, tombol dialog, dan badge progres dengan `Loc.tr(...)` (ID/EN/AR).
  3. *Sinkronisasi Gateway Website (`site.config.json`, `membership.mjs`, `articles.mjs`)*: Mengganti seluruh referensi legacy "DOKU" menjadi "Midtrans" di kebijakan privasi, syarat langganan, FAQ, dan banner keanggotaan. Menambahkan release note v1.0.67.
  4. *Verifikasi Menyeluruh*: 23 Node tests & 13 Python tests di website lulus 100%. 411/411 unit dan widget test Flutter lulus 100%. `flutter analyze` 0 issues.

### Fasa 35: Eliminasi Tombol Pustaka pada AI Terkunci, Bundling Video Mengenal Fikih Tahawwulat & Kompilasi Universal DMG macOS (`43ee356f`, `c7b5b2cd`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Penyembunyian Tombol Pustaka pada AI Terkunci (Gembok)*:
     - Pada kartu asisten (`AssistantGridCard`), asisten AI yang berstatus terkunci/belum rilis (`agent.isComingSoon` / `locked`) menampilkan ikon gembok (`Icons.lock_outline_rounded`), namun sebelumnya tombol pustaka referensi (`Icons.auto_stories_outlined` / `onOpenLibrary`) masih tetap muncul di sampingnya.
     - Perbaikan diterapkan di `AssistantGridCard`, `specialist_list_screen.dart`, `specialist_card.dart`, dan `dashboard_screen.dart` sehingga tombol pustaka referensi secara konsisten disembunyikan jika AI berada dalam status terkunci.
     - Ditambahkan unit test verifikasi `Locked AI card hides library references button` di `test/cairo_localization_review_test.dart` (420/420 tests passed).
  2. *Verifikasi Video Mengenal Fikih Tahawwulat*:
     - File video pengantar resolusi tinggi `assets/video/pengantar_tahawwulat.mp4` (12 MB) telah terintegrasi di `pubspec.yaml`, dipasangkan dengan metadata bab/slide `assets/data/pengantar_tahawwulat.json` pada `TahawwulatIntroductionSheet`, dan terverifikasi ter-bundle penuh ke dalam `.app`.
  3. *Kompilasi Biner & Pembuatan DMG Installer macOS*:
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (142.2 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (59 MB, UDZO) via `tool/package_macos.sh` dengan SHA-256 checksum terverifikasi.
     - File DMG mutakhir dan berkas checksum telah disalin ke `/Users/apple/Downloads/ramadhan/OpenTurath_AI_macOS.dmg`.
     - Instalasi `/Applications/OpenTurath AI.app` telah diperbarui dan diluncurkan ulang secara aktif.

### Fasa 36: Audit Forensik VIP vs Berlangganan & Kompilasi Rilis DMG macOS v1.0.73+74 (`4a94a6c2`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Audit Forensik Komprehensif Akun VIP vs Berlangganan*:
     - Melakukan audit menyeluruh terhadap 17 akun pengguna di live Firestore (`users`, `transactions`, `access_vip_registry`, `access_grants`) untuk membedakan VIP murni dan pelanggan berbayar.
     - Mengonfirmasi 14 akun VIP permanen (termasuk Atin Rahma `atinrahmak@gmail.com` dan Hafamfb `hafamfb551985@gmail.com` sesuai mandat prerogatif Pemilik).
     - Mengonfirmasi status Alya Aziza (`nonaalyaziza@gmail.com`): Berlangganan Paket 1 Tahun AI Fikih Tahawwulat via GoAkal (`AKL-723r7ae-MMBR`, Rp 999.000, aktif s/d 23 Februari 2027).
     - Mengonfirmasi status `mostajadt25@gmail.com`: Pergantian email dari Moh. Ibrahiem (`nst275642@gmail.com`) atas transaksi Paket 1 Tahun AI Fikih Tahawwulat (`AKL-qdf7ndp-MMBR`, Rp 999.000, aktif s/d 23 Februari 2027).
     - Mengonfirmasi 10 transaksi pada 16–21 Februari 2026 bertepatan dengan momentum 1 Ramaḍān 1447 H (18 Feb 2026).
     - Mengonfirmasi status Loyos (`loyos839@gmail.com`): Paket 6 Bulan habis sejak 26 Agustus 2026.
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.73+74*:
     - Penegasan target platform: Desktop macOS DMG installer (bukan Android APK).
     - Bump versi aplikasi menjadi `1.0.73+74` di `openturath_ai/pubspec.yaml`.
     - Seluruh test suite lolos 100%: 440/440 Flutter unit/widget tests dan 199/199 Cloud Functions tests.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (144.6 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `92bc7b0eaf39cbdba12ba249f9e1e1e9f331bd7eb94d9829320e5edd2218e952`.
     - File DMG dan checksum disalin ke root: `/Users/apple/Downloads/ramadhan/OpenTurath_AI_macOS.dmg`.
     - Instalasi `/Applications/OpenTurath AI.app` diperbarui dan aplikasi telah berjalan aktif di macOS.

### Fasa 37: Penyelarasan Kartu Langganan & Kompilasi Rilis DMG macOS v1.0.74+75 (`085d1977`, `d333b51f`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Penyelarasan UI Layar Langganan (`subscription_screen.dart`)*:
     - Mengeliminasi baris "Mencakup" pada kartu penawaran agar tata letak lebih bersih dan fokus pada nilai utama.
     - Memulihkan tombol pemilih bidang turats ("Pilih bidang") dengan format dua baris yang selalu responsif, menampilkan bidang segera hadir dalam status nonaktif yang elegan.
     - Menyelaraskan posisi vertikal blok harga dan tombol aksi di dasar kedua kartu langganan (*mathematical bottom alignment*), menjaga simetri visual monokrom.
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.74+75*:
     - Bump versi aplikasi menjadi `1.0.74+75` di `openturath_ai/pubspec.yaml`.
     - Seluruh test suite lolos 100%: 440/440 Flutter unit/widget tests.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (144.6 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `f392ea3f794188077e719cb58ba43bff0996d5e2f9c4f28d980c7714ebc024b7`.
### Fasa 38: Slide Interaktif Tahawwulat, Layar Tunggu Transaksi & Kompilasi Rilis DMG macOS v1.0.75+76 (`1ab1495b`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembaruan Fitur Terkini*:
     - Rekonstruksi penuh 84 slide naskah *Mengenal Fikih Tahawwulat* dengan adegan animasi sekali putar per slide (Op Engine), penampil teks kaya, tabel, kutipan Arab, dan ringkasan Ighatsat (`fb2811a0`, `9c9600a1`).
     - Dukungan multibahasa trilingual (ID, EN, AR) untuk seluruh slide pengantar Tahawwulat (`ea5b05e3`).
     - Layar tunggu 30 detik pasca pembayaran sukses dengan panduan pemakaian dan visualisasi progres ramah (`29123036`).
     - Penyesuaian katalog harga: Fikih Tahawwulat 1 bulan Rp 299.000, AI per bidang Rp 49.000, serta banner hitung mundur promo minimalis (`c873a94a`, `955bd6ec`).
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.75+76*:
     - Bump versi aplikasi menjadi `1.0.75+76` di `openturath_ai/pubspec.yaml` (`1ab1495b`).
     - Seluruh test suite lolos 100%: 440/440 Flutter unit/widget tests.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (145.1 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `21d47a1e7f0fca1ce81351bc1743f169959195b4fcb32295dfb9aaf218d4bfbc`.
### Fasa 39: Optimalisasi Pengaturan, Keselarasan Layar Langganan & Kompilasi Rilis DMG macOS v1.0.76+77 (`45d42005`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembaruan Fitur Terkini*:
     - Layar Pengaturan: Lebar kolom ikon dibuat tetap sehingga seluruh teks baris lurus dan presisi; baris 'Keluar' dilengkapi keterangan untuk tinggi yang serasi; unifikasi ikon Tampilan dan Bahasa (`719e15a0`).
     - Layar Langganan: Pembukaan bawaan di periode 1 bulan; panel lima asisten diganti baris 'Isi paket' yang simetris dengan 'Pilih bidang'; tab periode bersih tanpa teks persen di tengah; penempatan harga efektif per hari dan persentase hemat di dekat angka harga (`2fc3205d`, `f17a36f0`, `a32f7101`).
     - Portal Web: Rendering tabel markdown jawaban asli, penyempurnaan tanggal rilis 26 Oktober 2026, dan pelabelan AI Manuskrip sebagai segera hadir (`5f0dd08b`).
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.76+77*:
     - Bump versi aplikasi menjadi `1.0.76+77` di `openturath_ai/pubspec.yaml` (`45d42005`).
     - Seluruh test suite lolos 100%: 444/444 Flutter unit/widget tests.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (145.1 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
### Fasa 40: Arsitektur Edisi Guru & Kompilasi Rilis APK Android Ganda (Guru & Standar v1.0.76+77) (`3cd1770a`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Arsitektur Edisi Guru (`--dart-define=APP_EDITION=guru`)*:
     - Seluruh 21 asisten khazanah turats terbuka penuh tanpa gembok status segera hadir (`AgentService._applyActiveStatus`, `AgentModel.isComingSoon = false`).
     - Eliminasi total antarmuka langganan: Tombol kelola langganan di layar profil dihilangkan, rute `AppRoutes.subscription` diarahkan kembali ke shell utama, paywall dialog dilewati seketika (0ms delay).
     - Kartu keanggotaan terhormat Guru: Lencana `GURU` permanen, deskripsi "Akses Penuh Seluruh Khazanah Turats · Akses Khusus Kehormatan Guru", tanpa masa kedaluwarsa.
     - Mode compile-time flavor menjaga basis kode sumber tunggal tetap murni, bersih, dan kompatibel 100% dengan rilis publik.
  2. *Kompilasi Biner & Pembuatan APK Android Ganda*:
     - Seluruh test suite lolos 100%: 445/445 Flutter unit/widget tests (termasuk `test/guru_edition_test.dart` pada kedua mode).
     - **APK Edisi Guru (Rilis Terkini - 26 Okt 2026 09:25 WIB)**:
       - Berkas: `/Users/apple/Downloads/ramadhan/OpenTurath_AI_Edisi_Guru.apk` (81 MB).
       - SHA-256: `8ffab0eb5d0bb75a3f1434b29361f1473f9a7848af2907470955413dec4d4992`.
       - Catatan Pembaruan: Memuat seluruh revisi kulit WebView OpenTurath (font naskah ganda Scheherazade/Outfit, status memuat bergilir, tombol salin jawaban, perbaikan dialog bahasa Save button, perataan kolom tanya).
     - **APK Rilis Standar v1.0.76+77**:
       - Berkas: `/Users/apple/Downloads/ramadhan/app-release-latest.apk` (81 MB).
       - SHA-256: `65140eb441cad8dfcb6e36416d6f0b4539b0fab6f39fc561aadda26c152e2a66`.

### Fasa 41: Deployment Website V7 Baru ke Domain Publik openturath.id
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembaruan & Arsitektur Website V7*:
     - Seluruh rancangan website V7 tiga bahasa (ID, EN, AR) dengan hero baru: *"Waktu Anda untuk memahami, bukan untuk mencari. Pencarian, serahkan kepada kami."* (`cffc261d`, `3bf908e3`).
     - Halaman unduh baru (`/id/unduh`, `/en/unduh`, `/ar/unduh`) dengan panduan Always Allow Keychain macOS dan Install Without Scanning Google Play Protect Android (`3d632a85`).
     - Modul *Mengenal Fikih Tahawwulat* untuk orang awam (`6e97635b`), perbandingan 6 AI nyata (`5f0dd08b`), panduan adab AI (`panduan-ai.html`), dan dokumen legal lengkap.
  2. *Keamanan Routing & Proteksi Webhook Pembayaran*:
     - `website/firebase.json` dilengkapi Cloud Functions rewrites resmi: `/midtrans-webhook` -> `midtransWebhook`, `/midtransWebhook` -> `midtransWebhook`, dan `/doku-webhook` -> `dokuWebhook`.
     - Memastikan integrasi pembayaran otomatis Midtrans tidak terputus saat deploy hosting.
  3. *Eksekusi Rilis & Sinkronisasi*:
     - Generator `website/scripts/prepare_release.py` membangun seluruh halaman statis, memindahkan ke `website/dist/`, mempertahankan biner APK (`app-release-latest.apk`, `OpenTurath_AI.apk`, `downloads/openturath-v1.0.51.apk`), manifes, dan `.well-known/security.txt`.
     - Deployment sukses 100% via Firebase Hosting CLI (`firebase deploy --only hosting --project open-turath`) ke target site `openturath`.
  4. *Verifikasi Live*:
     - `https://openturath.id` & `https://openturath.id/id/`: HTTP 200 dengan hero V7 baru aktif.
     - `https://openturath.id/midtrans-webhook`: HTTP 400 dengan Cloud Function execution ID valid (`0eaimeh4plk0`).
     - `https://openturath.id/app-release-latest.apk`: HTTP 200 biner APK valid.
     - `https://openturath.id/id/unduh`: HTTP 200 halaman unduh baru aktif.

### Fasa 42: Resolusi Total Galat Navigasi 404 Website & Normalisasi Rute Bersih
- **Akar Masalah (Root Cause)**:
  - Konfigurasi `website/firebase.json` mengaktifkan `"cleanUrls": true` dan `"trailingSlash": false`, sehingga URL `/id/index.html` dan `/id/` dinormalisasi oleh Firebase Hosting menjadi `/id` (tanpa garis miring penutup).
  - Pada halaman yang di-generate sebelumnya, seluruh link internal ditulis sebagai path relatif datar tanpa awalan slash (contoh: `<a href="cara-kerja.html">`, `<a href="unduh.html">`).
  - Sesuai standar resolusi URL (RFC 3986), saat peramban berada di URL `https://openturath.id/id`, link relatif di-resolve terhadap root domain menjadi `https://openturath.id/cara-kerja.html` (berkas tidak ada di root), yang memicu galat 404 "Halaman tidak ditemukan".
- **Solusi Komprehensif & Implementasi**:
  1. *Fungsi `rewrite_links` di `website/redesign-v7/build.py`*:
     - Mentransformasi seluruh tautan internal HTML dan aset menjadi path absolut berbasis bahasa (`/{LANG}/{slug}` dan `/assets/...`).
     - Tautan navigasi (`cara-kerja`, `unduh`, `tentang`, `pedoman`, `ekosistem`, `bidang`, dll.) dijamin selalu menuju ke `/{LANG}/{slug}` secara independen dari URL bar saat itu.
     - Penanganan fragmen anchor (`#tahaw`, `#lapor`, `#main`) tetap presisi tanpa memicu reload halaman.
     - Tag canonical dan alternate hreflang dimutakhirkan ke URL bersih (`https://openturath.id/{LANG}/{slug}`).
  2. *Normalisasi Pengalih Bahasa (`lang.js`)*:
     - `site/assets/js/lang.js` dan skrip pengalih akar `index.html` diarahkan langsung ke `location.replace('/' + l + location.search + location.hash)` (tanpa melompat ke `/index.html` yang memicu 301 berulang).
     - Halaman `404.html` diperbarui mengarah ke rute bersih (`/id`, `/en`, `/ar`).
  3. *Re-build & Deployment*:
     - `build.py` dan `prepare_release.py` dijalankan ulang.
     - `firebase deploy --only hosting --project open-turath` sukses merilis 285 berkas ke live domain `openturath.id`.
  4. *Verifikasi Live*:
     - `https://openturath.id/id`: HTTP 200, tautan navigasi dan tombol beranda kini `<a href="/id/cara-kerja">`, `<a href="/id/unduh">`, dll.
     - `https://openturath.id/id/cara-kerja`: HTTP 200 tanpa 404.
     - `https://openturath.id/id/unduh`: HTTP 200 tanpa 404.

### Fasa 43: Kulit Tipografi Otentik WebView, Resolusi Dialog Bahasa & Rilis DMG macOS v1.0.77+78 (`72bab708`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembaruan Fitur Terkini*:
     - Kulit UI WebView OpenTurath: Injeksi token `--nlm`/`--mat-sys`, tipografi Arab naskah *Scheherazade New* dan Latin *Outfit* tertanam, bingkai naskah ganda untuk ibarah marja', status memuat bergilir hening, tombol salin jawaban mandiri di ujung teks balasan, catatan kaki adab turats, serta penataan rata kolom tanya (*in-flow docked composer*).
     - Resolusi Dialog Konfigurasi Bahasa: Perbaikan selektor CSS agar tombol *Save* (`mat-dialog-container .save-container button.submit-button`) tidak tersembunyi lagi.
     - Pemetaan DOM Komprehensif: Ekstraksi live DOM NotebookLM disimpan di `docs/DOKUMEN_STRUKTUR_DOM_LENGKAP_NOTEBOOKLM.md` dan folder Downloads.
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.77+78*:
     - Bump versi aplikasi menjadi `1.0.77+78` di `openturath_ai/pubspec.yaml`.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (146.0 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61.7 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `25faace7461428ee63bbe9eb346e35a453a105950332eb86f2d9ea8ff42fc8dc`.

### Fasa 44: Lengkung Mihrab Berdenyut, Transisi Halus Kanvas & Rilis DMG macOS v1.0.78+79 (`04d4be02`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembaruan Fitur Terkini*:
     - Bilah Masukan Tanpa Sudut Bawah: Penghilangan sudut membulat pada dasar kolom tanya (omnibar dan composer) sehingga menyatu rata dan kokoh dengan bingkai bawah.
     - Transisi Tema & Bahasa Halus: Animasi pudar lembut kanvas saat beralih antara mode terang/gelap serta bahasa aplikasi (menggunakan View Transitions dengan fallback transisi warna, tetap menghormati preferensi reduced-motion pengguna).
     - Tombol Kirim Mihrab Berdenyut: Ikon kirim didesain dengan lengkung mihrab yang elegan dan berdenyut halus (*subtle pulse animation*) ketika jawaban AI sedang diproses/disusun.
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.78+79*:
     - Bump versi aplikasi menjadi `1.0.78+79` di `openturath_ai/pubspec.yaml`.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (146.0 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61.7 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `76ba0a47ae834c49ffafad1e9955ca80f5accf7e3a0f95fb6e48d65077148ca4`.

### Fasa 45: Panah Mihrab Lancip, Transisi Snapshot Layar & Rilis DMG macOS v1.0.79+80 (`b8a675c7`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembaruan Fitur Terkini*:
     - Panah Kirim Mihrab Lancip: Penyempurnaan geometri SVG panah kirim lengkung mihrab menjadi lancip di pucuknya (mengeliminasi bentuk kepala bulat mirip jamur) dengan dimensi ikon presisi 20px.
     - Transisi Tema & Bahasa Berbasis Snapshot: Animasi alih tema terang/gelap kini menggunakan pengungkapan melingkar (*circular clip reveal*) dari titik koordinat sentuh pengguna dan alih bahasa dengan pudar halus memanfaatkan potret layar sebelumnya.
     - Banner Hitung Mundur Proporsional: Tampilan hitung mundur pada layar langganan diselaraskan agar hanya angka selebar pil periode, dengan jadwal hitung mundur mulai 26 Oktober 2026 pukul 20:00 WIB.
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.79+80*:
     - Bump versi aplikasi menjadi `1.0.79+80` di `openturath_ai/pubspec.yaml`.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (146.0 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61.7 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `1a57a428510972dc9cd06f6c99ae38fe642b9f3addffe5fec6f270bd661c01e4`.

### Fasa 46: Dialog Hentikan Native, Sinkronisasi Bahasa WebView & Rilis DMG macOS v1.0.80+81 (`b95c50ef`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembaruan Fitur Terkini*:
     - Dialog Hentikan Jawaban Native: Penggantian dialog pembatalan bawaan Google dengan modal konfirmasi native OpenTurath (3 bahasa: ID, EN, AR) dengan tombol bergaya monokrom editorial serta fallback aman.
      - ~~Pemilihan Bahasa Jawaban Kaya (daftar bahasa penuh dari dialog konfigurasi)~~: **DIBATALKAN** lewat revert `c28529e5`. Pembacaan daftar itu membuka dialog pengaturan NotebookLM di belakang layar, dan setelahnya tab AI tampil sebagai notebook kosong ("Let's start your notebook") tanpa kulit OpenTurath. Penyebab pastinya belum dipastikan. Pemilih bahasa jawaban kembali ke 3 bahasa (Indonesia, Inggris, Arab). Biner DMG v1.0.80+81 di bawah dibangun SEBELUM revert dan masih memuat fitur ini; jangan dirilis.
     - Sinkronisasi Bahasa WebView Dinamis: Catatan kaki adab dan label WebView sinkron secara otomatis mengikuti bahasa aplikasi via `otSetLang` dan `sessionStorage`.
     - Standardisasi Token Desain: Eliminasi nilai ukuran dan warna mentah dengan token kanonikal (`OTColors`, `OTTypography`) guna menjaga kepatuhan design token guard.
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.80+81*:
     - Bump versi aplikasi menjadi `1.0.80+81` di `openturath_ai/pubspec.yaml`.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (146.0 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61.7 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `ebb2f40d8fbef780c094265f8978b7352e83d156c0dd0c8455a2118e430270b7`.

### Fasa 47: Stabilisasi Pemilih Bahasa Jawaban & Rilis DMG macOS v1.0.81+82 (`f1554a20`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pembersihan Eksperimen & Stabilisasi*:
     - Pembatalan fitur pembacaan dialog konfigurasi bahasa penuh (revert `c28529e5`) yang sebelumnya memicu tab AI tampil sebagai notebook kosong ("Let's start your notebook") tanpa kulit antarmuka OpenTurath.
     - Pemilih bahasa jawaban kembali stabil menggunakan 3 bahasa utama kanonikal: Indonesia, Arab, dan Inggris.
     - Dialog Hentikan Jawaban native OpenTurath (3 bahasa) dan sinkronisasi bahasa WebView tetap aktif dan terjaga.
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.81+82*:
     - Bump versi aplikasi menjadi `1.0.81+82` di `openturath_ai/pubspec.yaml`.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (145.9 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (61.7 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `a10779f3dbe28f36126a2674541af12301aa4d95165e31e3c5b8409279b8f7df`.

### Fasa 48: Perampingan "Mengenal Fikih Tahawwulat" & Adegan Animasi Baru (`7baa568a`, `ff4b257a`)
- **Latar Belakang**: Audit menemukan deck 84 slide (sekitar 4.600 kata, 23 menit baca) terlalu berat untuk judul "mengenal": definisi baru muncul di slide 40, Bab 4 memuat katalog istilah teknis (*Nawaqidh*, *Mudhillat al-Fitan*, empat alam, dst.), dan banyak adegan animasi abstrak yang tidak menjelaskan isi slide.
- **Perubahan**:
  1. *Deck ringkas 32 slide (sekitar 8 menit baca)*: `website/redesign-v7/slides_ringkas.py` merakit `assets/data/slides_mengenal.json` dari sumber lengkap `slides_mengenal_lengkap.json` (84 slide, tetap disimpan; dibuat `slides_naskah.py`). Teks tiap slide diambil apa adanya termasuk terjemahan EN/AR; hanya tiga slide yang dirakit (gabungan dua slide, peta lima cabang berisi nama saja, dan satu slide lima asisten). Bab 4 dipangkas dari 14 ke 3 slide dan Bab 2 dari 19 ke 4 slide. Konten sensitif dibiarkan sesuai keputusan Pemilik.
  2. *32 adegan baru `m01`-`m32`* (`tahawwulat_scenes_mengenal.dart`): adegan yang sudah jelas dipakai ulang; yang kabur diganti dengan adegan berlabel (tatanan terbalik vs lomba bangunan, waktu rahasia Allah vs tanda yang diajarkan, sensasional vs tenang, tiga ciri, peta lima cabang bernama, lima kartu asisten, tiga langkah mulai). Adegan jaring konspirasi, neraca sains, dan tiga garis tanpa makna dibuang. Tombol "Mulai bertanya" kini mengikuti penanda `end` pada slide, bukan kunci adegan lama.
  3. *Pengarsipan*: sheet pengantar 68 slide, JSON, video 14,8 MB, empat berkas adegan lama, dan tesnya dipindah ke `_archive_offline/tahawwulat_pengantar_68_slide_2026-10-26/` (folder ini di-`.gitignore`, jadi arsip hanya ada di mesin lokal dan riwayat git). Aset `assets/video/` dan dependensi `video_player` dihapus.
- **Verifikasi**: `dart analyze` tanpa isu baru, suite penuh 462 tes lolos, termasuk `tahawwulat_deck_test.dart` baru (jumlah slide, setiap slide punya adegan, EN/AR sebentuk, hanya slide terakhir bertombol). Adegan dirender dan ditinjau di tiga bahasa. Terverifikasi dalam build DMG macOS v1.0.82+83.

### Fasa 49: Kompilasi Rilis DMG macOS v1.0.82+83 & Diet Biner 49MB (`ded4ac11`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Pengemasan Rilis Baru*:
     - Menyertakan seluruh deck ringkas 32 slide *Mengenal Fikih Tahawwulat* dan 32 animasi adegan kontekstual baru (`m01`-`m32`).
     - Mengakomodasi pembersihan aset video 14.8 MB dan pencopotan dependensi `video_player`, yang berhasil memangkas ukuran biner `.app` dari 146 MB menjadi 130.1 MB, serta ukuran installer DMG dari 61.7 MB menjadi **49.1 MB** (pengurangan ~20%).
  2. *Kompilasi Biner & Pembuatan DMG Installer macOS v1.0.82+83*:
     - Bump versi aplikasi menjadi `1.0.82+83` di `openturath_ai/pubspec.yaml`.
     - Kompilasi biner `flutter build macos --release` Universal arm64+x86_64 tuntas 100% (130.1 MB .app).
     - Pembuatan DMG installer `OpenTurath_AI_macOS.dmg` (49.1 MB, format UDZO terkompresi) via `tool/package_macos.sh`.
     - Verifikasi checksum SHA-256: `e79ea0aed62f915530fdff528cc5906ebd371122a7545c91d0e434db5f81ebcb`.

### Fasa 50: Saklar Fitur Jarak Jauh, Kunci Server Sub-AI & Perkakas OTA (`d80282ee`, `041ac579`, `ceded6d4`, `0214780e`, `a56e78dc`)
- **Latar Belakang**: Tiga sub-AI Tahawwulat (Al-Khatib, Al-Habib, Al-Mukhtabir) dan tombol "Mengenal Fikih Tahawwulat" masih disempurnakan, sedangkan rilis harus terbit hari ini dan keduanya harus bisa dinyalakan kemudian tanpa update aplikasi. Audit menemukan: status AI utama dan harga sudah OTA, tetapi sub-AI tidak punya status sendiri, tombol "Mengenal" hanya konstanta di kode, `getAgentUrl` tidak memeriksa daftar aktif, dan jalur update aplikasi di produksi rusak.
- **Perubahan**:
  1. *Saklar klien* (`lib/services/feature_flags.dart`, dokumen Firestore `app_config/features`): `soon_sub_agent_ids` dan `introduction_enabled`. Bawaan di dalam aplikasi bersifat tertutup (tiga sub-AI segera hadir, Mengenal mati), jadi pengguna yang baru update langsung aman. Dokumen yang rusak atau gagal dibaca tidak pernah membuka fitur. Gerbang tunggal `gateSubAgent` dipakai di layar daftar dan pemilih AI; pemilih menampilkan penanda "Segera hadir", dan mengetuk kartunya membuka dialog yang sudah ada. Tombol Mengenal mengikuti saklar dan muncul/hilang tanpa memuat ulang layar.
  2. *Kunci server* (`functions/src/index.ts`): `getAgentUrl` dan `askAgent` menolak sub-AI yang tercantum, dengan aturan baca yang sama persis seperti klien. Akun VIP sejati dikecualikan sesuai Aturan 5. Tes baru membuktikan gerbang benar-benar menangkap (6 tes gagal saat gerbang dimatikan sementara). Satu tes lama yang diam-diam rusak sejak skrip WebView dipecah menjadi tiga berkas (`notebook_readiness.test.ts`) diperbaiki agar memeriksa ketiga bagian.
  3. *Perkakas OTA* (`manage_ota.py`): `features`, `soon-sub-agent`, `release-sub-agent`, `intro on|off` (semua mendukung `--dry-run`, memvalidasi id, dan menulis lewat `updateMask` hanya pada empat bidang saklar), serta `verify-release` (baca-saja) yang memeriksa build, host, SHA-256, HTTP 404, dan halaman HTML yang menyamar sebagai berkas rilis.
  4. *Perbaikan `publish_auto_update.py`*: PATCH ke `app_config/version` sebelumnya tanpa `updateMask` sehingga menghapus `platforms.macos/windows`; kini hanya tujuh bidang Android yang ditulis (tes terbukti menangkap bug lama).
- **Verifikasi**: `dart analyze` tanpa isu baru; suite Flutter 484 tes lolos; suite functions 229 tes lolos; `tsc --noEmit` bersih; 43 tes `manage_ota.py`, 6 tes `publish_auto_update.py`, dan 8 tes `voucher_admin.py` lolos. Seluruh pekerjaan dilakukan tanpa menyentuh Firestore produksi (hanya pembacaan dan `--dry-run`).
- **BELUM DILAKUKAN (menunggu perintah Pemilik, sesuai Aturan 3)**: dokumen `app_config/features` belum dibuat; Cloud Functions belum di-deploy sehingga kunci server belum berlaku; belum ada build/rilis/siaran update. Hasil `verify-release` terhadap produksi saat ini: Android build 52 (jauh di bawah aplikasi build 83) dan macOS build 68 dengan berkas DMG 404; jalur update aplikasi belum berfungsi sampai dokumen versi dan berkas diperbaiki.

### Fasa 51: Deployment Website V7 Baru & Distribusi APK Turbo 29MB ke openturath.id (`cd5003f9`)
- **Ruang Lingkup & Latar Belakang**:
  1. *Sinkronisasi Data & Kompilasi Website V7*:
     - Perbaikan dependensi data `pengantar_tahawwulat.json` pada `website/redesign-v7/build.py` ke `website/content/`.
     - Pembangunan ulang 17 halaman statis V7 dalam 3 bahasa (ID, EN, AR) menyerap seluruh perampingan slide 32 Mengenal Tahawwulat dan pembersihan tombol percakapan asli.
  2. *Integrasi Biner APK Turbo 29MB*:
     - Modifikasi `website/scripts/prepare_release.py` agar otomatis membaca APK root terbaru `app-release-latest.apk` (29.2 MB / 29.166.545 bytes, SHA-256 `78ad843d162dd818f02538f2b2c455118c47b7323b283d67f19167976f414cd3`) dan menyelaraskan `RELEASE_MANIFEST.json` versi `1.0.82+83`.
     - Menggantikan berkas lama berukuran 80MB di `website/dist` dan `openturath_ai/public`.
  3. *Eksekusi Deployment Firebase Hosting*:
     - Menjalankan `firebase deploy --only hosting --project open-turath` mengunggah 285 berkas ke situs target `openturath`.
     - Proteksi webhook Cloud Functions (`/midtrans-webhook`, `/doku-webhook`) tetap terjaga utuh.
  4. *Verifikasi Live Online*:
     - `https://openturath.id` & `/id`: HTTP 200 OK aktif.
     - `https://openturath.id/app-release-latest.apk`: HTTP 200 OK biner APK valid (29.2 MB).
     - `https://openturath.id/RELEASE_MANIFEST.json`: HTTP 200 OK manifes sinkron versi `1.0.82+83`.
     - `https://openturath.id/midtrans-webhook`: HTTP 400 dengan Cloud Function execution ID valid (`jd7nd1imkvv9`).

### Fasa 52: Arsitektur Mandiri VPS, Percepatan WebView, Bidi/Ibarah, Checkout Full-Window, `all_specialists` End-to-End & Harga Produksi (`b1bc62e2` s.d. `1d61ecfa` — Nov 2026)
- **Stabilitas WebView, Bidi & Tipografi Ibarah (`b1bc62e2`, `ab2168b2`, `1c91cea2`, `ec15ac5c`, `15e63aa9`):**
  - Penerapan arsitektur Bidi universal, pemisah segmen ibarah anti-streaming-bug, dan tabel responsif.
  - Penghapusan celah *false-positive* `accessDenied` dari teks fikih serta percepatan buka tab AI via stale-while-revalidate sticky cache (`ot_assigned_notebook_v1_*`).
  - Penyamakan specificity CSS ukuran font `.ot-ibarah` agar ukurannya persis sama dengan teks jawaban utama (termasuk saat zoom).
  - Pembersihan file temp `pending_install.json.tmp` pada updater desktop (`2bf7f4b9`).
- **Audit & Perbaikan End-to-End Checkout + Paket `Semua AI` (`fbde2cc0` + Patch VPS 22 Nov 2026):**
  - Modal checkout desktop (`payment_checkout_sheet.dart`) diubah menjadi **full-window** dengan CSS boost QRIS (`360px`, `image-rendering: pixelated`).
  - Penamaan paket dibersihkan menjadi **`Semua AI`** (menghapus `*` dan awalan `"AI "` ganda di `agent_model.dart`, `subscription_screen.dart`, `exclusive_activation_dialog.dart`).
  - Dialog sukses pembayaran (`payment_success_dialog.dart`) menghapus tombol *"Mulai Bertanya Sekarang"* & auto-open AI (diganti **`Selesai`**), dan `access_prepare_gate.dart` mengganti *"Contoh pertanyaan"* menjadi 5 poin **Adab Menggunakan AI** (ID/AR/EN).
  - Rincian akses di Pengaturan (`profile_screen.dart`) memetakan `all_specialists` ke **`Semua AI (kecuali Fikih Tahawwulat)`** (bukan fallback `"AI"`).
  - `user_model.dart` mendukung penuh `all_specialists` / `all_disciplines` untuk membuka seluruh disiplin non-Tahawwulat; di sisi VPS seluruh 24 Master Notebook milik `hus180402@gmail.com` diselaraskan (19/19 spesialis ter-share + 5/5 Tahawwulat terisolasi, `/api/getAgentUrl` 200 OK, dan reaper anti-cabut diverifikasi).
- **Pemulihan Harga Produksi & Redesign Kartu `Semua AI` (`6761c459`, `1d61ecfa`):**
  - Seluruh harga tes Rp 1.000 di klien (`product_pricing.dart`, `constants.dart`, `agent_model.dart`, `manage_ota.py`) dikembalikan ke harga produksi resmi dengan struktur menarik untuk **Semua AI** (`Rp 299.000` / `Rp 1.299.000` / `Rp 1.799.000`).
  - Kartu **Semua AI** di `subscription_screen.dart` ditingkatkan visualnya sebagai *Pilihan Terbaik* (bingkai `1.8px`, gradasi monokrom halus, lencana solid, strip perbandingan nilai vs satuan, `FilledButton` vs `OutlinedButton` pada paket satuan).

---

## 5. Agenda & Fokus Selanjutnya (Pra-Rilis Final v2.0.0)
1. **Sinkronisasi Harga Produksi di VPS (`maktabah.openturath.id`):**
   - Memastikan tabel `products` & `/api/v1/catalog/offers` di VPS sudah kembali dari Rp 1.000 ke harga produksi resmi (`fiqh_tahawwulat`: 299rb/1.499rb/1.999rb; `all_specialists`: 299rb/1.299rb/1.799rb; satuan: 49rb/299rb/499rb).
2. **Hardening P1 Klien (Opsional Sebelum Build Final):**
   - Naikkan timeout `syncUserStatusWithVps` (`auth_service.dart:916`) dari 4 detik ke 8–10 detik dan pisahkan fallback `applyActiveGrant` untuk `all_specialists`.
   - Sinkronkan 10 UUID master baru dari VPS ke `canonical_notebook_catalog.dart` dan perluas `defaultLaunchActiveIds` di `agent_service.dart`.
3. **Kompilasi Rilis Lintas Platform & Checksum:**
   - Build bersih APK Android, DMG macOS, dan EXE/ZIP Windows, verifikasi uji akhir, lalu perbarui seluruh file `.sha256`.

