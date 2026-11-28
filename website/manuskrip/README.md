# OpenTurath Manuskrip (`manuskrip.openturath.id`)

Frontend statis tanpa framework untuk layanan transkripsi manuskrip Arab OpenTurath Manuskrip (Fase 1 dari `PLAN.md` v2.0), terhubung ke backend terisolasi di `ecosystem/openturath_manuskrip/` (FastAPI `:8092`).

## Berkas Utama
- `index.html`: landing page Monochrome Editorial OpenTurath (Hero bertahap non-blocking LCP, Demo Slider split 2-kolom dengan sorot fitur interaktif, Spesimen Isi Hasil, Bukti Terukur ringkas, Cara Kerja 4 tahap, Harga + Matriks 7 pembeda + Kalkulator 2-kolom dengan preset & DP 50%, Lembaga/Batas/Privasi Zero AI Training, FAQ 2-kolom, Form Unggah 1–3 halaman + pemilih 3 halaman PDF.js on-demand + Turnstile + OTP 6 digit + tombol konsultasi WhatsApp).
- `order.html`: halaman status pesanan Magic Link (`/order/OTM-...?t=...` dengan `Referrer-Policy: no-referrer`) yang mencakup seluruh state machine (OTP, progres dinamis, unduh sampel, chunked upload 15 MB / Google Drive `file_id`, sampling 5 halaman, Midtrans Snap DP 50% & pelunasan, unduh ZIP/kuitansi via signed URL 5 menit, lapor revisi, dan hapus berkas mandiri).
- `assets/css/manuskrip.css`: satu berkas CSS terpadu tanpa dead code, kontras WCAG 2.2 AA, target sentuh ≥ 44px, responsif 320px–1440px.
- `assets/js/boot.js`, `assets/js/config.js`, `assets/js/manuskrip.js`, `assets/js/order.js`: inisialisasi, konfigurasi publik (termasuk `whatsappNumber`, `turnstileSiteKey`, `midtransClientKey`), dan interaksi halaman.
- `assets/samples/kasyf-al-hijab-hal-3.txt`: berkas contoh teks Arab autentik yang dapat diunduh langsung dari demo.

## Uji Lokal
```bash
python3 -m http.server 8778 --bind 127.0.0.1
```
- Buka `http://127.0.0.1:8778/` untuk landing page.
- Buka `http://127.0.0.1:8778/order.html?demo=FULL_AWAITING_DP` (atau state lain) untuk pratinjau visual seluruh tahap pesanan tanpa backend.
- Parameter `?nofx=1` menonaktifkan animasi.
