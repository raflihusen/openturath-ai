#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
products="$project_root/build/macos/Build/Products/Release"
app="$products/Maktabah Fikih Tahawwulat.app"
test -d "$app"

# Verifikasi arsitektur Mach-O pada biner utama (arm64 dan/atau x86_64).
main_bin="$app/Contents/MacOS/Maktabah Fikih Tahawwulat"
test -x "$main_bin"
lipo -info "$main_bin" >/dev/null
plutil -lint "$app/Contents/Info.plist"

stage="$(mktemp -d "$products/dmg-stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Maktabah Fikih Tahawwulat.app"
ln -s /Applications "$stage/Applications"

dmg_path="$products/Maktabah_Tahawwulat_macOS.dmg"
hdiutil create -volname 'Maktabah Fikih Tahawwulat' -srcfolder "$stage" -ov -format UDZO "$dmg_path"
(cd "$products" && shasum -a 256 Maktabah_Tahawwulat_macOS.dmg > Maktabah_Tahawwulat_macOS.dmg.sha256)

# Distribusi publik (OPENTURATH_PUBLIC_DIST=1) wajib Developer ID + notarisasi Gatekeeper.
if [ "${OPENTURATH_PUBLIC_DIST:-0}" = "1" ]; then
  if ! codesign -dv "$app" 2>&1 | grep -q 'Authority=Developer ID Application'; then
    echo "Distribusi publik ditolak: aplikasi tidak ditandatangani Developer ID Application." >&2; exit 1
  fi
  spctl --assess --type execute -v "$app" || { echo "Distribusi publik ditolak: Gatekeeper menolak aplikasi." >&2; exit 1; }
  xcrun stapler validate "$app" || { echo "Distribusi publik ditolak: tiket notarisasi belum distaple." >&2; exit 1; }
fi

echo "DMG ready: $dmg_path"
