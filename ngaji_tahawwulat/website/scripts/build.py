#!/usr/bin/env python3
"""Modular Static Site Generator for Maktabah Tahawwulat.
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
    ("syarh.html", "syarh"),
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
    dl = t["download"]
    ver_str = releases["app_version"]
    cards = []

    for pid in ("android", "macos", "windows", "linux"):
        p = releases["platforms"][pid]
        c_info = dl["card_steps"][pid]
        status = p.get("status", "pipeline")
        url = (p.get("download_url") or "").strip()
        sha = (p.get("sha256") or "").strip()

        steps_li = "".join(f"<li>{esc(step)}</li>" for step in c_info["steps"])
        meta_text = c_info["meta"].format(ver=ver_str)

        if status == "ready" and url:
            action_html = (
                f'<a class="btn btn-primary" href="{esc(url)}" download '
                f'data-post-dl-guide="{pid}">{ICONS["download"]}<span>{esc(c_info["cta"])}</span></a>'
            )
            status_note = ""
        elif status == "built_pending_url":
            action_html = (
                f'<button type="button" class="btn btn-primary" data-open-guide="{pid}">'
                f'<span>{esc(dl["btn_install_guide"])} · {esc(p["name"])}</span></button>'
            )
            status_note = f'<p class="fine-print">{esc(dl["status_built_ready"])}</p>'
        else:
            action_html = (
                f'<button type="button" class="btn btn-outline" data-open-guide="{pid}">'
                f'<span>{esc(c_info["cta"])}</span></button>'
            )
            status_note = f'<p class="fine-print">{esc(dl["status_pipeline"])}</p>'

        sha_html = ""
        if sha:
            sha_html = (
                f'<div class="sha-row">'
                f'<span class="sha-code" title="{esc(sha)}">{esc(dl["sha_label"])}: {esc(sha[:16])}…{esc(sha[-8:])}</span>'
                f'<button type="button" class="copy-mini" data-copy="{esc(sha)}" data-copied-label="{esc(dl["copied"])}">{esc(dl["copy_sha"])}</button>'
                f'</div>'
            )

        cards.append(f"""<article class="plat-card rv" id="{pid}" data-platform="{pid}">
  <div class="plat-head">
    <div class="plat-title-group">
      <div class="plat-icon">{ICONS[pid]}</div>
      <div>
        <h3>{esc(p['name'])}</h3>
        <span class="muted-sm">{esc(c_info['req'])}</span>
      </div>
    </div>
    <span class="plat-rec-badge">{esc(dl['rec_badge'])}</span>
  </div>
  <ul class="plat-steps">{steps_li}</ul>
  <div class="plat-actions">{action_html}</div>
  <p class="fine-print">{esc(meta_text)}</p>
  {status_note}
  {sha_html}
</article>""")

    return '<div class="plat-grid">' + "\n".join(cards) + "</div>"


def _format_idr_for_lang(amount: int, lang: str) -> str:
    if amount <= 0:
        return ""
    if lang == "id":
        return "Rp " + f"{amount:,}".replace(",", ".")
    if lang == "en":
        return f"IDR {amount:,}"
    return f"{amount:,} روبية"


def render_syarh_block(t: dict, books_by_id: dict, standalone: bool = False) -> str:
    lang = t["lang"]
    s = t["syarh"]
    syarh_book = books_by_id.get("syarh_al_usus", {})
    cov_src = esc(syarh_book.get("cover", "../assets/covers/syarh_al_usus.webp"))
    cov_w = syarh_book.get("cover_w", 420)
    cov_h = syarh_book.get("cover_h", 600)
    img_attr = ' fetchpriority="high"' if standalone else ' loading="lazy" decoding="async"'
    title_tag = "h1" if standalone else "h2"

    price_now_val = int(syarh_book.get("price_idr") or 0)
    price_was_val = int(syarh_book.get("regular_price_idr") or 0)
    price_now_str = _format_idr_for_lang(price_now_val, lang) if price_now_val >= 10000 else s["price_now"]
    price_was_str = (
        _format_idr_for_lang(price_was_val, lang)
        if price_was_val > price_now_val and price_now_val >= 10000
        else (s["price_was"] if s.get("price_was") and s.get("price_was") != price_now_str else "")
    )
    price_was_html = f'<span class="price-was">{esc(price_was_str)}</span>' if price_was_str else ""

    stats_html = "".join(
        f'<div class="syarh-stat"><strong>{esc(st["num"])}</strong><span>{esc(st["label"])}</span></div>'
        for st in s["stats"]
    )
    steps_html = "".join(f"<li>{esc(step)}</li>" for step in s["flow_steps"])

    detail_block = ""
    if standalone:
        detail_block = f"""
          <div class="syarh-stats">{stats_html}</div>
          <div class="price-block">
            <span class="price-now">{esc(price_now_str)}</span>
            {price_was_html}
            <span class="price-tag">{esc(s['price_tag'])}</span>
          </div>
          <div class="buy-flow">
            <div class="buy-flow-title">{esc(s['flow_title'])}</div>
            <ol>{steps_html}</ol>
          </div>"""
    else:
        detail_block = f'<p class="syarh-home-note">{esc(s["home_note"])}</p>'

    secondary_cta = "" if standalone else f'<a class="btn btn-inv-outline" href="syarh.html">{esc(s["cta_more"])}</a>'

    return f"""<section class="sec" data-parallax-sec>
  <div class="inv-wrap">
    <div class="inv rv">
      <div class="syarh-grid">
        <div class="syarh-cover-panel rv">
          <div class="syarh-book-frame">
            <img src="{cov_src}" alt="{esc(s['h2'])}" width="{cov_w}" height="{cov_h}"{img_attr}>
          </div>
          <button type="button" class="btn btn-inv-outline btn-sm" data-book-id="syarh_al_usus">{esc(s['cta_toc'])}</button>
        </div>
        <div>
          <span class="kicker rv">{esc(s['kicker'])}</span>
          <{title_tag} class="rv">{esc(s['h2'])}</{title_tag}>
          <p class="syarh-lede rv">{esc(s['lede'])}</p><div class="rv">{detail_block}</div>
          <div class="cta-row rv">
            <a class="btn btn-inv" href="unduh.html">{ICONS['download']}<span>{esc(s['cta_download'])}</span></a>
            {secondary_cta}
          </div>
        </div>
      </div>
    </div>
  </div>
</section>"""


def render_syarh_quiet(t: dict, books_by_id: dict) -> str:
    lang = t["lang"]
    s = t["syarh"]
    syarh_book = books_by_id.get("syarh_al_usus", {})
    cov_src = esc(syarh_book.get("cover", "../assets/covers/syarh_al_usus.webp"))
    cov_w = syarh_book.get("cover_w", 420)
    cov_h = syarh_book.get("cover_h", 600)
    price_now_val = int(syarh_book.get("price_idr") or 0)
    price_now_str = _format_idr_for_lang(price_now_val, lang) if price_now_val >= 10000 else s["price_now"]

    return f"""<section class="sec sec-soft" id="syarh">
  <div class="wrap syarh-quiet">
    <div class="syarh-quiet-cover rv">
      <button type="button" class="stage-book syarh-quiet-btn" data-book-id="syarh_al_usus" aria-label="{esc(s['h2'])}">
        <span class="book-frame">
          <img src="{cov_src}" alt="{esc(s['h2'])}" width="{cov_w}" height="{cov_h}" loading="lazy" decoding="async">
        </span>
      </button>
    </div>
    <div class="syarh-quiet-copy">
      <span class="kicker rv">{esc(s['kicker'])} · {esc(price_now_str)}</span>
      <h2 class="rv">{esc(s['h2'])}</h2>
      <p class="rv">{esc(s['lede'])}</p>
      <p class="muted-sm rv">{esc(s['home_note'])}</p>
      <div class="cta-row rv">
        <a class="btn btn-outline" href="syarh.html">{esc(s['cta_more'])}</a>
        <button type="button" class="btn btn-tonal" data-book-id="syarh_al_usus">{esc(s['cta_toc'])}</button>
      </div>
    </div>
  </div>
</section>"""


def render_home(t: dict, books: list[dict], books_by_id: dict, releases: dict) -> str:
    h = t["hero"]
    pil = t["pillars"]
    sc = t["showcase"]
    faq = t["faq"]

    b_usus = books_by_id.get("al_usus_wal_munthalaqat", books[0])
    b_syarh = books_by_id.get("syarh_al_usus", books[1])
    b_iqlid = books_by_id.get("al_iqlid", books[2])

    pillars_html = "".join(
        f"""<article class="pillar-card rv">
        <span class="pillar-num">{esc(item['num'])}</span>
        <h3>{esc(item['title'])}</h3>
        <p>{esc(item['body'])}</p>
      </article>"""
        for item in pil["items"]
    )

    shot_cards_data = (
        ("app_reader.webp", sc["reader"]),
        ("app_search.webp", sc["search"]),
        ("app_home.webp", sc["home"]),
        ("app_library.webp", sc["library"]),
    )
    shots_html = "".join(
        f"""<article class="shot-card rv">
        <div class="shot-visual">
          <img src="../assets/screenshots/{img_name}" alt="{esc(item['title'])}" width="934" height="749" loading="lazy" decoding="async">
        </div>
        <div class="shot-copy">
          <h3>{esc(item['title'])}</h3>
          <p>{esc(item['body'])}</p>
        </div>
      </article>"""
        for img_name, item in shot_cards_data
    )

    faq_items = "".join(
        f"""<details class="faq-item rv">
  <summary><span>{esc(item['q'])}</span><span class="faq-plus" aria-hidden="true">+</span></summary>
  <div class="faq-body"><p>{esc(item['a'])}</p></div>
</details>"""
        for item in faq["items"]
    )

    return f"""
<section class="hero" data-parallax-hero>
  <div class="wrap hero-grid">
    <div class="hero-copy">
      <h1 class="hero-enter" data-step="0">{esc(h['h1'])}</h1>
      <p class="hero-lede hero-enter" data-step="1">{esc(h['lede'])}</p>
      <div class="cta-row hero-enter" data-step="2">
        <a class="btn btn-primary" href="unduh.html" data-os-hero-cta>{ICONS['download']}<span data-os-hero-label>{esc(h['cta_primary_default'])}</span></a>
        <a class="btn btn-outline" href="#tampilan">{esc(h['cta_secondary'])}</a>
      </div>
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
    </div>
  </div>
</section>

<section class="sec sec-soft" id="keunggulan">
  <div class="wrap">
    <div class="sec-head rv">
      <span class="kicker">{esc(pil['kicker'])}</span>
      <h2>{esc(pil['h2'])}</h2>
    </div>
    <div class="pillars-grid">{pillars_html}</div>
  </div>
</section>

<section class="sec" id="tampilan" data-parallax-sec>
  <div class="wrap">
    <div class="sec-head-split">
      <div class="rv">
        <span class="kicker">{esc(sc['kicker'])}</span>
        <h2>{esc(sc['h2'])}</h2>
      </div>
      <p class="rv">{esc(sc['lede'])}</p>
    </div>
    <div class="shots-grid-2">{shots_html}</div>
  </div>
</section>

<section class="sec" id="unduh" data-parallax-sec>
  <div class="inv-wrap">
    <div class="inv dl-band rv">
      <span class="kicker rv">{esc(t['download']['kicker'])}</span>
      <h2 class="rv">{esc(t['download']['home_band_title'])}</h2>
      <p class="dl-band-lede rv">{esc(t['download']['home_band_body'])}</p>
      <div class="pchips rv" aria-hidden="true">
        <span class="pchip">{ICONS['android']}<span>Android</span></span>
        <span class="pchip">{ICONS['macos']}<span>macOS</span></span>
        <span class="pchip">{ICONS['windows']}<span>Windows</span></span>
        <span class="pchip">{ICONS['linux']}<span>Linux</span></span>
      </div>
      <div class="dl-band-cta rv">
        <a class="btn btn-inv" href="unduh.html">{ICONS['download']}<span>{esc(t['download']['home_band_cta'])}</span></a>
      </div>
    </div>
  </div>
</section>

{render_syarh_quiet(t, books_by_id)}

<section class="sec" id="faq">
  <div class="wrap faq-grid">
    <div class="rv">
      <span class="kicker">{esc(faq['kicker'])}</span>
      <h2>{esc(faq['h2'])}</h2>
      <p class="faq-lede">{esc(faq['lede'])}</p>
    </div>
    <div class="faq-list">{faq_items}</div>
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
            <button type="button" class="search-clear" data-cat-clear aria-label="{esc(t['catalog']['search_clear'])}" hidden>{ICONS['close']}</button>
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
    return render_syarh_block(t, books_by_id, standalone=True)


def render_download_page(t: dict, releases: dict) -> str:
    dl = t["download"]
    chips_html = "".join(f"<span>{esc(ch)}</span>" for ch in dl["access_chips"])
    steps_html = "".join(
        f"""<div class="step-card rv">
      <div class="step-num">{esc(st['num'])}</div>
      <h3>{esc(st['title'])}</h3>
      <p>{esc(st['body'])}</p>
    </div>"""
        for st in dl["after_steps"]
    )
    return f"""
<section class="sec sec-tight">
  <div class="wrap">
    <div class="sec-head">
      <span class="kicker">{esc(dl['kicker'])}</span>
      <h1>{esc(dl['h2'])}</h1>
      <p>{esc(dl['lede'])}</p>
    </div>

    {render_download_cards(t, releases)}

    <div class="access-strip rv">{chips_html}</div>
  </div>
</section>

<section class="sec sec-soft">
  <div class="wrap">
    <div class="sec-head rv">
      <span class="kicker">{esc(dl['after_kicker'])}</span>
      <h2>{esc(dl['after_h2'])}</h2>
    </div>
    <div class="steps-3">{steps_html}</div>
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
        "catalog": {
            "page_prefix": t["catalog"]["page_prefix"],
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
  <div class="scroll-progress" aria-hidden="true"></div>
  <a class="skip-link" href="#main-content">{esc(t['skip_to_content'])}</a>

  <header class="site-header">
    <a class="brand" href="index.html">
      <span class="brand-mark">{LOGO_SVG}</span>
      <span class="brand-name">{esc(t['short_brand'])}</span>
    </a>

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
        <div class="footer-brand rv">
          <a class="brand brand-flush" href="index.html">
            <span class="brand-mark">{LOGO_SVG}</span>
            <span class="brand-name">{esc(t['site_name'])}</span>
          </a>
          <p>{esc(t['footer']['desc'])}</p>
        </div>

        <nav class="footer-col rv" aria-label="{esc(t['footer']['col_pages'])}">
          <h4>{esc(t['footer']['col_pages'])}</h4>
          <ul>
            {"".join(f'<li><a href="{fname}">{esc(t["nav"][key])}</a></li>' for fname, key in PAGES)}
          </ul>
        </nav>

        <div class="footer-col rv">
          <h4>{esc(t['footer']['col_support'])}</h4>
          <ul>
            <li><a href="mailto:support@openturath.id"><bdi class="ltr">support@openturath.id</bdi></a></li>
            <li><a href="https://openturath.id" target="_blank" rel="noopener">{esc(t['footer']['link_openturath'])}</a></li>
            <li><a href="https://instagram.com/openturath.id" target="_blank" rel="noopener">{esc(t['footer']['link_instagram'])}</a></li>
          </ul>
        </div>
      </div>

      <div class="footer-bar rv">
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
  <title>Maktabah Tahawwulat</title>
  <meta http-equiv="refresh" content="0; url=id/index.html">
  <link rel="icon" type="image/svg+xml" href="assets/img/logo.svg">
  <link rel="stylesheet" href="assets/css/tokens.css">
  <link rel="stylesheet" href="assets/css/main.css">
</head>
<body class="sec">
  <main class="wrap">
    <h1>Maktabah Tahawwulat</h1>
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
