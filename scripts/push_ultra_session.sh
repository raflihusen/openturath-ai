#!/usr/bin/env bash
# Ekspor sesi Google Ultra dari browser lokal (Arc atau Chrome) lalu kirim aman
# ke VPS (/home/ubuntu/openturath-access/secrets/storage_state_ultra.json).
# TIDAK menyentuh sesi produksi akun lama (storage_state.json / hus180402).
#
# Contoh pakai:
#   ./scripts/push_ultra_session.sh email_ultra_anda@gmail.com arc
#   ./scripts/push_ultra_session.sh email_ultra_anda@gmail.com chrome
set -euo pipefail

EMAIL="${1:-}"
BROWSER="${2:-arc}"
HOST="${OT_VPS_HOST:-ubuntu@43.156.83.60}"
REMOTE_DIR="/home/ubuntu/openturath-access/secrets"
REMOTE_FILE="$REMOTE_DIR/storage_state_ultra.json"
NLM_BIN="${OT_NLM_BIN:-/Users/apple/Downloads/Kitab Tahawwulat RAG/.venv/bin/notebooklm}"

if [[ ! -x "$NLM_BIN" ]]; then
  echo "ERROR: notebooklm CLI tidak ditemukan di: $NLM_BIN" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
LOCAL_OUT="$TMP_DIR/storage_state_ultra.json"

echo "[1/3] Mengambil sesi NotebookLM Ultra dari browser ($BROWSER)..."
if [[ -n "$EMAIL" ]]; then
  "$NLM_BIN" login --browser-cookies "$BROWSER" --account "$EMAIL" --storage "$LOCAL_OUT"
else
  "$NLM_BIN" login --browser "$BROWSER" --fresh --storage "$LOCAL_OUT"
fi

chmod 600 "$LOCAL_OUT"

echo "[2/3] Mengirim ke VPS ($HOST:$REMOTE_FILE) secara atomik..."
scp -q "$LOCAL_OUT" "$HOST:$REMOTE_FILE.incoming"
ssh -o BatchMode=yes "$HOST" "chmod 600 '$REMOTE_FILE.incoming' && mv '$REMOTE_FILE.incoming' '$REMOTE_FILE'"

echo "[3/3] Memverifikasi autentikasi akun Ultra di VPS..."
ssh -o BatchMode=yes "$HOST" "/home/ubuntu/openturath-access/venv/bin/python /home/ubuntu/openturath-khassah-v10/scripts/khassah_ultra_pipeline.py verify-ultra-auth"
echo "Selesai! Sesi Ultra siap dipakai untuk upload Pilot 1 di VPS."
