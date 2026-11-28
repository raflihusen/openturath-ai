#!/usr/bin/env bash
# Install release tarball on VPS under /home/ubuntu/openturath-manuskrip/releases/<name> with atomic symlink & rollback safety.
set -euo pipefail

TARBALL="${1:?Usage: install_release.sh <openturath-manuskrip-version.tar.gz>}"
BASE="/home/ubuntu/openturath-manuskrip"
RELEASES="${BASE}/releases"

if [[ -f "${TARBALL}.sha256" ]]; then
  sha256sum -c "${TARBALL}.sha256"
fi

mkdir -p "${RELEASES}" "${BASE}/data" "${BASE}/storage/orders" "${BASE}/secrets"
chmod 700 "${BASE}/secrets"

REL_NAME="$(basename "${TARBALL}" .tar.gz)"
tar -xzf "${TARBALL}" -C "${RELEASES}"

PREV_TARGET=""
if [[ -L "${RELEASES}/current" ]]; then
  PREV_TARGET="$(readlink -f "${RELEASES}/current")"
fi

ln -sfn "${RELEASES}/${REL_NAME}" "${RELEASES}/current"

# Ensure Scheherazade New fonts are registered for Arabic PDF rendering
if [[ -d "${RELEASES}/current/web/assets/fonts" ]]; then
  sudo mkdir -p /usr/local/share/fonts/openturath
  sudo cp -f "${RELEASES}/current/web/assets/fonts/"scheherazade-new* /usr/local/share/fonts/openturath/ 2>/dev/null || true
  sudo fc-cache -fv >/dev/null 2>&1 || true
fi

sudo systemctl daemon-reload
sudo systemctl restart openturath-manuskrip-api openturath-manuskrip-worker

sleep 2
if ! curl -fsS http://127.0.0.1:8092/api/v1/health >/dev/null; then
  echo "Healthcheck FAILED! Rolling back..."
  if [[ -n "${PREV_TARGET}" ]]; then
    ln -sfn "${PREV_TARGET}" "${RELEASES}/current"
    sudo systemctl restart openturath-manuskrip-api openturath-manuskrip-worker
  fi
  exit 1
fi

echo "Installed and verified healthy: ${REL_NAME}"
