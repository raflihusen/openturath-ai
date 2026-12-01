"""CLI pack_book: mengemas kitab PDF (+ opsional Markdown & sampul) ke paket `.otbook` v1.

Contoh pemakaian:
  uv run python -m cli.pack_book \
    --pdf "/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/شرح_الأسس_والمنطلقات_كامل_مع_الغلاف.pdf" \
    --markdown "/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/شرح_الأسس_والمنطلقات_محقق.md" \
    --figs-dir "/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/figs" \
    --cover "/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/غلاف_أمامي_شرح_الأسس_والمنطلقات_300DPI.png" \
    --book-id syarh_al_usus \
    --version 1 \
    --printed-offset 1 \
    --sample-pages 30 \
    --out-dir storage/books/syarh_al_usus
"""
from __future__ import annotations

import argparse
import json
import secrets
from pathlib import Path
from typing import Any

import pymupdf
from PIL import Image

from app.arabic_text import build_search_and_reflow
from app.otbook_crypto import b64u_encode, build_otbook_container


def extract_toc_entries(doc: pymupdf.Document, printed_page_offset: int) -> list[dict[str, Any]]:
    raw_toc = doc.get_toc(simple=True)
    entries: list[dict[str, Any]] = []
    total = len(doc)
    for idx, row in enumerate(raw_toc):
        level, title, page = int(row[0]), str(row[1]).strip(), int(row[2])
        pdf_page = max(1, min(total, page))
        printed_page = max(1, pdf_page - printed_page_offset) if pdf_page > printed_page_offset else pdf_page
        entries.append(
            {
                "id": idx + 1,
                "level": level,
                "title": title,
                "pdf_page": pdf_page,
                "printed_page": printed_page,
            }
        )
    return entries


def build_sample_pdf(doc: pymupdf.Document, sample_pages: int, out_path: Path) -> int:
    count = max(1, min(len(doc), sample_pages))
    sample_doc = pymupdf.open()
    sample_doc.insert_pdf(doc, from_page=0, to_page=count - 1)
    # Pertahankan TOC yang jatuh di dalam rentang sampel saja
    toc = [row for row in doc.get_toc(simple=True) if int(row[2]) <= count]
    if toc:
        sample_doc.set_toc(toc)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sample_doc.save(str(out_path), deflate=True, garbage=4)
    sample_doc.close()
    return count


def build_cover_thumbnail(doc: pymupdf.Document, cover_path: Path | None, out_path: Path) -> Path:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if cover_path is not None and cover_path.exists():
        img = Image.open(cover_path).convert("RGB")
    else:
        pix = doc[0].get_pixmap(dpi=150)
        img = Image.frombytes("RGB", [pix.width, pix.height], pix.samples)
    img.thumbnail((720, 1080), Image.Resampling.LANCZOS)
    img.save(str(out_path), format="WEBP", quality=86, method=6)
    return out_path


def package_book(
    *,
    pdf_path: Path,
    out_dir: Path,
    book_id: str,
    version: int = 1,
    printed_offset: int = 0,
    sample_pages: int = 30,
    markdown_path: Path | None = None,
    figs_dir: Path | None = None,
    cover_path: Path | None = None,
    cek: bytes | None = None,
) -> dict[str, Any]:
    out_dir.mkdir(parents=True, exist_ok=True)
    doc = pymupdf.open(str(pdf_path))
    try:
        page_count = len(doc)
        toc_entries = extract_toc_entries(doc, printed_offset)
        search_pages, reflow_payload = build_search_and_reflow(
            doc=doc,
            toc_entries=toc_entries,
            printed_page_offset=printed_offset,
            md_path=markdown_path,
            figs_dir=figs_dir,
        )

        sample_file = out_dir / f"{book_id}_v{version}_sample.pdf"
        actual_sample_pages = build_sample_pdf(doc, sample_pages, sample_file)

        cover_file = out_dir / f"{book_id}_v{version}_cover.webp"
        build_cover_thumbnail(doc, cover_path, cover_file)
    finally:
        doc.close()

    toc_file = out_dir / f"{book_id}_v{version}_toc.json"
    toc_file.write_text(json.dumps(toc_entries, ensure_ascii=False, indent=2), encoding="utf-8")

    pdf_bytes = pdf_path.read_bytes()
    book_cek = cek or secrets.token_bytes(32)
    pkg = build_otbook_container(
        book_id=book_id,
        book_version=version,
        cek=book_cek,
        pdf_bytes=pdf_bytes,
        page_count=page_count,
        printed_page_offset=printed_offset,
        toc_entries=toc_entries,
        search_pages=search_pages,
        reflow_payload=reflow_payload,
    )

    otbook_file = out_dir / f"{book_id}_v{version}.otbook"
    otbook_file.write_bytes(pkg.otbook_bytes)

    manifest = {
        "book_id": book_id,
        "book_version": version,
        "page_count": page_count,
        "printed_page_offset": printed_offset,
        "sample_pages": actual_sample_pages,
        "toc_count": len(toc_entries),
        "search_pages_count": len(search_pages),
        "has_reflow": reflow_payload is not None,
        "otbook_filename": otbook_file.name,
        "otbook_size": pkg.file_size,
        "otbook_sha256": pkg.sha256_hex,
        "original_pdf_size": pkg.original_pdf_size,
        "total_chunks": pkg.total_chunks,
        "sample_filename": sample_file.name,
        "cover_filename": cover_file.name,
        "cek_b64": b64u_encode(book_cek),
    }
    manifest_file = out_dir / f"{book_id}_v{version}_manifest.secret.json"
    manifest_file.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description="Pack kitab PDF ke kontainer terenkripsi .otbook v1")
    parser.add_argument("--pdf", required=True, type=Path)
    parser.add_argument("--markdown", type=Path, default=None)
    parser.add_argument("--figs-dir", type=Path, default=None)
    parser.add_argument("--cover", type=Path, default=None)
    parser.add_argument("--book-id", required=True)
    parser.add_argument("--version", type=int, default=1)
    parser.add_argument("--printed-offset", type=int, default=0)
    parser.add_argument("--sample-pages", type=int, default=30)
    parser.add_argument("--out-dir", required=True, type=Path)
    args = parser.parse_args()

    manifest = package_book(
        pdf_path=args.pdf,
        out_dir=args.out_dir,
        book_id=args.book_id,
        version=args.version,
        printed_offset=args.printed_offset,
        sample_pages=args.sample_pages,
        markdown_path=args.markdown,
        figs_dir=args.figs_dir,
        cover_path=args.cover,
    )
    safe_summary = {k: v for k, v in manifest.items() if k != "cek_b64"}
    print(json.dumps(safe_summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
