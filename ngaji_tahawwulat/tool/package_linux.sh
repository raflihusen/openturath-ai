#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
bundle_dir="${1:-$project_root/build/linux/x64/release/bundle}"
out_dir="$project_root/build/linux/packages"
tools_dir="$project_root/tool/linux"

for required in \
  "ngaji_tahawwulat" \
  "lib/libflutter_linux_gtk.so" \
  "data/app.so" \
  "data/icudtl.dat" \
  "data/id.openturath.ngajitahawwulat.png" \
  "data/flutter_assets"; do
  if [ ! -e "$bundle_dir/$required" ]; then
    echo "Missing Linux bundle component: $bundle_dir/$required" >&2
    exit 1
  fi
done

version_line="$(grep -E '^version:' "$project_root/pubspec.yaml" | head -n 1 | awk '{print $2}' | tr -d '\r')"
app_version="${version_line%%+*}"
app_build="${version_line#*+}"
deb_version="${app_version}-build${app_build}"

mkdir -p "$out_dir"
rm -f "$out_dir"/Maktabah_Tahawwulat_Linux_* "$out_dir/SHA256SUMS.txt"

echo "==> 1/3 Checking shared library linkage (ldd)"
if command -v ldd >/dev/null 2>&1; then
  missing_libs="$(ldd "$bundle_dir/ngaji_tahawwulat" "$bundle_dir/lib/"*.so* 2>/dev/null | grep -E "=> not found" || true)"
  if [ -n "$missing_libs" ]; then
    echo "Missing shared libraries detected:" >&2
    echo "$missing_libs" >&2
    exit 1
  fi
fi

echo "==> 2/3 Building portable tar.gz"
tar_stage="$(mktemp -d "$out_dir/tar-stage.XXXXXX")"
trap 'rm -rf "$tar_stage" "${deb_stage:-}" "${appdir_stage:-}"' EXIT
cp -a "$bundle_dir" "$tar_stage/Maktabah_Fikih_Tahawwulat"
cp "$tools_dir/id.openturath.ngajitahawwulat.desktop" "$tar_stage/Maktabah_Fikih_Tahawwulat/"
cat > "$tar_stage/Maktabah_Fikih_Tahawwulat/run.sh" << 'EOF'
#!/bin/sh
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ "${OT_USE_X11:-0}" = "1" ]; then
  export GDK_BACKEND=x11
fi
exec "$HERE/ngaji_tahawwulat" "$@"
EOF
chmod 0755 "$tar_stage/Maktabah_Fikih_Tahawwulat/run.sh" "$tar_stage/Maktabah_Fikih_Tahawwulat/ngaji_tahawwulat"
tar -C "$tar_stage" -czf "$out_dir/Maktabah_Tahawwulat_Linux_x86_64.tar.gz" Maktabah_Fikih_Tahawwulat

echo "==> 3/3 Building Debian/Ubuntu .deb package"
deb_stage="$(mktemp -d "$out_dir/deb-stage.XXXXXX")"
mkdir -p \
  "$deb_stage/DEBIAN" \
  "$deb_stage/opt/maktabah-tahawwulat" \
  "$deb_stage/usr/bin" \
  "$deb_stage/usr/share/applications" \
  "$deb_stage/usr/share/metainfo" \
  "$deb_stage/usr/share/icons/hicolor/512x512/apps" \
  "$deb_stage/etc/apparmor.d"

cp -a "$bundle_dir/." "$deb_stage/opt/maktabah-tahawwulat/"
chmod 0755 "$deb_stage/opt/maktabah-tahawwulat/ngaji_tahawwulat"

cat > "$deb_stage/usr/bin/ngaji-tahawwulat" << 'EOF'
#!/bin/sh
set -eu
if [ "${OT_USE_X11:-0}" = "1" ]; then
  export GDK_BACKEND=x11
fi
exec /opt/maktabah-tahawwulat/ngaji_tahawwulat "$@"
EOF
chmod 0755 "$deb_stage/usr/bin/ngaji-tahawwulat"

install -m 0644 "$tools_dir/id.openturath.ngajitahawwulat.desktop" "$deb_stage/usr/share/applications/id.openturath.ngajitahawwulat.desktop"
install -m 0644 "$tools_dir/id.openturath.ngajitahawwulat.metainfo.xml" "$deb_stage/usr/share/metainfo/id.openturath.ngajitahawwulat.metainfo.xml"
install -m 0644 "$bundle_dir/data/id.openturath.ngajitahawwulat.png" "$deb_stage/usr/share/icons/hicolor/512x512/apps/id.openturath.ngajitahawwulat.png"
install -m 0644 "$tools_dir/id.openturath.ngajitahawwulat.apparmor" "$deb_stage/etc/apparmor.d/id.openturath.ngajitahawwulat"

if command -v desktop-file-validate >/dev/null 2>&1; then
  desktop-file-validate "$deb_stage/usr/share/applications/id.openturath.ngajitahawwulat.desktop"
fi
if command -v appstreamcli >/dev/null 2>&1; then
  appstreamcli validate --no-net "$deb_stage/usr/share/metainfo/id.openturath.ngajitahawwulat.metainfo.xml"
fi

installed_kb="$(du -sk "$deb_stage/opt/maktabah-tahawwulat" | awk '{print $1}')"
cat > "$deb_stage/DEBIAN/control" << EOF
Package: ngaji-tahawwulat
Version: $deb_version
Section: education
Priority: optional
Architecture: amd64
Installed-Size: $installed_kb
Maintainer: OpenTurath <support@openturath.id>
Homepage: https://maktabah.openturath.id
Depends: libgtk-3-0t64 | libgtk-3-0, libwebkit2gtk-4.1-0 | libwebkit2gtk-4.0-37, libsqlite3-0, libnss3, libxkbcommon0, xdg-utils
Description: Maktabah Fikih Tahawwulat - Digital Islamic Library
 Koleksi kitab Fikih Tahawwulat offline-first dengan pencarian presisi, daftar isi Arab, dan pembaca PDF nyaman.
EOF

cat > "$deb_stage/DEBIAN/conffiles" << 'EOF'
/etc/apparmor.d/id.openturath.ngajitahawwulat
EOF

cat > "$deb_stage/DEBIAN/postinst" << 'EOF'
#!/bin/sh
set -e
if [ "$1" = "configure" ]; then
  if command -v apparmor_parser >/dev/null 2>&1 && [ -e /sys/kernel/security/apparmor/profiles ] && [ -f /etc/apparmor.d/id.openturath.ngajitahawwulat ]; then
    apparmor_parser -r -T -W /etc/apparmor.d/id.openturath.ngajitahawwulat || true
  fi
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications || true
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
  fi
fi
exit 0
EOF
chmod 0755 "$deb_stage/DEBIAN/postinst"

cat > "$deb_stage/DEBIAN/postrm" << 'EOF'
#!/bin/sh
set -e
if [ "$1" = "purge" ] || [ "$1" = "remove" ]; then
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications || true
  fi
fi
exit 0
EOF
chmod 0755 "$deb_stage/DEBIAN/postrm"

if command -v dpkg-deb >/dev/null 2>&1; then
  dpkg-deb --root-owner-group --build "$deb_stage" "$out_dir/Maktabah_Tahawwulat_Linux_amd64.deb"
fi

if command -v appimagetool >/dev/null 2>&1 || [ -n "${APPIMAGETOOL:-}" ]; then
  echo "==> Bonus: Building AppImage"
  appimagetool_bin="${APPIMAGETOOL:-appimagetool}"
  appdir_stage="$(mktemp -d "$out_dir/appdir-stage.XXXXXX")"
  mkdir -p "$appdir_stage/usr/bin" "$appdir_stage/usr/share/icons/hicolor/512x512/apps"
  cp -a "$bundle_dir/." "$appdir_stage/usr/bin/"
  chmod 0755 "$appdir_stage/usr/bin/ngaji_tahawwulat"
  cp "$tools_dir/id.openturath.ngajitahawwulat.desktop" "$appdir_stage/id.openturath.ngajitahawwulat.desktop"
  sed -i 's|^Exec=.*|Exec=ngaji_tahawwulat %U|' "$appdir_stage/id.openturath.ngajitahawwulat.desktop"
  cp "$bundle_dir/data/id.openturath.ngajitahawwulat.png" "$appdir_stage/id.openturath.ngajitahawwulat.png"
  cp "$bundle_dir/data/id.openturath.ngajitahawwulat.png" "$appdir_stage/usr/share/icons/hicolor/512x512/apps/id.openturath.ngajitahawwulat.png"
  cat > "$appdir_stage/AppRun" << 'EOF'
#!/bin/sh
set -eu
HERE="$(dirname "$(readlink -f "$0")")"
if [ "${OT_USE_X11:-0}" = "1" ]; then
  export GDK_BACKEND=x11
fi
exec "$HERE/usr/bin/ngaji_tahawwulat" "$@"
EOF
  chmod 0755 "$appdir_stage/AppRun"
  ARCH=x86_64 "$appimagetool_bin" --appimage-extract-and-run --no-appstream "$appdir_stage" "$out_dir/Maktabah_Tahawwulat_Linux_x86_64.AppImage"
fi

(
  cd "$out_dir"
  for f in Maktabah_Tahawwulat_Linux_*; do
    [ -f "$f" ] || continue
    case "$f" in *.sha256) continue ;; esac
    sha256sum "$f" > "$f.sha256"
  done
  cat *.sha256 > SHA256SUMS.txt 2>/dev/null || true
)
echo "Linux packages ready in $out_dir:"
ls -lh "$out_dir"
