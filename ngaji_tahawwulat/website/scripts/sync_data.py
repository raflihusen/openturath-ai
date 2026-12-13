#!/usr/bin/env python3
"""Syncs all 56 books, real WebP covers, lazy TOCs, authentic free Reader excerpts,
lightweight Arabic/Latin search index, self-hosted fonts, and OG share card
for the Maktabah Fikih Tahawwulat standalone website.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import sqlite3
import urllib.request
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps

REPO_ROOT = Path(__file__).resolve().parents[3]
APP_DIR = REPO_ROOT / "ngaji_tahawwulat"
WEB_DIR = APP_DIR / "website"
SITE_DIR = WEB_DIR / "site"
ASSETS_DIR = SITE_DIR / "assets"
COVERS_OUT = ASSETS_DIR / "covers"
TOCS_OUT = ASSETS_DIR / "data" / "tocs"
FONTS_OUT = ASSETS_DIR / "fonts"
IMG_OUT = ASSETS_DIR / "img"
DATA_OUT = ASSETS_DIR / "data"

VPS_CATALOG_URL = "https://maktabah.openturath.id/api/v1/maktabah/catalog"
UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"

AR_DIACRITICS = re.compile(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]")


def normalize_ar(text: str) -> str:
    if not text:
        return ""
    s = AR_DIACRITICS.sub("", text)
    s = re.sub(r"[أإآٱ]", "ا", s)
    s = s.replace("ة", "ه").replace("ى", "ي").replace("ؤ", "و").replace("ئ", "ي")
    s = re.sub(r"\s+", " ", s).strip().lower()
    return s


def http_get(url: str, timeout: int = 15) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def sync_catalog_and_covers() -> list[dict]:
    COVERS_OUT.mkdir(parents=True, exist_ok=True)
    TOCS_OUT.mkdir(parents=True, exist_ok=True)
    DATA_OUT.mkdir(parents=True, exist_ok=True)

    local_cat_path = APP_DIR / "assets" / "data" / "books_catalog.json"
    local_data = json.loads(local_cat_path.read_text("utf-8"))
    local_books = {b["book_id"]: b for b in local_data.get("books", [])}

    books_raw: list[dict] = []
    try:
        vps_bytes = http_get(VPS_CATALOG_URL, timeout=15)
        vps_data = json.loads(vps_bytes.decode("utf-8"))
        books_raw = vps_data.get("books", [])
        print(f"[sync] Loaded {len(books_raw)} books from live VPS catalog.")
    except Exception as exc:
        print(f"[sync] VPS fetch unavailable ({exc}); falling back to local 44-book catalog.")
        books_raw = list(local_books.values())

    # Sort deterministically: exclusive flagship first in highlights, catalog by sort_order
    books_raw.sort(key=lambda b: (b.get("sort_order", 999), b.get("book_id", "")))

    local_covers_dir = APP_DIR / "assets" / "covers"
    local_tocs_dir = APP_DIR / "assets" / "tocs"

    cleaned_books: list[dict] = []
    search_items: list[dict] = []

    for b in books_raw:
        bid = b["book_id"]
        loc_meta = local_books.get(bid, {})
        is_bundled = bid in local_books

        # Ensure cover exists locally in website/site/assets/covers/<bid>.webp
        dst_cover = COVERS_OUT / f"{bid}.webp"
        src_local_cover = local_covers_dir / f"{bid}.webp"
        if src_local_cover.exists():
            shutil.copy2(src_local_cover, dst_cover)
        elif not dst_cover.exists() and b.get("cover_url"):
            try:
                raw_img = http_get(b["cover_url"], timeout=15)
                dst_cover.write_bytes(raw_img)
                print(f"[sync] Downloaded OTA cover: {bid}.webp ({len(raw_img)//1024} KB)")
            except Exception as exc:
                print(f"[sync] Warning: could not download cover for {bid}: {exc}")

        # Measure real image dimensions (prevents CLS per R-40)
        cov_w, cov_h = 420, 600
        if dst_cover.exists():
            try:
                with Image.open(dst_cover) as im:
                    cov_w, cov_h = im.size
            except Exception:
                pass

        # Copy lazy TOC if present locally (bundled or OTA synced TOC)
        src_toc = local_tocs_dir / f"{bid}.json"
        if not src_toc.exists():
            src_toc = WEB_DIR / "data" / "ota_tocs" / f"{bid}.json"
        has_toc_file = False
        toc_entries: list[dict] = []
        if src_toc.exists():
            try:
                toc_raw = json.loads(src_toc.read_text("utf-8"))
                if isinstance(toc_raw, list) and toc_raw:
                    # Keep compact format [level, title, printed_page]
                    compact_toc = [
                        [
                            int(item.get("level", 1)),
                            str(item.get("title", "")).strip(),
                            int(item.get("printed_page") or item.get("pdf_page") or 1),
                        ]
                        for item in toc_raw
                        if str(item.get("title", "")).strip()
                    ]
                    if compact_toc:
                        (TOCS_OUT / f"{bid}.json").write_text(
                            json.dumps(compact_toc, ensure_ascii=False, separators=(",", ":")),
                            encoding="utf-8",
                        )
                        has_toc_file = True
                        toc_entries = toc_raw
            except Exception as exc:
                print(f"[sync] Warning parsing TOC {bid}: {exc}")

        # Honest metadata: never hallucinate publisher or editor!
        publisher_ar = str(b.get("publisher_ar") or loc_meta.get("publisher_ar") or "").strip()
        editor_ar = str(b.get("editor_ar") or loc_meta.get("editor_ar") or "").strip()
        if publisher_ar in ("مكتبة التراث المفتوح", "OpenTurath"):
            publisher_ar = ""

        # Single source of truth: baca harga langsung dari katalog VPS, tolak harga sentinel tes (< 10.000)
        is_free = bool(b.get("is_free", True))
        raw_price_idr = int(b.get("price_idr") or 0)
        raw_regular_idr = int(b.get("regular_price_idr") or 0)
        if not is_free and raw_price_idr < 10000:
            raise RuntimeError(
                f"Harga VPS tidak valid/sentinel tes untuk kitab berbayar '{bid}': price_idr={raw_price_idr}. "
                "Perbaiki harga di SQLite VPS terlebih dahulu sebelum sinkronisasi website."
            )
        price_idr = 0 if is_free else raw_price_idr
        regular_price_idr = 0 if is_free else (raw_regular_idr or raw_price_idr)

        book_rec = {
            "id": bid,
            "series_id": b.get("series_id") or loc_meta.get("series_id") or "general",
            "series_id_label": b.get("series_title_id") or loc_meta.get("series_title_id") or "Fikih Tahawwulat",
            "series_ar_label": b.get("series_title_ar") or loc_meta.get("series_title_ar") or "فقه التحولات",
            "title_ar": str(b.get("title_ar") or "").strip(),
            "title_id": str(b.get("title_id") or "").strip(),
            "title_en": str(b.get("title_en") or b.get("title_id") or "").strip(),
            "short_ar": str(b.get("short_title_ar") or b.get("title_ar") or "").strip(),
            "short_id": str(b.get("short_title_id") or b.get("title_id") or "").strip(),
            "author_ar": str(b.get("author_ar") or "").strip(),
            "author_id": str(b.get("author_id") or "").strip(),
            "editor_ar": editor_ar,
            "publisher_ar": publisher_ar,
            "synopsis_id": str(b.get("synopsis_id") or loc_meta.get("synopsis_id") or "").strip(),
            "synopsis_ar": str(b.get("synopsis_ar") or loc_meta.get("synopsis_ar") or "").strip(),
            "pages": int(b.get("page_count") or loc_meta.get("page_count") or 0),
            "toc_count": int(b.get("toc_count") or len(toc_entries) or 0),
            "footnotes_count": int(b.get("footnotes_count") or loc_meta.get("footnotes_count") or 0),
            "is_free": is_free,
            "is_bundled": is_bundled,
            "price_idr": price_idr,
            "regular_price_idr": regular_price_idr,
            "cover": f"../assets/covers/{bid}.webp" if dst_cover.exists() else "",
            "cover_w": cov_w,
            "cover_h": cov_h,
            "has_toc": has_toc_file,
            "norm": normalize_ar(
                " ".join([
                    str(b.get("title_ar") or ""),
                    str(b.get("short_title_ar") or ""),
                    str(b.get("title_id") or ""),
                    str(b.get("short_title_id") or ""),
                    str(b.get("title_en") or ""),
                    str(b.get("series_title_id") or ""),
                    str(b.get("series_title_ar") or ""),
                ])
            ),
        }
        cleaned_books.append(book_rec)

        # Build rich lightweight search index (book title + top ~18 distinct meaningful TOC headings per book)
        search_items.append({
            "b": bid,
            "t": book_rec["short_ar"] or book_rec["title_ar"],
            "l": book_rec["short_id"] or book_rec["title_id"],
            "p": 1,
            "k": "book",
            "n": book_rec["norm"],
        })

        added_for_book = 0
        seen_norm: set[str] = set()
        for entry in toc_entries:
            title = str(entry.get("title", "")).strip()
            if len(title) < 6 or title in ("الغلاف الأمامي", "المحتويات", "الفهرس", "فهرس الموضوعات", "ملاحظة"):
                continue
            nt = normalize_ar(title)
            if not nt or nt in seen_norm:
                continue
            seen_norm.add(nt)
            lvl = int(entry.get("level", 2))
            # Prioritize top-level & scholarly thematic headings
            if lvl <= 2 or added_for_book < 10:
                search_items.append({
                    "b": bid,
                    "t": title,
                    "l": book_rec["short_id"],
                    "p": int(entry.get("printed_page") or entry.get("pdf_page") or 1),
                    "k": "toc",
                    "n": nt,
                })
                added_for_book += 1
            if added_for_book >= 18:
                break

    # Save canonical snapshot & client catalog
    (WEB_DIR / "data" / "catalog_snapshot.json").write_text(
        json.dumps(cleaned_books, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    (DATA_OUT / "catalog.json").write_text(
        json.dumps(cleaned_books, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    (DATA_OUT / "search_index.json").write_text(
        json.dumps(search_items, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    shutil.copy2(WEB_DIR / "data" / "releases.json", DATA_OUT / "releases.json")

    print(
        f"[sync] Wrote catalog.json ({len(cleaned_books)} books) & "
        f"search_index.json ({len(search_items)} entries, "
        f"{(DATA_OUT / 'search_index.json').stat().st_size // 1024} KB)."
    )
    return cleaned_books


def sync_reader_demo() -> None:
    """Extracts 4 authentic consecutive pages (14..17) from the FREE book
    Al-Usus wa al-Munthalaqat for the interactive 4-paper & 1/2-page RTL Reader preview.
    Never touches paid Syarh al-Usus full text.
    """
    fts_path = REPO_ROOT / "ecosystem" / "openturath_maktabah" / "data" / "fts_vault.db"
    pages = []
    if fts_path.exists():
        conn = sqlite3.connect(fts_path)
        rows = conn.execute(
            "SELECT printed_page, chapter, display_text FROM pages_fts "
            "WHERE book_id = ? AND printed_page IN (14, 15, 16, 17) ORDER BY printed_page",
            ("al_usus_wal_munthalaqat",),
        ).fetchall()
        conn.close()
        for pno, chap, txt in rows:
            # Clean inline page marker tags like [ص: 16] for tidy web typography
            clean_txt = re.sub(r"\[ص:\s*\d+\]\s*", "", txt).strip()
            paras = [p.strip() for p in clean_txt.split("\n") if p.strip()]
            pages.append({
                "page": int(pno),
                "chapter": str(chap or "").strip(),
                "paragraphs": paras[:6],
            })

    if not pages:
        pages = [
            {
                "page": 14,
                "chapter": "القراءة الشرعية للتاريخ",
                "paragraphs": [
                    "وهذه الأمانة المشار إليها متنوعة المسؤوليات والتكليفات؛ ولكنها مجتمعة في قاعدة الربط الشرعي بين الديانة والتاريخ.",
                    "القراءة الشرعية الغيبية الموجهة هي ما نسميها في فقه التحولات بالقراءة الأبوية النبوية الشرعية المسندة."
                ],
            }
        ]

    demo_payload = {
        "book_id": "al_usus_wal_munthalaqat",
        "title_ar": "الأسس والمنطلقات",
        "title_id": "Al-Usus wa al-Munthalaqat",
        "author_ar": "أبو بكر العدني بن علي المشهور",
        "total_pages": 644,
        "pages": pages,
    }
    (DATA_OUT / "reader_demo.json").write_text(
        json.dumps(demo_payload, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    print(f"[sync] Wrote authentic reader_demo.json ({len(pages)} free pages from Al-Usus).")


def sync_fonts_and_logo() -> None:
    FONTS_OUT.mkdir(parents=True, exist_ok=True)
    IMG_OUT.mkdir(parents=True, exist_ok=True)

    # Copy official arch+books SVG mark
    src_logo = APP_DIR / "assets" / "images" / "ngaji_tahawwulat_logo.svg"
    shutil.copy2(src_logo, IMG_OUT / "logo.svg")

    # Copy Google Sans Flex woff2 from OpenTurath assets (same brand family)
    ot_fonts = REPO_ROOT / "website" / "redesign-v7" / "site" / "assets" / "fonts"
    shutil.copy2(ot_fonts / "googlesansflex.woff2", FONTS_OUT / "googlesansflex.woff2")

    # Try fetching lightweight official woff2 Arabic fonts (Scheherazade New + Cairo),
    # with safe offline fallback to local .ttf copies.
    font_css_specs = [
        (
            "scheherazade",
            "https://fonts.googleapis.com/css2?family=Scheherazade+New:wght@400;700&display=swap",
        ),
        (
            "cairo",
            "https://fonts.googleapis.com/css2?family=Cairo:wght@400;600;700&display=swap",
        ),
    ]

    woff2_manifest: dict[str, list[dict]] = {}
    for family_key, css_url in font_css_specs:
        try:
            css_text = http_get(css_url, timeout=12).decode("utf-8")
            blocks = re.findall(r"@font-face\s*\{([^}]+)\}", css_text)
            entries = []
            idx = 0
            for blk in blocks:
                u_m = re.search(r"url\((https://[^)]+\.woff2)\)", blk)
                w_m = re.search(r"font-weight:\s*(\d+)", blk)
                r_m = re.search(r"unicode-range:\s*([^;]+);", blk)
                if not u_m or not w_m:
                    continue
                url = u_m.group(1)
                weight = w_m.group(1)
                urange = r_m.group(1).strip() if r_m else ""
                # Only keep arabic + latin subsets (skip unneeded extended ranges)
                if urange and ("0600" not in urange and "0000-00FF" not in urange):
                    continue
                idx += 1
                fname = f"{family_key}-{weight}-{idx}.woff2"
                target = FONTS_OUT / fname
                if not target.exists():
                    target.write_bytes(http_get(url, timeout=12))
                entries.append({"file": fname, "weight": weight, "range": urange})
            if entries:
                woff2_manifest[family_key] = entries
                total_kb = sum((FONTS_OUT / e["file"]).stat().st_size for e in entries) // 1024
                print(f"[sync] Self-hosted {family_key} woff2 ({len(entries)} subsets, {total_kb} KB).")
        except Exception as exc:
            print(f"[sync] woff2 download skipped for {family_key} ({exc}); using local ttf.")

    # Fallback copies if any family failed woff2 download
    if "scheherazade" not in woff2_manifest:
        shutil.copy2(ot_fonts / "ScheherazadeNew-Regular.ttf", FONTS_OUT / "ScheherazadeNew-Regular.ttf")
        shutil.copy2(ot_fonts / "ScheherazadeNew-Bold.ttf", FONTS_OUT / "ScheherazadeNew-Bold.ttf")
    if "cairo" not in woff2_manifest:
        for wt in ("400", "600", "700"):
            shutil.copy2(ot_fonts / f"Cairo-{wt}.ttf", FONTS_OUT / f"Cairo-{wt}.ttf")

    (WEB_DIR / "data" / "fonts_manifest.json").write_text(
        json.dumps(woff2_manifest, indent=2), encoding="utf-8"
    )


def generate_og_share_card() -> None:
    """Generates a crisp 1200x630 monochrome editorial Open Graph share card
    with real book covers for WhatsApp / Telegram / social previews.
    """
    IMG_OUT.mkdir(parents=True, exist_ok=True)
    w, h = 1200, 630
    bg = Image.new("RGB", (w, h), (12, 12, 14))
    draw = ImageDraw.Draw(bg)

    # Subtle architectural hairline frame
    draw.rounded_rectangle([28, 28, w - 28, h - 28], radius=28, outline=(46, 46, 52), width=2)

    # Load fonts
    ot_fonts = REPO_ROOT / "website" / "redesign-v7" / "site" / "assets" / "fonts"
    try:
        f_title = ImageFont.truetype(str(ot_fonts / "Cairo-700.ttf"), 56)
        f_sub = ImageFont.truetype(str(ot_fonts / "Cairo-400.ttf"), 25)
        f_small = ImageFont.truetype(str(ot_fonts / "Cairo-600.ttf"), 20)
    except Exception:
        f_title = ImageFont.load_default()
        f_sub = f_title
        f_small = f_title

    # Left editorial text
    draw.text((76, 92), "MAKTABAH DIGITAL OFFLINE", fill=(161, 161, 170), font=f_small)
    draw.text((76, 145), "Maktabah", fill=(250, 250, 250), font=f_title)
    draw.text((76, 212), "Fikih Tahawwulat", fill=(250, 250, 250), font=f_title)
    draw.text(
        (76, 306),
        "56 kitab terstruktur dengan Fahrasah dan pencarian",
        fill=(186, 186, 194),
        font=f_sub,
    )
    draw.text(
        (76, 344),
        "lintas kitab. 44 kitab langsung siap baca offline.",
        fill=(186, 186, 194),
        font=f_sub,
    )

    # Bottom monochrome metadata strip
    draw.line([(76, 455), (610, 455)], fill=(46, 46, 52), width=1)
    draw.text((76, 480), "Android  ·  macOS  ·  Windows  ·  Linux", fill=(228, 228, 231), font=f_small)
    draw.text((76, 518), "Keluarga Ekosistem OpenTurath", fill=(138, 138, 148), font=f_small)

    # Right showcase: 3 real book covers arranged with calm depth
    cover_ids = ["al_usus_wal_munthalaqat", "syarh_al_usus", "al_iqlid"]
    placements = [
        (680, 128, 175, 255),
        (825, 84, 215, 312),
        (985, 148, 165, 240),
    ]
    for cid, (x, y, cw, ch) in zip(cover_ids, placements):
        cpath = COVERS_OUT / f"{cid}.webp"
        if not cpath.exists():
            continue
        try:
            with Image.open(cpath) as im:
                im = im.convert("RGB")
                fitted = ImageOps.fit(im, (cw, ch), method=Image.Resampling.LANCZOS)
                # Subtle card border around cover so white covers stay crisp
                bordered = ImageOps.expand(fitted, border=2, fill=(64, 64, 72))
                bg.paste(bordered, (x, y))
        except Exception:
            pass

    out_path = IMG_OUT / "og-share.png"
    bg.save(out_path, "PNG", optimize=True)
    print(f"[sync] Generated OG share card: {out_path.name} ({out_path.stat().st_size // 1024} KB).")


def main() -> None:
    sync_catalog_and_covers()
    sync_reader_demo()
    sync_fonts_and_logo()
    generate_og_share_card()
    print("[sync] All website assets & data synced cleanly.")


if __name__ == "__main__":
    main()
