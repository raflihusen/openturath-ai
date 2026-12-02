#!/usr/bin/env bash
set -euo pipefail

# Skrip instalasi produksi Ngaji Tahawwulat di VPS Ubuntu/Debian (127.0.0.1:8093)
APP_DIR="/opt/openturath_maktabah"

echo "[1/4] Menyiapkan direktori & venv Python..."
sudo mkdir -p "$APP_DIR/data" "$APP_DIR/storage/books"
sudo cp -r app cli deploy pyproject.toml "$APP_DIR/"
cd "$APP_DIR"
python3 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install .

if [ ! -f "$APP_DIR/.env" ]; then
  echo "[2/4] Membuat .env awal dengan kunci kriptografi acak..."
  cp .env.example .env 2>/dev/null || true
  .venv/bin/python -m cli.gen_keys
  echo "PENTING: Salin kunci di atas ke $APP_DIR/.env lalu atur MIDTRANS_SERVER_KEY & MAIL_PROVIDER."
fi

echo "[3/4] Memasang systemd service..."
sudo cp deploy/openturath-maktabah.service /etc/systemd/system/openturath-maktabah.service
sudo systemctl daemon-reload
sudo systemctl enable --now openturath-maktabah.service

echo "[4/4] Pastikan blok Nginx (deploy/nginx_maktabah_location.conf) dimasukkan ke vhost maktabah.openturath.id lalu jalankan: sudo nginx -t && sudo systemctl reload nginx"
