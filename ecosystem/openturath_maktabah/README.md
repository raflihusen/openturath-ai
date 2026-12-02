# OpenTurath Maktabah — Backend & CLI (`ecosystem/openturath_maktabah`)

Layanan microservice mandiri untuk aplikasi **Ngaji Tahawwulat** (port `127.0.0.1:8094`, diproksi di `/api/v1/maktabah/*` pada `maktabah.openturath.id` via Caddy), terisolasi dari `webhook_server.py` maupun `openturath_manuskrip`.

## Menjalankan Uji Lokal
```bash
cd ecosystem/openturath_maktabah
/Users/apple/Downloads/ramadhan/ecosystem/openturath_manuskrip/.venv/bin/python -m pytest -v
```

## Mengemas Kitab Baru
```bash
python -m cli.pack_book \
  --pdf "/path/to/kitab.pdf" \
  --markdown "/path/to/kitab.md" \
  --book-id syarh_al_usus \
  --printed-offset 1 \
  --out-dir storage/books/syarh_al_usus
```
