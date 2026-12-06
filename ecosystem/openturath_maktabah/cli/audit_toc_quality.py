"""Audit otomatis kualitas Daftar Isi (TOC) seluruh 44 Kitab Fikih Tahawwulat."""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

import pymupdf

from app.docx_corpus import (
    detect_printed_page_offset,
    extract_verified_toc,
    is_running_header_noise,
    parse_word_pages,
    read_docx_paragraphs,
)
from cli.pack_all_tahawwulat import CATALOG_SPECS, WORD_ROOT, _resolve_best_pdf, _resolve_existing

_FORBIDDEN_SUBSTRINGS = (
    "نسخة تحت التعديل",
    "النسخة تحت التعديل",
    "نسخة قيد",
    "@",
    "http",
    "www.",
)


def check_entries(book_id: str, entries: list[dict[str, Any]], title_ar: str, *, allow_long_outline: bool = False) -> list[str]:
    issues: list[str] = []
    if not entries:
        return ["empty TOC"]
    if len(entries) < 3:
        issues.append(f"too few entries ({len(entries)})")

    pages = [int(e.get("pdf_page", 0)) for e in entries]
    if any(p <= 0 for p in pages):
        issues.append("non-positive pdf_page")
    if any(pages[i] > pages[i + 1] for i in range(len(pages) - 1)):
        issues.append("out_of_order pdf_page")

    for idx, e in enumerate(entries):
        title = str(e.get("title", "")).strip()
        if not title:
            issues.append(f"entry #{idx} empty title")
            continue
        if is_running_header_noise(title, title_ar):
            issues.append(f"running header leaked: {title[:45]}")
        for bad in _FORBIDDEN_SUBSTRINGS:
            if bad in title.lower():
                issues.append(f"forbidden token '{bad}': {title[:45]}")
        if not allow_long_outline and len(title) > 105:
            issues.append(f"oversized title ({len(title)} chars): {title[:50]}")
        if re.search(r"\([0-9]+\)\.?$", title):
            issues.append(f"bibliography ref suffix: {title[:45]}")
        if title.endswith("...") or title.endswith(".."):
            issues.append(f"trailing ellipsis: {title[:45]}")
    return issues


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit 44 TOC Fikih Tahawwulat")
    parser.add_argument(
        "--live-extract",
        action="store_true",
        help="Ekstrak langsung dari .docx + .pdf tanpa membaca assets/tocs/*.json",
    )
    args = parser.parse_args()

    toc_dir = Path("/Users/apple/Downloads/ramadhan/ngaji_tahawwulat/assets/tocs")
    failures = 0

    for spec in CATALOG_SPECS:
        if args.live_extract:
            docx_path = _resolve_existing(WORD_ROOT, spec.docx_rel)
            txt_path = None
            if spec.txt_rel:
                try:
                    txt_path = _resolve_existing(WORD_ROOT, spec.txt_rel)
                except FileNotFoundError:
                    txt_path = None
            pdf_path = _resolve_best_pdf(spec.pdf_candidates)
            doc = pymupdf.open(str(pdf_path))
            try:
                docx_paras = read_docx_paragraphs(docx_path)
                word_pages, w_max = parse_word_pages(docx_path, txt_path, book_title_ar=spec.title_ar)
                offset = 1 if spec.book_id == "syarh_al_usus" else detect_printed_page_offset(doc, w_max)
                entries, src = extract_verified_toc(
                    doc=doc,
                    pdf_path=pdf_path,
                    docx_paras=docx_paras,
                    word_pages=word_pages,
                    txt_fallback_path=txt_path,
                    printed_offset=offset,
                    book_title_ar=spec.title_ar,
                )
            finally:
                doc.close()
        else:
            p = toc_dir / f"{spec.book_id}.json"
            entries = json.loads(p.read_text(encoding="utf-8")) if p.exists() else []
            src = "json"

        issues = check_entries(
            spec.book_id,
            entries,
            spec.title_ar,
            allow_long_outline=(spec.book_id == "syarh_al_usus"),
        )
        status = "PASS" if not issues else f"FAIL ({len(issues)})"
        print(f"[{spec.sort_order:02d}] {spec.book_id:32} | n={len(entries):4} | src={src:15} | {status}")
        if issues:
            failures += 1
            for iss in issues[:5]:
                print(f"     - {iss}")

    print(f"\nRingkasan Audit TOC: {len(CATALOG_SPECS) - failures}/{len(CATALOG_SPECS)} lulus.")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
