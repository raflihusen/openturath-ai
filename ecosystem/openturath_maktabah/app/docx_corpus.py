"""Ekstraktor korpus Word (.docx) + PDF Fikih Tahawwulat dan pembangun TOC akurat."""
from __future__ import annotations

import json
import re
import unicodedata
import zipfile
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path
from typing import Any

import pymupdf

from app.arabic_text import normalize_arabic_search

WNS = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"

_PAGE_LINE_RE = re.compile(
    r"^(?:\*\*)?(?:##\s*)?(?:الصفحة|صفحة)\s*[:：]?\s*([0-9١٢٣٤٥٦٧٨٩٠]+)(?:\s*\*\*)?(?:\s*\(.*\))?$"
)
_INLINE_PAGE_RE = re.compile(
    r"^\[\s*(?:ص\s*[:：]|[^\]]+،\s*ص)\s*([0-9١٢٣٤٥٦٧٨٩٠]+)\s*\]\s*(.*)$"
)
_MD_HEADING_RE = re.compile(r"^(#{1,4})\s+(.+?)\s*$")
_FIHRIS_MARKER_RE = re.compile(
    r"^(?:\[\s*[^\]]{1,40}\]\s*)?(?:#+\s*)?(?:الفهرس|فهرس\s+الموضوعات|فهرس\s+الكتاب|فهرس\s+المحتويات|المحتويات)\s*$"
)
_BIBLIOGRAPHY_MARKER_RE = re.compile(
    r"(?:قائمة\s+المؤلفات|من\s+مؤلفات\s+المؤلف|من\s+آثار\s+المؤلف|كتب\s+صدرت\s+للمؤلف|إصدارات\s+(?:الدعوة|المؤلف))"
)
_FIHRIS_END_NUM_RE = re.compile(r"^(.+?)\s+([0-9١٢٣٤٥٦٧٨٩٠]{1,4})\s*$")
_FIHRIS_PREFIX_NUM_RE = re.compile(
    r"^([0-9١٢٣٤٥٦٧٨٩٠]{1,4})\s+([^\d٠-٩.\-–—)].+?)\s*$"
)
_CLASSICAL_HEADING_RE = re.compile(
    r"^(?:"
    r"بسم الله الرحمن الرحيم|المطلع\s+القرآني|المطلع\s+النبوي|المطلع\s+الأبوي|الإهداء|شاهد\s+الحال|"
    r"مقدمة(?:\s+المؤلف|\s+الكتاب|\s+الشرح|\s+التحقيق)?|المقدمة|تمهيد|التمهيد|تقديم|الباعث|"
    r"المدخل|إطلالة|الإطلالة|"
    r"(?:الباب|الفصل|المبحث|المطلب|الوقفة|المرحلة|القاعدة|الركن|الأصل|المقصد|المحور|المقال|الدرس|المسألة|التنبيه|فصل)\s+(?:الأول|الأولى|الثاني|الثانية|الثالث|الثالثة|الرابع|الرابعة|الخامس|الخامسة|السادس|السادسة|السابع|الثامن|التاسع|العاشر|[0-9١٢٣٤٥٦٧٨٩٠]+)(?:\s*[:：\-–—]\s*.{2,45})?|"
    r"الخاتمة|خاتمة(?:\s+الكتاب)?|ما\s+قبل\s+الخاتمة|ثبت\s+المراجع|المصادر\s+والمراجع|المراجع|قائمة\s+المصادر"
    r")\s*$"
)
_RUNNING_HEADER_NOISE_RE = re.compile(
    r"(?:نسخة\s+تحت\s+التعديل|النسخة\s+تحت\s+التعديل|نسخة\s+قيد\s+التعديل|نسخة\s+تجريبية)"
)

_INVALID_TOC_GENERIC = frozenset({
    "الموضوع",
    "الصفحة",
    "الموضوع الصفحة",
    "ت",
    "البيان",
    "بدون عنوان",
    "والله ولي التوفيق",
    "بسم الله الرحمن الرحيم",
    "المحتويات",
    "structured bookmarks",
    "bookmarks",
    "outline",
    "table of contents",
})
_PREPOSITION_STUBS = frozenset({"في", "من", "على", "عن", "إلى", "مع", "بين", "حول", "أو", "ثم"})
_DANGLING_END_WORDS = frozenset({
    "في", "من", "على", "عن", "إلى", "مع", "أن", "إن", "بأن", "لأن",
    "حيث", "التي", "الذي", "الذين", "وهو", "وهي", "أو", "ثم", "بل", "لكن",
})
_DATE_OR_STAMP_RE = re.compile(
    r"(?:^[0-9١٢٣٤٥٦٧٨٩٠\s\-–—/().。V]+$|"
    r"^[0-9١٢٣٤٥٦٧٨٩٠\s]*هـ\s*[-–—]\s*[0-9١٢٣٤٥٦٧٨٩٠\s]*م$|"
    r"نسخة\s+(?:قيد|تحت)|"
    r"^سلسلة\s+تأصيل|"
    r"@|http|www\.|\.com|"
    r"^(?:اسم الكتاب|اسم المؤلف|حقوق الطبع|الطبعة|قياس|رقم|\[حاشية))"
)
_NUMBERED_BIBLIO_RE = re.compile(r"^[0-9١٢٣٤٥٦٧٨٩٠]{1,3}\s*[.\-)]\s+.+\([0-9]+\)\.?$")


def arabic_digits_to_int(raw: str) -> int | None:
    norm = unicodedata.normalize("NFKC", str(raw))
    out: list[str] = []
    for ch in norm:
        if "\u0660" <= ch <= "\u0669":
            out.append(str(ord(ch) - 0x0660))
        elif "\u06F0" <= ch <= "\u06F9":
            out.append(str(ord(ch) - 0x06F0))
        elif ch.isdigit():
            out.append(ch)
    if not out:
        return None
    try:
        return int("".join(out))
    except ValueError:
        return None


def _parse_fihris_column_number(raw: str) -> int | None:
    """Mengurai nomor halaman kolom tabel Fihris, termasuk artefak OCR digit tunggal."""
    cleaned = unicodedata.normalize("NFKC", raw).strip("()[] \t.")
    if cleaned in {"。", "ه", "٥"}:
        return 5
    if cleaned in {"V", "v"}:
        return 7
    if cleaned in {"I", "l", "|"}:
        return 1
    if re.fullmatch(r"[0-9\u0660-\u0669\u06F0-\u06F9]{1,4}", cleaned):
        return arabic_digits_to_int(cleaned)
    return None


def is_running_header_noise(line: str, book_title_ar: str = "") -> bool:
    s = unicodedata.normalize("NFKC", line).strip()
    if not s:
        return False
    if len(s) <= 80 and _RUNNING_HEADER_NOISE_RE.search(s):
        return True
    if book_title_ar:
        words = [w for w in normalize_arabic_search(book_title_ar).split() if len(w) >= 2]
        prefix = " ".join(words[:2])
        if prefix and len(s) <= 55:
            norm_s = normalize_arabic_search(re.sub(r"[0-9١٢٣٤٥٦٧٨٩٠()\[\]\-–—]+", " ", s))
            if norm_s == prefix and any(ch.isdigit() or "\u0660" <= ch <= "\u0669" for ch in s):
                return True
    return False


def read_docx_paragraphs(docx_path: Path) -> list[str]:
    """Membaca paragraf non-kosong dari berkas .docx secara berurutan."""
    with zipfile.ZipFile(docx_path) as zf:
        root = ET.fromstring(zf.read("word/document.xml"))
    paras: list[str] = []
    for para in root.findall(f".//{WNS}p"):
        txt = "".join(t.text or "" for t in para.findall(f".//{WNS}t")).strip()
        if txt:
            paras.append(unicodedata.normalize("NFKC", txt))
    return paras


def _strip_repeating_page_headers(pages: dict[int, list[str]], book_title_ar: str = "") -> dict[int, list[str]]:
    """Menghapus header/footer berulang antar-halaman dari teks bersih Word."""
    boundary_counts: Counter[str] = Counter()
    for pr_pg, lines in pages.items():
        if not lines:
            continue
        samples = lines[:2] + (lines[-2:] if len(lines) > 2 else [])
        seen_pg: set[str] = set()
        for ln in samples:
            if len(ln) > 70 or is_running_header_noise(ln, book_title_ar):
                continue
            skeleton = normalize_arabic_search(re.sub(r"[0-9١٢٣٤٥٦٧٨٩٠()\[\].,،\-–—]+", " ", ln))
            if skeleton and len(skeleton) >= 4 and skeleton not in seen_pg:
                seen_pg.add(skeleton)
                boundary_counts[skeleton] += 1

    repeating = {k for k, c in boundary_counts.items() if c >= 4}
    cleaned_pages: dict[int, list[str]] = {}
    for pr_pg, lines in pages.items():
        kept: list[str] = []
        for idx, ln in enumerate(lines):
            if is_running_header_noise(ln, book_title_ar):
                continue
            if idx <= 1 or idx >= len(lines) - 2:
                skel = normalize_arabic_search(re.sub(r"[0-9١٢٣٤٥٦٧٨٩٠()\[\].,،\-–—]+", " ", ln))
                if skel in repeating and len(ln) <= 70:
                    continue
            kept.append(ln)
        if kept:
            cleaned_pages[pr_pg] = kept
    return cleaned_pages


def parse_word_pages(
    docx_path: Path,
    txt_fallback_path: Path | None = None,
    *,
    book_title_ar: str = "",
) -> tuple[dict[int, list[str]], int]:
    """Mengelompokkan teks bersih Word ke dalam nomor halaman tercetak (`1..M`)."""
    paras = read_docx_paragraphs(docx_path)
    pages: dict[int, list[str]] = {}
    current_page = 1
    page_markers_seen = 0

    for raw in paras:
        if is_running_header_noise(raw, book_title_ar):
            continue
        m_pg = _PAGE_LINE_RE.match(raw)
        if m_pg:
            num = arabic_digits_to_int(m_pg.group(1))
            if num and 1 <= num <= 2000:
                current_page = num
                page_markers_seen += 1
            continue

        m_in = _INLINE_PAGE_RE.match(raw)
        if m_in:
            num = arabic_digits_to_int(m_in.group(1))
            if num and 1 <= num <= 2000:
                current_page = num
                page_markers_seen += 1
            rest = m_in.group(2).strip()
            if rest and not is_running_header_noise(rest, book_title_ar):
                pages.setdefault(current_page, []).append(rest)
            continue

        pages.setdefault(current_page, []).append(raw)

    if page_markers_seen < 3 and txt_fallback_path is not None and txt_fallback_path.exists():
        pages = {}
        current_page = 1
        page_markers_seen = 0
        for raw in txt_fallback_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            clean = unicodedata.normalize("NFKC", raw).strip()
            if not clean or is_running_header_noise(clean, book_title_ar):
                continue
            m_in = _INLINE_PAGE_RE.match(clean)
            if m_in:
                num = arabic_digits_to_int(m_in.group(1))
                if num and 1 <= num <= 2000:
                    current_page = num
                    page_markers_seen += 1
                rest = m_in.group(2).strip()
                if rest and not is_running_header_noise(rest, book_title_ar):
                    pages.setdefault(current_page, []).append(rest)
                continue
            m_md_pg = re.match(r"^##\s*.*?ص\s*([0-9١٢٣٤٥٦٧٨٩٠]+)\s*$", clean)
            if m_md_pg:
                num = arabic_digits_to_int(m_md_pg.group(1))
                if num and 1 <= num <= 2000:
                    current_page = num
                    page_markers_seen += 1
                continue
            pages.setdefault(current_page, []).append(clean)

    pages = _strip_repeating_page_headers(pages, book_title_ar)
    max_page = max(pages.keys()) if pages else 1
    return pages, max_page


def detect_printed_page_offset(doc: pymupdf.Document, word_max_page: int) -> int:
    """Menyelaraskan nomor halaman cetak terhadap nomor halaman PDF (1-based)."""
    total = len(doc)
    if total <= 1:
        return 0
    diffs: list[int] = []
    step = max(1, total // 18)
    for idx in range(min(4, total), total - 1, step):
        raw = unicodedata.normalize("NFKC", doc[idx].get_text("text") or "")
        lines = [ln.strip() for ln in raw.splitlines() if ln.strip()]
        candidates = lines[:4] + lines[-4:]
        for cand in candidates:
            if re.fullmatch(r"[0-9١٢٣٤٥٦٧٨٩٠]{1,3}", cand):
                num = arabic_digits_to_int(cand)
                if num and 2 <= num <= total:
                    diff = (idx + 1) - num
                    if -2 <= diff <= 15:
                        diffs.append(diff)
                        break

    if len(diffs) >= 2:
        best = max(set(diffs), key=diffs.count)
        if diffs.count(best) >= 2:
            return best

    first_page_txt = (doc[0].get_text("text") or "").strip()
    diff_max = total - word_max_page
    if not first_page_txt and 1 <= diff_max <= 4:
        return 1
    if total == word_max_page:
        return 0
    if 0 <= diff_max <= 3:
        return diff_max
    return 1 if not first_page_txt else 0


def _clean_toc_title(raw: str) -> str:
    s = unicodedata.normalize("NFKC", raw).strip()
    s = re.sub(r"^#{1,4}\s*", "", s).strip()
    s = re.sub(r"^\*\*(.+)\*\*$", r"\1", s).strip()
    s = re.sub(r"^\[\s*[^\]]{1,80}?(?:ص|[:：])\s*[:：]?\s*[0-9١٢٣٤٥٦٧٨٩٠]+\s*\]\s*", "", s).strip()
    s = re.sub(r"^#{1,4}\s*", "", s).strip()
    s = re.sub(r"\s*[.\u2026_]{2,}$", "", s).strip()
    s = re.sub(r"\s*\([0-9١٢٣٤٥٦٧٨٩٠]{1,3}\)\.?\s*$", "", s).strip()
    s = re.sub(r"\s+", " ", s)
    return s


def _is_meaningful_toc_title(
    title: str,
    *,
    allow_short_classical: bool = False,
    book_title_ar: str = "",
) -> bool:
    if not title or len(title) < 3:
        return False
    if title.startswith((":", "：", "(", ")", "•", "-")):
        return False
    low = title.lower()
    if low in _INVALID_TOC_GENERIC:
        return False
    if is_running_header_noise(title, book_title_ar):
        return False
    if _DATE_OR_STAMP_RE.search(title):
        return False
    if _NUMBERED_BIBLIO_RE.match(title):
        return False
    if re.search(r"(?:\d\s*(?:هـ|م)|(?:13|14|19|20)\d{2})$", title) and len(title) <= 26:
        return False
    words = title.split()
    if words and words[-1].rstrip(".,،؛:؟!") in _DANGLING_END_WORDS:
        return False
    if not allow_short_classical and not _CLASSICAL_HEADING_RE.match(title):
        if len(words) <= 2 and words[0] in _PREPOSITION_STUBS:
            return False
    return True


def _locate_title_in_word_pages(
    title: str,
    word_pages: dict[int, list[str]] | None,
    min_page: int,
    max_page: int,
) -> int | None:
    """Mencari halaman cetak asli di teks Word bila angka Fihris melompat mundur akibat salah cetak."""
    if not word_pages:
        return None
    target_norm = normalize_arabic_search(title)
    if len(target_norm) < 6:
        return None
    words = target_norm.split()
    probe = " ".join(words[: min(4, len(words))])
    for pr_pg in range(max(1, min_page), max_page + 1):
        lines = word_pages.get(pr_pg)
        if not lines:
            continue
        joined = normalize_arabic_search(" ".join(lines[:8]))
        if probe in joined:
            return pr_pg
    return None


def _parse_split_column_fihris(
    lines: list[str],
    total_pdf_pages: int,
    printed_offset: int,
    book_title_ar: str,
) -> list[dict[str, Any]]:
    """Mengurai tabel Fihris 2-kolom terpisah per halaman baik [Judul->Angka] maupun [Angka->Judul]."""
    # Pecah berdasarkan penanda halaman ('الصفحة 98') agar Fihris multi-halaman terpasang presisi.
    page_blocks: list[list[str]] = [[]]
    for raw in lines:
        s = unicodedata.normalize("NFKC", raw).strip()
        if not s:
            continue
        if _PAGE_LINE_RE.match(s):
            if page_blocks[-1]:
                page_blocks.append([])
            continue
        if _FIHRIS_MARKER_RE.match(s) or is_running_header_noise(s, book_title_ar):
            continue
        page_blocks[-1].append(s)

    all_entries: list[dict[str, Any]] = []
    last_pdf_pg = 1

    for block in page_blocks:
        if not block:
            continue
        # Hapus nomor halaman footer sendiri di ujung blok (mis. "97" / "98" yang sama dengan halaman akhir)
        trimmed = list(block)
        while trimmed:
            tail_num = _parse_fihris_column_number(trimmed[-1])
            if tail_num is not None and tail_num >= max(1, total_pdf_pages - 6):
                trimmed.pop()
            else:
                break

        # Pisahkan urutan run angka vs run judul dalam satu halaman Fihris
        nums: list[int] = []
        titles: list[str] = []
        for s in trimmed:
            num = _parse_fihris_column_number(s)
            if num is not None:
                if s.startswith("(") and s.endswith(")") and num >= max(1, total_pdf_pages - 4):
                    continue
                if 1 <= num <= total_pdf_pages + 6:
                    nums.append(min(num, total_pdf_pages))
                continue
            title = _clean_toc_title(s)
            if not title or len(title) > 110:
                continue
            # Gabungkan baris lanjutan pendek (mis. 'ما من خلال تاريخ التشريع الإسلامي')
            if titles and len(titles) > len(nums) and len(title.split()) <= 6 and title.startswith(("ما ", "في ", "من ", "على ", "و")):
                titles[-1] = f"{titles[-1]} {title}"
                continue
            if _is_meaningful_toc_title(title, allow_short_classical=True, book_title_ar=book_title_ar):
                titles.append(title)

        if len(titles) >= 3 and len(nums) >= 3:
            pair_count = min(len(titles), len(nums))
            for title, num in zip(titles[:pair_count], nums[:pair_count]):
                pdf_pg = max(last_pdf_pg, min(total_pdf_pages, num + printed_offset))
                last_pdf_pg = pdf_pg
                lvl = 1 if any(k in title for k in ("الباب", "القسم", "المقدمة", "الخاتمة", "التمهيد", "الملحق")) else 2
                all_entries.append({
                    "level": lvl,
                    "title": title,
                    "pdf_page": pdf_pg,
                    "printed_page": num,
                })

    return all_entries if len(all_entries) >= 5 else []


def _finalize_monotonic_entries(
    raw_entries: list[dict[str, Any]],
    total_pdf_pages: int,
    printed_offset: int,
    word_pages: dict[int, list[str]] | None,
) -> list[dict[str, Any]]:
    """Memastikan urutan halaman non-turun (monotonic), memulihkan typo cetak, dan merapikan level/id."""
    if not raw_entries:
        return []
    dedup: list[dict[str, Any]] = []
    seen: set[tuple[str, int]] = set()
    last_pdf_pg = 1
    last_pr_pg = 1

    for idx, item in enumerate(raw_entries):
        title = _clean_toc_title(item["title"])
        pr_pg = int(item.get("printed_page") or 1)
        pdf_pg = int(item.get("pdf_page") or 1)

        if pdf_pg < last_pdf_pg:
            next_pr = raw_entries[idx + 1].get("printed_page", total_pdf_pages) if idx + 1 < len(raw_entries) else total_pdf_pages
            recovered = _locate_title_in_word_pages(
                title,
                word_pages,
                last_pr_pg,
                min(total_pdf_pages, max(last_pr_pg + 45, int(next_pr))),
            )
            if recovered is not None:
                pr_pg = recovered
                pdf_pg = max(last_pdf_pg, min(total_pdf_pages, pr_pg + printed_offset))
            else:
                pdf_pg = last_pdf_pg
                pr_pg = max(last_pr_pg, pr_pg)

        key = (normalize_arabic_search(title), pdf_pg)
        if not key[0] or key in seen:
            continue
        seen.add(key)
        last_pdf_pg = pdf_pg
        last_pr_pg = max(last_pr_pg, pr_pg)
        dedup.append({
            "level": int(item.get("level", 2)),
            "title": title,
            "pdf_page": pdf_pg,
            "printed_page": pr_pg,
        })

    if dedup and all(e["level"] >= 2 for e in dedup):
        for e in dedup:
            e["level"] = 1
    for i, e in enumerate(dedup, start=1):
        e["id"] = i
    return dedup


def _parse_fihris_lines(
    lines: list[str],
    total_pdf_pages: int,
    printed_offset: int,
    *,
    book_title_ar: str = "",
    word_pages: dict[int, list[str]] | None = None,
) -> list[dict[str, Any]]:
    """Mengurai baris daftar isi tercetak (`Judul .... Halaman`) menjadi entri TOC terkalibrasi."""
    entries: list[dict[str, Any]] = []
    pending_title: str | None = None
    max_pr_seen = 0
    seen_khatimah = False

    for raw in lines:
        raw_norm = unicodedata.normalize("NFKC", raw).strip()
        if not raw_norm:
            continue
        if _BIBLIOGRAPHY_MARKER_RE.search(raw_norm) and len(entries) >= 5:
            break
        line = _clean_toc_title(raw_norm)
        if not line or len(line) < 2:
            continue
        if _PAGE_LINE_RE.match(line) or _FIHRIS_MARKER_RE.match(line):
            continue
        if is_running_header_noise(line, book_title_ar):
            continue
        if not _is_meaningful_toc_title(line, allow_short_classical=True, book_title_ar=book_title_ar):
            continue
        if len(line) > 125:
            pending_title = None
            continue

        def _accept_entry(title_val: str, num_val: int) -> bool:
            nonlocal max_pr_seen, seen_khatimah
            # Hentikan bila daftar isi utama telah selesai (>45% isi atau melewati الخاتمة)
            # lalu muncul blok baru bernomor kecil (lampiran / draf kedua / daftar karya).
            if len(entries) >= 8 and (seen_khatimah or max_pr_seen >= max(24, int(total_pdf_pages * 0.45))):
                if num_val < max_pr_seen * 0.55 and (max_pr_seen - num_val) >= 25:
                    return False
            pdf_pg = max(1, min(total_pdf_pages, num_val + printed_offset))
            lvl = 1 if any(k in title_val for k in ("الباب", "القسم", "المجلد", "المقدمة", "الخاتمة", "التمهيد")) else 2
            entries.append({
                "level": lvl,
                "title": title_val,
                "pdf_page": pdf_pg,
                "printed_page": num_val,
            })
            if num_val > max_pr_seen:
                max_pr_seen = num_val
            if "الخاتمة" in title_val or title_val.startswith("خاتمة"):
                seen_khatimah = True
            return True

        # Kasus 1: "Judul Bab .... 123"
        cleaned_sep = re.sub(r"[.\u2026_]{2,}", " ", line).strip()
        m = _FIHRIS_END_NUM_RE.match(cleaned_sep)
        if m:
            title = _clean_toc_title(m.group(1))
            num = arabic_digits_to_int(m.group(2))
            if (
                title
                and num
                and 1 <= num <= total_pdf_pages
                and len(title) <= 95
                and _is_meaningful_toc_title(title, allow_short_classical=True, book_title_ar=book_title_ar)
            ):
                if not _accept_entry(title, num):
                    break
                pending_title = None
                continue

        # Kasus 2: Nomor halaman di awal kolom dua kolom ("123   Judul Bab", bukan butir "1. ...")
        m2 = _FIHRIS_PREFIX_NUM_RE.match(line)
        if m2:
            num = arabic_digits_to_int(m2.group(1))
            title = _clean_toc_title(m2.group(2))
            looks_like_small_seq = (
                num is not None
                and num <= 10
                and (not entries or num == len(entries) + 1)
                and total_pdf_pages >= 25
                and max_pr_seen <= 10
            )
            if (
                title
                and num
                and 1 <= num <= total_pdf_pages
                and not looks_like_small_seq
                and 4 <= len(title) <= 95
                and not title[0].isdigit()
                and _is_meaningful_toc_title(title, allow_short_classical=True, book_title_ar=book_title_ar)
            ):
                if not _accept_entry(title, num):
                    break
                pending_title = None
                continue

        # Kasus 3: Angka halaman berdiri sendiri tepat di baris setelah judul
        if re.fullmatch(r"[0-9١٢٣٤٥٦٧٨٩٠]{1,4}", line) and pending_title:
            num = arabic_digits_to_int(line)
            if (
                num
                and 1 <= num <= total_pdf_pages
                and _is_meaningful_toc_title(pending_title, allow_short_classical=True, book_title_ar=book_title_ar)
            ):
                if not _accept_entry(pending_title, num):
                    break
                pending_title = None
                continue

        if 4 <= len(line) <= 85 and not re.search(r"[.!؟]$", line):
            pending_title = line
        else:
            pending_title = None

    # Kasus 4: Tabel 2-kolom terpisah ([T1..Tn] diikuti [P1..Pn]) bila kasus 1-3 belum cukup
    if len(entries) < 5:
        split_entries = _parse_split_column_fihris(lines, total_pdf_pages, printed_offset, book_title_ar)
        if len(split_entries) >= 5:
            return _finalize_monotonic_entries(split_entries, total_pdf_pages, printed_offset, word_pages)

    if len(entries) >= 5:
        return _finalize_monotonic_entries(entries, total_pdf_pages, printed_offset, word_pages)
    return []


def _find_docx_fihris_slice(docx_paras: list[str]) -> list[str]:
    """Menemukan blok daftar isi di ekor `.docx` baik berlabel الفهرس maupun gugus entri padat."""
    n = len(docx_paras)
    search_floor = int(n * 0.55)

    # 1. Prioritaskan penanda الفهرس terawal di paruh belakang dokumen agar seluruh daftar isi tercakup
    for idx in range(search_floor, n):
        line = docx_paras[idx].strip()
        if _FIHRIS_MARKER_RE.match(line):
            return docx_paras[idx:]

    # 2. Deteksi gugus padat `Judul + Nomor Halaman` atau `Nomor Halaman + Judul` pada 30% bagian akhir dokumen
    tail_start = int(n * 0.70)
    numbered_indices: list[int] = []
    for idx in range(tail_start, n):
        cleaned = _clean_toc_title(docx_paras[idx])
        sep_clean = re.sub(r"[.\u2026_]{2,}", " ", cleaned).strip()
        if _FIHRIS_END_NUM_RE.match(sep_clean) or _FIHRIS_PREFIX_NUM_RE.match(sep_clean):
            numbered_indices.append(idx)
    if len(numbered_indices) >= 6:
        first_hit = numbered_indices[0]
        slice_start = max(tail_start, first_hit - 3)
        return docx_paras[slice_start:]
    return []


def _extract_word_markdown_headings(
    *,
    word_pages: dict[int, list[str]],
    total_pages: int,
    printed_offset: int,
    book_title_ar: str,
) -> list[dict[str, Any]]:
    """Mengekstrak tajuk Markdown eksplisit (#, ##, ###) dari naskah Word bersih."""
    entries: list[dict[str, Any]] = []
    book_norm = normalize_arabic_search(book_title_ar)
    for pr_pg in sorted(word_pages.keys()):
        for raw in word_pages[pr_pg]:
            s = re.sub(r"^\[\s*[^\]]{1,60}?\s*\]\s*", "", raw.strip()).strip()
            m = _MD_HEADING_RE.match(s)
            if not m:
                continue
            hashes = m.group(1)
            raw_title = m.group(2).strip()
            if _PAGE_LINE_RE.match(s) or re.match(r"^(?:الصفحة|صفحة)\s*[:：]?\s*[0-9١-٩]+", raw_title):
                continue
            title = _clean_toc_title(raw_title)
            if not title or len(title) < 3 or len(title) > 95:
                continue
            if _BIBLIOGRAPHY_MARKER_RE.search(title):
                return _finalize_monotonic_entries(entries, total_pages, printed_offset, word_pages)
            if normalize_arabic_search(title) == book_norm:
                continue
            if not _is_meaningful_toc_title(title, allow_short_classical=True, book_title_ar=book_title_ar):
                continue
            lvl = max(1, min(3, len(hashes)))
            pdf_pg = max(1, min(total_pages, pr_pg + printed_offset))
            entries.append({
                "level": lvl,
                "title": title,
                "pdf_page": pdf_pg,
                "printed_page": pr_pg,
            })
    return _finalize_monotonic_entries(entries, total_pages, printed_offset, word_pages)


def _extract_word_structural_headings(
    *,
    word_pages: dict[int, list[str]],
    total_pages: int,
    printed_offset: int,
    book_title_ar: str,
) -> list[dict[str, Any]]:
    """Menyusun TOC dari tajuk struktural bersih di Word (tanpa header berulang / bait syair)."""
    struct_entries: list[dict[str, Any]] = []
    seen_titles: set[str] = set()
    book_norm = normalize_arabic_search(book_title_ar)

    for pr_pg in sorted(word_pages.keys()):
        lines = word_pages[pr_pg]
        for pos, line in enumerate(lines[:5]):
            title = _clean_toc_title(line)
            t_norm = normalize_arabic_search(title)
            if not title or len(title) < 4 or len(title) > 65:
                continue
            if _BIBLIOGRAPHY_MARKER_RE.search(title):
                return _finalize_monotonic_entries(struct_entries, total_pages, printed_offset, word_pages)
            if t_norm in seen_titles or t_norm == book_norm:
                continue
            if not _is_meaningful_toc_title(title, allow_short_classical=False, book_title_ar=book_title_ar):
                continue

            is_classical = bool(_CLASSICAL_HEADING_RE.match(title.rstrip(".")))
            next_len = len(lines[pos + 1]) if pos + 1 < len(lines) else 0
            # Tajuk berdiri sendiri: tidak muncul di halaman sampul (pr_pg > 3), pendek, tanpa tanda baca kalimat,
            # diikuti paragraf prosa panjang — hindari bait syair berima (mis. نظم وشرح 6-10 kata berima).
            # Izinkan titik tunggal di akhir bila judul pendek bersih diikuti prosa panjang (artefak OCR).
            stripped_dot = title[:-1].strip() if title.endswith(".") and not title.endswith("..") else title
            word_count = len(stripped_dot.split())
            looks_like_verse = word_count >= 6 and (
                re.search(r"(?:را|رى|نا|يا|ها|ما|لا)$", stripped_dot) is not None
                or "—" in stripped_dot
            )
            has_internal_clause = any(ch in stripped_dot for ch in ("،", "؛", "﴿", "﴾", "«", "»", "\""))
            is_standalone = (
                pr_pg >= 3
                and pos <= 3
                and 5 <= len(stripped_dot) <= 58
                and word_count <= 8
                and not looks_like_verse
                and not has_internal_clause
                and not re.search(r"[!؟،؛:\-–—]$", stripped_dot)
                and not re.match(r"^[0-9١-٩•*\-]", stripped_dot)
                and next_len >= max(90, len(stripped_dot) * 2.2)
            )
            if is_classical or is_standalone:
                clean_heading = stripped_dot
                seen_titles.add(t_norm)
                pdf_pg = max(1, min(total_pages, pr_pg + printed_offset))
                struct_entries.append({
                    "level": 1 if is_classical else 2,
                    "title": clean_heading,
                    "pdf_page": pdf_pg,
                    "printed_page": pr_pg,
                })

    return _finalize_monotonic_entries(struct_entries, total_pages, printed_offset, word_pages)


def extract_verified_toc(
    *,
    doc: pymupdf.Document,
    pdf_path: Path,
    docx_paras: list[str],
    word_pages: dict[int, list[str]],
    txt_fallback_path: Path | None,
    printed_offset: int,
    book_title_ar: str,
) -> tuple[list[dict[str, Any]], str]:
    """Membangun Daftar Isi (TOC) terverifikasi & monotonik dari outline PDF bersih, الفهرس .docx, & struktur bab."""
    total_pages = len(doc)

    # 1. Embedded PDF Outline kaya & terverifikasi (>= 8 entri bermakna bebas mojibake)
    raw_toc = doc.get_toc(simple=True)
    outline_has_mojibake = any(
        re.search(r"[\u00c0-\u00ff]", str(r[1])) for r in raw_toc[:20]
    )
    if len(raw_toc) >= 8 and not outline_has_mojibake:
        entries = []
        skipped_root = False
        for row in raw_toc:
            lvl = max(1, min(3, int(row[0])))
            title = unicodedata.normalize("NFKC", str(row[1])).strip()
            if not title or title.lower() in _INVALID_TOC_GENERIC:
                if lvl == 1:
                    skipped_root = True
                continue
            if not _is_meaningful_toc_title(title, allow_short_classical=True, book_title_ar=book_title_ar):
                continue
            if skipped_root and lvl > 1:
                lvl -= 1
            pdf_pg = max(1, min(total_pages, int(row[2])))
            pr_pg = max(1, pdf_pg - printed_offset) if pdf_pg > printed_offset else pdf_pg
            entries.append({
                "level": lvl,
                "title": title,
                "pdf_page": pdf_pg,
                "printed_page": pr_pg,
            })
        if len(entries) >= 8:
            return _finalize_monotonic_entries(entries, total_pages, printed_offset, word_pages), "pdf_outline"

    # 2. Cari bagian الفهرس bersih di ekor Word .docx
    fihris_slice = _find_docx_fihris_slice(docx_paras)
    if fihris_slice:
        parsed = _parse_fihris_lines(
            fihris_slice,
            total_pages,
            printed_offset,
            book_title_ar=book_title_ar,
            word_pages=word_pages,
        )
        if len(parsed) >= 5:
            # Jika fihris yang ditemukan hanya potongan paruh akhir buku (mis. p. 103..154 pada fash_al_aqiq),
            # lengkapi bagian awal dengan tajuk struktural bersih sebelum halaman pertama fihris.
            if parsed[0]["pdf_page"] > max(20, int(total_pages * 0.40)):
                head_struct = [
                    e
                    for e in _extract_word_structural_headings(
                        word_pages=word_pages,
                        total_pages=total_pages,
                        printed_offset=printed_offset,
                        book_title_ar=book_title_ar,
                    )
                    if e["pdf_page"] < parsed[0]["pdf_page"]
                ]
                if head_struct:
                    parsed = _finalize_monotonic_entries(head_struct + parsed, total_pages, printed_offset, word_pages)
            return parsed, "docx_fihris"

    # 2b. Tajuk Markdown eksplisit (#, ##, ###) dari naskah Word terstruktur (mis. al_watsiqah, al_marsad_an_nabawi_2)
    md_entries = _extract_word_markdown_headings(
        word_pages=word_pages,
        total_pages=total_pages,
        printed_offset=printed_offset,
        book_title_ar=book_title_ar,
    )
    if len(md_entries) >= 8:
        return md_entries, "word_markdown"

    # 3. Tajuk struktural bersih dari Word (.docx)
    struct_entries = _extract_word_structural_headings(
        word_pages=word_pages,
        total_pages=total_pages,
        printed_offset=printed_offset,
        book_title_ar=book_title_ar,
    )
    # Jika ekor .docx hanya memuat potongan akhir fihris (<5 atau >4 baris parsial seperti fash_al_aqiq 102..153),
    # gabungkan secara unik dengan tajuk struktural awal.
    if fihris_slice:
        partial_fihris = _parse_fihris_lines(
            fihris_slice,
            total_pages,
            printed_offset,
            book_title_ar=book_title_ar,
            word_pages=word_pages,
        )
        if partial_fihris:
            merged = struct_entries + partial_fihris
            struct_entries = _finalize_monotonic_entries(merged, total_pages, printed_offset, word_pages)

    if len(struct_entries) >= 4:
        return struct_entries, "word_structural"

    # 4. Fallback .txt Fihris hanya bila .docx belum mencukupi
    if txt_fallback_path is not None and txt_fallback_path.exists():
        txt_lines = [
            unicodedata.normalize("NFKC", x).strip()
            for x in txt_fallback_path.read_text(encoding="utf-8", errors="ignore").splitlines()
            if x.strip()
        ]
        t_start = next(
            (i for i in range(int(len(txt_lines) * 0.55), len(txt_lines)) if _FIHRIS_MARKER_RE.match(txt_lines[i])),
            None,
        )
        if t_start is not None:
            parsed = _parse_fihris_lines(
                txt_lines[t_start:],
                total_pages,
                printed_offset,
                book_title_ar=book_title_ar,
                word_pages=word_pages,
            )
            if len(parsed) >= 5:
                return parsed, "txt_fihris"

    if struct_entries:
        return struct_entries, "word_structural"

    return [{
        "id": 1,
        "level": 1,
        "title": book_title_ar,
        "pdf_page": 1 + printed_offset if total_pages > printed_offset else 1,
        "printed_page": 1,
    }], "fallback_root"


def build_clean_word_search_pages(
    *,
    word_pages: dict[int, list[str]],
    toc_entries: list[dict[str, Any]],
    total_pdf_pages: int,
    printed_offset: int,
) -> list[dict[str, Any]]:
    """Menyusun indeks per-halaman dari teks bersih Word untuk Vault Server & Blinded SSE."""
    chapter_map: dict[int, str] = {}
    sorted_toc = sorted(toc_entries, key=lambda e: int(e["pdf_page"]))
    cur_chap = sorted_toc[0]["title"] if sorted_toc else ""
    t_idx = 0
    for pdf_pg in range(1, total_pdf_pages + 1):
        while t_idx < len(sorted_toc) and int(sorted_toc[t_idx]["pdf_page"]) <= pdf_pg:
            cur_chap = sorted_toc[t_idx]["title"]
            t_idx += 1
        chapter_map[pdf_pg] = cur_chap

    rows: list[dict[str, Any]] = []
    for pr_pg in sorted(word_pages.keys()):
        lines = [ln for ln in word_pages[pr_pg] if not _PAGE_LINE_RE.match(ln) and not is_running_header_noise(ln)]
        body = "\n".join(lines).strip()
        if not body:
            continue
        pdf_pg = max(1, min(total_pdf_pages, pr_pg + printed_offset))
        norm = normalize_arabic_search(body)
        if not norm:
            continue
        rows.append(
            {
                "pdf_page": pdf_pg,
                "printed_page": pr_pg,
                "chapter": chapter_map.get(pdf_pg, ""),
                "display_text": body,
                "norm_text": norm,
            }
        )
    return rows
