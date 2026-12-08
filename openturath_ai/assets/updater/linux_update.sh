#!/bin/sh
# Linux AppImage OTA updater: verifies SHA-256 and swaps only the writable AppImage binary.
# User data, Chromium/WebView profiles, and tokens remain untouched.
set -eu

mode=$1
fail() { echo "$1" >&2; exit 1; }

if [ "$mode" = prepare ]; then
  pkg=$2; target=$3; build=$4; hash=$5
  case "$build" in ''|*[!0-9]*) fail 'Invalid build';; esac
  [ -f "$target" ] && [ ! -L "$target" ] || fail 'Install directory or AppImage is not writable'
  parent=$(dirname "$target")
  [ -w "$parent" ] && [ -w "$target" ] || fail 'AppImage folder is not writable'
  actual=$(sha256sum "$pkg" | awk '{print $1}')
  [ "$actual" = "$hash" ] || fail 'Package checksum changed'

  stage=$(mktemp -d "$parent/.ot-update.XXXXXXXX")
  cp "$pkg" "$stage/next.AppImage"
  chmod 0755 "$stage/next.AppImage"
  printf '%s' "$target" > "$stage/target"
  printf '%s\n' "$stage"

elif [ "$mode" = install ]; then
  stage=$2; target=$3; oldpid=$4; build=$5; norelaunch=${6:-0}
  trap 'rc=$?; if [ "$rc" != 0 ]; then echo failed > "$stage/handoff_failed"; fi' EXIT
  case "$oldpid:$build" in *[!0-9:]*|:*) fail 'Invalid install request';; esac
  [ "$(cat "$stage/target")" = "$target" ] || fail 'Install target changed'
  [ "$(dirname "$stage")" = "$(dirname "$target")" ] || fail 'Invalid staging folder'

  echo waiting > "$stage/status"
  touch "$stage/ready"

  n=0
  while kill -0 "$oldpid" 2>/dev/null; do
    [ ! -f "$stage/cancelled" ] || fail 'Install cancelled'
    n=$((n+1)); [ "$n" -lt 120 ] || fail 'Application did not close'
    sleep 1
  done
  [ ! -f "$stage/cancelled" ] || fail 'Install cancelled'

  replaced=0
  rollback() {
    result=$?
    set +e
    if [ "$replaced" = 1 ] && [ -f "$stage/previous.AppImage" ]; then
      mv -f "$stage/previous.AppImage" "$target" 2>/dev/null || true
      echo rolled_back > "$stage/status"
    fi
    if [ "$result" != 0 ]; then echo failed > "$stage/handoff_failed"; fi
  }
  trap rollback EXIT

  mv "$target" "$stage/previous.AppImage"
  replaced=1
  mv "$stage/next.AppImage" "$target"
  chmod 0755 "$target"
  echo installed > "$stage/status"

  if [ "$norelaunch" = "1" ] || [ "$norelaunch" = "norelaunch" ]; then
    replaced=0
    exit 0
  fi

  nohup "$target" >/dev/null 2>&1 &
  replaced=0
else
  fail 'Unknown updater operation'
fi
