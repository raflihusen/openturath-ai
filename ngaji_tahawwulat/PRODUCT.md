# Maktabah Fikih Tahawwulat — Product Context

## Product
**Maktabah Fikih Tahawwulat** adalah aplikasi lintas platform (Flutter: macOS, Android, iOS, Windows) yang menghadirkan perpustakaan digital 44 kitab khazanah Fikih Tahawwulat karya al-Habib Abu Bakr al-Adni bin Ali al-Masyhur dalam brankas terenkripsi `.otbook`.

## 5-Tab Architecture
1. **Beranda (`⌘1`):** Sambutan personal, kartu *Lanjut Baca*, Kalender Hijriah/Masehi ganda, sorotan Maktabah berdesain editorial, dan kolofon adab mutalaah.
2. **Maktabah (`⌘2`):** Etalase katalog 44 kitab (43 kitab gratis offline + kitab induk eksklusif berbayar *Syarh al-Usus wa al-Munthalaqat*), pratinjau sampel gratis, dan saringan kategori.
3. **Cari (`⌘3`):** Pencarian frasa persis ala Maktabah Syamilah (berbasis indeks terbutakan HMAC-SHA256 `free_search_v3.otidx` di perangkat + server FTS5 `maktabah.openturath.id`), toleran harakat dan variasi hamzah tanpa manipulasi sinonim.
4. **Catatan (`⌘4`):** Pengelolaan Markah dan Catatan kajian per akun dengan sinkronisasi lintas perangkat, penghapusan bertombstone, serta ekspor ke **Markdown (`.md`)**.
5. **Pengaturan (`⌘5`):** Profil akun (OTP email & kata sandi opsional), aktivasi kode akses, pengenalan interaktif, tema, bahasa (ID/EN/AR), manajemen perangkat, brankas offline, dokumen hukum, serta penghapusan akun permanen.

## Core Reader Capabilities
- Pembaca PDF beresolusi tinggi via streaming dekripsi acak 64 KB AES-256-GCM (zero plaintext PDF on disk) dengan 6 tema kertas, skala kontras tinta ramah kertas krem, tata letak RTL 1 halaman / 2 halaman / gulir vertikal, daftar isi 3 tingkat, ikhtisar halaman, dan *Audio Dars*.
- Keamanan eksklusif terpisah: kitab gratis bebas restriksi layar, sedangkan kitab berbayar dilindungi lisensi Ed25519 + X25519 (45 hari offline), `FLAG_SECURE` Android, notifikasi capture iOS, best-effort window/recorder guard macOS, dan penanda edisi forensik per pembeli.

## Brand Commitments
- Bahasa visual: **Quiet Scholarly Architecture** — monokrom editorial, bebas iklan, bebas pelacakan pihak ketiga.
