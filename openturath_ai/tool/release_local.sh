#!/usr/bin/env bash
# Local Mac release coordinator (AGENTS.md Rule 2 & 3):
#   - Builds Android APK and macOS DMG locally on Mac
#   - Downloads Windows & Linux artifacts from GitHub Release Draft for tag <tag>
#   - Uploads local APK & DMG to that GitHub Release Draft
#   - Produces combined SHA256SUMS.txt (never broadcasts OTA automatically)
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <release-tag> [--skip-build] [--sign-manifest]" >&2
  exit 1
fi

TAG="$1"
shift
SKIP_BUILD=0
for arg in "$@"; do
  case "$arg" in
    --skip-build) SKIP_BUILD=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
app_dir="$repo_root/openturath_ai"
stage_dir="$repo_root/build/release_$TAG"
mkdir -p "$stage_dir"

if ! command -v gh >/dev/null 2>&1; then
  echo "gh CLI is required (brew install gh && gh auth login)." >&2
  exit 1
fi

if [ "$SKIP_BUILD" -eq 0 ]; then
  echo "==> Building Android APK locally"
  (cd "$app_dir" && flutter pub get --enforce-lockfile && flutter build apk --release)
  python3 "$app_dir/tool/check_android_google_signin.py" --apk "$app_dir/build/app/outputs/flutter-apk/app-release.apk"

  echo "==> Building macOS DMG locally"
  (cd "$app_dir" && flutter build macos --release)
  bash "$app_dir/tool/package_macos.sh"
fi

apk_src="$app_dir/build/app/outputs/flutter-apk/app-release.apk"
dmg_src="$app_dir/build/macos/Build/Products/Release/OpenTurath_AI_macOS.dmg"
cp "$apk_src" "$stage_dir/OpenTurath_AI_Android.apk"
cp "$dmg_src" "$stage_dir/OpenTurath_AI_macOS.dmg"
(cd "$stage_dir" && shasum -a 256 OpenTurath_AI_Android.apk > OpenTurath_AI_Android.apk.sha256)
(cd "$stage_dir" && shasum -a 256 OpenTurath_AI_macOS.dmg > OpenTurath_AI_macOS.dmg.sha256)

echo "==> Uploading APK & DMG to GitHub Release Draft $TAG"
gh release upload "$TAG" \
  "$stage_dir/OpenTurath_AI_Android.apk" \
  "$stage_dir/OpenTurath_AI_Android.apk.sha256" \
  "$stage_dir/OpenTurath_AI_macOS.dmg" \
  "$stage_dir/OpenTurath_AI_macOS.dmg.sha256" \
  --clobber

echo "==> Downloading Windows & Linux assets from $TAG to verify combined SHA256SUMS.txt"
gh release download "$TAG" --dir "$stage_dir" --clobber
(
  cd "$stage_dir"
  : > SHA256SUMS.txt
  for f in OpenTurath_AI_*; do
    [ -f "$f" ] || continue
    case "$f" in *.sha256) continue ;; esac
    shasum -a 256 "$f" >> SHA256SUMS.txt
  done
)
cat "$stage_dir/SHA256SUMS.txt"
echo "Done. Review release draft and broadcast OTA separately when ready."
