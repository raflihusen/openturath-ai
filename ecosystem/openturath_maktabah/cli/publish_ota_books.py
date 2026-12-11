#!/usr/bin/env python3
"""
Pengemas & Pemublikasi Kitab Tambahan OTA (On-Demand) untuk Maktabah Fikih Tahawwulat.

Mengemas kitab dari `/Users/apple/Documents/KITAB TAHAWWULAT/KITAB TAHAWWULAT TERUPDATE`
(beserta korpus Word opsional dari `katalog_master_kitab.json`) menjadi:
  - `<book_id>_v2.otbook` (terenkripsi AES-256-GCM + TOC + Blinded SSE/KWIC)
  - `<book_id>_v2_cover.webp` (sampul 720x1080 tajam dari halaman 1 PDF)
  - `<book_id>_v2_toc.json` (Fahrasah terverifikasi)
  - `<book_id>_v2_fts.json` (baris teks bersih untuk `fts_vault.db` VPS)
  - `<book_id>_v2_meta.json` (metadata lengkap + `cek_b64` sementara untuk dibungkus KEK produksi VPS)

Penggunaan:
  MAKTABAH_ENV=development PYTHONPATH=. uv run python cli/publish_ota_books.py
"""
from __future__ import annotations

import base64
import json
import secrets
from pathlib import Path
from typing import Any

import pymupdf

from app.arabic_text import normalize_arabic_search
from app.docx_corpus import (
    build_clean_word_search_pages,
    detect_printed_page_offset,
    extract_verified_toc,
    parse_word_pages,
    read_docx_paragraphs,
)
from app.otbook_crypto import (
    OTBOOK_V2,
    build_kwic_shards_payload,
    build_otbook_container,
    build_sse_payload,
)
from cli.pack_all_tahawwulat import (
    AUTHOR_AR_DEFAULT,
    AUTHOR_ID_DEFAULT,
    build_cover_assets,
)

MASTER_JSON = Path("/Users/apple/Documents/KITAB TAHAWWULAT/katalog_master_kitab.json")
PDF_DIR = Path("/Users/apple/Documents/KITAB TAHAWWULAT/KITAB TAHAWWULAT TERUPDATE")
OUT_STORAGE = Path("/Users/apple/Downloads/ramadhan/ecosystem/openturath_maktabah/storage/books")

# 12 Kitab Prosa Utama Batch OTA Pertama (Fikih Tahawwulat, Tafsir, Ahlul Bait, Dakwah & Suluk)
OTA_BOOK_SPECS: list[dict[str, Any]] = [
    {
        "book_id": "khuruj_min_al_dairah",
        "series_id": "ummahat_tahawwulat",
        "series_title_id": "Induk Fikih Tahawwulat",
        "series_title_ar": "أمهات فقه التحولات",
        "title_ar": "الخروج من الدائرة الحمراء",
        "title_id": "Al-Khuruj min ad-Da'irah al-Hamra'",
        "title_en": "Exiting the Red Circle",
        "sort_order": 45,
    },
    {
        "book_id": "usul_al_din",
        "series_id": "ummahat_tahawwulat",
        "series_title_id": "Induk Fikih Tahawwulat",
        "series_title_ar": "أمهات فقه التحولات",
        "title_ar": "أصول الدين الأربعة بين الثوابت والمتغيرات",
        "title_id": "Ushul ad-Din al-Arba'ah",
        "title_en": "The Four Foundations of Religion",
        "sort_order": 46,
    },
    {
        "book_id": "tafsir_surat_alkahf",
        "series_id": "tafsir_tahawwuli",
        "series_title_id": "Tafsir & Ahlul Bait",
        "series_title_ar": "التفسير ودراسات أهل البيت",
        "title_ar": "تفسير سورة الكهف على ضوء فقه التحولات",
        "title_id": "Tafsir Surat al-Kahfi (Fikih Tahawwulat)",
        "title_en": "Tafsir of Surah al-Kahf in Light of Fiqh al-Tahawwulat",
        "sort_order": 47,
    },
    {
        "book_id": "lamaat",
        "series_id": "ummahat_tahawwulat",
        "series_title_id": "Induk Fikih Tahawwulat",
        "series_title_ar": "أمهات فقه التحولات",
        "title_ar": "لمعات عن إيضاح مفهوم المتغيرات والمستجدات",
        "title_id": "Lama'at fi Fiqh al-Tahawwulat",
        "title_en": "Glimpses on Variables in Fiqh al-Tahawwulat",
        "sort_order": 48,
    },
    {
        "book_id": "ighathat_al_sarikh",
        "series_id": "ummahat_tahawwulat",
        "series_title_id": "Induk Fikih Tahawwulat",
        "series_title_ar": "أمهات فقه التحولات",
        "title_ar": "إغاثة الصريخ للربط بين الديانة والتاريخ",
        "title_id": "Ighatsah ash-Sharikh",
        "title_en": "Aid for the Seeker: Linking Religion and History",
        "sort_order": 49,
    },
    {
        "book_id": "nubdhat_al_nubdha",
        "series_id": "ummahat_tahawwulat",
        "series_title_id": "Induk Fikih Tahawwulat",
        "series_title_ar": "أمهات فقه التحولات",
        "title_ar": "نبذة النبذة لطلاب جيل السلامة",
        "title_id": "Nubdzah an-Nubdzah",
        "title_en": "Essence of an-Nubdzah for Jil as-Salamah",
        "sort_order": 50,
    },
    {
        "book_id": "brief",
        "series_id": "ummahat_tahawwulat",
        "series_title_id": "Induk Fikih Tahawwulat",
        "series_title_ar": "أمهات فقه التحولات",
        "title_ar": "نبذة تعريفية عن فقه التحولات",
        "title_id": "Nubdzah Ta'rifiyyah 'an Fiqh al-Tahawwulat",
        "title_en": "Brief Introduction to Fiqh al-Tahawwulat",
        "sort_order": 51,
    },
    {
        "book_id": "hamsheaat",
        "series_id": "ummahat_tahawwulat",
        "series_title_id": "Induk Fikih Tahawwulat",
        "series_title_ar": "أمهات فقه التحولات",
        "title_ar": "هامشتات حول فقه التحولات",
        "title_id": "Hamisyat haula Fiqh al-Tahawwulat",
        "title_en": "Marginalia on Fiqh al-Tahawwulat",
        "sort_order": 52,
    },
    {
        "book_id": "ahl_albayt_alnabawi",
        "series_id": "tafsir_tahawwuli",
        "series_title_id": "Tafsir & Ahlul Bait",
        "series_title_ar": "التفسير ودراسات أهل البيت",
        "title_ar": "أهل البيت النبوي",
        "title_id": "Ahlul Bait an-Nabawi",
        "title_en": "The Prophetic Household (Ahl al-Bayt)",
        "sort_order": 53,
    },
    {
        "book_id": "tawdih_almaalim",
        "series_id": "tafsir_tahawwuli",
        "series_title_id": "Tafsir & Ahlul Bait",
        "series_title_ar": "التفسير ودراسات أهل البيت",
        "title_ar": "توضيح المعالم لما اشتبه فيه الفهم على ابن العالم",
        "title_id": "Taudhih al-Ma'alim",
        "title_en": "Clarifying the Landmarks of Understanding",
        "sort_order": 54,
    },
    {
        "book_id": "fiqh_al_dawah_al_muasira",
        "series_id": "dakwah_tarbiyah",
        "series_title_id": "Dakwah, Tarbiyah & Suluk",
        "series_title_ar": "فقه الدعوة والتربية والسلوك",
        "title_ar": "فقه الدعوة في المرحلة المعاصرة",
        "title_id": "Fiqh ad-Da'wah fi al-Marhalah al-Mu'ashirah",
        "title_en": "Jurisprudence of Da'wah in the Contemporary Era",
        "sort_order": 55,
    },
    {
        "book_id": "siyaha_nafsiyah",
        "series_id": "dakwah_tarbiyah",
        "series_title_id": "Dakwah, Tarbiyah & Suluk",
        "series_title_ar": "فقه الدعوة والتربية والسلوك",
        "title_ar": "سياحة نفسية في رحاب الإمام الغزالي",
        "title_id": "Siyahah Nafsiyyah fi Rihab al-Imam al-Ghazali",
        "title_en": "A Spiritual Journey with Imam al-Ghazali",
        "sort_order": 56,
    },
]


def _extract_pdf_fallback_pages(doc: pymupdf.Document) -> tuple[dict[int, list[str]], int]:
    pages: dict[int, list[str]] = {}
    for idx in range(len(doc)):
        txt = (doc[idx].get_text("text") or "").strip()
        if txt:
            lines = [ln.strip() for ln in txt.splitlines() if ln.strip()]
            if lines:
                pages[idx + 1] = lines
    return pages, len(doc)


def main() -> None:
    master_raw = json.loads(MASTER_JSON.read_text(encoding="utf-8"))
    master_list = master_raw if isinstance(master_raw, list) else master_raw.get("books", [])
    master_by_slug = {b["slug"]: b for b in master_list if isinstance(b, dict) and "slug" in b}

    summary: list[dict[str, Any]] = []
    book_version = 2

    for spec in OTA_BOOK_SPECS:
        bid = spec["book_id"]
        m = master_by_slug.get(bid, {})
        pdf_path = PDF_DIR / f"{bid}.pdf"
        if not pdf_path.exists():
            print(f"[SKIP] PDF tidak ditemukan: {pdf_path}")
            continue

        word_path_raw = str(m.get("word_backend_path") or "").strip()
        docx_path = Path(word_path_raw) if word_path_raw and Path(word_path_raw).exists() else None

        out_dir = OUT_STORAGE / bid
        out_dir.mkdir(parents=True, exist_ok=True)

        doc = pymupdf.open(str(pdf_path))
        try:
            page_count = len(doc)
            if docx_path is not None:
                docx_paras = read_docx_paragraphs(docx_path)
                word_pages, w_max = parse_word_pages(docx_path, None, book_title_ar=spec["title_ar"])
                printed_offset = detect_printed_page_offset(doc, w_max)
            else:
                docx_paras = []
                word_pages, w_max = _extract_pdf_fallback_pages(doc)
                printed_offset = 0

            toc_entries, toc_src = extract_verified_toc(
                doc=doc,
                pdf_path=pdf_path,
                docx_paras=docx_paras,
                word_pages=word_pages,
                txt_fallback_path=None,
                printed_offset=printed_offset,
                book_title_ar=spec["title_ar"],
            )

            cover_file, _ = build_cover_assets(
                doc=doc,
                book_id=bid,
                version=book_version,
                out_dir=out_dir,
                flutter_cover_dir=None,  # OTA: tidak menambah ukuran bundel APK/DMG
            )

            search_pages = build_clean_word_search_pages(
                word_pages=word_pages,
                toc_entries=toc_entries,
                total_pdf_pages=page_count,
                printed_offset=printed_offset,
            )
            # Pastikan setiap halaman teks terindeks bila build_clean_word_search_pages kosong
            if not search_pages:
                for idx in range(page_count):
                    body = (doc[idx].get_text("text") or "").strip()
                    norm = normalize_arabic_search(body)
                    if body and norm:
                        search_pages.append({
                            "pdf_page": idx + 1,
                            "printed_page": idx + 1,
                            "chapter": toc_entries[0]["title"] if toc_entries else spec["title_ar"],
                            "display_text": body,
                            "norm_text": norm,
                        })
        finally:
            doc.close()

        cek = secrets.token_bytes(32)
        sse_payload = build_sse_payload(
            cek=cek,
            book_id=bid,
            book_version=book_version,
            search_pages=search_pages,
            toc_entries=toc_entries,
        )
        kwic_payload = build_kwic_shards_payload(
            cek=cek,
            book_id=bid,
            book_version=book_version,
            search_pages=search_pages,
        )
        pdf_bytes = pdf_path.read_bytes()
        pkg = build_otbook_container(
            book_id=bid,
            book_version=book_version,
            cek=cek,
            pdf_bytes=pdf_bytes,
            page_count=page_count,
            printed_page_offset=printed_offset,
            toc_entries=toc_entries,
            search_pages=None,
            reflow_payload=None,
            sse_payload=sse_payload,
            kwic_payload=kwic_payload,
            container_version=OTBOOK_V2,
        )

        otb_file = out_dir / f"{bid}_v{book_version}.otbook"
        otb_file.write_bytes(pkg.otbook_bytes)
        toc_file = out_dir / f"{bid}_v{book_version}_toc.json"
        toc_file.write_text(json.dumps(toc_entries, ensure_ascii=False, indent=2), encoding="utf-8")
        fts_file = out_dir / f"{bid}_v{book_version}_fts.json"
        fts_file.write_text(json.dumps(search_pages, ensure_ascii=False), encoding="utf-8")

        synopsis_id = str(m.get("summary_id") or "").strip() or (
            f"Karya ilmiah Al-Habib Abu Bakr al-'Adni ibn 'Ali al-Masyhur dalam seri {spec['series_title_id']}."
        )
        synopsis_ar = f"{spec['title_ar']} — من مؤلفات الحبيب أبي بكر العدني بن علي المشهور."

        meta = {
            "book_id": bid,
            "book_version": book_version,
            "series_id": spec["series_id"],
            "series_title_id": spec["series_title_id"],
            "series_title_ar": spec["series_title_ar"],
            "title_ar": spec["title_ar"],
            "title_id": spec["title_id"],
            "title_en": spec["title_en"],
            "author_ar": AUTHOR_AR_DEFAULT,
            "author_id": AUTHOR_ID_DEFAULT,
            "editor_ar": "",
            "publisher_ar": "",
            "language": "ar",
            "synopsis_ar": synopsis_ar,
            "synopsis_id": synopsis_id,
            "page_count": page_count,
            "printed_page_offset": printed_offset,
            "sample_pages": min(page_count, 30),
            "dimensions_cm": "15 × 21 cm",
            "lessons_count": 0,
            "footnotes_count": 0,
            "toc_count": len(toc_entries),
            "has_reflow": False,
            "is_free": True,
            "is_published": True,
            "price_idr": 0,
            "regular_price_idr": 0,
            "price_usd": 0.0,
            "otbook_object_key": f"{bid}/{otb_file.name}",
            "otbook_size": pkg.file_size,
            "otbook_sha256": pkg.sha256_hex,
            "sample_object_key": "",
            "cover_object_key": f"{bid}/{cover_file.name}",
            "cek_b64": base64.urlsafe_b64encode(cek).decode("ascii").rstrip("="),
            "sort_order": spec["sort_order"],
        }
        (out_dir / f"{bid}_v{book_version}_ota_meta.json").write_text(
            json.dumps(meta, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )
        summary.append(meta)
        print(
            f"  [{spec['sort_order']:02d}] {bid:26s} | pdf={page_count:3d}p | toc={len(toc_entries):3d} ({toc_src:15s}) "
            f"| fts={len(search_pages):3d}p | size={pkg.file_size / 1024 / 1024:.2f} MB",
            flush=True,
        )

    manifest_out = OUT_STORAGE / "_ota_batch_manifest.json"
    manifest_out.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\nSelesai mengemas {len(summary)} kitab OTA baru -> {manifest_out}")


if __name__ == "__main__":
    main()
