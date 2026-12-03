# Riset Mendalam Desain Minimalis Fresh, Komunitas Artikel & Modul Fikih Tahawwulat

- **Tanggal:** 3 Desember 2026
- **Tujuan:** Menetapkan arah desain minimalis yang benar-benar segar (*anti-AI-slop*) dan arsitektur produk 3-pilar untuk **Ngaji Tahawwulat** (**Komunitas Artikel + Modul Belajar ala Udemy + Pustaka Kitab**) sebelum melakukan perubahan kode apa pun.
- **Sumber Riset Utama:** Analisis pola UI/UX *Cosmos.so*, *Are.na*, *Read.cv*, *Substack (Posts & Notes)*, *Mymind*, *Apple Books macOS*, *Literal.club*, *Craft*, *Maven*, *Skool*, dan *Udemy*, dipadukan dengan prinsip *Swiss Editorial Grid* dan *Japanese Ma* (ruang negatif aktif).

---

## 1. Diagnosis: Mengapa Desain Minimalis Sering Jatuh Menjadi "AI Slop"?

Dari riset atas tren counter-movement desain 2025–2026 terhadap *AI slop*, ada 5 ciri yang membuat sebuah aplikasi langsung terasa seperti "template buatan AI":

1. **Box-itis (Segala Sesuatu Dibungkus Kartu):** Setiap bagian kecil ditaruh di dalam kartu putih ber-border dan berbayangan, padahal di *Substack*, *Are.na*, *Read.cv*, dan *Craft*, **halaman itu sendiri adalah kertas**, dan struktur dibangun oleh **tipografi, jarak lega (*Ma*), serta garis rambut 1px**.
2. **Dekorasi Tanpa Fungsi:** Pill/badge huruf kapital di atas judul, bola cahaya gradien (*glow orb*), ikon berwarna-warni dalam kotak pastel, dan subjudul klise yang menjelaskan hal yang sudah jelas.
3. **Palet Klise:** Untuk aplikasi Islami, hampir semuanya jatuh ke hijau zamrud + emas pekat yang terkesan berat/kuno; sementara untuk aplikasi kursus, jatuh ke biru/ungu neon SaaS generik.
4. **Halaman Terasa Kosong/Mati Saat Data Baru Sedikit:** Aplikasi buku murni terasa sepi jika hanya 1–2 kitab. Menjadikan **Komunitas (tulisan berkala Anda)** dan **Modul Belajar (bab demi bab)** sebagai tulang punggung membuat aplikasi **selalu hidup, relevan, dan layak dibuka setiap hari**.
5. **Navigasi Terpecah:** Menggabungkan komunitas + kursus + pustaka dengan cara menumpuk terlalu banyak tab, widget samping, dan notifikasi seperti Facebook/Discord/Circle versi berat.

---

## 2. Tiga Pilihan Arah Visual Minimalis Fresh (Untuk Dipilih Sebelum Eksekusi)

Semua opsi berikut **100% keluar dari desain OpenTurath AI**, bebas klise hijau-emas, dan memenuhi kontras WCAG AA:

| Aspek | **Opsi A — *Editorial Journal*** *(Substack × Kinfolk × Read.cv)* | **Opsi B — *Quiet Architectural Grid*** *(Are.na × Cosmos.so × Swiss)* | **Opsi C — *Warm Paper Studio*** *(Mymind × Literal.club × Apple Books)* |
|---|---|---|---|
| **Kesan Utama** | Seperti majalah pemikiran & jurnal ilmiah berkelas yang hangat dan akrab. | Tajam, modern, intelektual, bersih seperti galeri arsitektur / museum modern. | Paling tenang, organik, tanpa garis tajam, fokus kenyamanan baca panjang. |
| **Kanvas Light / Dark** | Kertas gading `#F9F8F4` / Arang hangat `#131312` | Putih bersih `#FFFFFF` / Hitam pekat `#0B0B0B` | Pasir linen `#F4F0E8` / Obsidian lembut `#141311` |
| **Aksen Tunggal** | **Terracotta / Merah Bata Manuskrip (`#B54A35`)** — segar, hangat, berkarakter! | **Biru Tinta Arsip (`#1E3A5F`)** atau **Sage Gelap (`#3B5243`)** | **Tembaga Hangat (`#9E5B2B`)** |
| **Pemisah Struktur** | Garis rambut tipis 1px + ruang napas lebar, tanpa kotak kartu berlebihan. | Kisi garis rambut 1px presisi + nomor indeks monospasi (`01 / 12`). | Blok permukaan tonal lembut tanpa border (*borderless surfaces*). |
| **Tipografi** | Serif editorial (*Newsreader*) untuk judul artikel/modul + Sans bersih (*Outfit*) + Arab (*Scheherazade New* / *Lotus Lotfi*). | Sans geometris tajam + Monospace untuk angka bab/durasi/halaman + Arab murni. | Serif hangat untuk judul + Sans ringan + Arab berjarak lega. |
| **Cocok Jika Anda Ingin...** | Fokus kuat pada **artikel & komunitas pembaca** seperti Substack modern. | Tampil **paling fresh, berani, dan beda total** dari semua aplikasi kajian yang ada. | Nuansa **paling santai & nyaman** untuk belajar modul + membaca kitab berjam-jam. |

> **Rekomendasi Riset:** **Opsi A (*Editorial Journal* dengan aksen Terracotta / Biru Tinta Arsip)** atau **hybrid Opsi A + kisi presisi Opsi B**. Sangat cocok untuk kombinasi *tulisan panjang + diskusi bermutu + kurikulum modul + kitab Arab*, dan langsung terasa segar serta tidak pasaran.

---

## 3. Arsitektur Navigasi 3 Pilar Terpadu (*Tripartite Calm Navigation*)

Merujuk pola *Substack + Maven + Skool* yang disaring dengan filosofi *Japanese Ma*, seluruh fitur menyatu rapi dalam **4 tujuan utama saja** (tanpa duplikasi):

- **Desktop (`>= 960px`):** Rail samping ultra-ramping (`200px`, bisa diciutkan menjadi ikon) yang **otomatis menghilang** saat masuk ruang baca kitab/modul agar layar 100% fokus.
- **Mobile (`< 640px`):** Bilah navigasi bawah 4 ikon bersih (*border-top 1px*, tanpa kapsul mencolok).

| # | Menu | Isi & Fungsi Utama |
|---|---|---|
| **1** | **Komunitas** *(Beranda)* | Feed tulisan/artikel & catatan kajian yang Anda terbitkan. Pembaca bisa **Like, Komentar berutas, Share, dan Simpan**. Menjadi wajah utama yang selalu segar tiap kali aplikasi dibuka. |
| **2** | **Modul** | Daftar **Modul Fikih Tahawwulat** ala Udemy × Maven: silabus bertingkat (Bab → Pelajaran), materi PDF + TOC, progres selesai per pelajaran, dan catatan belajar. |
| **3** | **Kitab** | Pustaka kitab cetak/digital resmi (*Syarh al-Usus wa al-Munthalaqat*, dll.) dengan Pro Reader (Halaman Cetak PDF, Teks Reflow, FTS5, Hasyiyah, Audio Dars). |
| **4** | **Akun** | Artikel tersimpan, markah & catatan kajian lintas kitab/modul, profil, perangkat offline, pengaturan tema/bahasa — serta **Studio Penulis (khusus akun Admin Anda)** untuk menulis artikel & mengelola modul. |

---

## 4. Riset UX Pilar Komunitas & Artikel (*Substack × Medium × Literal*)

Agar komunitas terasa **tenang, ilmiah, dan bermutu** (bukan riuh seperti grup WhatsApp atau Twitter):

### A. Feed Komunitas (`Komunitas`)
- **Filter Topik Garis Bawah:** `Semua` · `Artikel` · `Catatan Singkat` · `Tersimpan` (atau tag topik seperti *Dasar Tahawwulat*, *Tanya Jawab*, *Pengumuman*).
- **2 Format Tulisan yang Anda Terbitkan:**
  1. **Artikel Panjang (*Essay / Kajian*):** Judul serif tegas, pratinjau 2–3 baris, gambar sampul opsional (rasio `16:9` bersih tanpa overlay teks), estimasi waktu baca (`5 mnt baca`), tanggal, dan label topik halus.
  2. **Catatan Singkat (*Notes / Faedah*):** Seperti *Substack Notes* — tulisan pendek 1–3 paragraf, kutipan Arab RTL, atau tautan langsung ke **halaman kitab tertentu** atau **pelajaran modul tertentu** (mis. *"Baca lanjutan bahasan ini di Modul 02 · Pelajaran 4"*).
- **Tata Letak Feed:** Kolom baca terpusat (`maxWidth: 680px` di desktop — nyaman dibaca seperti Substack, bukan melar 1400px!), dipisahkan oleh **garis rambut 1px** dan ruang lega, bukan kartu bertumpuk. Di kanan (desktop lebar) bisa ada 1 kolom kecil statis/opsional: *Postingan Disematkan (Pinned)* atau *Lanjut Modul Terakhir* agar layar desktop tetap seimbang.
- **Bar Interaksi Minimalis (di bawah setiap postingan):**
  - `♡ 42` **Suka (Like)** — animasi halus saat ditekan, langsung tersinkron ke VPS.
  - `💬 12` **Komentar** — membuka diskusi berutas.
  - `↗` **Bagikan (Share)** — Native Share Sheet di HP (WhatsApp, Telegram, dll.) atau salin tautan/kutipan rapi di desktop.
  - `🔖` **Simpan** — masuk ke daftar bacaan tersimpan pengguna.

### B. Halaman Baca Artikel & Diskusi Berutas (*Threaded Comments*)
- **Pengalaman Baca ala Substack/Medium:** Tipografi lebar baca ideal (`660px`), dukungan **Markdown + blok kutipan Arab RTL** (otomatis memakai *Scheherazade New* / *Lotus Lotfi* yang jernih), dan tombol **Bagikan Kutipan** (*Share Quote*).
- **Komentar Berutas 2 Tingkat:**
  - Komentar utama → Balasan (*Reply*) dengan indentasi garis vertikal tipis.
  - Balasan dari akun Anda otomatis diberi tanda halus **`Penulis`** agar pembaca langsung mengenali jawaban resmi.
  - Anda (sebagai Admin) bisa menyematkan (*Pin*) komentar terbaik atau menghapus komentar yang melanggar adab.
- **Sticky Composer:** Kotak tulis komentar menempel rapi di bawah layar tanpa menggeser posisi baca.

### C. Mode Penulis Khusus Anda (*Author Composer*)
- Hanya tampil bila akun yang login memiliki hak **`admin` / penulis** (ditentukan dari VPS).
- Tombol **`+ Tulis`** di pojok kanan atas Komunitas membuka editor bersih: Judul, Tipe (`Artikel` / `Catatan`), Tag Topik, Gambar Sampul (opsional), Isi Markdown (dengan tombol bantu sisip kutipan Arab RTL), serta pilihan **Simpan Draf / Terbitkan / Sematkan**.

---

## 5. Riset UX Pilar Modul Fikih Tahawwulat (*Udemy × Maven × Craft*)

Agar modul buatan Anda terasa jauh lebih bersih, tenang, dan mudah diikuti dibanding Udemy yang ramai:

### A. Halaman Daftar Modul (`Modul`)
- **Ringkasan Progres Aktif di Atas (jika pengguna sudah mulai belajar):** Satu baris bersih *Lanjutkan Belajar* (nama modul, pelajaran terakhir, progress bar tipis 3px, tombol `Lanjut`).
- **Kisi / Daftar Modul Bernomor:**
  - Setiap modul menampilkan: Nomor urut (`01`, `02`, `03`), Judul Modul, deskripsi singkat 1–2 baris, ringkasan isi (`6 Bab · 24 Materi · PDF`), dan indikator progres (`35% selesai`) atau status akses (`Gratis` / `Berbayar`).
  - Tanpa bintang rating palsu, tanpa countdown diskon fiktif, tanpa badge promo norak.

### B. Ruang Belajar Modul (*Split Course Workspace* ala Udemy × Craft)
- **Pada Desktop (`>= 960px`) — Split-Pane Fokus:**
  - **Panel Kiri (`320px`, bisa dilipat dengan 1 klik untuk Mode Fokus):** Memiliki 2 tab ringkas:
    1. **`Silabus` (Kurikulum Accordion):**
       - Daftar Bab (*Section*) yang dapat dibuka-tutup, berisi Pelajaran (*Lessons*).
       - Status visual jelas per pelajaran: `✓` (Selesai), `●` (Sedang dibuka), `○` (Belum dibaca), `🔒` (Terkunci / perlu akses).
       - Info format ringkas di kanan (`PDF · 12 hal`, `Bacaan · 5 mnt`, `Audio`).
    2. **`Daftar Isi (TOC)`:**
       - Menampilkan struktur Daftar Isi (sub-bab / halaman) dari **PDF pelajaran yang sedang dibuka** sehingga pelajar bisa melompat presisi ke poin tertentu dalam 1 klik!
  - **Panel Kanan (Kanvas Materi Utama):**
    - **Header Pelajaran:** Breadcrumb ringkas (`Modul 01 › Bab 2 › Pelajaran 5`) + tombol `Tandai Selesai` + `Markah` + `Mode Fokus`.
    - **Viewer Materi Terpadu (In-App, Nol Keluar Aplikasi):**
      - Jika pelajaran berformat **PDF**: langsung tampil menggunakan mesin **Pro Reader** kita (6 tema kertas, mode malam cerdas, zoom/fit-width, pencarian teks, catatan kaki, dan dukungan **unduh offline**).
      - Jika pelajaran berformat **Artikel/Ringkasan Markdown** atau **Audio Dars**: langsung tampil rapi di kanvas yang sama.
    - **Tab Pendamping di Bawah / Laci Materi:** `Ringkasan Pelajaran` · `Catatan Saya` · `Lampiran / Rujukan Kitab` · `Diskusi Pelajaran` (opsional, terhubung ke mesin komentar yang sama dengan Komunitas!).
    - **Footer Navigasi:** `← Pelajaran Sebelumnya` · **`Tandai Selesai & Lanjut →`**.

- **Pada Mobile (`< 640px`):**
  - Halaman **Detail Modul** menampilkan header modul + progress bar + **Accordion Silabus penuh**.
  - Mengetuk pelajaran langsung membuka **Ruang Materi PDF/Teks** layar penuh dengan laci bawah (*bottom sheet*) untuk berpindah Pelajaran (Silabus) atau melompat via **TOC PDF**.

---

## 6. Pemetaan Teknis ke Backend VPS (`ecosystem/openturath_maktabah`)

Backend FastAPI + SQLite Anda di `https://maktabah.openturath.id/api/v1/maktabah` (`port 8094`, kode di `ecosystem/openturath_maktabah/app/`) sudah siap diperluas tanpa perlu server baru:

### A. Modul Komunitas (Tabel & Endpoint Baru)
- **Tabel SQLite:**
  - `community_posts` (`id`, `slug`, `author_email`, `post_type` [`article`|`note`], `title`, `excerpt`, `body_md`, `cover_image_url`, `topic`, `linked_book_id`, `linked_lesson_id`, `is_pinned`, `is_published`, `likes_count`, `comments_count`, `created_at`, `updated_at`)
  - `community_likes` (`post_id`, `user_email`, `created_at` — *unique constraint* anti duplikat)
  - `community_comments` (`id`, `post_id`, `parent_comment_id`, `user_email`, `user_name`, `is_author`, `body`, `created_at`, `deleted_at`)
  - `community_bookmarks` (`post_id`, `user_email`, `created_at`)
- **Endpoint API:**
  - `GET /community/posts?type=&topic=&cursor=` (feed publik/member dengan status `liked_by_me`, `bookmarked_by_me`)
  - `GET /community/posts/{post_id}` (detail artikel + komentar berutas)
  - `POST /community/posts/{post_id}/like` (toggle like)
  - `POST /community/posts/{post_id}/bookmark` (toggle simpan)
  - `POST /community/posts/{post_id}/comments` & `DELETE /community/comments/{id}`
  - `POST /admin/community/posts`, `PATCH /admin/community/posts/{id}`, `DELETE /admin/community/posts/{id}` (khusus Admin/Penulis)
  - `GET /share/post/{slug}` (halaman pratinjau ringan/OpenGraph agar tautan yang dibagikan ke WhatsApp menampilkan judul & ringkasan artikel dengan rapi!)

### B. Modul Belajar Fikih Tahawwulat (Tabel & Endpoint Baru)
- **Tabel SQLite:**
  - `courses` (`course_id`, `order_index`, `title`, `subtitle`, `description_md`, `cover_url`, `is_free`, `price_idr`, `regular_price_idr`, `is_published`, `created_at`)
  - `course_sections` (`section_id`, `course_id`, `order_index`, `title`)
  - `course_lessons` (`lesson_id`, `section_id`, `course_id`, `order_index`, `title`, `lesson_type` [`pdf`|`article`|`audio`], `summary_md`, `pdf_file_key`, `pdf_page_count`, `toc_json`, `audio_url`, `duration_minutes`, `is_preview`, `is_encrypted`)
  - `course_lesson_progress` (`user_email`, `course_id`, `lesson_id`, `is_completed`, `last_pdf_page`, `updated_at`)
  - `course_enrollments` (`user_email`, `course_id`, `source` [`free`|`midtrans`|`redeem`|`vip`], `granted_at`)
- **Endpoint API:**
  - `GET /courses` (daftar modul + jumlah bab/pelajaran + progres pengguna)
  - `GET /courses/{course_id}` (detail modul lengkap dengan pohon `sections` → `lessons` + status selesai)
  - `GET /courses/{course_id}/lessons/{lesson_id}/pdf` (mengambil PDF materi — mendukung cache offline + proteksi akses)
  - `POST /courses/{course_id}/lessons/{lesson_id}/progress` (simpan halaman terakhir & tandai selesai)
  - Endpoint Admin / CLI packer untuk mengunggah PDF materi & mengekstrak **TOC PDF otomatis** (`pypdf`/`pymupdf`) saat Anda menambah modul baru!

---

## 7. Keputusan yang Perlu Kita Sepakati Sebelum Eksekusi

Agar tidak ada lagi langkah yang meleset dari keinginan Anda, ada **5 keputusan kunci** yang perlu disepakati terlebih dahulu:

1. **Arah Visual Minimalis Fresh:** Mana yang paling dekat dengan selera Anda — **Opsi A (*Editorial Journal* — Kertas Gading + Terracotta)**, **Opsi B (*Quiet Architectural Grid* — Putih/Hitam + Garis 1px + Biru Tinta/Sage)**, atau **Opsi C (*Warm Paper Studio* — Pasir Linen + Tembaga)**?
2. **Hak Akses Komunitas:**
   - Apakah **hanya Anda (Admin)** yang membuat postingan/artikel utama, sementara anggota bebas **Like, Komentar, dan Share**? *(Pola Substack/Newsletter Komunitas)*
   - Atau anggota juga boleh membuat postingan baru sendiri?
3. **Model Akses Modul Fikih Tahawwulat:**
   - Apakah modul ada yang **Gratis**, sebagian **Berbayar per modul / bundel** (pakai Midtrans & Kode Akses yang sudah ada), atau semua gratis untuk member?
   - Apakah PDF materi modul cukup **cache offline terproteksi login + watermark** atau wajib enkripsi `.otbook` penuh seperti kitab utama?
4. **Cara Anda Mengelola Konten (Artikel & Modul):**
   - Untuk **Artikel Komunitas:** Apakah Anda ingin menulis langsung di **dalam aplikasi (tombol `+ Tulis` khusus akun Admin)**, lewat **panel web admin ringan**, atau keduanya?
   - Untuk **Upload Modul PDF + TOC:** Apakah ingin lewat **panel web admin / fitur upload di aplikasi** (TOC otomatis dibaca dari bookmark PDF + bisa diedit manual)?
5. **Urutan Eksekusi Bertahap:**
   - **Fase 1:** Sepakati & kunci fondasi visual baru (*Design System* terpilih) + Navigasi 4 menu (`Komunitas` · `Modul` · `Kitab` · `Akun`).
   - **Fase 2:** Bangun Backend & UI **Komunitas** (Feed Artikel/Catatan + Baca Artikel + Like/Komentar Berutas/Share + Composer Admin).
   - **Fase 3:** Bangun Backend & UI **Modul Fikih Tahawwulat** (Katalog Modul + Split Course Workspace + Silabus Accordion + In-App PDF & TOC Viewer + Progres Selesai + Uploader Modul).
