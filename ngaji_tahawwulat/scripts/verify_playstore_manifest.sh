#!/usr/bin/env bash
# Pemeriksa kepatuhan build Play Store (bebas REQUEST_INSTALL_PACKAGES & OTA receiver).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MAIN_MANIFEST="$ROOT_DIR/android/app/src/main/AndroidManifest.xml"
PLAY_MANIFEST="$ROOT_DIR/android/app/src/playstore/AndroidManifest.xml"

if grep -q "REQUEST_INSTALL_PACKAGES" "$MAIN_MANIFEST" "$PLAY_MANIFEST"; then
  echo "FAIL: REQUEST_INSTALL_PACKAGES ditemukan di manifest main atau playstore!" >&2
  exit 1
fi

if grep -q "UpdateReplacedReceiver" "$MAIN_MANIFEST" "$PLAY_MANIFEST"; then
  echo "FAIL: UpdateReplacedReceiver ditemukan di manifest main atau playstore!" >&2
  exit 1
fi

if [ "${1:-}" != "" ] && [ -f "$1" ]; then
  if command -v aapt >/dev/null 2>&1; then
    if aapt dump permissions "$1" | grep -q "REQUEST_INSTALL_PACKAGES"; then
      echo "FAIL: APK/AAB ($1) masih mengandung REQUEST_INSTALL_PACKAGES!" >&2
      exit 1
    fi
  fi
fi

echo "PASS: Konfigurasi flavor playstore bersih dari REQUEST_INSTALL_PACKAGES & OTA receiver."
