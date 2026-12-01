"""Utilitas normalisasi teks Arab, parser Markdown→Reflow AST, dan penyelarasan halaman PDF."""
from __future__ import annotations

import base64
import re
import unicodedata
from pathlib import Path
from typing import Any

import pymupdf

_ARABIC_DIACRITICS_RE = re.compile(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]")
_NON_WORD_AR_RE = re.compile(r"[^\w\u0600-\u06FF\s]")
_FOOTNOTE_DEF_RE = re.compile(r"^\[\^([^\]]+)\]:\s*(.+)$")
_FOOTNOTE_REF_RE = re.compile(r"\[\^([^\]]+)\]")
_IMAGE_RE = re.compile(r"^!\[([^\]]*)\]\(([^)]+)\)$")
_HEADING_RE = re.compile(r"^(#{1,4})\s+(.+?)\s*$")
_ARABIC_CHAR_RE = re.compile(r"[\u0600-\u06FF]")


def normalize_arabic_search(text: str) -> str:
    """Normalisasi teks Arab untuk pencarian FTS5 (bebas harakat, tatwil, variasi hamzah/ta/ya)."""
    if not text:
        return ""
    s = unicodedata.normalize("NFKC", text)
    s = _ARABIC_DIACRITICS_RE.sub("", s)
    s = (
        s.replace("\u0622", "\u0627")  # آ -> ا
        .replace("\u0623", "\u0627")  # أ -> ا
        .replace("\u0625", "\u0627")  # إ -> ا
        .replace("\u0671", "\u0627")  # ٱ -> ا
        .replace("\u0649", "\u064A")  # ى -> ي
        .replace("\u0629", "\u0647")  # ة -> ه
    )
    s = _NON_WORD_AR_RE.sub(" ", s)
    return re.sub(r"\s+", " ", s).strip().lower()


def extract_logical_pdf_page_text(page: pymupdf.Page) -> str:
    """Ekstraksi teks halaman PDF dengan NFKC + pemulihan arah visual Arab bila terbalik."""
    raw = page.get_text("text") or ""
    s = unicodedata.normalize("NFKC", raw)
    lines = []
    for line in s.splitlines():
        clean = line.strip()
        if not clean:
            continue
        # Banyak PDF Arab Dar al-Minhaj menyimpan glyph terbalik visual per baris.
        # Simpan versi normal maupun versi dibalik per kata agar FTS5 selalu cocok.
        if _ARABIC_CHAR_RE.search(clean):
            words = clean.split()
            reversed_words = " ".join(reversed(words))
            lines.append(clean if clean == reversed_words else f"{clean} {reversed_words}")
        else:
            lines.append(clean)
    return "\n".join(lines)


def parse_markdown_to_reflow_and_blocks(
    md_path: Path,
    figs_dir: Path | None = None,
) -> tuple[list[dict[str, Any]], dict[str, str], dict[str, str]]:
    """Mem-parse Markdown kitab menjadi blok terstruktur, kamus catatan kaki, dan aset gambar terkompresi."""
    raw_lines = md_path.read_text(encoding="utf-8").splitlines()

    footnotes: dict[str, str] = {}
    body_lines: list[str] = []
    current_fn_id: str | None = None

    for line in raw_lines:
        m = _FOOTNOTE_DEF_RE.match(line.strip())
        if m:
            current_fn_id = m.group(1).strip()
            footnotes[current_fn_id] = m.group(2).strip()
            continue
        if current_fn_id is not None:
            if line.strip() == "":
                current_fn_id = None
                body_lines.append("")
                continue
            if line.startswith("  ") or line.startswith("\t"):
                footnotes[current_fn_id] = f"{footnotes[current_fn_id]} {line.strip()}".strip()
                continue
            current_fn_id = None
        body_lines.append(line)

    blocks: list[dict[str, Any]] = []
    images_b64: dict[str, str] = {}
    para_buf: list[str] = []
    quote_buf: list[str] = []
    table_buf: list[str] = []

    def _flush_para() -> None:
        if not para_buf:
            return
        text = " ".join(x.strip() for x in para_buf).strip()
        para_buf.clear()
        if text:
            blocks.append(
                {
                    "type": "paragraph",
                    "text": text,
                    "fn_refs": _FOOTNOTE_REF_RE.findall(text),
                }
            )

    def _flush_quote() -> None:
        if not quote_buf:
            return
        text = "\n".join(x.lstrip("> ").strip() for x in quote_buf).strip()
        quote_buf.clear()
        if text:
            blocks.append(
                {
                    "type": "quote",
                    "text": text,
                    "fn_refs": _FOOTNOTE_REF_RE.findall(text),
                }
            )

    def _flush_table() -> None:
        if not table_buf:
            return
        rows: list[list[str]] = []
        for row_line in table_buf:
            stripped = row_line.strip().strip("|")
            cells = [c.strip() for c in stripped.split("|")]
            if all(re.fullmatch(r":?-{2,}:?", c or "---") for c in cells):
                continue
            rows.append(cells)
        table_buf.clear()
        if rows:
            flat = " ".join(" ".join(r) for r in rows)
            blocks.append({"type": "table", "rows": rows, "text": flat})

    for line in body_lines:
        stripped = line.strip()
        if not stripped or stripped == "---":
            _flush_para()
            _flush_quote()
            _flush_table()
            continue

        hm = _HEADING_RE.match(stripped)
        if hm:
            _flush_para()
            _flush_quote()
            _flush_table()
            blocks.append(
                {
                    "type": "heading",
                    "level": len(hm.group(1)),
                    "text": hm.group(2).strip(),
                }
            )
            continue

        im = _IMAGE_RE.match(stripped)
        if im:
            _flush_para()
            _flush_quote()
            _flush_table()
            alt, rel_path = im.group(1).strip(), im.group(2).strip()
            img_key = rel_path
            if figs_dir is not None:
                candidate = (md_path.parent / rel_path)
                if not candidate.exists():
                    candidate = figs_dir / Path(rel_path).name
                if candidate.exists() and img_key not in images_b64:
                    images_b64[img_key] = base64.b64encode(candidate.read_bytes()).decode("ascii")
            blocks.append({"type": "image", "alt": alt, "src": img_key, "text": alt})
            continue

        if stripped.startswith(">"):
            _flush_para()
            _flush_table()
            quote_buf.append(stripped)
            continue

        if stripped.startswith("|") and "|" in stripped[1:]:
            _flush_para()
            _flush_quote()
            table_buf.append(stripped)
            continue

        _flush_quote()
        _flush_table()
        para_buf.append(stripped)

    _flush_para()
    _flush_quote()
    _flush_table()
    return blocks, footnotes, images_b64


def build_search_and_reflow(
    *,
    doc: pymupdf.Document,
    toc_entries: list[dict[str, Any]],
    printed_page_offset: int,
    md_path: Path | None = None,
    figs_dir: Path | None = None,
) -> tuple[list[dict[str, Any]], dict[str, Any] | None]:
    """Membangun indeks teks per halaman PDF (untuk FTS5 in-memory) & Reflow AST jika MD tersedia."""
    total_pages = len(doc)
    page_chapters = [""] * (total_pages + 1)
    for entry in toc_entries:
        p = max(1, min(total_pages, int(entry["pdf_page"])))
        if not page_chapters[p] or int(entry["level"]) <= 2:
            page_chapters[p] = str(entry["title"])
    last_chap = ""
    for p in range(1, total_pages + 1):
        if page_chapters[p]:
            last_chap = page_chapters[p]
        else:
            page_chapters[p] = last_chap

    md_page_texts: dict[int, list[str]] = {p: [] for p in range(1, total_pages + 1)}
    reflow_payload: dict[str, Any] | None = None

    if md_path is not None and md_path.exists():
        blocks, footnotes, images_b64 = parse_markdown_to_reflow_and_blocks(md_path, figs_dir)
        # Selaraskan heading MD secara monoton terhadap TOC PDF
        toc_norm = [
            (normalize_arabic_search(e["title"]), int(e["pdf_page"]))
            for e in toc_entries
        ]
        toc_cursor = 0
        heading_pages: dict[int, int] = {}
        for idx, blk in enumerate(blocks):
            if blk["type"] != "heading":
                continue
            h_norm = normalize_arabic_search(blk["text"])
            if not h_norm:
                continue
            for t_i in range(toc_cursor, min(toc_cursor + 45, len(toc_norm))):
                t_norm, t_page = toc_norm[t_i]
                if t_norm and (h_norm == t_norm or h_norm in t_norm or t_norm in h_norm):
                    heading_pages[idx] = t_page
                    toc_cursor = t_i + 1
                    break

        # Tetapkan pdf_page ke setiap blok lewat interpolasi karakter antar anchor heading
        anchors = sorted(heading_pages.items())
        if not anchors:
            anchors = [(0, 1 + printed_page_offset)]
        anchor_pos = 0
        for idx, blk in enumerate(blocks):
            while anchor_pos + 1 < len(anchors) and idx >= anchors[anchor_pos + 1][0]:
                anchor_pos += 1
            start_idx, start_page = anchors[anchor_pos]
            if anchor_pos + 1 < len(anchors):
                end_idx, end_page = anchors[anchor_pos + 1]
                span_blocks = max(1, end_idx - start_idx)
                ratio = max(0.0, min(1.0, (idx - start_idx) / span_blocks))
                est_page = int(round(start_page + ratio * max(0, end_page - start_page)))
            else:
                est_page = start_page
            est_page = max(1, min(total_pages, est_page))
            blk["pdf_page"] = est_page
            blk["printed_page"] = max(1, est_page - printed_page_offset)
            text_val = str(blk.get("text") or "").strip()
            if text_val:
                md_page_texts[est_page].append(text_val)

        # Bagi teks catatan kaki ke halaman perkiraan kemunculannya
        fn_pages: dict[str, int] = {}
        for blk in blocks:
            for ref in blk.get("fn_refs", []):
                fn_pages.setdefault(ref, int(blk["pdf_page"]))
        for fn_id, fn_text in footnotes.items():
            p = fn_pages.get(fn_id)
            if p:
                md_page_texts[p].append(fn_text)

        reflow_payload = {
            "blocks": blocks,
            "footnotes": footnotes,
            "images": images_b64,
        }

    search_pages: list[dict[str, Any]] = []
    for pdf_page in range(1, total_pages + 1):
        md_chunk = "\n".join(md_page_texts.get(pdf_page, [])).strip()
        if md_chunk:
            display_text = md_chunk
            norm_text = normalize_arabic_search(md_chunk)
        else:
            raw_logical = extract_logical_pdf_page_text(doc[pdf_page - 1])
            display_text = raw_logical
            norm_text = normalize_arabic_search(raw_logical)
        if not norm_text:
            continue
        printed_page = max(1, pdf_page - printed_page_offset) if pdf_page > printed_page_offset else pdf_page
        search_pages.append(
            {
                "pdf_page": pdf_page,
                "printed_page": printed_page,
                "chapter": page_chapters[pdf_page],
                "display_text": display_text,
                "norm_text": norm_text,
            }
        )

    return search_pages, reflow_payload
