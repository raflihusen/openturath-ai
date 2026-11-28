# OpenTurath Manuskrip — Backend & Worker VPS (`ecosystem/openturath_manuskrip`)

Implementasi lengkap Fase 2–4 dari `website/manuskrip/PLAN.md` (v2.0): layanan mandiri terisolasi di port `127.0.0.1:8092` di bawah domain `https://manuskrip.openturath.id` tanpa mengganggu `maktabah.openturath.id` maupun `openturath-access.service`.

## Komponen Utama
- `app/api.py`: FastAPI (`:8092`) — public config, trial upload + OTP 6 digit, chunked upload 15 MB, Google Drive `file_id` anti-SSRF downloader, Midtrans Snap (`OTM-` prefix, `X-Override-Notification`), signed download URL 5 menit, revisi, hapus berkas mandiri, webhook Midtrans & Telegram.
- `app/db.py`: SQLite WAL (`manuskrip.db`) dengan 6 tabel (`orders`, `order_pages`, `payments`, `revisions`, `trial_guards`, `owner_actions`) dan state machine terkunci.
- `app/pricing.py`: tarif resmi (`Rp 20/kata` cetak, `Rp 30/kata` tulisan tangan, `+Rp 10/kata` Paket Lengkap), DP 50% seragam (min `Rp 50.000`), plafon maksimal `+10%`, dan verifikasi sampling 5 halaman (`10%/30%/50%/70%/90%`, deviasi `>20%`).
- `app/security.py`: normalisasi Gmail (hapus titik & `+alias`), blokir domain email disposable, circuit breaker 15 trial/hari, Cloudflare Turnstile, anti-SSRF Google Drive + validasi magic bytes, signed URL 5 menit.
- `app/midtrans.py`: Midtrans Snap 24 jam + prioritas QRIS nominal kecil + verifikasi webhook SHA-512 + idempotensi `UNIQUE midtrans_tx_id` + tolak `amount <= 0`.
- `app/telegram_bot.py`: Telegram Owner Bot khusus Manuskrip menggunakan **`@claudehus_bot`** (Kartu Audit 30 Detik + tombol `[ACC & Kirim]`, `[Ulangi Halaman Flag]`, `[Tahan / Hubungi WA]` + audit trail `owner_actions`).
- `worker/preprocess.py`: streaming render PDF 1 halaman per iterasi (maks `2000px`, hapus temp), auto-orient, deteksi & belah *double-page spread* (`w/h > 1.25` → halaman kanan dulu lalu kiri), deteksi *hasyiyah* kompleks.
- `worker/hermes_driver.py`: orkestrator Hermes → **Google AI Studio Paid Tier** (`Gemini 4 Hydrogen`, wajib `AI_STUDIO_BILLING_TIER=paid`, siap **Google OAuth Hermes 2 Desember 2026**), konteks lintas halaman `prev_page_tail` + anti-*ta'qibah*, rate limiter + backoff + auto-pause 5 error beruntun + alert Telegram + pencatat biaya token IDR.
- `worker/auto_qc.py`: Auto-QC Python deterministik (biaya Rp 0) — verifikasi ayat `﴿...﴾` terhadap `assets/quran_mushaf.json`, cek 2 syatr `[sadr, ajuz]`, anomali tinta vs `< 25 kata` (auto-retry maks 2×), hitung kata Arab murni cocok Microsoft Word, generator **Kartu Audit Visual 30 Detik** (`kartu_qc_*.html`).
- `worker/compiler.py`: `.docx` RTL + tabel 2 syatr + catatan kaki, `.pdf` Arab (WeasyPrint / Chromium Headless / LibreOffice / PyMuPDF fallback), `.txt` UTF-8, `kuitansi.pdf` resmi, dan paket `.zip`.
- `cron/reaper_30d.py`: hapus berkas scan & ZIP H+30 (metadata & kuitansi tetap aman) + pengingat pelunasan H+2 & H+7 (default dry-run, `--apply` untuk eksekusi).
- `cron/backup_ledger.py`: backup terenkripsi Fernet harian **HANYA `manuskrip.db` dan `kuitansi.pdf`** (tidak pernah file naskah pelanggan).
- `deploy/`: konfigurasi Nginx (`Referrer-Policy: no-referrer`, tanpa log query string `?t=`), unit `systemd` hardened (`api`, `worker`, `reaper.service`, `reaper.timer`), serta `build_release.sh` & `install_release.sh`.

## Menjalankan Uji Lokal
```bash
cd ecosystem/openturath_manuskrip
uv run --with fastapi --with uvicorn --with python-multipart --with pydantic --with httpx --with pillow --with pymupdf --with python-docx --with cryptography --with pytest pytest -v
```
