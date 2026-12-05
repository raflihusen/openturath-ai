# Ngaji Tahawwulat — Product Context

## Product
**Ngaji Tahawwulat** adalah aplikasi lintas platform (Flutter: macOS, Android, iOS, Windows) yang berfokus penuh pada **Maktabah Digital & Penjualan Kitab Fikih Tahawwulat** berlisensi offline terenkripsi.

## Focused 3-Tab Architecture
1. **Maktabah (`⌘1`):** Etalase penjualan kitab satuan dan bundel seri, pratinjau sampel gratis 30 halaman, *Lanjutkan Membaca*, rak kitab offline/milik pengguna, serta pencarian cepat `⌘K`.
2. **Catatan (`⌘2`):** Pengelolaan Markah, Catatan Kajian, dan Sorotan Reflow lintas kitab dengan dukungan **Urungkan (Undo)** instan dan ekspor ke **Markdown (`.md`)**.
3. **Akun (`⌘3`):** Profil pembaca, status kepemilikan kitab, aktivasi kode akses, pengenalan aplikasi, tema (Sistem/Terang/Gelap), bahasa (ID/EN/AR), serta manajemen perangkat & brankas offline.

## Core Reader Capabilities
- Pembaca PDF beresolusi tinggi dengan 6 tema kertas, kontrol ketebalan tinta, zoom, dan navigasi RTL kitab Arab.
- **Teks Reflow Arab** dengan penyesuaian ukuran huruf, font *Scheherazade New*, tombol tampil/sembunyikan harakat, sorotan 3 warna, Popover Hasyiyah desktop, dan **Kartu Kutipan PNG**.
- Pencarian naskah offline super cepat (**SQLite FTS5** tanpa harakat) beserta daftar isi 3 tingkat dan pemutar *Audio Dars*.

## Brand Commitments
- Bahasa visual: **Quiet Scholarly Architecture (Option B)** — tenang, kontras tinggi, fokus pada kitab dan penjualan resmi tanpa fitur sosial/kursus yang membebani antarmuka.
- Privasi & Amanah: Bebas iklan, bebas pelacakan pihak ketiga, brankas AES-256 terikat lisensi perangkat, serta catatan mutalaah tetap milik pembaca sepenuhnya.
