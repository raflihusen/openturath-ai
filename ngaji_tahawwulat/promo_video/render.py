#!/usr/bin/env python3
"""Deterministic Frame-by-Frame Renderer using Python Playwright + FFmpeg.
- Mode 1 (--stills): Renders contact sheet at exact timestamps for visual QA.
- Mode 2 (MP4): Pipes PNG/JPEG frames to H.264 yuv420p + OfflineAudioContext PCM -> AAC (-16 LUFS).
"""

from __future__ import annotations

import argparse
import base64
import math
import shutil
import subprocess
from pathlib import Path
from PIL import Image
from playwright.sync_api import sync_playwright

PROMO_DIR = Path(__file__).resolve().parent


def make_contact_sheet(frames: list[Path], out_path: Path, cols: int = 3) -> None:
    imgs = [Image.open(f) for f in frames]
    if not imgs:
        return
    # Resize each 1080x1920 still down to crisp 360x640 preview tile
    tw, th = 360, 640
    rows = math.ceil(len(imgs) / cols)
    pad = 16
    sheet = Image.new("RGB", (cols * tw + (cols + 1) * pad, rows * th + (rows + 1) * pad), (18, 18, 22))
    for i, im in enumerate(imgs):
        r, c = divmod(i, cols)
        resized = im.resize((tw, th), Image.Resampling.LANCZOS)
        sheet.paste(resized, (pad + c * (tw + pad), pad + r * (th + pad)))
        im.close()
    sheet.save(out_path, "PNG")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--stills", help="Comma-separated timestamps for contact sheet")
    parser.add_argument("--out", default=str(PROMO_DIR / "maktabah_promo_9x16.mp4"))
    parser.add_argument("--fps", type=int, default=30)
    args = parser.parse_args()

    html_path = PROMO_DIR / "promo.html"
    url = html_path.resolve().as_uri() + "?render"

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        page = browser.new_page(viewport={"width": 1080, "height": 1920}, device_scale_factor=1)
        page.goto(url, wait_until="load")
        page.wait_for_function("() => window.VIDEO && typeof window.seek === 'function'")
        page.evaluate("() => document.fonts.ready")
        v = page.evaluate("() => window.VIDEO")
        w, h, dur = int(v["w"]), int(v["h"]), float(v["duration"])

        if args.stills:
            times = [float(x.strip()) for x in args.stills.split(",") if x.strip()]
            tmp_dir = PROMO_DIR / "_stills_tmp"
            tmp_dir.mkdir(exist_ok=True)
            paths = []
            for idx, ts in enumerate(times):
                page.evaluate("t => window.seek(t)", ts)
                p_out = tmp_dir / f"still_{idx:02d}.jpg"
                p_out.write_bytes(page.screenshot(type="jpeg", quality=92))
                paths.append(p_out)
            sheet_path = PROMO_DIR / "stills_check.png"
            make_contact_sheet(paths, sheet_path, cols=3)
            shutil.rmtree(tmp_dir, ignore_errors=True)
            browser.close()
            print(f"[render] Saved contact sheet -> {sheet_path}")
            return

        # Full MP4 render (video piped directly to ffmpeg)
        out_mp4 = Path(args.out).resolve()
        silent_mp4 = PROMO_DIR / "_silent_tmp.mp4"
        pcm_path = PROMO_DIR / "_audio_tmp.pcm"

        total_frames = round(dur * args.fps)
        ff_cmd = [
            "ffmpeg", "-v", "error", "-y",
            "-f", "image2pipe", "-vcodec", "mjpeg",
            "-framerate", str(args.fps), "-i", "-",
            "-vf", "scale=in_range=full:out_range=limited,format=yuv420p",
            "-color_range", "tv",
            "-c:v", "libx264", "-pix_fmt", "yuv420p",
            "-crf", "18", "-preset", "medium",
            str(silent_mp4),
        ]
        ff = subprocess.Popen(ff_cmd, stdin=subprocess.PIPE)
        assert ff.stdin is not None

        for f in range(total_frames):
            t = f / args.fps
            page.evaluate("t => window.seek(t)", t)
            jpg = page.screenshot(type="jpeg", quality=94)
            ff.stdin.write(jpg)
            if (f + 1) % 60 == 0 or f + 1 == total_frames:
                print(f"[render] Video frames: {f + 1}/{total_frames}", flush=True)

        ff.stdin.close()
        rc = ff.wait()
        if rc != 0:
            raise RuntimeError(f"ffmpeg exited with code {rc}")

        # Synthesize OfflineAudioContext track inside headless Chromium
        has_audio = page.evaluate("() => typeof window.buildAudio === 'function'")
        if has_audio:
            print("[render] Rendering synthesised audio track...", flush=True)
            b64_pcm = page.evaluate(
                """async (duration) => {
                  const sr = 48000;
                  const ctx = new OfflineAudioContext(2, Math.ceil(sr * duration), sr);
                  await window.buildAudio(ctx);
                  const buf = await ctx.startRendering();
                  const L = buf.getChannelData(0);
                  const R = buf.getChannelData(buf.numberOfChannels > 1 ? 1 : 0);
                  const i16 = new Int16Array(L.length * 2);
                  for (let i = 0; i < L.length; i++) {
                    i16[2 * i] = Math.max(-1, Math.min(1, L[i])) * 32767;
                    i16[2 * i + 1] = Math.max(-1, Math.min(1, R[i])) * 32767;
                  }
                  const u8 = new Uint8Array(i16.buffer);
                  let s = '';
                  for (let i = 0; i < u8.length; i += 0x8000) {
                    s += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
                  }
                  return btoa(s);
                }""",
                dur,
            )
            pcm_path.write_bytes(base64.b64decode(b64_pcm))
            subprocess.run(
                [
                    "ffmpeg", "-v", "error", "-y",
                    "-i", str(silent_mp4),
                    "-f", "s16le", "-ar", "48000", "-ac", "2", "-i", str(pcm_path),
                    "-af", "loudnorm=I=-16:TP=-1.5:LRA=11",
                    "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
                    "-movflags", "+faststart", "-shortest",
                    str(out_mp4),
                ],
                check=True,
            )
        else:
            shutil.move(silent_mp4, out_mp4)

        silent_mp4.unlink(missing_ok=True)
        pcm_path.unlink(missing_ok=True)
        browser.close()
        print(f"[render] Final MP4 ready -> {out_mp4} ({out_mp4.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
