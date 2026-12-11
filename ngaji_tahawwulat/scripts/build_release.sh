#!/usr/bin/env bash
# Pembuat paket rilis lokal Maktabah Fikih Tahawwulat (APK, DMG, Linux).
# Berjalan lokal sepenuhnya sesuai aturan build: TIDAK mengunggah biner
# atau menyiarkan pembaruan publik secara otomatis.
set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
dist_dir="$project_root/dist"
host_os="$(uname -s)"

BUILD_APK=1
BUILD_MACOS=0
BUILD_LINUX=0
SKIP_TESTS=0

case "$host_os" in
  Darwin) BUILD_MACOS=1 ;;
  Linux) BUILD_LINUX=1 ;;
esac

while [ "$#" -gt 0 ]; do
  case "$1" in
    --apk-only)
      BUILD_APK=1
      BUILD_MACOS=0
      BUILD_LINUX=0
      ;;
    --macos-only)
      BUILD_APK=0
      BUILD_MACOS=1
      BUILD_LINUX=0
      ;;
    --linux-only)
      BUILD_APK=0
      BUILD_MACOS=0
      BUILD_LINUX=1
      ;;
    --skip-tests)
      SKIP_TESTS=1
      ;;
    *)
      echo "Opsi tidak dikenal: $1" >&2
      exit 1
      ;;
  esac
  shift
done

mkdir -p "$dist_dir"
cd "$project_root"

DART_DEFINES=()
if [ -n "${MAKTABAH_TLS_SHA256_PINS:-}" ]; then
  DART_DEFINES+=("--dart-define=MAKTABAH_TLS_SHA256_PINS=${MAKTABAH_TLS_SHA256_PINS}")
fi

if [ "$SKIP_TESTS" -eq 0 ]; then
  echo "==> Memeriksa analisis kode & unit test"
  flutter analyze
  flutter test
fi

if [ "$BUILD_APK" -eq 1 ]; then
  echo "==> Membangun Android APK arm64-v8a (Direct Release Website)"
  flutter build apk --release --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols/android ${DART_DEFINES[@]+"${DART_DEFINES[@]}"}
  apk_src="$project_root/build/app/outputs/flutter-apk/app-release.apk"
  test -f "$apk_src"
  cp -f "$apk_src" "$dist_dir/Maktabah_Tahawwulat_Android.apk"
  (cd "$dist_dir" && shasum -a 256 Maktabah_Tahawwulat_Android.apk > Maktabah_Tahawwulat_Android.apk.sha256)
fi

if [ "$BUILD_MACOS" -eq 1 ]; then
  if [ "$host_os" != "Darwin" ]; then
    echo "Build macOS DMG hanya dapat dijalankan di macOS." >&2
    exit 1
  fi
  echo "==> Membangun macOS App & DMG"
  flutter build macos --release --obfuscate --split-debug-info=build/symbols/macos ${DART_DEFINES[@]+"${DART_DEFINES[@]}"}
  bash "$project_root/tool/package_macos.sh"
  dmg_src="$project_root/build/macos/Build/Products/Release/Maktabah_Tahawwulat_macOS.dmg"
  test -f "$dmg_src"
  cp -f "$dmg_src" "$dist_dir/Maktabah_Tahawwulat_macOS.dmg"
  (cd "$dist_dir" && shasum -a 256 Maktabah_Tahawwulat_macOS.dmg > Maktabah_Tahawwulat_macOS.dmg.sha256)
fi

if [ "$BUILD_LINUX" -eq 1 ]; then
  if [ "$host_os" != "Linux" ]; then
    echo "Build Linux hanya dapat dijalankan di Linux atau GitHub Actions." >&2
    exit 1
  fi
  echo "==> Membangun Linux Bundle (.deb / .AppImage / .tar.gz)"
  flutter build linux --release --obfuscate --split-debug-info=build/symbols/linux ${DART_DEFINES[@]+"${DART_DEFINES[@]}"}
  chmod +x "$project_root/tool/package_linux.sh"
  bash "$project_root/tool/package_linux.sh"
  cp -f "$project_root/build/linux/packages"/Maktabah_Tahawwulat_Linux_* "$dist_dir/"
fi

(
  cd "$dist_dir"
  shasum -a 256 Maktabah_Tahawwulat_* 2>/dev/null | grep -v '\.sha256$' > SHA256SUMS.txt || true
)

echo ""
echo "Paket rilis lokal selesai di $dist_dir:"
ls -lh "$dist_dir"
