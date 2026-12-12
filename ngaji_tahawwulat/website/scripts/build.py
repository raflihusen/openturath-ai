#!/usr/bin/env python3
"""Modular Static Site Generator for Maktabah Fikih Tahawwulat.
Builds 5 focused pages x 3 languages (ID / EN / AR RTL) into website/site/.
Zero inline JS, zero inline CSS style attributes (strict CSP), zero em dashes.
"""

from __future__ import annotations

import hashlib
import html
import json
from pathlib import Path

WEB_DIR = Path(__file__).resolve().parents[1]
DATA_DIR = WEB_DIR / "data"
SITE_DIR = WEB_DIR / "site"
ASSETS_DIR = SITE_DIR / "assets"

LANGS = ("id", "en", "ar")
PAGES = (
    ("index.html", "home"),
    ("katalog.html", "catalog"),
    ("syarh-pro.html", "syarh"),
    ("unduh.html", "download"),
    ("legal.html", "legal"),
)

ICONS = {
    "download": '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4v11m0 0-4.5-4.5M12 15l4.5-4.5M4.5 19.5h15"/></svg>',
    "sun_moon": '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="4.5"/><path d="M12 2.5v2M12 19.5v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2.5 12h2M19.5 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>',
    "menu": '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M4 12h16M4 17h16"/></svg>',
    "close": '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18"/></svg>',
    "grid": '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="4" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5"/></svg>',
    "list": '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h2m4 0h10M4 12h2m4 0h10M4 17h2m4 0h10"/></svg>',
    "android": '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="4" width="12" height="16" rx="2.5"/><path d="M10.5 17h3"/></svg>',
    "macos": '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="5" width="18" height="12" rx="2"/><path d="M8 20h8M12 17v3"/></svg>',
    "windows": '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="4" width="7.5" height="7" rx="1"/><rect x="13" y="4" width="7.5" height="7" rx="1"/><rect x="3.5" y="13" width="7.5" height="7" rx="1"/><rect x="13" y="13" width="7.5" height="7" rx="1"/></svg>',
    "linux": '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><path d="m8 10 3 2.5L8 15m5 0h3.5"/></svg>',
}

LOGO_SVG = """<svg viewBox="0 0 128 128" aria-hidden="true">
  <path d="M 64.0 10.0 L 30.0 30.0 C 20.5 35.8 17.0 43.8 17.0 56.0 L 17.0 108.0 L 25.0 108.0 L 25.0 56.0 C 25.0 46.8 27.5 41.0 34.5 36.8 L 64.0 19.5 L 93.5 36.8 C 100.5 41.0 103.0 46.8 103.0 56.0 L 103.0 108.0 L 111.0 108.0 L 111.0 56.0 C 111.0 43.8 107.5 35.8 98.0 30.0 Z"/>
  <path d="M 64.0 30.0 L 93.0 46.0 L 64.0 62.0 L 35.0 46.0 Z"/>
  <path d="M 35.0 49.0 C 32.2 52.0 32.2 58.0 35.0 61.0 L 64.0 77.0 L 93.0 61.0 C 91.2 58.2 91.2 53.6 93.0 50.8 L 64.0 66.5 Z"/>
  <path d="M 35.0 64.5 C 32.2 67.5 32.2 73.5 35.0 76.5 L 64.0 92.5 L 93.0 76.5 C 91.2 73.7 91.2 69.1 93.0 66.3 L 64.0 82.0 Z"/>
  <path d="M 35.0 80.0 C 32.2 83.0 32.2 89.0 35.0 92.0 L 64.0 108.0 L 93.0 92.0 C 91.2 89.2 91.2 84.6 93.0 81.8 L 64.0 97.5 Z"/>
</svg>"""


def esc(s: str) -> str:
    return html.escape(str(s), quote=True)


def generate_fonts_css() -> None:
    manifest_path = DATA_DIR / "fonts_manifest.json"
    manifest = json.loads(manifest_path.read_text("utf-8")) if manifest_path.exists() else {}

    lines = [
        "/* Self-hosted WOFF2 Font Declarations (Zero third-party requests) */",
        '@font-face { font-family: "OT Sans"; src: url("../fonts/googlesansflex.woff2") format("woff2"); font-weight: 100 900; font-style: normal; font-display: swap; }',
    ]

    if "scheherazade" in manifest:
        for e in manifest["scheherazade"]:
            rng = f" unicode-range: {e['range']};" if e.get("range") else ""
            lines.append(
                f'@font-face {{ font-family: "OT Naskh"; src: url("../fonts/{e["file"]}") format("woff2"); '
                f'font-weight: {e["weight"]}; font-style: normal; font-display: swap;{rng} }}'
            )
    else:
        lines.append('@font-face { font-family: "OT Naskh"; src: url("../fonts/ScheherazadeNew-Regular.ttf") format("truetype"); font-weight: 400; font-display: swap; }')
        lines.append('@font-face { font-family: "OT Naskh"; src: url("../fonts/ScheherazadeNew-Bold.ttf") format("truetype"); font-weight: 700; font-display: swap; }')

    if "cairo" in manifest:
        for e in manifest["cairo"]:
            rng = f" unicode-range: {e['range']};" if e.get("range") else ""
            lines.append(
                f'@font-face {{ font-family: "OT Cairo"; src: url("../fonts/{e["file"]}") format("woff2"); '
                f'font-weight: {e["weight"]}; font-style: normal; font-display: swap;{rng} }}'
            )
    else:
        for wt in ("400", "600", "700"):
            lines.append(f'@font-face {{ font-family: "OT Cairo"; src: url("../fonts/Cairo-{wt}.ttf") format("truetype"); font-weight: {wt}; font-display: swap; }}')

    (ASSETS_DIR / "css" / "fonts.css").write_text("\n".join(lines) + "\n", encoding="utf-8")


def render_book_card(book: dict, t: dict, lang: str, lazy: bool = True) -> str:
    bid = esc(book["id"])
    title_ar = esc(book["short_ar"] or book["title_ar"])
    title_lat = esc(book["short_id"] if lang != "en" else (book["title_en"] or book["short_id"]))
    pages = book.get("pages", 0)
    is_free = book.get("is_free", True)
    is_bundled = book.get("is_bundled", True)

    if not is_free:
        tag_cls = "book-tag exclusive"
        tag_lbl = esc(t["catalog"]["badge_exclusive"])
        scope = "exclusive"
    elif is_bundled:
        tag_cls = "book-tag"
        tag_lbl = esc(t["catalog"]["badge_offline"])
        scope = "offline"
    else:
        tag_cls = "book-tag"
        tag_lbl = esc(t["catalog"]["badge_ota"])
        scope = "ota"

    loading_attr = ' loading="lazy" decoding="async"' if lazy else ' fetchpriority="high"'
    series_key = esc(book.get("series_id", "general"))
    norm = esc(book.get("norm", ""))

    lat_line = f'<span class="book-title-lat">{title_lat}</span>' if lang != "ar" else ""
    pages_txt = f"{pages} {esc(t['catalog']['pages_unit'])}" if pages else ""

    return f"""<button type="button" class="book-card" data-book-id="{bid}" data-series="{series_key}" data-scope="{scope}" data-norm="{norm}">
  <span class="book-cover-mat">
    <img src="{esc(book['cover'])}" alt="{title_ar}" width="{book['cover_w']}" height="{book['cover_h']}"{loading_attr}>
  </span>
  <span class="book-info">
    <bdi class="book-title-ar" dir="rtl" lang="ar">{title_ar}</bdi>
    {lat_line}
    <span class="book-meta-row">
      <span>{pages_txt}</span>
      <span class="{tag_cls}">{tag_lbl}</span>
    </span>
  </span>
</button>"""


def render_download_cards(t: dict, releases: dict) -> str:
    lang = t["lang"]
    dl = t["download"]
    ver_lbl = f"v{releases['app_version']}"
    cards = []

    for pid in ("android", "macos", "windows", "linux"):
        p = releases["platforms"][pid]
        note = p.get(f"note_{lang}") or p["note_id"]
        status = p.get("status", "pipeline")
        url = (p.get("download_url") or "").strip()
        sha = (p.get("sha256") or "").strip()

        if sha:
            sha_html = f"""<div class="sha-row">
  <span class="sha-code" title="{esc(sha)}">{esc(dl['sha_label'])}: {esc(sha[:18])}…{esc(sha[-8:])}</span>
  <button type="button" class="copy-mini" data-copy="{esc(sha)}" data-copied-label="{esc(dl['copied'])}">{esc(dl['copy_sha'])}</button>
</div>"""
        else:
            sha_html = f"""<div class="sha-row">
  <span class="sha-code">{esc(dl['status_pipeline'])}</span>
</div>"""

        if status == "ready" and url:
            primary_action = (
                f'<a class="btn btn-primary" href="{esc(url)}" target="_blank" rel="noopener" '
                f'data-post-dl-guide="{pid}">{ICONS["download"]}<span>{esc(dl["btn_download_now"])} {esc(p["name"])} ({esc(p["size_label"])})</span></a>'
                f'<button type="button" class="btn btn-tonal btn-sm" data-open-guide="{pid}">{esc(dl["btn_install_guide"])}</button>'
            )
            status_note = ""
        elif status == "built_pending_url":
            primary_action = (
                f'<button type="button" class="btn btn-primary" data-open-guide="{pid}">{ICONS["download"]}<span>{esc(dl["btn_install_guide"])} · {esc(p["name"])}</span></button>'
            )
            status_note = f'<p class="muted-sm">{esc(dl["status_built_ready"])}</p>'
        else:
            primary_action = (
                f'<button type="button" class="btn btn-outline" data-open-guide="{pid}"><span>{esc(dl["btn_install_guide"])} · {esc(p["name"])}</span></button>'
            )
            status_note = f'<p class="muted-sm">{esc(dl["btn_pipeline_soon"])}</p>'

        cards.append(f"""<article class="plat-card rv" data-platform="{pid}">
  <div class="plat-head">
    <div class="plat-title-group">
      <div class="plat-icon">{ICONS[pid]}</div>
      <div>
        <h3>{esc(p['name'])}</h3>
        <span class="muted-sm">{esc(p['arch'])}</span>
      </div>
    </div>
    <span class="plat-rec-badge">{esc(dl['rec_badge'])}</span>
  </div>
  <p>{esc(note)}</p>
  <dl class="plat-specs">
    <div><dt>{esc(dl['spec_size'])}</dt><dd>{esc(p['size_label'])}</dd></div>
    <div><dt>{esc(dl['spec_os'])}</dt><dd>{esc(p['min_os'])}</dd></div>
    <div><dt>{esc(dl['spec_ver'])}</dt><dd>{esc(ver_lbl)}</dd></div>
    <div><dt>{esc(dl['spec_arch'])}</dt><dd>{esc(p['arch'].split(' ')[0])}</dd></div>
  </dl>
  {sha_html}
  {status_note}
  <div class="plat-actions">{primary_action}</div>
</article>""")

    return '<div class="plat-grid">' + "\n".join(cards) + "</div>"


def render_syarh_and_pro_block(t: dict, books_by_id: dict, standalone: bool = False) -> str:
    s = t["syarh"]
    syarh_book = books_by_id.get("syarh_al_usus", {})
    cov_src = esc(syarh_book.get("cover", "../assets/covers/syarh_al_usus.webp"))
    cov_w = syarh_book.get("cover_w", 420)
    cov_h = syarh_book.get("cover_h", 600)
    img_attr = ' fetchpriority="high"' if standalone else ' loading="lazy" decoding="async"'
    title_tag = "h1" if standalone else "h2"
    pro_tag = "h2" if standalone else "h3"
    card_tag = "h3" if standalone else "h4"

    stats_html = "".join(
        f'<div class="syarh-stat"><strong>{esc(st["num"])}</strong><span>{esc(st["label"])}</span></div>'
        for st in s["stats"]
    )
    steps_html = "".join(f"<li>{esc(step)}</li>" for step in s["flow_steps"])
    orig_li = "".join(f"<li>{esc(i)}</li>" for i in s["orig_items"])
    tahqiq_li = "".join(f"<li>{esc(i)}</li>" for i in s["tahqiq_items"])

    return f"""<section class="sec">
  <div class="inv-wrap">
    <div class="inv">
      <div class="syarh-grid">
        <div class="syarh-cover-panel">
          <div class="syarh-book-frame">
            <img src="{cov_src}" alt="{esc(s['h2'])}" width="{cov_w}" height="{cov_h}"{img_attr}>
          </div>
          <button type="button" class="btn btn-inv-outline btn-sm" data-book-id="syarh_al_usus">{esc(s['cta_toc'])}</button>
        </div>
        <div>
          <span class="kicker">{esc(s['kicker'])}</span>
          <{title_tag}>{esc(s['h2'])}</{title_tag}>
          <p class="syarh-lede">{esc(s['lede'])}</p>
          <div class="syarh-stats">{stats_html}</div>
          <div class="price-block">
            <span class="price-now">{esc(s['price_now'])}</span>
            <span class="price-was">{esc(s['price_was'])}</span>
            <span class="price-tag">{esc(s['price_tag'])}</span>
          </div>
          <div class="buy-flow">
            <div class="buy-flow-title">{esc(s['flow_title'])}</div>
            <ol>{steps_html}</ol>
          </div>
          <div class="cta-row">
            <a class="btn btn-inv" href="unduh.html">{ICONS['download']}<span>{esc(s['cta_download'])}</span></a>
          </div>
        </div>
      </div>

      <hr class="pro-divider">

      <div class="pro-head">
        <div class="pro-head-copy">
          <span class="kicker">{esc(s['pro_kicker'])}</span>
          <{pro_tag} class="pro-head-title">{esc(s['pro_h3'])}</{pro_tag}>
          <p class="pro-head-lede">{esc(s['pro_lede'])}</p>
        </div>
        <span class="status-label">{esc(s['pro_badge'])}</span>
      </div>

      <div class="compare-grid">
        <div class="compare-card">
          <{card_tag}>{esc(s['orig_title'])}</{card_tag}>
          <p class="inv-muted-sm">{esc(s['orig_sub'])}</p>
          <ul class="compare-list">{orig_li}</ul>
        </div>
        <div class="compare-card featured">
          <{card_tag}>{esc(s['tahqiq_title'])}</{card_tag}>
          <p class="inv-muted-sm">{esc(s['tahqiq_sub'])}</p>
          <ul class="compare-list">{tahqiq_li}</ul>
        </div>
      </div>
    </div>
  </div>
</section>"""


def render_home(t: dict, books: list[dict], books_by_id: dict, releases: dict) -> str:
    lang = t["lang"]
    h = t["hero"]
    lab = t["lab"]
    pth = t["path"]
    faq = t["faq"]
    aria = t["aria"]

    b_usus = books_by_id.get("al_usus_wal_munthalaqat", books[0])
    b_syarh = books_by_id.get("syarh_al_usus", books[1])
    b_iqlid = books_by_id.get("al_iqlid", books[2])

    facts_html = "".join(
        f'<div><span class="hero-fact-num">{esc(f["num"])}</span><span class="hero-fact-lbl">{esc(f["label"])}</span></div>'
        for f in h["facts"]
    )

    chips_html = "".join(
        f'<button type="button" class="chip ar-ui" data-search-chip="{esc(ch)}">{esc(ch)}</button>'
        for ch in lab["search_chips"]
    )

    path_cards = []
    for st in pth["steps"]:
        bk = books_by_id.get(st["book_id"], {})
        cov = esc(bk.get("cover", f"../assets/covers/{st['book_id']}.webp"))
        cw = bk.get("cover_w", 400)
        ch = bk.get("cover_h", 560)
        ar_sub = f'<div class="path-ar"><bdi dir="rtl" lang="ar">{esc(st["title_ar"])}</bdi></div>' if lang != "ar" else ""
        path_cards.append(f"""<article class="path-card rv">
  <div class="path-top">
    <span class="path-step">{esc(st['step'])}</span>
    <span class="path-thumb"><img src="{cov}" alt="{esc(st['title_ar'])}" width="{cw}" height="{ch}" loading="lazy" decoding="async"></span>
  </div>
  <h3>{esc(st['title'])}</h3>
  {ar_sub}
  <p>{esc(st['desc'])}</p>
  <div class="path-action">
    <button type="button" class="text-btn" data-book-id="{esc(st['book_id'])}">{esc(pth['cta_toc'])}</button>
  </div>
</article>""")

    preview_ids = [
        "syarh_al_usus", "al_usus_wal_munthalaqat", "dawair_al_iadah", "al_iqlid",
        "al_watsiqah", "al_abniyah_al_fikriyah", "al_marsad_an_nabawi_1", "usul_al_din",
    ]
    preview_books = [books_by_id[i] for i in preview_ids if i in books_by_id]
    preview_cards = "\n".join(render_book_card(b, t, lang, lazy=True) for b in preview_books)

    faq_items = "".join(
        f"""<details class="faq-item">
  <summary><span>{esc(item['q'])}</span><span class="faq-plus" aria-hidden="true">+</span></summary>
  <div class="faq-body"><p>{esc(item['a'])}</p></div>
</details>"""
        for item in faq["items"]
    )

    return f"""
<section class="hero">
  <div class="wrap hero-grid">
    <div class="hero-copy">
      <h1>{esc(h['h1'])}</h1>
      <p class="hero-lede">{esc(h['lede'])}</p>
      <div class="cta-row">
        <a class="btn btn-primary" href="unduh.html" data-os-hero-cta>{ICONS['download']}<span data-os-hero-label>{esc(h['cta_primary_default'])}</span></a>
        <a class="btn btn-outline" href="katalog.html">{esc(h['cta_secondary'])}</a>
      </div>
      <p class="hero-meta-note">{esc(h['meta_note'])}</p>
      <div class="hero-facts">{facts_html}</div>
    </div>

    <div class="book-stage">
      <div class="stage-arch" aria-hidden="true"></div>
      <div class="stage-trio">
        <button type="button" class="stage-book side-start" data-book-id="{esc(b_usus['id'])}" aria-label="{esc(b_usus['short_ar'])}">
          <span class="book-frame">
            <img src="{esc(b_usus['cover'])}" alt="{esc(b_usus['short_ar'])}" width="{b_usus['cover_w']}" height="{b_usus['cover_h']}" decoding="async">
          </span>
        </button>
        <button type="button" class="stage-book center" data-book-id="{esc(b_syarh['id'])}" aria-label="{esc(b_syarh['short_ar'])}">
          <span class="book-frame">
            <img src="{esc(b_syarh['cover'])}" alt="{esc(b_syarh['short_ar'])}" width="{b_syarh['cover_w']}" height="{b_syarh['cover_h']}" fetchpriority="high">
          </span>
        </button>
        <button type="button" class="stage-book side-end" data-book-id="{esc(b_iqlid['id'])}" aria-label="{esc(b_iqlid['short_ar'])}">
          <span class="book-frame">
            <img src="{esc(b_iqlid['cover'])}" alt="{esc(b_iqlid['short_ar'])}" width="{b_iqlid['cover_w']}" height="{b_iqlid['cover_h']}" decoding="async">
          </span>
        </button>
      </div>
      <p class="stage-caption">{esc(h['stage_caption'])}</p>
    </div>
  </div>
</section>

<section class="sec sec-soft" id="pratinjau">
  <div class="wrap">
    <div class="sec-head rv">
      <span class="kicker">{esc(lab['kicker'])}</span>
      <h2>{esc(lab['h2'])}</h2>
      <p>{esc(lab['lede'])}</p>
    </div>

    <div class="lab-shell rv" data-lab>
      <div class="lab-tabs">
        <div class="tablist" role="tablist" aria-label="{esc(lab['kicker'])}">
          <button type="button" class="tab-btn" role="tab" id="tab-reader" aria-controls="panel-reader" aria-selected="true" tabindex="0">{esc(lab['tab_reader'])}</button>
          <button type="button" class="tab-btn" role="tab" id="tab-search" aria-controls="panel-search" aria-selected="false" tabindex="-1">{esc(lab['tab_search'])}</button>
        </div>
        <button type="button" class="text-btn" data-book-id="al_usus_wal_munthalaqat">{esc(lab['open_toc'])}</button>
      </div>

      <div class="lab-panel" id="panel-reader" role="tabpanel" aria-labelledby="tab-reader" data-paper="cream">
        <div class="reader-toolbar">
          <div class="reader-book-meta">
            <strong dir="rtl" lang="ar">الأسس والمنطلقات</strong>
            <span data-reader-chapter>القراءة الشرعية للتاريخ</span>
          </div>
          <div class="reader-controls">
            <div class="paper-swatches" role="group" aria-label="{esc(aria['paper_group'])}">
              <button type="button" class="swatch-btn" data-set-paper="white" aria-pressed="false"><span class="swatch-dot white" aria-hidden="true"></span><span>{esc(lab['paper_white'])}</span></button>
              <button type="button" class="swatch-btn" data-set-paper="cream" aria-pressed="true"><span class="swatch-dot cream" aria-hidden="true"></span><span>{esc(lab['paper_cream'])}</span></button>
              <button type="button" class="swatch-btn" data-set-paper="sepia" aria-pressed="false"><span class="swatch-dot sepia" aria-hidden="true"></span><span>{esc(lab['paper_sepia'])}</span></button>
              <button type="button" class="swatch-btn" data-set-paper="night" aria-pressed="false"><span class="swatch-dot night" aria-hidden="true"></span><span>{esc(lab['paper_night'])}</span></button>
            </div>
            <div class="spread-toggle" role="group" aria-label="{esc(aria['spread_group'])}">
              <button type="button" class="spread-btn" data-set-spread="1" aria-pressed="false">{esc(lab['single_page'])}</button>
              <button type="button" class="spread-btn" data-set-spread="2" aria-pressed="true">{esc(lab['double_page'])}</button>
            </div>
          </div>
        </div>
        <div class="reader-canvas">
          <div class="reader-spread two-up" data-reader-spread>
            <div class="state-box"><strong>{esc(t['catalog']['drawer_loading'])}</strong></div>
          </div>
        </div>
        <div class="reader-footer-bar">
          <button type="button" class="reader-nav-btn" data-reader-prev>{esc(lab['prev_page'])}</button>
          <span class="page-pill" data-reader-page-pill>{esc(lab['page_prefix'])} 14</span>
          <button type="button" class="reader-nav-btn" data-reader-next>{esc(lab['next_page'])}</button>
        </div>
      </div>

      <div class="lab-panel" id="panel-search" role="tabpanel" aria-labelledby="tab-search" hidden>
        <div class="search-lab">
          <div class="search-form-row">
            <label class="field-label" for="demo-search-input">{esc(lab['search_label'])}</label>
            <div class="search-input-wrap">
              <input id="demo-search-input" class="search-input" type="search" autocomplete="off" placeholder="{esc(lab['search_placeholder'])}" value="علامات الساعة">
              <button type="button" class="search-clear" data-demo-clear aria-label="{esc(lab['search_clear'])}">{ICONS['close']}</button>
            </div>
          </div>
          <div class="chip-row">{chips_html}</div>
          <p class="search-status" data-demo-status role="status" aria-live="polite">{esc(lab['search_hint'])}</p>
          <div class="search-results" data-demo-results></div>
        </div>
      </div>
    </div>
  </div>
</section>

<section class="sec">
  <div class="wrap">
    <div class="sec-head-split rv">
      <div>
        <span class="kicker">{esc(pth['kicker'])}</span>
        <h2>{esc(pth['h2'])}</h2>
        <p>{esc(pth['lede'])}</p>
      </div>
      <a class="btn btn-outline" href="katalog.html">{esc(pth['cta_all'])}</a>
    </div>
    <div class="path-grid">{"".join(path_cards)}</div>
  </div>
</section>

{render_syarh_and_pro_block(t, books_by_id, standalone=False)}

<section class="sec">
  <div class="wrap">
    <div class="sec-head-split rv">
      <div>
        <span class="kicker">{esc(t['catalog']['kicker'])}</span>
        <h2>{esc(t['catalog']['h2'])}</h2>
        <p>{esc(t['catalog']['lede'])}</p>
      </div>
      <a class="btn btn-primary" href="katalog.html">{esc(pth['cta_all'])}</a>
    </div>
    <div class="books-grid">{preview_cards}</div>
  </div>
</section>

<section class="sec sec-soft" id="unduh">
  <div class="wrap">
    <div class="sec-head rv">
      <span class="kicker">{esc(t['download']['kicker'])}</span>
      <h2>{esc(t['download']['h2'])}</h2>
      <p>{esc(t['download']['lede'])}</p>
    </div>
    <div class="offline-explain rv">
      <div>
        <strong class="explain-title">{esc(t['download']['why_220_title'])}</strong>
        <p>{esc(t['download']['why_220_body'])}</p>
      </div>
      <a class="btn btn-outline btn-sm" href="unduh.html">{esc(t['download']['btn_install_guide'])}</a>
    </div>
    {render_download_cards(t, releases)}
  </div>
</section>

<section class="sec" id="faq">
  <div class="wrap faq-grid">
    <div class="rv">
      <span class="kicker">{esc(faq['kicker'])}</span>
      <h2>{esc(faq['h2'])}</h2>
      <p class="faq-lede">{esc(faq['lede'])}</p>
    </div>
    <div class="faq-list rv">{faq_items}</div>
  </div>
</section>
"""


def render_catalog_page(t: dict, books: list[dict]) -> str:
    lang = t["lang"]
    c = t["catalog"]
    aria = t["aria"]

    series_map: dict[str, tuple[str, int]] = {}
    for b in books:
        sid = b.get("series_id", "general")
        lbl = b["series_ar_label"] if lang == "ar" else b["series_id_label"]
        if sid not in series_map:
            series_map[sid] = (lbl, 0)
        series_map[sid] = (lbl, series_map[sid][1] + 1)

    series_chips = [
        f'<button type="button" class="chip" data-filter-series="all" aria-pressed="true">{esc(c["filter_all"])} ({len(books)})</button>'
    ]
    for sid, (lbl, cnt) in series_map.items():
        series_chips.append(
            f'<button type="button" class="chip" data-filter-series="{esc(sid)}" aria-pressed="false">{esc(lbl)} ({cnt})</button>'
        )

    cards_html = "\n".join(render_book_card(b, t, lang, lazy=(idx >= 8)) for idx, b in enumerate(books))

    return f"""
<section class="sec">
  <div class="wrap">
    <div class="sec-head">
      <span class="kicker">{esc(c['kicker'])}</span>
      <h1>{esc(c['h2'])}</h1>
      <p>{esc(c['lede'])}</p>
    </div>

    <div class="catalog-controls" data-catalog-root>
      <div class="catalog-top-row">
        <div class="catalog-search-box">
          <label class="sr-only" for="catalog-search-input">{esc(c['search_label'])}</label>
          <div class="search-input-wrap">
            <input id="catalog-search-input" class="search-input" type="search" autocomplete="off" placeholder="{esc(c['search_placeholder'])}">
            <button type="button" class="search-clear" data-cat-clear aria-label="{esc(t['lab']['search_clear'])}" hidden>{ICONS['close']}</button>
          </div>
        </div>
        <div class="view-toggle-group">
          <span class="catalog-count" data-cat-count role="status" aria-live="polite">{esc(c['count_tpl'].format(shown=len(books), total=len(books)))}</span>
          <button type="button" class="morph-toggle" data-morph-toggle aria-pressed="false" aria-label="{esc(c['toggle_to_list'])}" data-label-list="{esc(c['toggle_to_list'])}" data-label-grid="{esc(c['toggle_to_grid'])}">
            <span data-icon-list>{ICONS['list']}</span>
            <span data-icon-grid hidden>{ICONS['grid']}</span>
          </button>
        </div>
      </div>

      <div class="chip-row" role="group" aria-label="{esc(aria['scope_filter'])}">
        <button type="button" class="chip" data-filter-scope="all" aria-pressed="true">{esc(c['scope_all'])}</button>
        <button type="button" class="chip" data-filter-scope="offline" aria-pressed="false">{esc(c['scope_offline'])}</button>
        <button type="button" class="chip" data-filter-scope="ota" aria-pressed="false">{esc(c['scope_ota'])}</button>
        <button type="button" class="chip" data-filter-scope="exclusive" aria-pressed="false">{esc(c['scope_exclusive'])}</button>
      </div>

      <div class="chip-row" role="group" aria-label="{esc(aria['series_filter'])}">{"".join(series_chips)}</div>
    </div>

    <div class="books-grid" data-books-grid>{cards_html}</div>

    <div class="state-box cat-empty-box" data-cat-empty hidden>
      <strong>{esc(c['empty_title'])}</strong>
      <p>{esc(c['empty_body'])}</p>
      <button type="button" class="btn btn-outline btn-sm" data-cat-reset>{esc(c['reset_filters'])}</button>
    </div>
  </div>
</section>
"""


def render_syarh_page(t: dict, books_by_id: dict) -> str:
    return render_syarh_and_pro_block(t, books_by_id, standalone=True)


def render_download_page(t: dict, releases: dict) -> str:
    dl = t["download"]
    return f"""
<section class="sec">
  <div class="wrap">
    <div class="sec-head">
      <span class="kicker">{esc(dl['kicker'])}</span>
      <h1>{esc(dl['h2'])}</h1>
      <p>{esc(dl['lede'])}</p>
    </div>

    <div class="offline-explain">
      <div>
        <strong class="explain-title">{esc(dl['why_220_title'])}</strong>
        <p>{esc(dl['why_220_body'])}</p>
      </div>
    </div>

    {render_download_cards(t, releases)}

    <details class="verify-box">
      <summary><span>{esc(dl['verify_title'])}</span><span class="faq-plus" aria-hidden="true">+</span></summary>
      <div class="verify-cmds">
        <p class="muted-sm">{esc(dl['verify_body'])}</p>
        <div class="cmd-box">
          <code class="ltr">{esc(dl['verify_mac_linux'])}</code>
          <button type="button" class="copy-mini" data-copy="{esc(dl['verify_mac_linux'])}" data-copied-label="{esc(dl['copied'])}">{esc(dl['copy_sha'])}</button>
        </div>
        <div class="cmd-box">
          <code class="ltr">{esc(dl['verify_windows'])}</code>
          <button type="button" class="copy-mini" data-copy="{esc(dl['verify_windows'])}" data-copied-label="{esc(dl['copied'])}">{esc(dl['copy_sha'])}</button>
        </div>
      </div>
    </details>
  </div>
</section>
"""


def render_legal_page(t: dict) -> str:
    leg = t["legal"]
    faq = t["faq"]
    aria = t["aria"]
    toc_links = "".join(f'<a href="#{esc(sec["id"])}">{esc(sec["nav"])}</a>' for sec in leg["sections"])
    toc_links += f'<a href="#faq-legal">{esc(faq["kicker"])}</a>'

    sections_html = []
    for sec in leg["sections"]:
        clauses_html = "".join(
            f'<div class="legal-clause"><h3>{esc(cl["h"])}</h3><p>{esc(cl["p"])}</p></div>'
            for cl in sec["clauses"]
        )
        sections_html.append(
            f'<section class="legal-section" id="{esc(sec["id"])}"><h2>{esc(sec["title"])}</h2><div class="legal-clauses">{clauses_html}</div></section>'
        )

    faq_items = "".join(
        f"""<details class="faq-item">
  <summary><span>{esc(item['q'])}</span><span class="faq-plus" aria-hidden="true">+</span></summary>
  <div class="faq-body"><p>{esc(item['a'])}</p></div>
</details>"""
        for item in faq["items"]
    )

    return f"""
<section class="sec">
  <div class="wrap">
    <div class="sec-head">
      <span class="kicker">{esc(leg['kicker'])}</span>
      <h1>{esc(leg['h2'])}</h1>
      <p>{esc(leg['lede'])}</p>
    </div>

    <div class="offline-explain legal-contact-box">
      <div>
        <strong class="explain-title">{esc(leg['contact_title'])}</strong>
        <p>{esc(leg['contact_body'])}</p>
        <p class="explain-meta">{esc(leg['contact_hours'])}</p>
      </div>
      <a class="btn btn-primary btn-sm" href="mailto:support@openturath.id"><bdi class="ltr">support@openturath.id</bdi></a>
    </div>

    <div class="legal-layout">
      <nav class="legal-toc" aria-label="{esc(aria['legal_nav'])}">{toc_links}</nav>
      <div class="legal-article">
        {"".join(sections_html)}
        <section class="legal-section legal-section-last" id="faq-legal">
          <h2>{esc(faq['h2'])}</h2>
          <div class="faq-list">{faq_items}</div>
        </section>
      </div>
    </div>
  </div>
</section>
"""


def asset_ver(rel_path: str) -> str:
    p = ASSETS_DIR / rel_path
    if not p.exists():
        return "1"
    return hashlib.sha256(p.read_bytes()).hexdigest()[:8]


def render_shell(t: dict, page_file: str, page_key: str, body_html: str) -> str:
    lang = t["lang"]
    direction = t["dir"]
    aria = t["aria"]
    page_title = t["site_name"] if page_key == "home" else f"{t['nav'][page_key]} · {t['site_name']}"

    nav_items = []
    sheet_items = []
    for fname, key in PAGES:
        cur = ' aria-current="page"' if fname == page_file else ""
        lbl = esc(t["nav"][key])
        nav_items.append(f'<li><a href="{fname}"{cur}>{lbl}</a></li>')
        sheet_items.append(f'<a class="sheet-link" href="{fname}"{cur}>{lbl}</a>')

    lang_labels = {"id": "ID", "en": "EN", "ar": "عربي"}
    lang_links = []
    for lc in LANGS:
        cur = ' aria-current="true"' if lc == lang else ""
        lang_links.append(f'<a href="../{lc}/{page_file}" hreflang="{lc}"{cur}>{lang_labels[lc]}</a>')
    lang_switcher_html = f'<div class="lang-switch" role="navigation" aria-label="{esc(aria["lang_nav"])}">{"".join(lang_links)}</div>'

    hreflang_tags = "\n  ".join(
        f'<link rel="alternate" hreflang="{lc}" href="../{lc}/{page_file}">'
        for lc in LANGS
    )

    client_i18n = {
        "lang": lang,
        "dir": direction,
        "lab": {
            "page_prefix": t["lab"]["page_prefix"],
            "search_hint": t["lab"]["search_hint"],
            "search_empty_title": t["lab"]["search_empty_title"],
            "search_empty_body": t["lab"]["search_empty_body"],
            "search_reset": t["lab"]["search_reset"],
        },
        "catalog": {
            "count_tpl": t["catalog"]["count_tpl"],
            "pages_unit": t["catalog"]["pages_unit"],
            "toc_unit": t["catalog"]["toc_unit"],
            "drawer_kicker": t["catalog"]["drawer_kicker"],
            "drawer_toc_heading": t["catalog"]["drawer_toc_heading"],
            "drawer_toc_search_label": t["catalog"]["drawer_toc_search_label"],
            "drawer_toc_placeholder": t["catalog"]["drawer_toc_placeholder"],
            "drawer_loading": t["catalog"]["drawer_loading"],
            "drawer_toc_empty": t["catalog"]["drawer_toc_empty"],
            "drawer_toc_error": t["catalog"]["drawer_toc_error"],
            "drawer_cta_download": t["catalog"]["drawer_cta_download"],
            "meta_author": t["catalog"]["meta_author"],
            "meta_editor": t["catalog"]["meta_editor"],
            "meta_publisher": t["catalog"]["meta_publisher"],
            "meta_series": t["catalog"]["meta_series"],
            "meta_pages": t["catalog"]["meta_pages"],
            "meta_access": t["catalog"]["meta_access"],
            "access_bundled": t["catalog"]["access_bundled"],
            "access_ota": t["catalog"]["access_ota"],
            "access_paid": t["catalog"]["access_paid"],
        },
        "download": {
            "btn_download_now": t["download"]["btn_download_now"],
            "modal_title_prefix": t["download"]["modal_title_prefix"],
            "modal_subtitle": t["download"]["modal_subtitle"],
            "modal_copy_cmd": t["download"]["modal_copy_cmd"],
            "copied": t["download"]["copied"],
            "guides": t["download"]["guides"],
        },
        "close_label": t["close_label"],
    }
    i18n_json = json.dumps(client_i18n, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")

    json_ld = ""
    if page_key == "home":
        ld_obj = {
            "@context": "https://schema.org",
            "@type": "SoftwareApplication",
            "name": t["site_name"],
            "operatingSystem": "Android, macOS, Windows, Linux",
            "applicationCategory": "ReferenceApplication",
            "description": t["meta_desc"],
            "offers": {"@type": "Offer", "price": "0", "priceCurrency": "IDR"},
        }
        json_ld = f'\n  <script type="application/ld+json">{json.dumps(ld_obj, ensure_ascii=False)}</script>'

    return f"""<!doctype html>
<html lang="{lang}" dir="{direction}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{esc(page_title)}</title>
  <meta name="description" content="{esc(t['meta_desc'])}">
  <meta property="og:type" content="website">
  <meta property="og:title" content="{esc(page_title)}">
  <meta property="og:description" content="{esc(t['meta_desc'])}">
  <meta property="og:image" content="../assets/img/og-share.png">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="icon" type="image/svg+xml" href="../assets/img/logo.svg">
  {hreflang_tags}
  <link rel="stylesheet" href="../assets/css/fonts.css?v={asset_ver('css/fonts.css')}">
  <link rel="stylesheet" href="../assets/css/tokens.css?v={asset_ver('css/tokens.css')}">
  <link rel="stylesheet" href="../assets/css/main.css?v={asset_ver('css/main.css')}">{json_ld}
</head>
<body>
  <a class="skip-link" href="#main-content">{esc(t['skip_to_content'])}</a>

  <header class="site-header">
    <a class="brand" href="index.html">
      <span class="brand-mark">{LOGO_SVG}</span>
      <span class="brand-name">{esc(t['short_brand'])}</span>
    </a>

    <nav aria-label="{esc(aria['main_nav'])}">
      <ul class="nav-links">{"".join(nav_items)}</ul>
    </nav>

    <div class="header-actions">
      <div class="header-lang">{lang_switcher_html}</div>
      <button type="button" class="icon-btn" data-theme-toggle aria-label="{esc(t['theme_toggle_label'])}">{ICONS['sun_moon']}</button>
      <a class="btn btn-primary btn-sm header-cta" href="unduh.html">{ICONS['download']}<span>{esc(t['nav']['download'])}</span></a>
      <button type="button" class="menu-btn" data-menu-toggle aria-expanded="false" aria-controls="mobile-sheet">
        {ICONS['menu']}<span>{esc(t['menu_label'])}</span>
      </button>
    </div>
  </header>

  <div class="mobile-sheet" id="mobile-sheet" hidden>
    {"".join(sheet_items)}
    <div class="mobile-sheet-row">
      {lang_switcher_html}
      <a class="btn btn-primary btn-sm" href="unduh.html">{ICONS['download']}<span>{esc(t['nav']['download'])}</span></a>
    </div>
  </div>

  <main id="main-content">
    {body_html}
  </main>

  <footer class="site-footer">
    <div class="wrap">
      <div class="footer-grid">
        <div class="footer-brand">
          <a class="brand brand-flush" href="index.html">
            <span class="brand-mark">{LOGO_SVG}</span>
            <span class="brand-name">{esc(t['site_name'])}</span>
          </a>
          <p>{esc(t['footer']['desc'])}</p>
        </div>

        <div class="footer-col">
          <h4>{esc(t['footer']['col_pages'])}</h4>
          <ul>
            {"".join(f'<li><a href="{fname}">{esc(t["nav"][key])}</a></li>' for fname, key in PAGES)}
          </ul>
        </div>

        <div class="footer-col">
          <h4>{esc(t['footer']['col_support'])}</h4>
          <ul>
            <li><a href="mailto:support@openturath.id"><bdi class="ltr">support@openturath.id</bdi></a></li>
            <li><a href="https://openturath.id" target="_blank" rel="noopener">{esc(t['footer']['link_openturath'])}</a></li>
            <li><a href="https://instagram.com/openturath.id" target="_blank" rel="noopener">{esc(t['footer']['link_instagram'])}</a></li>
          </ul>
        </div>
      </div>

      <div class="footer-bar">
        <span>{esc(t['footer']['copy'])}</span>
        {lang_switcher_html}
      </div>
    </div>
  </footer>

  <div class="backdrop" data-backdrop></div>

  <aside class="drawer" data-drawer role="dialog" aria-modal="true" aria-labelledby="drawer-title" hidden>
    <div class="drawer-head">
      <div>
        <span class="kicker kicker-tight">{esc(t['catalog']['drawer_kicker'])}</span>
        <h2 id="drawer-title" class="ar drawer-heading"></h2>
      </div>
      <button type="button" class="icon-btn" data-close-overlays aria-label="{esc(t['close_label'])}">{ICONS['close']}</button>
    </div>
    <div class="drawer-body" data-drawer-body></div>
  </aside>

  <div class="modal" data-guide-modal role="dialog" aria-modal="true" aria-labelledby="guide-modal-title" hidden>
    <div class="modal-card">
      <div class="modal-head">
        <div>
          <span class="kicker kicker-tight">{esc(t['download']['modal_title_prefix'])}</span>
          <h2 id="guide-modal-title" class="modal-heading"></h2>
        </div>
        <button type="button" class="icon-btn" data-close-overlays aria-label="{esc(t['close_label'])}">{ICONS['close']}</button>
      </div>
      <div data-guide-body></div>
    </div>
  </div>

  <script id="maktabah-i18n" type="application/json">{i18n_json}</script>
  <script src="../assets/js/app.js?v={asset_ver('js/app.js')}" defer></script>
</body>
</html>
"""


def write_root_entry_and_seo() -> None:
    root_html = """<!doctype html>
<html lang="id">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Maktabah Fikih Tahawwulat</title>
  <meta http-equiv="refresh" content="0; url=id/index.html">
  <link rel="icon" type="image/svg+xml" href="assets/img/logo.svg">
  <link rel="stylesheet" href="assets/css/tokens.css">
  <link rel="stylesheet" href="assets/css/main.css">
</head>
<body class="sec">
  <main class="wrap">
    <h1>Maktabah Fikih Tahawwulat</h1>
    <p class="faq-lede">Pilih bahasa untuk masuk ke halaman utama.</p>
    <div class="cta-row cat-empty-box">
      <a class="btn btn-primary" href="id/index.html">Bahasa Indonesia</a>
      <a class="btn btn-outline" href="en/index.html">English</a>
      <a class="btn btn-outline ar-ui" href="ar/index.html">العربية</a>
    </div>
  </main>
</body>
</html>
"""
    (SITE_DIR / "index.html").write_text(root_html, encoding="utf-8")
    (SITE_DIR / "robots.txt").write_text("User-agent: *\nAllow: /\n", encoding="utf-8")

    urls = []
    for lc in LANGS:
        for fname, _ in PAGES:
            urls.append(f"  <url><loc>/{lc}/{fname}</loc></url>")
    sitemap = '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' + "\n".join(urls) + "\n</urlset>\n"
    (SITE_DIR / "sitemap.xml").write_text(sitemap, encoding="utf-8")


def main() -> None:
    generate_fonts_css()
    books = json.loads((DATA_DIR / "catalog_snapshot.json").read_text("utf-8"))
    books_by_id = {b["id"]: b for b in books}
    releases = json.loads((DATA_DIR / "releases.json").read_text("utf-8"))

    total_pages = 0
    for lc in LANGS:
        t = json.loads((DATA_DIR / f"i18n_{lc}.json").read_text("utf-8"))
        out_dir = SITE_DIR / lc
        out_dir.mkdir(parents=True, exist_ok=True)

        builders = {
            "home": lambda: render_home(t, books, books_by_id, releases),
            "catalog": lambda: render_catalog_page(t, books),
            "syarh": lambda: render_syarh_page(t, books_by_id),
            "download": lambda: render_download_page(t, releases),
            "legal": lambda: render_legal_page(t),
        }

        for fname, key in PAGES:
            html_out = render_shell(t, fname, key, builders[key]())
            if "—" in html_out:
                raise ValueError(f"Em dash found in rendered {lc}/{fname}!")
            if " style=" in html_out:
                raise ValueError(f"Inline style attribute found in rendered {lc}/{fname}!")
            (out_dir / fname).write_text(html_out, encoding="utf-8")
            total_pages += 1

    write_root_entry_and_seo()
    print(f"[build] Generated {total_pages} strict-CSP pages across ID/EN/AR (0 inline styles, 0 em dashes).")


if __name__ == "__main__":
    main()
