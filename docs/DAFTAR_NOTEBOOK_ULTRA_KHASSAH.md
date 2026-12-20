# Daftar Notebook Google AI Ultra — OpenTurath Al-Khassah

> **Pembaruan Terakhir:** 20 Desember 2026  
> **Akun Google AI Ultra:** `uchen300500@gmail.com`  
> **Pipeline VPS:** `/home/ubuntu/openturath-khassah-v10/scripts/khassah_ultra_pipeline.py`  
> **Catatan Keamanan:** Semua notebook Ultra dikunci ganda (*Restricted Invite-Only*, *Chat Only*, *Longer response*, dan pemisahan nisbah sumber ketat).

---

## 1. Notebook Ultra yang Sudah Selesai (`READY` & Terkunci Ganda)

| No | Bundle Key | Judul Notebook | Cakupan Modul | Jumlah Sumber | Status | Selesai (UTC) | Link NotebookLM |
|---:|---|---|---|---:|---|---|---|
| 1 | `jami_hadits` | `KHASSAH - JAMI AL-HADITS (02+10+17 MASTER ULTRA)` | `02_HADITS`, `10_SYARAH_HADITS`, `17_MUSTHALAH_HADITS` | `562` berkas | `READY` · `double_locked: true` | `2026-12-17T02:03:48Z` | https://notebooklm.google.com/notebook/6ef39dc0-6b54-4da7-a4bd-6866317fdb5d |
| 2 | `muhaqqiq_ft_hadits` | `KHASSAH - MUHAQQIQ TAHAWWULAT x HADITS (06+02+10+17 MASTER ULTRA)` | `06_TAHAWWULAT` (+ 5 berkas ekstra), `02_HADITS`, `10_SYARAH_HADITS`, `17_MUSTHALAH_HADITS` | `594` berkas | `READY` · `double_locked: true` | `2026-12-17T03:22:42Z` | https://notebooklm.google.com/notebook/15637c30-ed73-4008-809f-348c20ce1f6a |

### Khusus yang Berhubungan dengan Fikih Tahawwulat (Sudah Aktif)
- **`muhaqqiq_ft_hadits`** — https://notebooklm.google.com/notebook/15637c30-ed73-4008-809f-348c20ce1f6a  
  Menggabungkan korpus `06_TAHAWWULAT` (termasuk 5 berkas tambahan yang sebelumnya hilang dari master produksi) dengan rumpun Hadits lengkap (`02_HADITS` + `10_SYARAH_HADITS` + `17_MUSTHALAH_HADITS`).

---

## 2. Antrean Notebook Ultra (Belum Terunggah)

Gelombang 2 (`run_wave2_tafsir.sh`) sudah selesai menarik dan memaketkan `jami_tafsir`, tetapi berhenti sebelum membuat notebook karena sesi Ultra kedaluwarsa (`RPC CCqFvf status code 16 (Unauthenticated)`).

| Gelombang | Bundle Key | Judul Rencana | Cakupan Modul | Fikih Tahawwulat? | Status Saat Ini |
|---|---|---|---|---|---|
| 2 | `jami_tafsir` | `KHASSAH - JAMI AL-TAFSIR WA ULUM AL-QURAN (05+15 MASTER ULTRA)` | `05_TAFSIR`, `15_TAJWID_QIRAAT` | Tidak | **Sudah dipaketkan (`266` berkas, `1.2G` di VPS)** — menunggu refresh sesi Ultra |
| 2 | `muhaqqiq_ft_tafsir` | `KHASSAH - MUHAQQIQ TAHAWWULAT x TAFSIR (06+05+15 MASTER ULTRA)` | `06_TAHAWWULAT`, `05_TAFSIR`, `15_TAJWID_QIRAAT` | **Ya** | Bahan mentah lengkap di staging VPS — menunggu refresh sesi Ultra |
| 3 | `jami_fiqh_4mazhab` | `KHASSAH - JAMI AL-FIQH AL-ARBA'AH & FATAWA (01+11+12+13+09 MASTER ULTRA)` | `01_FIKIH_SYAFII`, `11_FIKIH_HANAFI`, `12_FIKIH_MALIKI`, `13_FIKIH_HANBALI`, `09_FATAWA_MASAIL` | Tidak | Terdaftar di `BUNDLES`, belum ditarik |
| 3 | `muhaqqiq_ft_fiqh` | `KHASSAH - MUHAQQIQ TAHAWWULAT x FIKIH 4 MAZHAB (06+01+11+12+13+09 MASTER ULTRA)` | `06_TAHAWWULAT`, `01_FIKIH_SYAFII`, `11_FIKIH_HANAFI`, `12_FIKIH_MALIKI`, `13_FIKIH_HANBALI`, `09_FATAWA_MASAIL` | **Ya** | Terdaftar di `BUNDLES`, belum ditarik |
| 3 | `jami_ushul_qawaid` | `KHASSAH - JAMI USHUL FIQH & QAWAID FIQHIYYAH (03+16 MASTER ULTRA)` | `03_USHUL_FIKIH`, `16_QAWAID_FIQHIYYAH` | Tidak | Terdaftar di `BUNDLES`, belum ditarik |
| 4 | `jami_tarikh_sirah` | `KHASSAH - JAMI TARIKH & SIRAH NABAWIYYAH (07 MASTER ULTRA)` | `07_TARIKH_SIRAH` | Tidak | Terdaftar di `BUNDLES`, belum ditarik |
| 4 | `muhaqqiq_ft_tarikh` | `KHASSAH - MUHAQQIQ TAHAWWULAT x TARIKH & SIRAH (06+07 MASTER ULTRA)` | `06_TAHAWWULAT`, `07_TARIKH_SIRAH` | **Ya** | Terdaftar di `BUNDLES`, belum ditarik |
| 5 | `jami_tasawwuf` | `KHASSAH - JAMI TASAWWUF & ADZKAR (14 MASTER ULTRA)` | `14_TASAWWUF_ADZKAR` | Tidak | Terdaftar di `BUNDLES`, belum ditarik |
| 5 | `muhaqqiq_ft_tasawwuf` | `KHASSAH - MUHAQQIQ TAHAWWULAT x TASAWWUF (06+14 MASTER ULTRA)` | `06_TAHAWWULAT`, `14_TASAWWUF_ADZKAR` | **Ya** | Terdaftar di `BUNDLES`, belum ditarik |
| 5 | `jami_bahasa_arab` | `KHASSAH - JAMI BAHASA, BALAGHAH & SASTRA ARAB (04+26 MASTER ULTRA)` | `04_BAHASA_ARAB`, `26_BIBLIOGRAFI` | Tidak | Terdaftar di `BUNDLES`, belum ditarik |

---

## 3. Kondisi Staging & Disk VPS (`43.156.83.60`)

- **Disk root (`/`):** `45G` terpakai, **`13G` kosong** (`79%`).
- **Isi staging `/home/ubuntu/openturath-khassah-v10/staging/`:**
  - `05_TAFSIR`: `1.2G`
  - `15_TAJWID_QIRAAT`: `37M`
  - `bundle_jami_tafsir`: `1.2G` (`266` berkas siap unggah)
  - `06_TAHAWWULAT`: `120M`
  - `06_TAHAWWULAT_EXTRA`: `27M`
- **Langkah lanjut setelah refresh sesi Ultra (`storage_state_ultra.json`):**
  1. Verifikasi autentikasi: `khassah_ultra_pipeline.py verify-ultra-auth`
  2. Unggah `jami_tafsir` (`--cleanup-packed`) tanpa menarik ulang
  3. Pack & unggah `muhaqqiq_ft_tafsir` (`--cleanup-packed`), lalu hapus `staging/05_TAFSIR` dan `staging/15_TAJWID_QIRAAT`
  4. Lanjut Gelombang 3 → 4 → 5 secara berurutan agar disk VPS tetap lega.
