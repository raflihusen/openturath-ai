#!/usr/bin/env python3
"""
Generator & publisher manifest rilis OTA untuk aplikasi Maktabah Fikih Tahawwulat.
Menghasilkan `ota_manifest.json` lengkap dengan SHA-256 untuk Android (.apk),
macOS (.dmg), dan Windows (.exe), kompatibel penuh dengan `PlatformRelease.parse`.

PEMAKAIAN MANUAL SAJA (dilarang dijalankan otomatis tanpa perintah pengguna):
  python3 cli/publish_ota_release.py \
    --version 1.2.0 --build 12 \
    --android-apk ../../ngaji-tahawwulat-release.apk \
    --macos-dmg ../../Ngaji_Tahawwulat_macOS.dmg \
    --out data/ota_manifest.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description="Build Maktabah OTA release manifest JSON")
    parser.add_argument("--version", required=True, help="Semver, e.g. 1.2.0")
    parser.add_argument("--build", required=True, type=int, help="Monotonic build number")
    parser.add_argument("--notes", default="Pembaruan katalog, pencarian presisi Syamilah, dan penyempurnaan pembaca kitab.")
    parser.add_argument("--base-url", default="https://maktabah.openturath.id/downloads/ngaji_tahawwulat")
    parser.add_argument("--android-apk", type=Path)
    parser.add_argument("--macos-dmg", type=Path)
    parser.add_argument("--windows-exe", type=Path)
    parser.add_argument("--out", type=Path, default=Path("data/ota_manifest.json"))
    args = parser.parse_args()

    platforms: dict[str, dict] = {}
    base = args.base_url.rstrip("/")

    if args.android_apk and args.android_apk.exists():
        platforms["android"] = {
            "version": args.version,
            "build": args.build,
            "url": f"{base}/{args.android_apk.name}",
            "sha256": sha256_file(args.android_apk),
            "notes": args.notes,
        }
    if args.macos_dmg and args.macos_dmg.exists():
        platforms["macos"] = {
            "version": args.version,
            "build": args.build,
            "url": f"{base}/{args.macos_dmg.name}",
            "sha256": sha256_file(args.macos_dmg),
            "notes": args.notes,
        }
    if args.windows_exe and args.windows_exe.exists():
        platforms["windows"] = {
            "version": args.version,
            "build": args.build,
            "url": f"{base}/{args.windows_exe.name}",
            "sha256": sha256_file(args.windows_exe),
            "installer_protocol": 1,
            "notes": args.notes,
        }

    manifest = {
        "version": args.version,
        "build": args.build,
        "published_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "notes": args.notes,
        "platforms": platforms,
    }
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {args.out} ({len(platforms)} platforms)")


if __name__ == "__main__":
    main()
