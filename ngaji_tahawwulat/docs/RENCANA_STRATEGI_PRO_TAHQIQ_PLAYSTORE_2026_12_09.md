# Peta Jalan Produk & Arsitektur Baru: Langganan Pro, Edisi Tahqiq (*Thab'ah Maktabah*), Terjemahan, & Rilis Play Store

> **Dokumen:** Master Plan Strategis & Teknis — Maktabah Fikih Tahawwulat  
> **Tanggal Penyusunan:** 9 Desember 2026  
> **Status Kode Dasar Saat Ini:** Commit `d0091329` (44 kitab terkalibrasi penuh, *audit TOC* 44/44 lulus, *Flutter test* 91/91 lulus, *backend pytest* 18/18 lulus)

---

## 1. Visi Inti & Nilai Jual Utama (Mengapa Pengguna Mau Berlangganan)

Jika aplikasi hanya menyajikan pindaian PDF cetakan lama, pengguna tidak memiliki alasan kuat untuk berlangganan karena PDF sering dianggap bisa ditemukan gratis. Dengan memadukan **dua kekuatan yang tidak dimiliki PDF biasa**, **Maktabah Fikih Tahawwulat** bertransformasi menjadi **ruang kerja ilmiah & kanon rujukan digital utama**:

1. **Cetakan Khusus *"Thab'ah Maktabah Fikih Tahawwulat"* (الطبعة المحقّقة):**
   - Naskah yang telah **di-tahqiq per-ibarah**: membersihkan salah cetak dari edisi asli, menyeragamkan harakat serta tanda baca, memverifikasi rasm dan nomor ayat Al-Qur'an, melengkapi takhrij ringkas hadis, menghadirkan catatan kaki interaktif, dan menyinkronkan nomor halaman serta Daftar Isi (*Fahras*).
   - **Nilai psikologisnya tinggi:** Ustadz, mahasiswa, dan peneliti yang sudah memegang buku fisik tetap memerlukan edisi digital ini untuk memverifikasi ketepatan lafaz sebelum mengutip dalam majelis atau karya tulis.
2. **Akses Terpadu Kitab Terjemahan + Mesin Riset Syamilah:**
   - Satu langganan membuka seluruh **kitab terjemahan Bahasa Indonesia** (memperluas pasar dari kalangan pesantren/pembaca kitab gundul ke masyarakat umum & jamaah majelis), ditambah alat riset cepat lintas 44+ kitab yang bisa diakses *offline* di HP maupun laptop.

---

## 2. Tolok Ukur Pasar: Belajar dari Gramedia Digital

| Aspek | Gramedia Digital (Pasar Umum) | Maktabah Fikih Tahawwulat (Mandiri) |
| :--- | :--- | :--- |
| **Paket Kategori** | Rp 49.000 / 30 hari (Fiksi / Non-Fiksi) | — |
| **Paket Full Access** | **Rp 99.000 / 30 hari** (*All You Can Read*) | **Rp 29.000 / bln** *(Direct)* · **Rp 35.000 / bln** *(Play Store)* |
| **Opsi Beli Satuan** | Tetap ada; buku satuan menjadi **milik selamanya** | Tetap ada untuk kitab induk tertentu (mis. *Syarh al-Usus*) |
| **Struktur Margin** | Harus bagi hasil ke puluhan penerbit pihak ketiga | **100% milik mandiri** (tanpa bagi hasil penerbit eksternal) |

**Kesimpulan Strategis (Model Hybrid *All-Access* + *Beli Satuan Opsional*):**
- Karena tidak ada pembagian royalti ke penerbit pihak ketiga, kita dapat mematok harga **sepertiga harga Gramedia Digital** namun tetap bermargin tinggi.
- Seperti Gramedia Digital: **Langganan Pro** membuka seluruh katalog eksklusif, edisi tahqiq, dan buku terjemahan **selama langganan aktif**; sementara **Beli Satuan** tetap disediakan bagi kolektor yang ingin memiliki judul tertentu **seumur hidup** tanpa langganan rutin.

---

## 3. Matriks Tier & Hak Akses Pengguna

| Fitur / Aset Konten | Gratis (`free`) | Langganan Pro *All-Access* (`pro`) | Pemilik Satuan Putus (mis. `syarh_al_usus`) |
| :--- | :--- | :--- | :--- |
| **43 Kitab Arab Dasar (PDF Standar)** | Penuh & Offline | Penuh & Offline | Penuh & Offline |
| **Cetakan Tahqiq (*Thab'ah Maktabah*)** | Sampel bab awal | **Penuh semua kitab + rilis baru OTA** | Sesuai kitab yang dibeli (jika berlaku) |
| **Buku Terjemahan Indonesia (+ Dual-Lang)** | Sampel awal | **Penuh semua judul terjemahan** | Jika membeli judul terjemahan satuan |
| **Kitab Induk `Syarh al-Usus`** | Sampel 30 halaman | **Terbuka penuh selama Pro aktif** | **Milik permanen selamanya** |
| **Pencarian Lintas Kitab (Syamilah)** | Kuota harian (**5–10x/hari**) | **Tanpa batas harian + filter kitab/bab + akar kata** | Sesuai tier akun (`free` / `pro`) |
| **Salin Teks & Sitasi Akademis** | Baca saja | **Salin per ibarah + sitasi otomatis** | Aktif di kitab miliknya |
| **Markah, Sorotan & Dossier Kajian** | Maks. 10 markah lokal | **Tanpa batas + Dossier + ekspor `.md`/`.docx`/PDF** | Sesuai tier akun (`free` / `pro`) |
| **Perangkat Aktif** | 1 perangkat | **Hingga 3 perangkat lintas OS** (Android/iOS/macOS/Win) | Hingga 3 perangkat |

---

## 4. Peta Lengkap Fitur Pro (*Scholar & Workspace*)

Agar terasa jauh lebih bernilai daripada sekadar "buka batas pencarian", fitur Pro dibagi ke dalam **4 kelompok utama** dan dirilis bertahap dalam 3 gelombang:

### A. Scholar Engine (Riset & Tahqiq Mendalam)
1. **Reader Edisi *Thab'ah Maktabah*:** tampilan teks Arab *reflow* bersih berkaligrafi tajam dengan catatan kaki aktif (ketuk nomor catatan kaki untuk *popover* tanpa pindah halaman).
2. **Panel Koreksi Tahqiq (*Apparatus Criticus* Ringan):** penanda halus pada ibarah yang telah ditashih — saat diklik, menampilkan perbandingan *"Cetakan Lama vs Hasil Tahqiq Maktabah"* serta takhrij ayat/hadis.
3. **Kamus Istilah Khas (*Musthalahat Fikih Tahawwulat*):** ketuk istilah kunci (*al-Rukn al-Rabi'*, *al-Ghusya'iyyah*, *Fikih al-Mawaqif*, *al-Abawiyyah vs al-Anawiyyah*, *al-Qawasim al-Musytarakah*) untuk melihat kartu definisi resmi & rujukan lintas kitab.
4. **Pencarian Syamilah Peneliti:** tanpa batas harian, pencarian **frasa persis**, **kedekatan kata (*proximity*)** dalam satu halaman, **berbasis akar kata Arab (*stem/root*)**, filter per kitab/kategori, serta peta sebaran hasil.

### B. Teaching & Dakwah Workspace (Alat Kerja Ustadz, Da'i & Penulis)
5. **Dossier / Folder Kajian:** kumpulkan potongan ibarah dan catatan pribadi dari berbagai kitab ke dalam satu folder tematik (mis. *"Khutbah Qawasim Musytarakah"*), susun urutannya, lalu **ekspor langsung menjadi draf materi (`.docx` / `.md` / PDF)** lengkap dengan daftar rujukan otomatis.
6. **Salin Ibarah + Sitasi Otomatis:** sekali salin, clipboard otomatis menyertakan atribusi sumber (Penulis, Judul Kitab, Edisi Tahqiq Maktabah, Bab, Halaman), disertai Kartu Kutipan (*Quote Card*) siap sebar.
7. **Mode Komparasi Multi-Tab (Desktop & Tablet):** buka 2–4 kitab bersebelahan (mis. *Matan Al-Usus* vs *Syarh al-Usus*, atau perbandingan antar-bagian *Al-Marsad*) sekaligus.

### C. Guided Mastery (Belajar Terstruktur)
8. **Manhaj Mutalaah Terpandu:** kurikulum baca berjenjang (*Mubtadi' → Mutawassith → Muntahi*) dengan checklist progres, target baca harian (*wird mutalaah*), dan pelacak khatam.
9. **Audio Dars Tersinkron:** audio kajian terpasang per pelajaran/bab dengan kontrol kecepatan (`1x`–`2x`) dan pemutaran latar belakang.
10. **Diagram Interaktif Tahawwulat:** skema 4 Rukun Agama, 5 Ilmu Tahawwulat, dan klasifikasi tanda kiamat (*Sughra–Wustha–Kubra*) yang cabangnya bisa diklik langsung ke bab terkait.

### D. Ekosistem & Kenyamanan
11. **Mode Dwibahasa Sejajar (Arab–Indonesia):** khusus kitab terjemahan, pembaca Pro bisa menampilkan teks Arab dan terjemahan Indonesia bersebelahan/berpasangan per paragraf.
12. **Sinkronisasi Penuh 3 Perangkat:** halaman terakhir, sorotan warna, dossier kajian, dan riwayat pencarian sinkron otomatis antar HP dan laptop.

### Prioritas Rilis Fitur (Agar Tidak Terlambat Meluncur)
- **Gelombang Peluncuran (MVP Pro):** (1) Edisi Tahqiq 5–10 kitab inti + 1–2 terjemahan perdana, (2) Pencarian Syamilah tanpa batas + kedekatan/akar kata, (3) Salin dengan sitasi otomatis + Dossier & ekspor Markdown/PDF, (4) Sinkronisasi 3 perangkat.
- **Gelombang Ekspansi 1 (Bulan 1–2):** Kamus Istilah *Musthalahat*, Manhaj Mutalaah Terpandu, Mode Komparasi Multi-Tab.
- **Gelombang Ekspansi 2 (Bulan 3+):** Panel Koreksi Tahqiq interaktif, Mode Dwibahasa Arab–Indonesia sejajar per paragraf, Audio Dars, & Diagram Interaktif.

---

## 5. Standar Naskah *"Thab'ah Maktabah"* & Pipeline OTA Kitab

1. **Struktur Kontainer `.otbook` v3 (Tahqiq & Terjemahan):**
   - Mempertahankan enkripsi per-chunk AES-256-GCM + verifikasi lisensi offline Ed25519 yang sudah ada.
   - Menambahkan/mengaktifkan payload terenkripsi **`reflow` (Naskah Tahqiq Terstruktur JSON)** dan **`bilingual` (Terjemahan per-Ibarah)** di samping PDF asli, sehingga seluruh teks Tahqiq & terjemahan tetap terlindungi (*Zero-Word-On-Client* mentah sebelum dibuka oleh CEK berlisensi Pro).
2. **Metadata Katalog (`books_catalog.json` & VPS `/api/v1/maktabah/catalog`):**
   - Menjaga kalibrasi Fahras **44/44 akurat** ([`docx_corpus.py`](file:///Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/app/docx_corpus.py)) serta pemisahan bersih **Penerbit** vs **Cetakan** vs **Keterangan Terbitan** ([`maktabah_book.dart`](file:///Users/apple/Downloads/ramadhan/ngaji_tahawwulat/lib/models/maktabah_book.dart#L303-L343)).
   - Menambahkan metadata baru per kitab:
     - `has_tahqiq`: boolean
     - `tahqiq_version`: integer
     - `has_translation`: boolean
     - `pro_included`: boolean
3. **Siklus Update OTA Kitab (Retensi Pelanggan):**
   - Tidak perlu menunggu seluruh 44 kitab selesai di-tahqiq untuk mulai membuka langganan.
   - Rilis awal dengan 5–10 kitab utama berlabel **"Edisi Tahqiq Maktabah v1"**, lalu rilis berkala tiap 2–4 minggu (2–3 kitab Tahqiq / terjemahan baru) melalui OTA katalog VPS — membuat pelanggan selalu melihat nilai nyata untuk memperpanjang langganan.

---

## 6. Strategi Harga & Simulasi Margin (Play Store vs Direct)

| Paket | SKU Google Play (`playstore`) | Harga Play Store *(incl. buffer 15% + PPN)* | Estimasi Bersih Play Store | Harga Direct *(Midtrans / Web)* |
| :--- | :--- | :--- | :--- | :--- |
| **Pro Bulanan** | `maktabah_pro_monthly` | **Rp 35.000 / bln** | ~Rp 26.800 | **Rp 29.000 / bln** |
| **Pro 6 Bulan** | `maktabah_pro_semiannual` | **Rp 169.000 / 6 bln** | ~Rp 129.400 | **Rp 139.000 / 6 bln** |
| **Pro Tahunan** *(Utama)* | `maktabah_pro_yearly` | **Rp 249.000 / thn** | ~Rp 190.600 | **Rp 199.000 / thn** |
| **Syarh al-Usus (Putus)** | `book_syarh_al_usus` | **Rp 129.000** *(sekali)* | ~Rp 98.800 | **Rp 99.000** *(tetap)* |

> **Taktik Konversi Play Store:** Aktifkan **Uji Coba Gratis (*Free Trial*) 7 Hari** atau **Harga Perkenalan Bulan Pertama Rp 9.000** pada `maktabah_pro_monthly` / `maktabah_pro_yearly` untuk mengurangi keraguan pengguna baru.

---

## 7. Arsitektur Lintas Jalur Distribusi (Play Store vs Direct Release)

Untuk memenuhi kebijakan Google Play Store sekaligus mempertahankan kebebasan penuh di jalur Direct APK, macOS DMG, dan Windows EXE, aplikasi memisahkan **2 Build Flavor**:

### Jalur 1 — Google Play Store (`--flavor playstore -t lib/main.dart --dart-define=DIST_CHANNEL=playstore`)
- **Penyesuaian Manifest & Kode Wajib (Syarat Lulus Review Play Store):**
  1. **Hapus izin `REQUEST_INSTALL_PACKAGES`** dari manifest flavor `playstore` serta nonaktifkan UI/layanan OTA self-update APK (pembaruan biner Play Store sepenuhnya ditangani Google Play).
  2. **Ganti pembayaran Midtrans dengan Google Play Billing (`in_app_purchase`):** tidak ada WebView/tautan pembayaran eksternal di dalam build Play Store agar lolos kebijakan *Google Play Payments*.
  3. **Kelengkapan Administratif Play Console:** isi formulir *Data Safety* (email, device hash untuk manajemen maksimal 3 perangkat), siapkan akun reviewer demo, pertahankan fitur *Hapus Akun Permanen*, dan jalankan **uji tertutup (*closed testing*) 12–20 tester selama 14 hari** sebelum rilis produksi.

### Jalur 2 — Direct Release (Android APK / macOS / Windows)
- **Tetap Independen & 0% Potongan Toko:** memakai Midtrans (QRIS/VA/E-Wallet), Aktivasi Kode Akses majelis, dan OTA self-update resmi.
- **Akun Terpadu:** akun `email` yang berlangganan lewat Google Play Billing di Android **tetap sinkron otomatis** ke aplikasi macOS dan Windows melalui VPS `maktabah.openturath.id`.

---

## 8. Rancangan Teknis Backend VPS (`maktabah.openturath.id`)

### A. Penambahan Skema & Endpoint
1. **Tabel `subscriptions` / kolom pada `users`:**
   - `pro_tier` (`none` / `pro`), `pro_source` (`google_play` / `midtrans` / `redeem` / `vip`), `pro_product_id`, `pro_expires_at`, `pro_auto_renew`, `external_purchase_token`.
2. **Endpoint Baru:**
   - `POST /api/v1/maktabah/billing/google-play/verify`: memvalidasi `purchaseToken` langsung ke **Google Play Developer API** (`purchases.subscriptionsv2.get` / `purchases.products.get`), menyimpan hasil secara idempoten, lalu memperbarui status user.
   - `POST /api/v1/maktabah/billing/google-play/rtdn`: webhook **Real-Time Developer Notifications** untuk memperbarui status otomatis saat terjadi *renewal*, *cancel*, *grace period*, atau *refund*.
   - `GET /api/v1/maktabah/me`: mengembalikan `is_pro`, `pro_expires_at`, `pro_source`, dan daftar entitlement kitab secara utuh.
3. **Kebijakan Lisensi & Kuota Pencarian:**
   - Kunci dekripsi `.otbook` untuk edisi Tahqiq / terjemahan **tidak** dibundel di `BundledFreeBookKeys`; hanya diterbitkan oleh `POST /api/v1/maktabah/license` bila `user.is_pro_active` atau `user.is_vip` atau `book_id in owned_book_ids`.
   - Penghitung kuota pencarian harian akun gratis disimpan di ruang terlindungi lokal (`FlutterSecureKeyValueStore`) dengan *timestamp* harian yang terverifikasi.

---

## 9. Peta Jalan Eksekusi Bertahap (Checklist Implementasi)

- [ ] **Fase 0 — Sinkronisasi VPS & Rilis Saat Ini**
  - Deploy pembaruan backend terbaru (`api.py` + `maktabah.db` dengan `publisher_ar` & `toc_count` bersih + seluruh `.otbook` v2 hasil kalibrasi `d0091329`) ke VPS `maktabah.openturath.id`.
  - Pastikan `/api/v1/maktabah/books/{id}/free-package`, `/banners`, dan `/config/update` merespons normal (`200 OK`).
- [ ] **Fase 1 — Fondasi Sistem Langganan & Build Flavor Play Store**
  - Tambah skema `subscriptions`, Google Play Billing verifier + RTDN di backend, dan SKU Midtrans langganan Pro di backend.
  - Tambah build flavor `direct` vs `playstore` di `ngaji_tahawwulat/android/app/build.gradle.kts` (`REQUEST_INSTALL_PACKAGES` khusus `direct`, `in_app_purchase` aktif pada `playstore`).
  - Tambah kuota pencarian harian (`GlobalSearchScreen`) + UI layar langganan Pro (`SubscriptionScreen`) yang menampilkan perbandingan Gratis vs Pro secara jernih.
- [ ] **Fase 2 — Pengalaman Baca *Thab'ah Maktabah* & Sitasi**
  - Aktifkan reader mode *Naskah Tahqiq (Reflow Arab terstruktur)* + *popover* catatan kaki + tombol **Salin dengan Sitasi Otomatis** + **Dossier Materi Kajian** + mode **Dwibahasa Sejajar**.
- [ ] **Fase 3 — Produksi Gelombang 1 Naskah Tahqiq & Terjemahan**
  - Mulai dari 5–10 kitab inti (*Al-Usus*, *An-Nubdzah*, *Al-Iqlid*, *Dawa'ir al-I'adah*, *Al-Muwajahah*) + judul terjemahan perdana, kemas ke `.otbook` v3, dan unggah ke VPS.
- [ ] **Fase 4 — Peluncuran Play Store & Siklus Rilis OTA**
  - Lengkapi Data Safety & akun uji Play Console, jalankan Closed Testing 14 hari, rilis versi `playstore` ke Google Play & versi `direct` ke APK/macOS/Windows, lalu jalankan jadwal rilis kitab Tahqiq & terjemahan baru setiap 2–4 minggu via OTA.
