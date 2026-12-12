#!/usr/bin/env python3
"""Builds self-contained deterministic 9:16 (1080x1920) 20s promotional HTML
for Maktabah Fikih Tahawwulat with embedded WOFF2 fonts, real WebP book covers,
pure seek(t) timeline animation, and synthesised warm instrumental + SFX audio.
"""

from __future__ import annotations

import base64
import json
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
WEB_ASSETS = REPO_ROOT / "ngaji_tahawwulat" / "website" / "site" / "assets"
PROMO_DIR = REPO_ROOT / "ngaji_tahawwulat" / "promo_video"


def b64_file(path: Path, mime: str) -> str:
    raw = path.read_bytes()
    return f"data:{mime};base64,{base64.b64encode(raw).decode('ascii')}"


def load_font_faces() -> str:
    fonts_dir = WEB_ASSETS / "fonts"
    css = []
    # Google Sans Flex
    sans_b64 = b64_file(fonts_dir / "googlesansflex.woff2", "font/woff2")
    css.append(
        f'@font-face {{ font-family: "OT Sans"; src: url("{sans_b64}") format("woff2"); font-weight: 100 900; font-style: normal; }}'
    )
    # Scheherazade New Arabic subsets
    for fname, wt, rng in [
        ("scheherazade-400-1.woff2", 400, "U+0600-06FF, U+0750-077F, U+08A0-08FF, U+FB50-FDFF, U+FE70-FEFF, U+0000-00FF"),
        ("scheherazade-700-3.woff2", 700, "U+0600-06FF, U+0750-077F, U+08A0-08FF, U+FB50-FDFF, U+FE70-FEFF, U+0000-00FF"),
    ]:
        fpath = fonts_dir / fname
        if fpath.exists():
            u = b64_file(fpath, "font/woff2")
            css.append(f'@font-face {{ font-family: "OT Naskh"; src: url("{u}") format("woff2"); font-weight: {wt}; unicode-range: {rng}; }}')
    # Cairo Arabic UI subsets
    for fname, wt in [
        ("cairo-600-3.woff2", 600),
        ("cairo-700-5.woff2", 700),
    ]:
        fpath = fonts_dir / fname
        if fpath.exists():
            u = b64_file(fpath, "font/woff2")
            css.append(f'@font-face {{ font-family: "OT Cairo"; src: url("{u}") format("woff2"); font-weight: {wt}; }}')
    return "\n    ".join(css)


def main() -> None:
    PROMO_DIR.mkdir(parents=True, exist_ok=True)
    font_css = load_font_faces()

    cover_keys = [
        "syarh_al_usus",
        "al_usus_wal_munthalaqat",
        "al_iqlid",
        "dawair_al_iadah",
        "al_watsiqah",
        "al_marsad_an_nabawi_1",
        "al_abniyah_al_fikriyah",
        "usul_al_din",
    ]
    covers = {k: b64_file(WEB_ASSETS / "covers" / f"{k}.webp", "image/webp") for k in cover_keys}

    # Authentic Al-Usus passages from reader_demo.json
    reader_demo = json.loads((WEB_ASSETS / "data" / "reader_demo.json").read_text("utf-8"))
    pages = reader_demo["pages"][:2]

    html = f"""<!doctype html>
<html lang="id">
<head>
  <meta charset="utf-8">
  <title>Promo Video · Maktabah Fikih Tahawwulat (9:16)</title>
  <style>
    {font_css}

    *, *::before, *::after {{ box-sizing: border-box; }}
    html, body {{
      margin: 0; padding: 0;
      width: 100%; height: 100%;
      background: #070709;
      color: #fafafa;
      font-family: "OT Sans", -apple-system, BlinkMacSystemFont, sans-serif;
      overflow: hidden;
    }}

    /* Preview Chrome (Hidden automatically when ?render is present) */
    body.is-preview {{
      display: grid;
      grid-template-rows: 1fr auto;
      place-items: center;
      padding: 18px;
      gap: 14px;
    }}
    .viewport-shell {{
      position: relative;
      width: 1080px;
      height: 1920px;
      transform-origin: center center;
      overflow: hidden;
      background: #0B0C0E;
      box-shadow: 0 32px 96px rgba(0, 0, 0, 0.72);
    }}
    body:not(.is-preview) .viewport-shell {{
      transform: none !important;
      box-shadow: none;
    }}
    .preview-controls {{
      display: flex;
      align-items: center;
      gap: 12px;
      padding: 10px 18px;
      border-radius: 9999px;
      background: #16161a;
      border: 1px solid rgba(250, 250, 250, 0.14);
      color: #fafafa;
      z-index: 999;
      font-size: 14px;
    }}
    body:not(.is-preview) .preview-controls {{ display: none; }}
    .preview-controls button {{
      cursor: pointer;
      padding: 7px 16px;
      border-radius: 9999px;
      border: 0;
      background: #fafafa;
      color: #0b0c0e;
      font-weight: 600;
      font-family: inherit;
    }}
    .preview-controls input[type="range"] {{
      width: 240px;
      accent-color: #fafafa;
    }}

    /* Stage & Safe-Zone Contract (9:16 TikTok / Reels / Shorts Safe Zone)
       Top >= 180px | Bottom >= 340px | Left >= 65px | Right >= 145px */
    .stage {{
      position: relative;
      width: 1080px;
      height: 1920px;
      overflow: hidden;
      background: #0B0C0E;
    }}
    .bg-wash {{
      position: absolute;
      inset: 0;
      pointer-events: none;
    }}
    .grain-layer {{
      position: absolute;
      inset: 0;
      opacity: 0.055;
      pointer-events: none;
      mix-blend-mode: overlay;
    }}
    .vignette-layer {{
      position: absolute;
      inset: 0;
      background: radial-gradient(circle at 50% 42%, transparent 45%, rgba(0, 0, 0, 0.22) 100%);
      pointer-events: none;
    }}

    /* Carried Architectural Geometry: Editorial Safe Frame + Mihrab Arch
       Aligned pixel-for-pixel with Safe-Zone content center (x = 502.5px) */
    .arch-frame {{
      position: absolute;
      left: 52px;
      top: 150px;
      width: 901px;
      height: 1440px;
      border-radius: 450px 450px 44px 44px;
      border: 1.5px solid rgba(250, 250, 250, 0.12);
      pointer-events: none;
      z-index: 2;
    }}

    .hud-top {{
      position: absolute;
      left: 68px;
      right: 148px;
      top: 108px;
      display: flex;
      align-items: center;
      justify-content: space-between;
      font-size: 20px;
      font-weight: 600;
      letter-spacing: 0.08em;
      text-transform: uppercase;
      z-index: 40;
      pointer-events: none;
    }}

    .scene {{
      position: absolute;
      inset: 0;
      padding: 190px 145px 350px 70px;
      display: flex;
      flex-direction: column;
      justify-content: center;
      z-index: 10;
      pointer-events: none;
      opacity: 0;
    }}

    .ar-naskh {{
      font-family: "OT Naskh", serif;
      direction: rtl;
      unicode-bidi: isolate;
    }}
    .ar-cairo {{
      font-family: "OT Cairo", sans-serif;
      direction: rtl;
      unicode-bidi: isolate;
    }}

    /* Shared Transition Hairline / Flood */
    .flood-wipe {{
      position: absolute;
      inset: 0;
      transform-origin: center bottom;
      z-index: 8;
      pointer-events: none;
    }}

    /* Scene 01: Obsidian Opening */
    .s1-wrap {{
      display: flex;
      flex-direction: column;
      align-items: flex-start;
      gap: 28px;
    }}
    .s1-logo-box {{
      width: 148px;
      height: 148px;
      border-radius: 36px;
      background: #16171B;
      border: 1.5px solid rgba(250, 250, 250, 0.18);
      display: grid;
      place-items: center;
      box-shadow: 0 24px 48px rgba(0, 0, 0, 0.45);
    }}
    .s1-logo-box svg {{
      width: 92px;
      height: 92px;
      fill: #FAFAFA;
    }}
    .s1-ar-kicker {{
      font-size: 46px;
      color: #D4D4D8;
      line-height: 1.5;
    }}
    .mask-line {{
      overflow: hidden;
      padding-bottom: 6px;
    }}
    .s1-h1 {{
      font-size: 104px;
      font-weight: 600;
      line-height: 1.03;
      letter-spacing: -0.045em;
      color: #FAFAFA;
      margin: 0;
    }}
    .s1-sub {{
      font-size: 36px;
      line-height: 1.45;
      color: #B4B4BE;
      max-width: 780px;
      margin: 0;
    }}
    .s1-rule {{
      width: 100%;
      height: 2px;
      background: rgba(250, 250, 250, 0.25);
      transform-origin: left center;
    }}

    /* Scene 02: Alabaster Cover Cascade + Numbers */
    .s2-wrap {{
      display: flex;
      flex-direction: column;
      gap: 44px;
    }}
    .s2-fan {{
      position: relative;
      height: 610px;
      width: 100%;
    }}
    .fan-card {{
      position: absolute;
      width: 315px;
      border-radius: 18px;
      overflow: hidden;
      background: #ffffff;
      border: 1.5px solid rgba(17, 18, 20, 0.15);
      box-shadow: 0 26px 56px rgba(17, 18, 20, 0.20);
      transform-origin: center center;
    }}
    .fan-card img {{
      width: 100%;
      height: auto;
      display: block;
    }}
    .s2-headline {{
      font-size: 66px;
      font-weight: 600;
      line-height: 1.1;
      letter-spacing: -0.035em;
      color: #111214;
      margin: 0;
    }}
    .s2-stats {{
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 18px;
    }}
    .stat-pill {{
      padding: 24px 20px;
      border-radius: 26px;
      background: #FFFFFF;
      border: 1.5px solid rgba(17, 18, 20, 0.12);
    }}
    .stat-num {{
      display: block;
      font-size: 64px;
      font-weight: 700;
      letter-spacing: -0.04em;
      font-variant-numeric: tabular-nums;
      color: #111214;
      line-height: 1.05;
    }}
    .stat-lbl {{
      display: block;
      margin-top: 8px;
      font-size: 24px;
      font-weight: 500;
      color: #484A52;
      line-height: 1.3;
    }}

    /* Scene 03: Authentic 4-Paper Reader */
    .s3-wrap {{
      display: flex;
      flex-direction: column;
      gap: 30px;
    }}
    .s3-head {{
      display: flex;
      flex-direction: column;
      gap: 12px;
    }}
    .s3-kicker {{
      font-size: 24px;
      font-weight: 600;
      letter-spacing: 0.06em;
      text-transform: uppercase;
    }}
    .s3-title {{
      font-size: 64px;
      font-weight: 600;
      line-height: 1.1;
      letter-spacing: -0.035em;
      margin: 0;
    }}
    .reader-card {{
      border-radius: 34px;
      overflow: hidden;
      border: 2px solid rgba(17, 18, 20, 0.14);
      box-shadow: 0 32px 72px rgba(0, 0, 0, 0.16);
    }}
    .rc-toolbar {{
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      padding: 20px 24px;
      direction: ltr;
      border-bottom: 1.5px solid rgba(128, 128, 128, 0.22);
    }}
    .rc-book {{
      font-size: 36px;
      font-weight: 700;
      line-height: 1.3;
    }}
    .rc-swatches {{
      display: flex;
      gap: 8px;
      align-items: center;
      flex-shrink: 0;
    }}
    .rc-swatch {{
      padding: 8px 15px;
      border-radius: 9999px;
      font-size: 21px;
      font-weight: 600;
      border: 2px solid transparent;
    }}
    .rc-body {{
      padding: 38px 36px;
      min-height: 670px;
      display: flex;
      flex-direction: column;
      justify-content: space-between;
      direction: rtl;
    }}
    .rc-chap {{
      display: flex;
      justify-content: space-between;
      align-items: center;
      font-size: 26px;
      padding-bottom: 18px;
      margin-bottom: 20px;
      border-bottom: 1.5px solid rgba(128, 128, 128, 0.22);
    }}
    .rc-prose {{
      font-size: 40px;
      line-height: 1.98;
    }}
    .rc-prose p {{ margin: 0 0 22px 0; }}
    .rc-footer {{
      display: flex;
      justify-content: space-between;
      align-items: center;
      padding-top: 18px;
      border-top: 1.5px solid rgba(128, 128, 128, 0.22);
      font-size: 23px;
      font-weight: 600;
      direction: ltr;
    }}

    /* Scene 04: Syamilah Search + Morph Grid->List */
    .s4-wrap {{
      display: flex;
      flex-direction: column;
      gap: 28px;
    }}
    .search-mock {{
      padding: 24px 28px;
      border-radius: 26px;
      background: #FFFFFF;
      border: 2px solid #111214;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 16px;
      box-shadow: 0 18px 40px rgba(17, 18, 20, 0.08);
    }}
    .search-mock-q {{
      font-size: 42px;
      color: #111214;
      font-weight: 700;
      min-height: 58px;
    }}
    .search-caret {{
      display: inline-block;
      width: 3px;
      height: 36px;
      background: #111214;
      vertical-align: middle;
      margin-inline-start: 4px;
    }}
    .search-hits {{
      display: grid;
      gap: 14px;
    }}
    .hit-card {{
      padding: 18px 24px;
      border-radius: 22px;
      background: #FFFFFF;
      border: 1.5px solid rgba(17, 18, 20, 0.12);
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 18px;
    }}
    .hit-ar {{
      font-size: 32px;
      color: #111214;
      line-height: 1.5;
      display: block;
      margin-bottom: 12px;
    }}
    .hit-ar mark {{
      background: #111214;
      color: #FFFFFF;
      padding: 0 7px;
      line-height: 1.3;
      display: inline-block;
      border-radius: 5px;
    }}
    .hit-meta {{
      font-size: 22px;
      color: #565860;
      display: block;
      line-height: 1.3;
    }}
    .hit-pg {{
      font-size: 23px;
      font-weight: 700;
      padding: 8px 16px;
      border-radius: 9999px;
      background: #F2F2F5;
      color: #111214;
      flex-shrink: 0;
    }}
    .morph-stage {{
      position: relative;
      height: 390px;
      margin-top: 8px;
    }}
    .morph-bar {{
      display: flex;
      align-items: center;
      justify-content: space-between;
      margin-bottom: 16px;
    }}
    .morph-pill-btn {{
      width: 58px;
      height: 58px;
      border-radius: 50%;
      border: 2px solid #111214;
      background: #FFFFFF;
      display: grid;
      place-items: center;
      color: #111214;
    }}
    .morph-card {{
      position: absolute;
      border-radius: 22px;
      background: #FFFFFF;
      border: 1.5px solid rgba(17, 18, 20, 0.13);
      display: flex;
      align-items: center;
      overflow: hidden;
      padding: 14px;
      gap: 16px;
      box-shadow: 0 12px 26px rgba(17, 18, 20, 0.08);
    }}
    .morph-card img {{
      height: 100%;
      width: auto;
      border-radius: 8px;
      border: 1px solid rgba(17, 18, 20, 0.12);
    }}
    .morph-card-txt {{
      display: flex;
      flex-direction: column;
      gap: 4px;
      min-width: 0;
    }}

    /* Scene 05: Obsidian Syarh al-Usus Monolith */
    .s5-wrap {{
      display: flex;
      flex-direction: column;
      gap: 32px;
      align-items: flex-start;
    }}
    .s5-badge {{
      padding: 8px 20px;
      border-radius: 9999px;
      border: 1.5px solid rgba(250, 250, 250, 0.28);
      font-size: 22px;
      font-weight: 600;
      letter-spacing: 0.05em;
      text-transform: uppercase;
      color: #E4E4E7;
    }}
    .s5-hero-row {{
      display: flex;
      align-items: center;
      gap: 34px;
      width: 100%;
    }}
    .s5-cover {{
      width: 340px;
      flex-shrink: 0;
      border-radius: 18px;
      overflow: hidden;
      border: 1.5px solid rgba(250, 250, 250, 0.28);
      box-shadow: 0 34px 72px rgba(0, 0, 0, 0.65);
    }}
    .s5-cover img {{ width: 100%; display: block; }}
    .s5-title-col {{
      display: flex;
      flex-direction: column;
      gap: 14px;
    }}
    .s5-ar {{
      font-size: 58px;
      line-height: 1.35;
      color: #FAFAFA;
      font-weight: 700;
    }}
    .s5-lat {{
      font-size: 38px;
      font-weight: 600;
      line-height: 1.2;
      color: #D4D4D8;
    }}
    .s5-stats {{
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 16px;
      width: 100%;
    }}
    .s5-stat {{
      padding: 22px 18px;
      border-radius: 22px;
      background: #16171C;
      border: 1.5px solid rgba(250, 250, 250, 0.14);
    }}
    .s5-stat strong {{
      display: block;
      font-size: 50px;
      font-weight: 700;
      font-variant-numeric: tabular-nums;
      color: #FAFAFA;
    }}
    .s5-stat span {{
      display: block;
      margin-top: 6px;
      font-size: 22px;
      color: #B4B4BE;
    }}
    .s5-offer {{
      width: 100%;
      padding: 28px 32px;
      border-radius: 28px;
      background: #FAFAFA;
      color: #0B0C0E;
      display: flex;
      flex-direction: column;
      gap: 10px;
    }}
    .s5-price-line {{
      display: flex;
      align-items: baseline;
      gap: 18px;
    }}
    .s5-price-now {{
      font-size: 62px;
      font-weight: 700;
      letter-spacing: -0.03em;
      font-variant-numeric: tabular-nums;
    }}
    .s5-price-was {{
      font-size: 32px;
      color: #565860;
      text-decoration: line-through;
      font-variant-numeric: tabular-nums;
    }}

    /* Scene 06: 4 Platforms & Arch Finale */
    .s6-wrap {{
      display: flex;
      flex-direction: column;
      align-items: center;
      text-align: center;
      gap: 34px;
    }}
    .s6-arch-emblem {{
      width: 176px;
      height: 176px;
      border-radius: 44px;
      background: #111214;
      display: grid;
      place-items: center;
      box-shadow: 0 28px 60px rgba(17, 18, 20, 0.22);
    }}
    .s6-arch-emblem svg {{
      width: 110px;
      height: 110px;
      fill: #FAFAFA;
    }}
    .s6-h2 {{
      font-size: 80px;
      font-weight: 600;
      line-height: 1.08;
      letter-spacing: -0.04em;
      color: #111214;
      margin: 0;
    }}
    .s6-sub {{
      font-size: 34px;
      line-height: 1.45;
      color: #484A52;
      max-width: 720px;
      margin: 0;
    }}
    .s6-plats {{
      display: grid;
      grid-template-columns: repeat(2, 1fr);
      gap: 16px;
      width: 100%;
    }}
    .s6-plat {{
      padding: 22px 24px;
      border-radius: 24px;
      background: #FFFFFF;
      border: 1.5px solid rgba(17, 18, 20, 0.14);
      font-size: 30px;
      font-weight: 600;
      color: #111214;
    }}
    .s6-plat small {{
      display: block;
      margin-top: 4px;
      font-size: 21px;
      font-weight: 500;
      color: #565860;
    }}
    .s6-cta {{
      padding: 24px 44px;
      border-radius: 9999px;
      background: #111214;
      color: #FFFFFF;
      font-size: 34px;
      font-weight: 600;
    }}
    .s6-foot {{
      font-size: 24px;
      font-weight: 600;
      color: #565860;
      letter-spacing: 0.03em;
    }}
  </style>
</head>
<body class="is-preview">
  <div class="viewport-shell" id="shell">
    <div class="stage" id="stage">
      <div class="bg-wash" id="bg-wash"></div>
      <div class="flood-wipe" id="flood-wipe"></div>
      <canvas class="grain-layer" id="grain" width="1080" height="1920"></canvas>
      <div class="vignette-layer" id="vignette"></div>
      <div class="arch-frame" id="arch-frame"></div>

      <div class="hud-top" id="hud-top">
        <span id="hud-left">MAKTABAH FIKIH TAHAWWULAT</span>
        <span id="hud-right">00:00.0</span>
      </div>

      <!-- SCENE 01: Obsidian Opening (0.0s - 2.5s) -->
      <section class="scene" id="scene1">
        <div class="s1-wrap">
          <div class="s1-logo-box" id="s1-logo">
            <svg viewBox="0 0 128 128" aria-hidden="true">
              <path d="M 64.0 10.0 L 30.0 30.0 C 20.5 35.8 17.0 43.8 17.0 56.0 L 17.0 108.0 L 25.0 108.0 L 25.0 56.0 C 25.0 46.8 27.5 41.0 34.5 36.8 L 64.0 19.5 L 93.5 36.8 C 100.5 41.0 103.0 46.8 103.0 56.0 L 103.0 108.0 L 111.0 108.0 L 111.0 56.0 C 111.0 43.8 107.5 35.8 98.0 30.0 Z"/>
              <path d="M 64.0 30.0 L 93.0 46.0 L 64.0 62.0 L 35.0 46.0 Z"/>
              <path d="M 35.0 49.0 C 32.2 52.0 32.2 58.0 35.0 61.0 L 64.0 77.0 L 93.0 61.0 C 91.2 58.2 91.2 53.6 93.0 50.8 L 64.0 66.5 Z"/>
              <path d="M 35.0 64.5 C 32.2 67.5 32.2 73.5 35.0 76.5 L 64.0 92.5 L 93.0 76.5 C 91.2 73.7 91.2 69.1 93.0 66.3 L 64.0 82.0 Z"/>
              <path d="M 35.0 80.0 C 32.2 83.0 32.2 89.0 35.0 92.0 L 64.0 108.0 L 93.0 92.0 C 91.2 89.2 91.2 84.6 93.0 81.8 L 64.0 97.5 Z"/>
            </svg>
          </div>
          <div class="ar-naskh s1-ar-kicker" id="s1-ar">مكتبة فقه التحولات</div>
          <div>
            <div class="mask-line"><h1 class="s1-h1" id="s1-h1a">56 Kitab.</h1></div>
            <div class="mask-line"><div class="s1-h1" id="s1-h1b">Satu Ruang Baca.</div></div>
          </div>
          <div class="s1-rule" id="s1-rule"></div>
          <p class="s1-sub" id="s1-sub">Khazanah lengkap Fikih Tahawwulat, siap dibaca dan dicari tanpa internet.</p>
        </div>
      </section>

      <!-- SCENE 02: Alabaster Cover Cascade + Numbers (2.5s - 5.0s) -->
      <section class="scene" id="scene2">
        <div class="s2-wrap">
          <div class="s2-fan" id="s2-fan">
            <div class="fan-card" id="fc-4"><img src="{covers['al_watsiqah']}" alt=""></div>
            <div class="fan-card" id="fc-3"><img src="{covers['dawair_al_iadah']}" alt=""></div>
            <div class="fan-card" id="fc-2"><img src="{covers['al_iqlid']}" alt=""></div>
            <div class="fan-card" id="fc-1"><img src="{covers['syarh_al_usus']}" alt=""></div>
            <div class="fan-card" id="fc-0"><img src="{covers['al_usus_wal_munthalaqat']}" alt=""></div>
          </div>
          <h2 class="s2-headline" id="s2-head">Terpasang langsung. Siap mutalaah kapan saja.</h2>
          <div class="s2-stats" id="s2-stats">
            <div class="stat-pill"><span class="stat-num" id="st-n1">44</span><span class="stat-lbl">Kitab langsung offline</span></div>
            <div class="stat-pill"><span class="stat-num" id="st-n2">+12</span><span class="stat-lbl">Kitab tambahan gratis</span></div>
            <div class="stat-pill"><span class="stat-num" id="st-n3">6</span><span class="stat-lbl">Seri keilmuan utuh</span></div>
          </div>
        </div>
      </section>

      <!-- SCENE 03: Interactive 4-Paper Reader Showcase (5.0s - 9.375s) -->
      <section class="scene" id="scene3">
        <div class="s3-wrap">
          <div class="s3-head" id="s3-head">
            <span class="s3-kicker" id="s3-kicker">RUANG BACA NYAMAN</span>
            <h2 class="s3-title" id="s3-title">4 Tema Kertas &amp; RTL Klasik.</h2>
          </div>
          <div class="reader-card" id="rc-card">
            <div class="rc-toolbar" id="rc-toolbar">
              <span class="ar-naskh rc-book">الأسس والمنطلقات</span>
              <div class="rc-swatches">
                <span class="rc-swatch" id="sw-white">Putih</span>
                <span class="rc-swatch" id="sw-cream">Krem</span>
                <span class="rc-swatch" id="sw-sepia">Sepia</span>
                <span class="rc-swatch" id="sw-night">Malam</span>
              </div>
            </div>
            <div class="rc-body" id="rc-body">
              <div class="rc-chap" id="rc-chap">
                <span class="ar-naskh" style="font-size:32px;font-weight:700">{pages[0]['chapter']}</span>
                <span id="rc-pg">Hal. {pages[0]['page']}</span>
              </div>
              <div class="ar-naskh rc-prose" id="rc-prose">
                <p>{pages[0]['paragraphs'][0]}</p>
                <p>{pages[0]['paragraphs'][1] if len(pages[0]['paragraphs']) > 1 else pages[1]['paragraphs'][0]}</p>
              </div>
              <div class="rc-footer" id="rc-footer">
                <span>1 Halaman &middot; 2 Halaman RTL</span>
                <span>Fahrasah: 686 Bab</span>
              </div>
            </div>
          </div>
        </div>
      </section>

      <!-- SCENE 04: Syamilah Search + Morph Grid->List (9.375s - 12.5s) -->
      <section class="scene" id="scene4">
        <div class="s4-wrap">
          <div id="s4-head">
            <span class="s3-kicker" style="color:#565860">PENCARIAN LINTAS 56 KITAB</span>
            <h2 class="s3-title" style="color:#111214;margin-top:8px">Temukan frasa persis dalam sekejap.</h2>
          </div>
          <div class="search-mock" id="s4-bar">
            <span class="ar-cairo search-mock-q"><span id="s4-typed"></span><span class="search-caret" id="s4-caret"></span></span>
            <span style="font-size:24px;font-weight:600;color:#565860">56 Kitab</span>
          </div>
          <div class="search-hits" id="s4-hits">
            <div class="hit-card" id="hit-1">
              <div>
                <bdi class="ar-naskh hit-ar">الإحاطة والاحتياط من شبه <mark>علامات الساعة</mark></bdi>
                <span class="hit-meta">Al-Ihathah wa al-Ihtiyath &middot; Fahrasah Induk</span>
              </div>
              <span class="hit-pg">Hal. 1</span>
            </div>
            <div class="hit-card" id="hit-2">
              <div>
                <bdi class="ar-naskh hit-ar">العلم ب<mark>علامات الساعة</mark> هو الركن الرابع</bdi>
                <span class="hit-meta">Al-Usus wa al-Munthalaqat &middot; Hal. 17</span>
              </div>
              <span class="hit-pg">Hal. 17</span>
            </div>
            <div class="hit-card" id="hit-3">
              <div>
                <bdi class="ar-naskh hit-ar">من هو المهدي المنتظر و<mark>علامات الساعة</mark></bdi>
                <span class="hit-meta">Baina Yadai ad-Dajjal &middot; 17 Bab</span>
              </div>
              <span class="hit-pg">Hal. 111</span>
            </div>
          </div>

          <div style="margin-top:8px" id="s4-morph-box">
            <div class="morph-bar">
              <span style="font-size:26px;font-weight:600;color:#111214" id="morph-lbl">Tampilan Kisi &harr; Daftar</span>
              <div class="morph-pill-btn" id="morph-btn">
                <svg viewBox="0 0 24 24" width="28" height="28" stroke="currentColor" fill="none" stroke-width="2"><rect x="4" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5"/></svg>
              </div>
            </div>
            <div class="morph-stage">
              <div class="morph-card" id="mc-0"><img src="{covers['al_watsiqah']}" alt=""><div class="morph-card-txt"><bdi class="ar-naskh" style="font-size:32px;color:#111214">الوثيقة</bdi><span style="font-size:22px;color:#565860">Al-Watsiqah &middot; 44 Bab</span></div></div>
              <div class="morph-card" id="mc-1"><img src="{covers['al_abniyah_al_fikriyah']}" alt=""><div class="morph-card-txt"><bdi class="ar-naskh" style="font-size:32px;color:#111214">الأبنية الفكرية</bdi><span style="font-size:22px;color:#565860">Al-Abniyah &middot; 25 Bab</span></div></div>
              <div class="morph-card" id="mc-2"><img src="{covers['usul_al_din']}" alt=""><div class="morph-card-txt"><bdi class="ar-naskh" style="font-size:32px;color:#111214">أصول الدين الأربعة</bdi><span style="font-size:22px;color:#565860">Ushul ad-Din &middot; 47 Bab</span></div></div>
            </div>
          </div>
        </div>
      </section>

      <!-- SCENE 05: Obsidian Monolith Syarh al-Usus (12.5s - 16.875s) -->
      <section class="scene" id="scene5">
        <div class="s5-wrap">
          <span class="s5-badge" id="s5-badge">EDISI EKSKLUSIF OFFLINE</span>
          <div class="s5-hero-row" id="s5-hero">
            <div class="s5-cover" id="s5-cov"><img src="{covers['syarh_al_usus']}" alt=""></div>
            <div class="s5-title-col">
              <div class="ar-naskh s5-ar">شرح الأسس والمنطلقات</div>
              <div class="s5-lat">Syarh al-Usus wa al-Munthalaqat</div>
            </div>
          </div>
          <div class="s5-stats" id="s5-stats">
            <div class="s5-stat"><strong id="s5-p">1.207</strong><span>Halaman lengkap</span></div>
            <div class="s5-stat"><strong id="s5-t">1.109</strong><span>Entri Fahrasah</span></div>
            <div class="s5-stat"><strong id="s5-f">778</strong><span>Catatan kaki</span></div>
          </div>
          <div class="s5-offer" id="s5-offer">
            <div class="s5-price-line">
              <span class="s5-price-now">Rp 99.000</span>
              <span class="s5-price-was">Rp 149.000</span>
            </div>
            <span style="font-size:26px;font-weight:600;color:#111214">Beli sekali via Midtrans &middot; Aktif selamanya hingga 3 perangkat</span>
            <span style="font-size:23px;color:#484A52">Tanpa biaya bulanan. Seluruh kitab dasar tetap 100% gratis.</span>
          </div>
        </div>
      </section>

      <!-- SCENE 06: 4 Platforms & Arch End Card (16.875s - 20.0s) -->
      <section class="scene" id="scene6">
        <div class="s6-wrap">
          <div class="s6-arch-emblem" id="s6-logo">
            <svg viewBox="0 0 128 128" aria-hidden="true">
              <path d="M 64.0 10.0 L 30.0 30.0 C 20.5 35.8 17.0 43.8 17.0 56.0 L 17.0 108.0 L 25.0 108.0 L 25.0 56.0 C 25.0 46.8 27.5 41.0 34.5 36.8 L 64.0 19.5 L 93.5 36.8 C 100.5 41.0 103.0 46.8 103.0 56.0 L 103.0 108.0 L 111.0 108.0 L 111.0 56.0 C 111.0 43.8 107.5 35.8 98.0 30.0 Z"/>
              <path d="M 64.0 30.0 L 93.0 46.0 L 64.0 62.0 L 35.0 46.0 Z"/>
              <path d="M 35.0 49.0 C 32.2 52.0 32.2 58.0 35.0 61.0 L 64.0 77.0 L 93.0 61.0 C 91.2 58.2 91.2 53.6 93.0 50.8 L 64.0 66.5 Z"/>
              <path d="M 35.0 64.5 C 32.2 67.5 32.2 73.5 35.0 76.5 L 64.0 92.5 L 93.0 76.5 C 91.2 73.7 91.2 69.1 93.0 66.3 L 64.0 82.0 Z"/>
              <path d="M 35.0 80.0 C 32.2 83.0 32.2 89.0 35.0 92.0 L 64.0 108.0 L 93.0 92.0 C 91.2 89.2 91.2 84.6 93.0 81.8 L 64.0 97.5 Z"/>
            </svg>
          </div>
          <h2 class="s6-h2" id="s6-h2">Maktabah Fikih Tahawwulat</h2>
          <p class="s6-sub" id="s6-sub">Baca, telusuri, dan simpan 56 kitab tanpa internet.</p>
          <div class="s6-plats" id="s6-plats">
            <div class="s6-plat" id="sp-0">Android<small>APK arm64-v8a (220 MB)</small></div>
            <div class="s6-plat" id="sp-1">macOS<small>Universal DMG (213 MB)</small></div>
            <div class="s6-plat" id="sp-2">Windows<small>Setup EXE &amp; Portable ZIP</small></div>
            <div class="s6-plat" id="sp-3">Linux<small>DEB, AppImage &amp; tar.gz</small></div>
          </div>
          <div class="s6-cta" id="s6-cta">Unduh Gratis di OpenTurath</div>
          <div class="s6-foot" id="s6-foot">KELUARGA EKOSISTEM OPENTURATH &middot; SUPPORT@OPENTURATH.ID</div>
        </div>
      </section>
    </div>
  </div>

  <div class="preview-controls">
    <button type="button" id="btn-play">Putar / Jeda</button>
    <input type="range" id="scrubber" min="0" max="20" step="0.01" value="0">
    <span id="time-readout" style="font-variant-numeric:tabular-nums">0.00 / 20.00s</span>
  </div>

  <script>
    /* ========================================================================
       BEAT SHEET (20.0s @ 96 BPM | 1 beat = 0.625s | 1 bar = 2.5s)
       00.00s - 02.50s | Scene 01 Obsidian Intro ("56 Kitab. Satu Ruang Baca.") | Warm sub + felt chime + riser
       02.50s - 05.00s | Scene 02 Alabaster Cascade (5 covers + 44/+12/6 stats) | Air whoosh + chord shift
       05.00s - 09.375s| Scene 03 Authentic 4-Paper Reader (Putih->Krem->Sepia->Malam) | Paper tick on each theme
       09.375s- 12.50s | Scene 04 Syamilah Search + PowerPoint Morph Grid->List | Soft key taps + morph whoosh
       12.50s - 16.875s| Scene 05 Syarh al-Usus Monolith (1.207p / 1.109bab / Rp99rb) | Deep boom + chord swell
       16.875s- 20.00s | Scene 06 4 Platforms & Arch Finale End Card (1.5s hold) | Warm harmonic resolution
       ======================================================================== */
    window.VIDEO = {{ w: 1080, h: 1920, duration: 20.0 }};

    const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
    const lerp = (a, b, k) => a + (b - a) * k;
    const ease = x => {{ x = clamp(x); return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; }};
    const easeOut = x => {{ x = clamp(x); return 1 - Math.pow(1 - x, 3); }};
    const seg = (t, a, b) => clamp((t - a) / (b - a));
    function spring(t, w = 15, z = 0.82) {{
      if (t <= 0) return 0;
      if (z >= 1) return 1 - Math.exp(-w * t) * (1 + w * t);
      const wd = w * Math.sqrt(1 - z * z);
      return 1 - Math.exp(-z * w * t) * (Math.cos(wd * t) + (z * w / wd) * Math.sin(wd * t));
    }}
    const rng = s => () => (s = (s + 0x6D2B79F5) | 0, s = Math.imul(s ^ (s >>> 15), 1 | s), s ^= s + Math.imul(s ^ (s >>> 7), 61 | s), ((s ^ (s >>> 14)) >>> 0) / 4294967296);

    // Responsive preview scaling
    const isRender = new URLSearchParams(location.search).has("render");
    if (isRender) document.body.classList.remove("is-preview");
    function fitPreview() {{
      if (isRender) return;
      const sh = document.getElementById("shell");
      const maxH = window.innerHeight - 96;
      const maxW = window.innerWidth - 32;
      const sc = Math.min(maxW / 1080, maxH / 1920, 0.45);
      sh.style.transform = `scale(${{sc.toFixed(4)}})`;
    }}
    window.addEventListener("resize", fitPreview);
    fitPreview();

    // Pre-generate subtle monochrome paper grain once at load (deterministic PRNG)
    (function initGrain() {{
      const cv = document.getElementById("grain");
      if (!cv) return;
      const tile = document.createElement("canvas");
      tile.width = 180; tile.height = 180;
      const tctx = tile.getContext("2d");
      const img = tctx.createImageData(180, 180);
      const rnd = rng(1448);
      for (let i = 0; i < img.data.length; i += 4) {{
        const v = Math.floor(rnd() * 255);
        img.data[i] = v; img.data[i + 1] = v; img.data[i + 2] = v; img.data[i + 3] = 255;
      }}
      tctx.putImageData(img, 0, 0);
      const ctx = cv.getContext("2d");
      const pat = ctx.createPattern(tile, "repeat");
      ctx.fillStyle = pat;
      ctx.fillRect(0, 0, 1080, 1920);
    }})();

    const $ = id => document.getElementById(id);

    const PAPER_THEMES = {{
      white: {{ bg: "#FFFFFF", chrome: "#F5F5F7", ink: "#111214", muted: "#565860", stage: "#F6F5F1", stageInk: "#111214" }},
      cream: {{ bg: "#FAF6EE", chrome: "#F2ECE0", ink: "#1E1B16", muted: "#5A5246", stage: "#F4EFE4", stageInk: "#1E1B16" }},
      sepia: {{ bg: "#F1E6D2", chrome: "#E8DAC0", ink: "#2B2118", muted: "#5C4938", stage: "#EADDC6", stageInk: "#2B2118" }},
      night: {{ bg: "#121316", chrome: "#1A1B20", ink: "#ECEAE4", muted: "#A8A49B", stage: "#0B0C0E", stageInk: "#FAFAFA" }},
    }};

    const SEARCH_WORD = "علامات الساعة";

    window.seek = function(t) {{
      t = clamp(t, 0, 20.0);
      const hudLeft = $("hud-left"), hudRight = $("hud-right");
      const bgWash = $("bg-wash"), flood = $("flood-wipe"), arch = $("arch-frame");

      hudRight.textContent = `00:${{t.toFixed(1).padStart(4, "0")}}`;

      // Base Canvas & HUD polarity per macro scene
      let darkMode = (t < 2.50) || (t >= 7.80 && t < 9.375) || (t >= 12.50 && t < 16.875);
      let canvasBg = darkMode ? "#0B0C0E" : "#F7F6F2";
      if (t >= 5.00 && t < 9.375) {{
        const pKey = t < 6.00 ? "white" : t < 7.00 ? "cream" : t < 8.00 ? "sepia" : "night";
        canvasBg = PAPER_THEMES[pKey].stage;
        darkMode = pKey === "night";
      }}
      bgWash.style.background = canvasBg;
      hudLeft.style.color = darkMode ? "rgba(250,250,250,0.52)" : "rgba(17,18,20,0.52)";
      hudRight.style.color = darkMode ? "rgba(250,250,250,0.52)" : "rgba(17,18,20,0.52)";
      arch.style.borderColor = darkMode ? "rgba(250,250,250,0.13)" : "rgba(17,18,20,0.12)";

      // Carried geometric wipe curtain between dark <-> light scenes
      const w1 = seg(t, 2.25, 2.55);
      const w4 = seg(t, 12.25, 12.55);
      const w5 = seg(t, 16.65, 16.95);
      if (w1 > 0 && w1 < 1) {{
        flood.style.background = "#F7F6F2";
        flood.style.transform = `scaleY(${{easeOut(w1)}})`;
        flood.style.opacity = 1;
      }} else if (w4 > 0 && w4 < 1) {{
        flood.style.background = "#0B0C0E";
        flood.style.transform = `scaleY(${{easeOut(w4)}})`;
        flood.style.opacity = 1;
      }} else if (w5 > 0 && w5 < 1) {{
        flood.style.background = "#F7F6F2";
        flood.style.transform = `scaleY(${{easeOut(w5)}})`;
        flood.style.opacity = 1;
      }} else {{
        flood.style.opacity = 0;
      }}

      // Arch breathing scale subtly across scenes
      const archScale = 1 + 0.018 * Math.sin(t * 0.45);
      arch.style.transform = `scale(${{archScale.toFixed(4)}})`;

      // ---------------- SCENE 01 (0.0 - 2.5s) ----------------
      const s1 = $("scene1");
      if (t < 2.60) {{
        const fadeOut = 1 - seg(t, 2.22, 2.52);
        s1.style.opacity = fadeOut;
        const pLogo = spring(t - 0.08, 16, 0.8);
        $("s1-logo").style.transform = `translateY(${{(1 - pLogo) * 40}}px) scale(${{lerp(0.84, 1, pLogo)}})`;
        $("s1-logo").style.opacity = clamp(pLogo);

        const pAr = spring(t - 0.35, 16, 0.85);
        $("s1-ar").style.transform = `translateY(${{(1 - pAr) * 28}}px)`;
        $("s1-ar").style.opacity = clamp(pAr);

        const pA = spring(t - 0.72, 18, 0.86);
        $("s1-h1a").style.transform = `translateY(${{(1 - pA) * 110}}%)`;
        const pB = spring(t - 0.92, 18, 0.86);
        $("s1-h1b").style.transform = `translateY(${{(1 - pB) * 110}}%)`;

        const pR = easeOut(seg(t, 1.15, 1.65));
        $("s1-rule").style.transform = `scaleX(${{pR}})`;

        const pSub = easeOut(seg(t, 1.28, 1.75));
        $("s1-sub").style.opacity = pSub;
        $("s1-sub").style.transform = `translateY(${{(1 - pSub) * 18}}px)`;
      }} else {{
        s1.style.opacity = 0;
      }}

      // ---------------- SCENE 02 (2.45 - 5.05s) ----------------
      const s2 = $("scene2");
      if (t >= 2.45 && t < 5.15) {{
        const inOp = easeOut(seg(t, 2.45, 2.75));
        const outOp = 1 - seg(t, 4.78, 5.05);
        s2.style.opacity = Math.min(inOp, outOp);

        const fanSpecs = [
          {{ id: "fc-0", x: 270, y: 18, r: 0, s: 1.0, z: 5, d: 2.55 }},
          {{ id: "fc-1", x: 465, y: 48, r: 8, s: 0.92, z: 4, d: 2.63 }},
          {{ id: "fc-2", x: 95, y: 54, r: -8, s: 0.92, z: 3, d: 2.71 }},
          {{ id: "fc-3", x: 585, y: 112, r: 14, s: 0.82, z: 2, d: 2.79 }},
          {{ id: "fc-4", x: 0, y: 118, r: -14, s: 0.82, z: 1, d: 2.87 }},
        ];
        fanSpecs.forEach((f, idx) => {{
          const el = $(f.id);
          const p = spring(t - f.d, 14, 0.80);
          const drift = Math.sin((t - 2.5) * 1.4 + idx) * 6;
          el.style.zIndex = f.z;
          el.style.opacity = clamp(p * 1.3);
          el.style.transform = `translate3d(${{f.x}}px, ${{f.y + (1 - p) * 90 + drift}}px, 0) rotate(${{f.r * p}}deg) scale(${{f.s * lerp(0.86, 1, p)}})`;
        }});

        const ph = spring(t - 2.95, 16, 0.85);
        $("s2-head").style.opacity = clamp(ph);
        $("s2-head").style.transform = `translateY(${{(1 - ph) * 26}}px)`;

        const ps = spring(t - 3.20, 16, 0.85);
        $("s2-stats").style.opacity = clamp(ps);
        $("s2-stats").style.transform = `translateY(${{(1 - ps) * 32}}px)`;

        const c1 = Math.round(lerp(1, 44, easeOut(seg(t, 3.20, 4.10))));
        const c2 = Math.round(lerp(0, 12, easeOut(seg(t, 3.30, 4.20))));
        const c3 = Math.round(lerp(1, 6, easeOut(seg(t, 3.35, 4.15))));
        $("st-n1").textContent = String(c1);
        $("st-n2").textContent = `+${{c2}}`;
        $("st-n3").textContent = String(c3);
      }} else {{
        s2.style.opacity = 0;
      }}

      // ---------------- SCENE 03: 4-PAPER READER (4.95 - 9.45s) ----------------
      const s3 = $("scene3");
      if (t >= 4.95 && t < 9.45) {{
        const inOp = easeOut(seg(t, 4.95, 5.25));
        const outOp = 1 - seg(t, 9.15, 9.45);
        s3.style.opacity = Math.min(inOp, outOp);

        const pKey = t < 6.00 ? "white" : t < 7.00 ? "cream" : t < 8.00 ? "sepia" : "night";
        const th = PAPER_THEMES[pKey];
        $("s3-kicker").style.color = th.stageInk;
        $("s3-title").style.color = th.stageInk;
        const card = $("rc-card");
        card.style.background = th.bg;
        card.style.color = th.ink;
        card.style.borderColor = pKey === "night" ? "rgba(250,250,250,0.22)" : "rgba(17,18,20,0.14)";
        $("rc-toolbar").style.background = th.chrome;
        $("rc-chap").style.color = th.muted;
        $("rc-footer").style.color = th.muted;

        ["white", "cream", "sepia", "night"].forEach(k => {{
          const sw = $("sw-" + k);
          const active = k === pKey;
          sw.style.background = active ? th.ink : PAPER_THEMES[k].bg;
          sw.style.color = active ? th.bg : PAPER_THEMES[k].ink;
          sw.style.borderColor = active ? th.ink : "rgba(128,128,128,0.35)";
          sw.style.transform = active ? "scale(1.08)" : "scale(1)";
        }});

        const pIn = spring(t - 5.00, 14, 0.84);
        card.style.transform = `translateY(${{(1 - pIn) * 56}}px) scale(${{lerp(0.95, 1, pIn)}})`;
      }} else {{
        s3.style.opacity = 0;
      }}

      // ---------------- SCENE 04: SEARCH & MORPH (9.35 - 12.6s) ----------------
      const s4 = $("scene4");
      if (t >= 9.35 && t < 12.60) {{
        const inOp = easeOut(seg(t, 9.35, 9.65));
        const outOp = 1 - seg(t, 12.25, 12.55);
        s4.style.opacity = Math.min(inOp, outOp);

        const typeCount = Math.floor(lerp(0, SEARCH_WORD.length, seg(t, 9.55, 10.35)));
        $("s4-typed").textContent = SEARCH_WORD.slice(0, typeCount);
        $("s4-caret").style.opacity = Math.floor(t * 4) % 2 === 0 ? 1 : 0.15;

        [0, 1, 2].forEach(i => {{
          const hit = $("hit-" + (i + 1));
          const hp = spring(t - (10.15 + i * 0.14), 16, 0.85);
          hit.style.opacity = clamp(hp);
          hit.style.transform = `translateY(${{(1 - hp) * 28}}px)`;
        }});

        // PowerPoint Morph: 3 vertical compact cards -> horizontal stacked list rows!
        const morphProg = ease(seg(t, 10.85, 11.48));
        $("morph-btn").style.transform = `rotate(${{morphProg * 90}}deg)`;

        // Grid slots vs List slots inside 865x340px stage
        const gridPos = [
          {{ x: 0, y: 0, w: 274, h: 310, col: true }},
          {{ x: 295, y: 0, w: 274, h: 310, col: true }},
          {{ x: 590, y: 0, w: 274, h: 310, col: true }},
        ];
        const listPos = [
          {{ x: 0, y: 0, w: 864, h: 102, col: false }},
          {{ x: 0, y: 116, w: 864, h: 102, col: false }},
          {{ x: 0, y: 232, w: 864, h: 102, col: false }},
        ];
        [0, 1, 2].forEach(i => {{
          const mc = $("mc-" + i);
          const a = gridPos[i], b = listPos[i];
          const x = lerp(a.x, b.x, morphProg);
          const y = lerp(a.y, b.y, morphProg);
          const w = lerp(a.w, b.w, morphProg);
          const h = lerp(a.h, b.h, morphProg);
          mc.style.left = `${{x.toFixed(1)}}px`;
          mc.style.top = `${{y.toFixed(1)}}px`;
          mc.style.width = `${{w.toFixed(1)}}px`;
          mc.style.height = `${{h.toFixed(1)}}px`;
          mc.style.flexDirection = morphProg < 0.45 ? "column" : "row";
          mc.style.justifyContent = morphProg < 0.45 ? "center" : "flex-start";
          mc.style.textAlign = morphProg < 0.45 ? "center" : "left";
          const im = mc.querySelector("img");
          im.style.height = morphProg < 0.45 ? "174px" : "74px";
          im.style.width = morphProg < 0.45 ? "auto" : "52px";
          im.style.objectFit = "contain";
        }});
      }} else {{
        s4.style.opacity = 0;
      }}

      // ---------------- SCENE 05: SYARH MONOLITH (12.45 - 16.95s) ----------------
      const s5 = $("scene5");
      if (t >= 12.45 && t < 16.95) {{
        const inOp = easeOut(seg(t, 12.45, 12.78));
        const outOp = 1 - seg(t, 16.65, 16.92);
        s5.style.opacity = Math.min(inOp, outOp);

        const pCov = spring(t - 12.60, 14, 0.84);
        $("s5-cov").style.transform = `translateY(${{(1 - pCov) * 50}}px) scale(${{lerp(0.92, 1, pCov)}})`;

        const pSt = spring(t - 13.05, 16, 0.85);
        $("s5-stats").style.opacity = clamp(pSt);
        $("s5-stats").style.transform = `translateY(${{(1 - pSt) * 32}}px)`;

        $("s5-p").textContent = Math.round(lerp(100, 1207, easeOut(seg(t, 13.10, 14.05)))).toLocaleString("id-ID");
        $("s5-t").textContent = Math.round(lerp(50, 1109, easeOut(seg(t, 13.15, 14.15)))).toLocaleString("id-ID");
        $("s5-f").textContent = Math.round(lerp(20, 778, easeOut(seg(t, 13.20, 14.10)))).toLocaleString("id-ID");

        const pOff = spring(t - 14.20, 16, 0.84);
        $("s5-offer").style.opacity = clamp(pOff);
        $("s5-offer").style.transform = `translateY(${{(1 - pOff) * 44}}px)`;
      }} else {{
        s5.style.opacity = 0;
      }}

      // ---------------- SCENE 06: 4 PLATFORMS & FINALE (16.80 - 20.0s) ----------------
      const s6 = $("scene6");
      if (t >= 16.80) {{
        const inOp = easeOut(seg(t, 16.80, 17.12));
        s6.style.opacity = inOp;

        const pLogo = spring(t - 16.88, 15, 0.82);
        $("s6-logo").style.transform = `scale(${{lerp(0.82, 1, pLogo)}})`;

        const pH2 = spring(t - 17.02, 16, 0.86);
        $("s6-h2").style.opacity = clamp(pH2);
        $("s6-h2").style.transform = `translateY(${{(1 - pH2) * 28}}px)`;

        const pSub = spring(t - 17.16, 16, 0.86);
        $("s6-sub").style.opacity = clamp(pSub);

        [0, 1, 2, 3].forEach(i => {{
          const pl = $("sp-" + i);
          const pp = spring(t - (17.28 + i * 0.09), 18, 0.84);
          pl.style.opacity = clamp(pp);
          pl.style.transform = `translateY(${{(1 - pp) * 24}}px) scale(${{lerp(0.95, 1, pp)}})`;
        }});

        const pCta = spring(t - 17.75, 16, 0.85);
        $("s6-cta").style.opacity = clamp(pCta);
        $("s6-cta").style.transform = `translateY(${{(1 - pCta) * 22}}px)`;
        $("s6-foot").style.opacity = clamp(pCta);
      }} else {{
        s6.style.opacity = 0;
      }}
    }};

    /* ========================================================================
       Synthesised Warm Scholarly Instrumental + Cinematic SFX (OfflineAudioContext)
       96 BPM · Key of D minor warm extended chords (Dm9 -> Bbmaj7 -> Gm9 -> A7sus4)
       ======================================================================== */
    window.buildAudio = async function(ctx) {{
      const sr = ctx.sampleRate;
      const dur = 20.0;
      const master = ctx.createGain();
      master.gain.setValueAtTime(0.85, 0);
      master.connect(ctx.destination);

      // Seeded pink-ish noise buffer for gentle air whooshes & paper flips
      const nLen = Math.ceil(sr * 2.0);
      const nBuf = ctx.createBuffer(1, nLen, sr);
      const nData = nBuf.getChannelData(0);
      const rnd = rng(707);
      let b0 = 0, b1 = 0, b2 = 0;
      for (let i = 0; i < nLen; i++) {{
        const w = rnd() * 2 - 1;
        b0 = 0.997 * b0 + w * 0.029;
        b1 = 0.985 * b1 + w * 0.032;
        b2 = 0.950 * b2 + w * 0.048;
        nData[i] = (b0 + b1 + b2) * 0.7;
      }}

      function warmPadNote(freq, start, length, amp = 0.085) {{
        const osc = ctx.createOscillator();
        const sub = ctx.createOscillator();
        const lp = ctx.createBiquadFilter();
        const g = ctx.createGain();
        osc.type = "triangle";
        sub.type = "sine";
        osc.frequency.setValueAtTime(freq, start);
        sub.frequency.setValueAtTime(freq * 2, start);
        lp.type = "lowpass";
        lp.frequency.setValueAtTime(740, start);
        lp.frequency.exponentialRampToValueAtTime(340, start + length);
        g.gain.setValueAtTime(0.0001, start);
        g.gain.linearRampToValueAtTime(amp, start + 0.08);
        g.gain.exponentialRampToValueAtTime(0.0001, start + length);
        osc.connect(lp); sub.connect(lp);
        lp.connect(g); g.connect(master);
        osc.start(start); sub.start(start);
        osc.stop(start + length + 0.05); sub.stop(start + length + 0.05);
      }}

      function pulseKick(tStart, amp = 0.34) {{
        const osc = ctx.createOscillator();
        const g = ctx.createGain();
        osc.type = "sine";
        osc.frequency.setValueAtTime(112, tStart);
        osc.frequency.exponentialRampToValueAtTime(42, tStart + 0.14);
        g.gain.setValueAtTime(amp, tStart);
        g.gain.exponentialRampToValueAtTime(0.0001, tStart + 0.28);
        osc.connect(g); g.connect(master);
        osc.start(tStart); osc.stop(tStart + 0.3);
      }}

      function softTick(tStart, freq = 920, amp = 0.07) {{
        const osc = ctx.createOscillator();
        const g = ctx.createGain();
        osc.type = "sine";
        osc.frequency.setValueAtTime(freq, tStart);
        osc.frequency.exponentialRampToValueAtTime(freq * 0.55, tStart + 0.045);
        g.gain.setValueAtTime(amp, tStart);
        g.gain.exponentialRampToValueAtTime(0.0001, tStart + 0.06);
        osc.connect(g); g.connect(master);
        osc.start(tStart); osc.stop(tStart + 0.07);
      }}

      function airWhoosh(tStart, length = 0.45, amp = 0.16) {{
        const src = ctx.createBufferSource();
        src.buffer = nBuf;
        const bp = ctx.createBiquadFilter();
        const g = ctx.createGain();
        bp.type = "bandpass";
        bp.Q.setValueAtTime(1.6, tStart);
        bp.frequency.setValueAtTime(280, tStart);
        bp.frequency.exponentialRampToValueAtTime(1400, tStart + length * 0.55);
        bp.frequency.exponentialRampToValueAtTime(360, tStart + length);
        g.gain.setValueAtTime(0.0001, tStart);
        g.gain.linearRampToValueAtTime(amp, tStart + length * 0.45);
        g.gain.exponentialRampToValueAtTime(0.0001, tStart + length);
        src.connect(bp); bp.connect(g); g.connect(master);
        src.start(tStart); src.stop(tStart + length + 0.05);
      }}

      // Warm chord progression across 8 bars (2.5s per bar)
      const chords = [
        [146.83, 220.00, 261.63, 329.63], // Dm9
        [116.54, 174.61, 220.00, 293.66], // Bbmaj7
        [98.00,  174.61, 233.08, 293.66], // Gm9
        [110.00, 164.81, 220.00, 293.66], // A7sus4
      ];
      for (let bar = 0; bar < 8; bar++) {{
        const t0 = bar * 2.5;
        const ch = chords[bar % chords.length];
        ch.forEach((f, idx) => warmPadNote(f, t0 + idx * 0.04, 2.45, 0.068));

        // Gentle rhythmic heartbeat @ 96 BPM (beat = 0.625s)
        pulseKick(t0, 0.30);
        pulseKick(t0 + 1.25, 0.22);
        softTick(t0 + 0.625, 760, 0.045);
        softTick(t0 + 1.875, 840, 0.045);
      }}

      // Melodic felt arpeggios during Scene 1 & Finale
      [[0.15, 440], [0.45, 523.25], [0.75, 659.25], [17.0, 440], [17.35, 587.33], [17.7, 659.25], [18.1, 880]].forEach(([ts, fr]) => {{
        warmPadNote(fr, ts, 1.4, 0.055);
      }});

      // Scene transition whooshes synced to visual wipes
      [2.25, 4.90, 9.25, 12.25, 16.65].forEach(ts => airWhoosh(ts, 0.42, 0.16));

      // Tactile micro-clicks for 4 Paper Swatches (5s, 6s, 7s, 8s) & Morph (10.9s)
      [5.0, 6.0, 7.0, 8.0, 10.95].forEach(ts => softTick(ts, 1180, 0.095));

      // Gentle search typing clicks (9.6s - 10.3s)
      for (let k = 0; k < 7; k++) softTick(9.58 + k * 0.11, 1420, 0.032);

      // Final warm resonance fade
      master.gain.setValueAtTime(0.85, dur - 0.8);
      master.gain.linearRampToValueAtTime(0.0, dur);
    }};

    // Initial deterministic paint
    window.seek(0);

    // Live interactive preview playback & scrub controls
    if (!isRender) {{
      let buf = null, ac = null, src = null, startAt = 0, offset = 0, playing = false;
      const playBtn = $("btn-play"), scrub = $("scrubber"), readout = $("time-readout");

      async function togglePlay() {{
        if (playing) {{
          offset += ac.currentTime - startAt;
          if (src) src.stop();
          playing = false;
          return;
        }}
        ac = ac || new AudioContext();
        if (ac.state === "suspended") await ac.resume();
        if (!buf) {{
          const off = new OfflineAudioContext(2, Math.ceil(48000 * window.VIDEO.duration), 48000);
          await window.buildAudio(off);
          buf = await off.startRendering();
        }}
        src = ac.createBufferSource();
        src.buffer = buf;
        src.connect(ac.destination);
        src.start(0, offset % window.VIDEO.duration);
        startAt = ac.currentTime;
        playing = true;
      }}

      playBtn.addEventListener("click", togglePlay);
      scrub.addEventListener("input", () => {{
        const wasPlaying = playing;
        if (playing) {{ src.stop(); playing = false; }}
        offset = parseFloat(scrub.value);
        window.seek(offset);
        readout.textContent = `${{offset.toFixed(2)}} / 20.00s`;
        if (wasPlaying) togglePlay();
      }});

      (function loop() {{
        const cur = playing ? (offset + ac.currentTime - startAt) % window.VIDEO.duration : offset;
        if (playing) {{
          window.seek(cur);
          scrub.value = cur;
          readout.textContent = `${{cur.toFixed(2)}} / 20.00s`;
        }}
        requestAnimationFrame(loop);
      }})();
    }}
  </script>
</body>
</html>
"""

    out_html = PROMO_DIR / "promo.html"
    out_html.write_text(html, encoding="utf-8")
    print(f"[promo] Wrote self-contained {out_html} ({out_html.stat().st_size // 1024} KB).")


if __name__ == "__main__":
    main()
