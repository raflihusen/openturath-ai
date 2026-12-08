# Peta Jalan Produk & Arsitektur Baru (Revisi Final): Langganan Pro, Edisi Tahqiq (*Thab'ah Maktabah*), Terjemahan, & Rilis Lintas Platform

> **Dokumen:** Master Plan Strategis & Teknis (Revisi Pasca-Audit) — Maktabah Fikih Tahawwulat  
> **Tanggal Revisi:** 9 Desember 2026  
> **Status Kode Dasar:** Commit `d0091329` (44 kitab terkalibrasi penuh, *audit TOC* 44/44 lulus, *Flutter test* 91/91 lulus, *backend pytest* 18/18 lulus)

---

## 1. Visi Inti & Prinsip Produk (Yang Tidak Boleh Dilanggar)

1. **Matan Asli Tetap Gratis Tanpa Hambatan:**
   - Seluruh **43 kitab Arab dasar (PDF standar)** dan **pencarian Frasa Persis lintas 44 kitab** tetap gratis, *offline*, tanpa wajib login, tanpa kuota harian, dan tanpa batas perangkat pada tier gratis.
   - Tidak ada leaderboard khatam publik atau fitur pamer progres agar selaras dengan adab penuntut ilmu (menghindari *riya'*).
2. **Alasan Orang Berlangganan Pro = Naskah Ter-Tahqiq + Terjemahan + Alat Kerja Riset:**
   - **"Thab'ah Maktabah Fikih Tahawwulat" (الطبعة المحقّقة):** naskah yang telah di-tahqiq per ibarah (perbaikan salah cetak edisi lama, penyeragaman harakat & rasm Al-Qur'an, takhrij hadis ringkas, catatan kaki interaktif, & sinkronisasi *Fahras*).
   - **Buku Terjemahan Indonesia (+ Mode Dwibahasa):** membuka pasar ke masyarakat umum dan jamaah majelis, tidak terbatas pada pembaca kitab gundul.
   - **Alat Kerja Ilmiah (*Workflow*):** *Tautan Matan–Syarh*, *Lembar Majelis*, *Muraja'ah Harian*, *Sitasi Otomatis*, dan sinkronisasi 3 perangkat.

---

## 2. Landasan Hukum, Hak Cipta, & Tata Kelola Keilmuan (Prasyarat Sebelum Monetisasi)

Al-Habib Abu Bakr al-'Adni bin Ali al-Masyhur wafat pada **27 Juli 2022**. Oleh karena itu, penerbitan **edisi Tahqiq** dan **terjemahan** berstatus sebagai karya turunan yang wajib memiliki dasar hukum dan keilmuan yang sah sebelum berjualan:

1. **Izin Tertulis Pemegang Hak Cipta:**
   - Mengamankan perjanjian/izin tertulis dari ahli waris atau lembaga pemegang hak karya penulis (mencakup distribusi digital, penyuntingan *tahqiq*, dan penerjemahan), serta memperjelas skema royalti/bagi hasil jika ada.
   - *(Catatan: klaim margin bersih baru boleh diputuskan setelah struktur perjanjian hak cipta dan status pajak — PKP vs PPh Final UMKM — dipastikan).*
2. **Legitimasi Keilmuan (*Lajnah & Taqdim*):**
   - Menetapkan dokumen tertulis **Manhaj Tahqiq** (kebijakan harakat, rasm ayat, penandaan takhrij, alur koreksi/ralat).
   - Menunjuk **Muhaqqiq, Lajnah Pentashih, dan Penerjemah** yang tercantum di halaman kolofon tiap kitab, serta mengupayakan **kata pengantar (*taqdim*)** dari pihak otoritatif agar *"Thab'ah Maktabah"* diakui sebagai khidmah ilmiah.
   - **Pilot Terukur:** men-tahqiq **1 kitab penuh (*Al-Usus wa al-Munthalaqat*)** terlebih dahulu untuk mengukur kecepatan nyata (halaman/pekan) sebelum menjanjikan jadwal rilis publik 2–4 mingguan.
3. **Kepatuhan Negara & Kebijakan:**
   - Pendaftaran **PSE Lingkup Privat (Komdigi)** sebelum menerima pembayaran langganan publik.
   - Pembaruan [`LegalCopy`](file:///Users/apple/Downloads/ramadhan/ngaji_tahawwulat/lib/core/legal_copy.dart) untuk mencakup pasal langganan, hak akses vs milik permanen, serta **halaman web Hapus Akun** sebagai pasangan fitur `DELETE /api/v1/maktabah/me` yang sudah aktif di aplikasi.

---

## 3. Matriks Tier & Hak Akses (*Gratis* vs *Pro* vs *Milik* vs *Lembaga*)

Daripada membatasi jumlah pencarian atau perangkat gratis, monetisasi diarahkan pada **kedalaman konten & alat produktivitas**.

| Komponen | Gratis (`free`) | Pro *All-Access* (`pro`) | Pemilik Satuan (`owned`, mis. `syarh_al_usus`) | Lembaga (`majelis`) |
| :--- | :--- | :--- | :--- | :--- |
| **43 Kitab Arab Dasar (PDF Standar)** | Penuh & Offline *(bebas login)* | Penuh & Offline | Penuh & Offline | Penuh & Offline |
| **Pencarian Frasa Persis Lintas Kitab** | **Tanpa batas harian** (pada 43 kitab gratis) | **Tanpa batas** seluruh korpus + filter bab + kedekatan kata | Sesuai tier akun | Penuh |
| **Edisi *Thab'ah Maktabah* (Tahqiq)** | Sampel awal per kitab | **Penuh seluruh kitab bertahqiq + update OTA** | Sesuai kitab dibeli | Penuh per kursi |
| **Buku Terjemahan Indonesia (+ Dwibahasa)** | Sampel awal per kitab | **Penuh semua terjemahan** | Jika dibeli satuan | Penuh per kursi |
| **Kitab Induk `Syarh al-Usus`** | Sampel 30 halaman | **Terbuka selama Pro aktif** *(+ permanen jika 24 bln)* | **Milik permanen selamanya** | Penuh per kursi |
| **Alat Riset & Majelis** | Markah lokal & Wird dasar | Tautan Matan–Syarh, Lembar Majelis, Sitasi, Muraja'ah Harian | Sesuai tier akun | Ditambah penugasan kelas ustadz |
| **Batas Perangkat Terautentikasi** | Tanpa batas (konten gratis offline) | **3 perangkat** lintas OS | **3 perangkat** lintas OS | **1–3 perangkat / kursi** |
| **Tetap Milik Setelah Berhenti?** | Ya (43 kitab gratis) | **Ya setelah 24 bulan Pro berturut-turut** *(kebijakan Legacy)* | **Ya, selamanya** | Selama kontrak lembaga |

> **Aturan Pencarian:** Mode pencarian baku **tetap Frasa Persis** (*exact phrase*). Jika kelak ditambahkan *Mode Akar Kata*, posisikan sebagai **toggle eksplisit terpisah** (*"Perluas dengan Akar Kata"*) — tidak pernah aktif diam-diam agar selaras dengan komitmen akurasi Syamilah.

---

## 4. Peta Fitur Pro (*Scholar & Workspace*) Berdasarkan Prioritas

### Gelombang MVP Pro (Peluncuran Direct Perdana)
1. **Reader Naskah Tahqiq (*Thab'ah Maktabah*) & Dwibahasa:** tampilan *reflow* Arab terverifikasi dengan *popover* catatan kaki, pembeda visual versi koreksi (*v1 → v2*), dan mode sejajar Arab–Indonesia untuk judul terjemahan.
2. **Tautan Matan–Syarh:** mengetuk ibarah pada *Al-Usus wa al-Munthalaqat* langsung membuka syarahnya di *Syarh al-Usus* berdampingan (dan rujukan silang antar-kitab).
3. **Lembar Majelis (*Dossier Kajian*):** mengumpulkan kutipan ibarah bertashih + terjemah + catatan pribadi ke dalam folder tematik, lalu mengekspornya langsung menjadi teks siap kirim WhatsApp, `.docx` / `.md` / PDF ber-daftar pustaka, atau tampilan presentasi.
4. **Salin Ibarah dengan Sitasi Otomatis (Terbatas Wajar):** setiap salinan otomatis melampirkan rujukan kitab, bab, halaman cetak, & edisi tahqiq; dibatasi batas salin wajar per sesi/hari untuk mencegah penyedotan naskah massal.
5. **Muraja'ah Harian & Wird Mutalaah Privat:** memunculkan kembali 3–5 ibarah yang pernah ditandai pengguna (*spaced repetition*) + target mutalaah pribadi dengan **2 hari jeda/pekan** agar konsisten tanpa tekanan publik.
6. **Pencarian Syamilah Lanjutan & Catatan Rilis Edisi:** filter per kitab/bab, kedekatan kata dalam satu halaman, log pembaruan ralat/kitab baru tiap rilis, serta sinkronisasi penuh 3 perangkat.
7. **Langganan Wakaf & Kebijakan Milik 24 Bulan:** fitur donatur membeli kursi Pro dalam bentuk kode akses (`redeem_codes` yang sudah ada) untuk dibagikan ke santri/majelis, serta hak milik permanen konten terunduh bagi pelanggan setia **24 bulan Pro berturut-turut**.

### Gelombang Ekspansi 1 (Pasca Peluncuran Pro)
8. **X-Ray Musthalahat & A'lam:** panel istilah khas Fikih Tahawwulat (*al-Rukn al-Rabi'*, *al-Ghusya'iyyah*, *Fikih al-Mawaqif*, *al-Qawasim*), kartu definisi resmi, & seluruh kemunculannya lintas 44 kitab.
9. **Kartu Ayat & Hadis:** ketuk ayat atau hadis di naskah Tahqiq untuk rasm Utsmani, nomor ayat, dan takhrij ringkas.
10. **Mode Skripsi:** ekspor sitasi RIS/BibTeX (Zotero/Mendeley) + format catatan kaki akademis.
11. **Mode Komparasi Multi-Tab (Desktop & Tablet):** buka 2–4 kitab bersebelahan secara bersamaan.

### Gelombang Ekspansi 2 (Lembaga & Lanjutan)
12. **Lisensi Majelis / Pesantren (B2B):** kursi santri kolektif, penugasan bab oleh pengajar, dan pantau progres baca santri (tanpa mengakses catatan pribadi).
13. **Audio Dars Tersinkron:** audio kajian terhubung langsung ke posisi halaman/bab terkait.
14. **Tanya Pustaka Berbasis Kutipan *(Opsional/Riset)*:** tanya-jawab bahasa alami yang **hanya** mengutip teks 44 kitab + tautan halaman, menolak pertanyaan fatwa, dan terpisah penuh dari mesin pencarian Frasa Persis.

---

## 5. Strategi Harga & Unit Ekonomi Nyata (Midtrans vs Play Store)

### A. Struktur Harga yang Disarankan

| Paket | Harga Direct *(Midtrans)* | Harga Play Store *(incl. buffer 15% + PPN)* | Catatan |
| :--- | :--- | :--- | :--- |
| **Pro Bulanan** | **Rp 29.000 / bln** *(Non-VA)* | **Rp 35.000 / bln** | Jangkar pembanding; Direct tanpa VA agar margin tidak tergerus Rp 4.000 |
| **Harga Intro Bulan Pertama** | **Rp 9.000** *(bulan ke-1)* | **Rp 9.000** *(Intro Price)* | **Menggantikan Free Trial 7 hari** agar tidak dieksploitasi untuk *bulk download* |
| **Pro 6 Bulan** | **Rp 139.000 / 6 bln** | **Rp 169.000 / 6 bln** | Cocok per semester pesantren/kuliah |
| **Pro Tahunan** *(Jangkar Utama)* | **Rp 199.000 / thn** | **Rp 249.000 / thn** | ~Rp 16–20 rb/bln; rasio 6,9× bulanan sesuai pola industri riset |
| **Syarh al-Usus (Putus)** | **Rp 99.000** | **Rp 129.000** | Tetap ada untuk pembeli satuan permanen |
| **Paket Santri & Wakaf** | Diskon kolektif / kode | *Redeem via Web* | Khusus pesantren & program wakaf santri |

### B. Pengendalian Kebocoran Margin & Churn di Jalur Direct
- **Blokir Virtual Account (VA) untuk Paket Bulanan Rp 29.000:** biaya tetap VA (±Rp 4.000 + PPN) memakan >15% nominal transaksi (lebih kecil bersihnya dibanding Play Store). Untuk Direct bulanan, sediakan **auto-debit GoPay/Kartu** atau **QRIS (0,7%)** saja; VA hanya aktif mulai paket 6 bulan / tahunan.
- **Dorong Paket Tahunan sebagai Fokus Utama:** baik di QRIS (Rp 197 rb bersih), VA (Rp 194 rb bersih), maupun Play Store (Rp 190 rb bersih jika incl. PPN + 15% fee), margin paket tahunan hampir seragam dan menekan *churn*.

---

## 6. Arsitektur Lintas Jalur Distribusi (`Direct` → `Play Store` → `iOS`)

| Jalur | Mekanisme Pembayaran | Aturan Kepatuhan Toko & Teknis |
| :--- | :--- | :--- |
| **Direct Release (APK Android, macOS, Windows, Web)** | Midtrans (QRIS/GoPay/Kartu/VA >Rp 50rb) + Kode Akses / Wakaf | OTA self-update resmi tetap aktif; diluncurkan **lebih dulu** sebagai kanal utama. |
| **Google Play Store (`flavor: playstore`)** | Google Play Billing (`in_app_purchase`) + RTDN Pub/Sub OIDC | 1) Pisahkan source set `src/direct/` agar **`REQUEST_INSTALL_PACKAGES` & installer APK hilang 100%** (cek `aapt dump permissions` di CI).<br>2) **Anti-Steering Keras:** sembunyikan UI Midtrans **dan tombol Kode Akses/Redeem** di build Play Store (penukaran kode/wakaf dilakukan di web, lalu cukup login di app Play Store).<br>3) Disarankan mendaftar akun **Organisasi (badan usaha + D-U-N-S)** agar bebas syarat 12 tester × 14 hari & siap *User Choice Billing* Indonesia. |
| **iOS App Store** | **Mode Reader App** (*consumption-only*, tanpa IAP di tahap awal) | Pengguna membeli lewat web/Direct lalu login di iOS. Jika ingin tautan ke web akun, wajib memakai *External Link Account Entitlement* tanpa menawarkan StoreKit IAP bersamaan. |

---

## 7. Penguatan Teknis & Keamanan Model Langganan (`maktabah.openturath.id`)

### Status Aktual Backend & Klien Hari Ini (Hasil Audit Kode Nyata)
- **Sudah Ada:** `DELETE /api/v1/maktabah/me`, verifikasi `signature_key` webhook Midtrans, `token_version` untuk revokasi sesi, `max_devices = 3`, `/health` bebas field `env`, dan kalibrasi *Fahras* 44/44 serta pemisah `Penerbit`/`Cetakan` di klien (`d0091329`).
- **Yang Harus Ditingkatkan Sebelum Menjual Pro:**
  1. **Deploy Sinkronisasi VPS:** pastikan endpoint `/free-package`, `/banners`, `/config/update`, dan 44 berkas `.otbook` + `maktabah.db` terbaru sudah aktif di VPS produksi.
  2. **Tabel `entitlements` Agnostik Sumber:** satukan sumber hak (`midtrans`, `google_play`, `code`, `wakaf`, `vip`, `legacy_24m`) dengan `scope` (`pro` atau `book:<id>`). Berhenti berlangganan Pro **tidak pernah** mencabut hak `owned` satuan (mis. *Syarh al-Usus*) maupun hak permanen `legacy_24m`.
  3. **TTL Lisensi Konten Pro Pendek:** hentikan TTL 180 hari untuk konten langganan. Konten Pro memakai **`expires_at = min(pro_expires_at + 7 hari grace, now + 30 hari)`** dan diperbarui otomatis di latar belakang selama langganan aktif.
  4. **Verifikasi Ketat Billing Play Store:** `POST /api/v1/maktabah/billing/google-play/verify` wajib memverifikasi `purchaseToken` ke Google Play Developer API secara idempoten, dan endpoint RTDN wajib memvalidasi token **OIDC Pub/Sub + `audience`**.
  5. **Perlindungan Naskah Tahqiq / Terjemahan:** seluruh payload `reflow` / `bilingual` tetap berada dalam kontainer terenkripsi `.otbook` (hanya didekripsi dengan CEK dari lisensi Pro aktif), disertai batas salin/ekspor harian per akun agar tidak mudah disedot otomatis.

---

## 8. Peta Jalan Eksekusi Bertahap (Dengan Gerbang Lulus Per Fase)

### Fase 0 — Legalitas, Keamanan, & Sinkronisasi Produksi *(2–3 Pekan, Paralel)*
- [ ] Amankan izin tertulis hak cipta karya Al-Habib Abu Bakr al-'Adni + tetapkan Manhaj Tahqiq & Muhaqqiq/Pentashih.
- [ ] Daftarkan PSE Lingkup Privat Komdigi, verifikasi badan usaha/pajak, & bangun **halaman web Hapus Akun** + perbarui `LegalCopy` untuk Pro.
- [ ] Deploy pembaruan backend lokal + 44 `.otbook` terkalibrasi + `maktabah.db` bersih ke VPS `maktabah.openturath.id`.
- *Gerbang Lulus:* perjanjian hak cipta ditandatangani & seluruh endpoint produksi (`health`, `free-package`, `catalog`) terverifikasi bersih.

### Fase 1 — Mesin Entitlement Pro & Penguatan Keamanan *(2 Pekan)*
- [ ] Tambah tabel `entitlements` agnostik sumber + dukungan *TTL dinamis 30 hari* untuk lisensi Pro + kebijakan *Legacy 24 Bulan*.
- [ ] Tambah paket langganan Pro di Midtrans (Tahunan + Bulanan non-VA via QRIS/GoPay/Kartu + Harga Intro Rp 9.000) & sistem *Langganan Wakaf* pada `redeem_codes`.
- [ ] Pisahkan build flavor Android `direct` vs `playstore` sejak awal di Gradle & CI (`aapt dump permissions`).

### Fase 2 — Pilot Tahqiq & Reader Pro *(3–5 Pekan, Paralel dengan Fase 1)*
- [ ] Selesaikan **1 kitab pilot (*Al-Usus wa al-Munthalaqat*)** dalam format *Thab'ah Maktabah* lengkap dengan penjajaran **Tautan Matan–Syarh**.
- [ ] Bangun UI **Reader Tahqiq + Mode Dwibahasa**, **Lembar Majelis**, **Muraja'ah Harian**, **Wird Privat**, **Salin + Sitasi Otomatis**, dan **Catatan Rilis Edisi**.
- [ ] Ukur kecepatan nyata tim Muhaqqiq & Pentashih sebelum menetapkan jadwal rilis rutin bulanan.
- *Gerbang Lulus:* Lajnah menyetujui kitab pilot & simulasi uji penetrasi lisensi Pro (TTL + batas salin) lulus.

### Fase 3 — Peluncuran Pro Jalur Direct *(APK, macOS, Windows, Web)*
- [ ] Rilis paket Pro Direct terlebih dahulu dengan Tahunan sebagai paket utama + Langganan Wakaf.
- [ ] Pantau konversi Harga Intro → perpanjangan, rasio Tahunan/Bulanan, dan *feedback* majelis sebelum masuk toko aplikasi.

### Fase 4 — Rilis Google Play Store (`playstore` flavor)
- [ ] Integrasi `in_app_purchase` (Play Billing) + verifier server-to-server + webhook RTDN tervalidasi OIDC.
- [ ] Lengkapi formulir Data Safety, siapkan akun reviewer Play Console, dan rilis (disarankan pakai akun **Organisasi**; siapkan *User Choice Billing* Indonesia bila tersedia).

### Fase 5 — Ekspansi iOS (*Reader App*) & Lisensi Majelis/Pesantren (B2B)
- [ ] Rilis iOS App Store sebagai *Reader App* (login akun Pro/Direct).
- [ ] Bangun fitur *X-Ray Musthalahat*, *Mode Skripsi (RIS/BibTeX)*, *Audio Dars Tersinkron*, dan paket kolektif *Lisensi Majelis/Pesantren*.

---

## Keputusan Pemilik Sebelum Eksekusi Dimulai

- [ ] **Pemegang Hak & Royalti:** kepastian pihak ahli waris/lembaga penulis, bentuk izin tertulis, dan persentase bagi hasil (bila ada).
- [ ] **Tim Ilmiah:** nama Muhaqqiq, Lajnah Pentashih, Penerjemah, dan pihak pemberi *taqdim*.
- [ ] **Entitas Usaha & Pajak:** badan usaha penjual untuk PSE, akun Play Organisasi (D-U-N-S), dan skema PKP vs UMKM.
- [ ] **Keputusan Kanal iOS:** *Reader App* (tanpa IAP) atau StoreKit IAP penuh.
- [ ] **Kebijakan *Milik Permanen 24 Bulan* & Harga Santri/Wakaf:** kepastian pemberlakuannya saat peluncuran Pro perdana.
