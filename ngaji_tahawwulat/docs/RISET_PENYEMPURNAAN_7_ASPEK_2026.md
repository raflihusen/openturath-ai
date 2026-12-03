# Riset Komprehensif 7 Aspek Penyempurnaan Total — Ngaji Tahawwulat

- **Tanggal:** 3 Desember 2026
- **Status:** Dokumen Riset & Cetak Biru (belum ada perubahan kode sebelum disetujui)
- **Referensi Produk Kelas Dunia:** *Ghost CMS*, *Substack (Posts & Notes)*, *Are.na*, *Cosmos.so*, *Readwise Reader*, *LiquidText*, *Apple Books*, *Literal.club*, *Maven*, *Udemy*, dan arsitektur *Offline-First Outbox Sync*.
- **Bahasa Visual Terkunci:** **Opsi B — *Quiet Architectural Grid*** (`#FFFFFF` / `#0B0C0E`, garis rambut 1px, sudut tajam `4/6/8px`, aksen Biru Tinta Arsip `#1E3A5F` / `#8BB4E7`).

---

## Ringkasan Eksekutif

Aplikasi **Ngaji Tahawwulat** kini sudah memiliki fondasi 3 pilar (**Komunitas · Modul · Kitab**) dengan 55/55 test Flutter dan 8/8 pytest backend. Namun untuk naik kelas dari *"berfungsi baik"* menjadi **produk berkelas dunia yang benar-benar matang, nyaman dipakai setiap hari, tahan kondisi offline pesantren, dan mudah Anda kelola sendiri sebagai Penulis/Admin**, riset atas 7 aspek menemukan **22 celah peningkatan strategis** yang dirangkum di bawah ini.

---

## Aspek 1 — Visual, Micro-UX, Tipografi Arab-Latin (Bidi) & Kesan Pertama

### Temuan Riset (*Are.na × Cosmos.so × Arabic-Latin Bidi Best Practices*)
- Skrip Arab memiliki tinggi vertikal lebih besar daripada Latin (harakat/tashkil & huruf memanjang), sehingga membutuhkan `line-height` minimal `1.75–1.95` dan penskalaan optis `+1–2px` saat berdampingan dengan teks Latin.
- Pembuatan layar muat dengan **Architectural Skeleton** (garis/blok tipis 1px) jauh lebih tenang daripada spinner melingkar yang melompat-lompat.
- Command Palette (`⌘K`) seharusnya menjadi *pintu tunggal* mencari seluruh ekosistem, bukan hanya 1 tab.

### Celah Nyata di Aplikasi Saat Ini & Rencana Penyempurnaan
1. **Onboarding Belum Mencerminkan 3 Pilar:** `onboarding_copy.dart` & `onboarding_art.dart` masih hanya membahas pembaca PDF kitab. Perlu diperbarui menjadi 4 slide ringkas yang memperkenalkan **Komunitas Artikel, Modul Belajar PDF+TOC, Pustaka Kitab Offline, & Privasi/Amanah Ilmu** dalam estetika Opsi B.
2. **Unified `⌘K` Command Palette Lintas 3 Pilar:** Perluas `QuickSearchDialog` agar satu kolom pencarian langsung menampilkan hasil terkelompok: **Artikel Komunitas** · **Modul & Pelajaran** · **Kitab & Naskah Arab FTS5**.
3. **Skeleton Loading & Indikator Offline Tenang:** Ganti spinner polos pada daftar feed/modul/kitab dengan *architectural skeleton* 1px, dan tambahkan penanda status kecil (`Mode Offline`) saat perangkat tidak tersambung internet.

---

## Aspek 2 — Pengalaman Komunitas, Diskusi & Berbagi Organik (*Substack × Literal.club*)

### Temuan Riset
- **Ghost / Substack** menjaga kualitas komunitas dengan memisahkan tulisan kurasi Penulis dari diskusi berutas yang tertib, serta menyediakan pratinjau sebelum terbit dan tautan rujukan langsung antar konten.
- **Literal.club** mendorong pertumbuhan organik paling efektif melalui **Kartu Kutipan (*Quote Card*)** estetik yang menghormati arah teks Arab (`RTL`) vs Latin (`LTR`) secara otomatis saat dibagikan ke WhatsApp / Instagram Story.

### Celah Nyata & Rencana Penyempurnaan
4. **Cross-Pillar Linking di Artikel:** Penulis dapat menautkan artikel langsung ke **Kitab + Halaman tertentu** atau **Modul + Pelajaran tertentu** (*embed card* 1px elegan di dalam artikel yang bila diketuk langsung melompat ke halaman kitab/modul terkait).
5. **Quote-Card Generator (Bagikan ke WhatsApp / IG Story):** Dari artikel Komunitas maupun teks Reflow Kitab, pengguna dapat mengetuk **"Buat Kartu Kutipan"** → memilih latar (`Putih Arsip` / `Hitam OLED` / `Biru Tinta`), atur perataan Arab/Latin otomatis, lalu simpan/bagikan sebagai gambar PNG berkualitas tinggi lengkap dengan atribusi sumber & judul kitab.
6. **Laci Aktivitas / Notifikasi Balasan:** Tab/ikon lonceng ringkas agar pembaca tahu saat Penulis membalas komentarnya atau ada artikel baru yang disematkan.

---

## Aspek 3 — Pedagogi & Ruang Belajar Modul (*Udemy × Maven × Craft*)

### Temuan Riset
- Tingkat penyelesaian kursus melonjak drastis saat materi bisa **diunduh 1-klik untuk offline**, dilengkapi **catatan pribadi per pelajaran**, **tanya-jawab kontekstual di bawah materi**, dan kelanjutan belajar (*Resume*) 1-klik.

### Celah Nyata & Rencana Penyempurnaan
7. **Unduh Offline 1 Modul Sekaligus:** Tambahkan tombol **"Unduh Semua PDF Modul"** dengan progres (`3/8 PDF tersimpan`) dan indikator ikon offline per pelajaran agar santri/pelajar bisa belajar penuh di tempat tanpa sinyal.
8. **Catatan Pribadi & Diskusi per Pelajaran:** Di `CourseWorkspaceScreen`, tambahkan panel/tab pendamping **`Ringkasan` · `Catatan Saya` · `Tanya Jawab`** (diskusi per pelajaran memakai mesin komentar berutas + label `Penulis` yang sama).
9. **Watermark Forensik pada PDF Modul:** Terapkan `ForensicWatermarkOverlay` pada PDF materi modul di `CourseWorkspaceScreen` agar materi buatan Anda terlindungi dari penyebaran liar sebagaimana kitab utama.
10. **Alur Aktivasi Modul Berbayar:** Sambungkan modul berbayar (`is_free = false`) ke `PaymentCheckoutSheet` (Midtrans) dan `RedeemCodeSheet` (kode akses pesantren/majelis) dengan pratinjau gratis pada Pelajaran 1 (`is_preview = true`).

---

## Aspek 4 — Pro Reader Kitab Ilmiah (*Readwise Reader × LiquidText × Shamela*)

### Temuan Riset
- Pada desktop, **LiquidText** dan **Readwise Reader** menghindari *modal bottom sheet* untuk catatan kaki karena memutus garis pandang; catatan kaki dibuka sebagai **Popover mengambang** tepat di samping teks atau di panel kanan.
- Peneliti membutuhkan **sorotan multi-warna (*highlights*)** yang dapat diekspor ke Markdown lengkap dengan rujukan halaman cetak.

### Celah Nyata & Rencana Penyempurnaan
11. **Desktop Footnote Popover / Side Peek:** Pada mode Reflow desktop, ketuk angka hasyiyah menampilkan popover tenang atau langsung muncul di panel kanan tanpa menutup halaman kitab.
12. **Sorotan Teks Persisten (*Highlights*) di Mode Reflow:** Mendukung 3 warna sorotan halus (*Arsip Biru*, *Manuskrip Kuning*, *Marja Hijau*) yang tersimpan ke `ReadingProgressService` & tersinkron ke VPS, serta tampil terkelompok di panel Catatan.
13. **Ekspor Catatan & Markah ke Markdown (`.md`):** Tombol **"Ekspor Catatan"** di panel Catatan Reader & layar `BookmarkScreen` untuk menyalin/menyimpan seluruh faedah 1 kitab beserta nomor halaman cetak (`ص ٤٥`).

---

## Aspek 5 — Studio Admin & CMS Penulis (*Ghost CMS × Substack Dashboard*)

### Temuan Riset
- **Ghost CMS** memisahkan secara tegas peran *Admin/Editor* dari *Member/VIP*, menyajikan **editor bebas distraksi dengan pratinjau langsung (Live Preview)**, manajemen **Draf & Terbit**, serta alur unggah aset tanpa menyentuh terminal.

### Celah Nyata & Rencana Penyempurnaan
14. **Pemisahan Ketat Role `admin` vs `vip` vs `reader` (Keamanan Kritis!):**
    - Tambahkan konfigurasi `MAKTABAH_ADMIN_EMAILS` di VPS & `isAdmin` di `MaktabahSessionUser`.
    - **Hanya email Admin milik Anda** yang mendapat akses tulis/edit/hapus artikel, kelola modul, dan hapus komentar orang lain; akun **VIP** tetap memiliki akses baca penuh semua kitab/modul tanpa hak mengubah konten!
15. **Studio Admin Terpadu di Dalam Aplikasi (`Akun → Studio Admin`):**
    - **Manajer Artikel:** Daftar semua artikel (*Terbit* & *Draf*), tombol **Edit**, **Hapus**, **Pin/Unpin**, dan **Editor Split-Preview** (tulis kiri, pratinjau persis seperti pembaca termasuk blok Arab RTL di kanan, unggah gambar sampul, dan pilih tautan kitab/modul).
    - **Course & PDF Builder:** Buat/Edit/Hapus Modul, Bab, dan Pelajaran; **File Picker PDF lokal** langsung dari Mac/Android/iOS yang mengunggah ke `/admin/courses/.../upload-pdf` lalu menampilkan hasil **TOC otomatis** (bisa diedit/ditambah sebelum disimpan!).
    - **Ringkasan Analitik Nyata:** Jumlah pengguna terdaftar, pembaca aktif 7 hari, artikel terpopuler, progres penyelesaian modul, dan rekap kode akses/penjualan.
16. **Perluasan Web Admin Panel VPS (`/api/v1/maktabah/admin/panel`):**
    - Tambahkan tab **Artikel Komunitas** dan **Upload Modul PDF** di panel web browser agar Anda bisa mengelola konten baik dari aplikasi maupun langsung dari browser laptop mana saja.

---

## Aspek 6 — Arsitektur Offline-First, Keamanan & Kebersihan Kode

### Temuan Riset (*Flutter Offline-First Outbox Pattern*)
- UI tidak boleh langsung blank/error saat internet putus: **cache lokal adalah sumber kebenaran pertama**, dan mutasi offline masuk ke **Outbox Sync Queue** dengan *idempotency key* untuk dikirim otomatis saat jaringan kembali.

### Celah Nyata & Rencana Penyempurnaan
17. **Cache Lokal Komunitas & Katalog Modul:** Simpan snapshot JSON terakhir feed Komunitas, detail artikel yang pernah dibuka, serta katalog & silabus Modul di penyimpanan lokal (`SharedPreferences` / file cache) sehingga tetap terbuka instan saat offline.
18. **Outbox Sync Queue untuk Progres Modul & Interaksi:** Saat pengguna menandai pelajaran selesai atau membaca halaman modul ketika offline, simpan mutasi di antrean lokal dan otomatis kirim ke VPS begitu koneksi pulih.
19. **Rate-Limiting & Proteksi Anti-Spam Komentar di Backend:** Tambahkan pembatas laju (*rate-limit*) khusus komentar & like di `community_courses.py` serta sanitasi teks/URL untuk mencegah spam dan tautan berbahaya.
20. **Pembersihan File Warisan Tak Terpakai (*Codebase Hygiene*):** Audit & hapus widget sisa OpenTurath AI yang tidak lagi dipakai di `ngaji_tahawwulat` agar proyek ramping dan bebas kebingungan.

---

## Aspek 7 — Pertumbuhan Organik & Ekosistem Beradab

### Celah Nyata & Rencana Penyempurnaan
21. **Halaman Share Web Artikel Berkelas (`/share/post/{slug}`):** Desain ulang halaman HTML publik dengan estetika Opsi B (tipografi serif + dukungan Arab RTL + meta OpenGraph lengkap untuk pratinjau WhatsApp/Telegram) + tombol tenang menuju halaman unduh aplikasi.
22. **Alur Belajar Terhubung (*Artikel → Modul → Kitab*):** Rekomendasi halus berbasis tautan nyata dari Penulis di akhir artikel dan modul agar pembaca memahami peta belajar Fikih Tahawwulat secara runtut.

---

## Peta Jalan Eksekusi Bertahap (Usulan Prioritas)

Agar setiap tahap teruji tuntas, stabil, dan langsung terasa manfaatnya:

| Tahap | Fokus Utama | Dampak Terbesar |
|---|---|---|
| **Tahap 1 — Fondasi Admin & Keamanan** *(Paling Mendesak)* | `#14` Pemisahan ketat `admin` vs `vip`, `#15` **Studio Admin** in-app (Editor Artikel Split-Preview + Edit/Hapus/Draf + Upload PDF Modul lokal & editor TOC), `#16` perluasan Web Admin Panel, `#19` rate-limit anti-spam. | Anda langsung bisa menulis, mengedit, mengelola draf, dan mengunggah modul PDF+TOC sendiri dengan aman. |
| **Tahap 2 — Offline-First, Modul Pro & Komunitas Hidup** | `#17` Cache lokal Komunitas & Modul, `#18` Outbox Sync Queue, `#7` Unduh Offline 1 Modul, `#8` Catatan & Diskusi per pelajaran, `#9` Watermark PDF Modul, `#4` Cross-Pillar Linking, `#5` Quote-Card PNG Sharing, `#21` Share Web Opsi B. | Aplikasi benar-benar tahan offline, interaktif, dan mudah dibagikan secara organik ke WhatsApp/IG. |
| **Tahap 3 — Polish Visual, Unified `⌘K` & Pro Reader Ilmiah** | `#1` Onboarding 3 pilar, `#2` Unified `⌘K` lintas 3 pilar, `#3` Architectural Skeleton & badge Offline, `#11` Desktop Footnote Popover, `#12` Multi-color Highlights Reflow, `#13` Ekspor Catatan Markdown, `#20` Bersih-bersih kode lama. | Kualitas visual & pengalaman riset setara *Readwise Reader × Craft × Substack*. |

---

## Konfirmasi Sebelum Eksekusi

Belum ada satu baris kode pun yang diubah dalam riset ini. Sebelum saya mulai mengeksekusi:
1. **Email Admin/Penulis Anda:** Email mana saja yang diberi peran `admin` (mis. `mas.raflihusen@gmail.com`, `hus180402@gmail.com`)?
2. **Urutan Eksekusi:** Apakah Anda setuju kita eksekusi berurutan **Tahap 1 → Tahap 2 → Tahap 3**, atau ada item tertentu yang ingin diprioritaskan/dilewati?
