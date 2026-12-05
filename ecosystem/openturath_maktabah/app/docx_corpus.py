"""Ekstraktor korpus Word (.docx) + PDF Fikih Tahawwulat dan pembangun TOC akurat."""
from __future__ import annotations

import json
import re
import unicodedata
import zipfile
import xml.etree.ElementTree as ET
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
    r"(?:الفهرس|فهرس\s+الموضوعات|فهرس\s+الكتاب|فهرس\s+المحتويات|المحتويات)\s*$"
)
_FIHRIS_END_NUM_RE = re.compile(r"^(.+?)\s+([0-9١٢٣٤٥٦٧٨٩٠]{1,4})\s*$")
_FIHRIS_PREFIX_NUM_RE = re.compile(
    r"^([0-9١٢٣٤٥٦٧٨٩٠]{1,4})[\s.\-–—]+(.+?)\s*$"
)
_CLASSICAL_HEADING_RE = re.compile(
    r"^(?:بسم الله الرحمن الرحيم|المطلع\s+القرآني|المطلع\s+النبوي|المطلع\s+الأبوي|الإهداء|"
    r"مقدمة(?:\s+المؤلف|\s+الكتاب|\s+الشرح|\s+التحقيق)?|المقدمة|تمهيد|التمهيد|تقديم|الباعث|"
    r"المدخل|إطلالة|الإطلالة|"
    r"(?:الباب|الفصل|المبحث|المطلب|الوقفة|المرحلة|القاعدة|الركن|الأصل|المقصد|المحور|المقال|الدرس|المسألة|التنبيه)\s+(?:الأول|الأولى|الثاني|الثانية|الثالث|الثالثة|الرابع|الرابعة|الخامس|الخامسة|السادس|السادسة|السابع|الثامن|التاسع|العاشر|[0-9١٢٣٤٥٦٧٨٩٠]+).*|"
    r"الخاتمة|خاتمة(?:\s+الكتاب)?|ما\s+قبل\s+الخاتمة|ثبت\s+المراجع|المصادر\s+والمراجع|المراجع|قائمة\s+المصادر)\s*$"
)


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


def parse_word_pages(
    docx_path: Path,
    txt_fallback_path: Path | None = None,
) -> tuple[dict[int, list[str]], int]:
    """Mengelompokkan teks bersih Word ke dalam nomor halaman tercetak (`1..M`)."""
    paras = read_docx_paragraphs(docx_path)
    # Cek apakah docx memiliki penanda halaman yang memadai
    pages: dict[int, list[str]] = {}
    current_page = 1
    page_markers_seen = 0

    for raw in paras:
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
            if rest:
                pages.setdefault(current_page, []).append(rest)
            continue

        pages.setdefault(current_page, []).append(raw)

    # Jika .docx ternyata tidak memuat penanda halaman cukup, coba .txt hasil kurasi
    if page_markers_seen < 3 and txt_fallback_path is not None and txt_fallback_path.exists():
        pages = {}
        current_page = 1
        page_markers_seen = 0
        for raw in txt_fallback_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            clean = unicodedata.normalize("NFKC", raw).strip()
            if not clean:
                continue
            m_in = _INLINE_PAGE_RE.match(clean)
            if m_in:
                num = arabic_digits_to_int(m_in.group(1))
                if num and 1 <= num <= 2000:
                    current_page = num
                    page_markers_seen += 1
                rest = m_in.group(2).strip()
                if rest:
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

    max_page = max(pages.keys()) if pages else 1
    return pages, max_page


def detect_printed_page_offset(doc: pymupdf.Document, word_max_page: int) -> int:
    """Menyelaraskan nomor halaman cetak terhadap nomor halaman PDF (1-based)."""
    total = len(doc)
    if total <= 1:
        return 0
    # Sampel angka halaman berdiri sendiri di baris atas/bawah halaman PDF tengah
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
        # Pilih modus diff yang konsisten
        best = max(set(diffs), key=diffs.count)
        if diffs.count(best) >= 2:
            return best

    # Fallback: jika PDF punya halaman sampul depan kosong lalu total - word_max_page berada di 1..4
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
    s = re.sub(r"[.\u2026_]{2,}$", "", s).strip()
    s = re.sub(r"\s+", " ", s)
    return s


_INVALID_TOC_GENERIC = frozenset({
    "الموضوع",
    "الصفحة",
    "الموضوع الصفحة",
    "ت",
    "البيان",
    "structured bookmarks",
    "bookmarks",
    "outline",
    "table of contents",
})
_PREPOSITION_STUBS = frozenset({"في", "من", "على", "عن", "إلى", "مع", "بين", "حول", "أو", "ثم"})
_DATE_OR_STAMP_RE = re.compile(
    r"(?:^[0-9١٢٣٤٥٦٧٨٩٠\s\-–—/]+$|"
    r"^[0-9١٢٣٤٥٦٧٨٩٠\s]*هـ\s*[-–—]\s*[0-9١٢٣٤٥٦٧٨٩٠\s]*م$|"
    r"نسخة\s+قيد|"
    r"^سلسلة\s+تأصيل|"
    r"^(?:اسم الكتاب|اسم المؤلف|حقوق الطبع|الطبعة|قياس|رقم|http|www|@|\[حاشية))"
)


def _is_meaningful_toc_title(title: str, *, allow_short_classical: bool = False) -> bool:
    if not title or len(title) < 3:
        return False
    low = title.lower()
    if low in _INVALID_TOC_GENERIC:
        return False
    if _DATE_OR_STAMP_RE.search(title):
        return False
    if re.search(r"(?:هـ|م|14\d\d|19\d\d|20\d\d)$", title) and len(title) <= 20:
        return False
    words = title.split()
    if not allow_short_classical and not _CLASSICAL_HEADING_RE.match(title):
        if len(words) <= 2 and words[0] in _PREPOSITION_STUBS:
            return False
    return True


def _parse_fihris_lines(
    lines: list[str],
    total_pdf_pages: int,
    printed_offset: int,
) -> list[dict[str, Any]]:
    """Mengurai baris daftar isi tercetak (`Judul .... Halaman`) menjadi entri TOC terkalibrasi."""
    entries: list[dict[str, Any]] = []
    pending_title: str | None = None

    for raw in lines:
        line = _clean_toc_title(raw)
        if not line or len(line) < 2:
            continue
        if _PAGE_LINE_RE.match(line) or _FIHRIS_MARKER_RE.match(line):
            continue
        if not _is_meaningful_toc_title(line, allow_short_classical=True):
            continue

        # Lewati paragraf panjang yang bukan entri Fihris
        if len(line) > 150:
            pending_title = None
            continue

        # Kasus 1: "Judul Bab .... 123" (bebas backtracking)
        cleaned_sep = re.sub(r"[.\u2026_]{2,}", " ", line).strip()
        m = _FIHRIS_END_NUM_RE.match(cleaned_sep)
        if m:
            title = _clean_toc_title(m.group(1))
            num = arabic_digits_to_int(m.group(2))
            if title and num and 1 <= num <= total_pdf_pages and _is_meaningful_toc_title(title):
                pdf_pg = max(1, min(total_pdf_pages, num + printed_offset))
                lvl = 1 if any(k in title for k in ("الباب", "القسم", "المجلد", "المقدمة", "الخاتمة", "التمهيد")) else 2
                entries.append({
                    "level": lvl,
                    "title": title,
                    "pdf_page": pdf_pg,
                    "printed_page": num,
                })
                pending_title = None
                continue

        # Kasus 2: Nomor di awal kolom ("123   Judul Bab" akibat arah tabel RTL->LTR OCR)
        m2 = _FIHRIS_PREFIX_NUM_RE.match(line)
        if m2:
            num = arabic_digits_to_int(m2.group(1))
            title = _clean_toc_title(m2.group(2))
            if title and num and 1 <= num <= total_pdf_pages and len(title) >= 4 and not title[0].isdigit() and _is_meaningful_toc_title(title):
                pdf_pg = max(1, min(total_pdf_pages, num + printed_offset))
                entries.append({
                    "level": 2,
                    "title": title,
                    "pdf_page": pdf_pg,
                    "printed_page": num,
                })
                pending_title = None
                continue

        # Kasus 3: Angka halaman berdiri sendiri di baris berikutnya setelah judul
        if re.fullmatch(r"[0-9١٢٣٤٥٦٧٨٩٠]{1,4}", line) and pending_title and _is_meaningful_toc_title(pending_title):
            num = arabic_digits_to_int(line)
            if num and 1 <= num <= total_pdf_pages:
                pdf_pg = max(1, min(total_pdf_pages, num + printed_offset))
                entries.append({
                    "level": 2,
                    "title": pending_title,
                    "pdf_page": pdf_pg,
                    "printed_page": num,
                })
                pending_title = None
                continue

        if 4 <= len(line) <= 75 and not re.search(r"[.!؟]$", line):
            pending_title = line
        else:
            pending_title = None

    # Jaga urutan menaik & hapus duplikat judul-halaman
    dedup: list[dict[str, Any]] = []
    seen: set[tuple[str, int]] = set()
    for e in entries:
        key = (normalize_arabic_search(e["title"]), e["pdf_page"])
        if key not in seen and key[0]:
            seen.add(key)
            dedup.append(e)

    if len(dedup) >= 3:
        # Pastikan level root rapi: promosikan bila semua level == 2
        if all(e["level"] >= 2 for e in dedup):
            for e in dedup:
                e["level"] = 1
        for i, e in enumerate(dedup, start=1):
            e["id"] = i
        return dedup
    return []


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
    """Membangun Daftar Isi (TOC) terverifikasi dari outline PDF, الفهرس Word/TXT, OCR tail PDF, & struktur bab."""
    total_pages = len(doc)

    # 1. Embedded PDF Outline kaya (>= 8 entri bermakna)
    raw_toc = doc.get_toc(simple=True)
    outline_has_mojibake = any(
        re.search(r"[\u00c0-\u00ff]", str(r[1])) for r in raw_toc[:20]
    )
    if len(raw_toc) >= 8 and not outline_has_mojibake:
        entries = []
        skipped_root = False
        for row in raw_toc:
            lvl = max(1, min(3, int(row[0])))
            title = _clean_toc_title(str(row[1]))
            if not title or title.lower() in _INVALID_TOC_GENERIC:
                if lvl == 1:
                    skipped_root = True
                continue
            if not _is_meaningful_toc_title(title, allow_short_classical=True):
                continue
            if skipped_root and lvl > 1:
                lvl -= 1
            pdf_pg = max(1, min(total_pages, int(row[2])))
            pr_pg = max(1, pdf_pg - printed_offset) if pdf_pg > printed_offset else pdf_pg
            entries.append({
                "id": len(entries) + 1,
                "level": lvl,
                "title": title,
                "pdf_page": pdf_pg,
                "printed_page": pr_pg,
            })
        if len(entries) >= 8:
            return entries, "pdf_outline"

    # 2. Cari bagian الفهرس di ekor Word .docx
    fihris_lines: list[str] = []
    fihris_start = None
    search_start = int(len(docx_paras) * 0.55)
    for idx in range(len(docx_paras) - 1, max(-1, search_start - 1), -1):
        if _FIHRIS_MARKER_RE.search(docx_paras[idx]):
            fihris_start = idx
            break
    if fihris_start is not None:
        fihris_lines = docx_paras[fihris_start:]
        parsed = _parse_fihris_lines(fihris_lines, total_pages, printed_offset)
        if len(parsed) >= 5:
            return parsed, "docx_fihris"

    # 3. Cari bagian الفهرس di Sudah_MD_v6/*.txt
    txt_lines: list[str] = []
    if txt_fallback_path is not None and txt_fallback_path.exists():
        txt_lines = [unicodedata.normalize("NFKC", x).strip() for x in txt_fallback_path.read_text(encoding="utf-8", errors="ignore").splitlines() if x.strip()]
        t_start = None
        for idx in range(len(txt_lines) - 1, max(-1, int(len(txt_lines) * 0.55) - 1), -1):
            if _FIHRIS_MARKER_RE.search(txt_lines[idx]):
                t_start = idx
                break
        if t_start is not None:
            parsed = _parse_fihris_lines(txt_lines[t_start:], total_pages, printed_offset)
            if len(parsed) >= 5:
                return parsed, "txt_fihris"

    # 4. Baca teks Fihris langsung dari 6 halaman terakhir PDF jika lapis teksnya bersih
    pdf_tail_lines: list[str] = []
    found_pdf_fihris = False
    for pno in range(max(1, total_pages - 6), total_pages + 1):
        raw_t = unicodedata.normalize("NFKC", doc[pno - 1].get_text("text") or "")
        lines = [ln.strip() for ln in raw_t.splitlines() if ln.strip()]
        for ln in lines:
            if _FIHRIS_MARKER_RE.search(ln) or "الفهرس" in ln or "المحتويات" in ln:
                found_pdf_fihris = True
        if found_pdf_fihris:
            pdf_tail_lines.extend(lines)
    if pdf_tail_lines:
        parsed = _parse_fihris_lines(pdf_tail_lines, total_pages, printed_offset)
        if len(parsed) >= 5:
            return parsed, "pdf_text_fihris"

    # 5. Ekstrak tajuk struktural & heading klasik langsung dari Word per halaman + Markdown heading
    struct_entries: list[dict[str, Any]] = []
    seen_titles: set[str] = set()
    book_norm = normalize_arabic_search(book_title_ar)

    if txt_fallback_path is not None and txt_fallback_path.exists():
        cur_p = 1
        for raw in txt_fallback_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            clean = unicodedata.normalize("NFKC", raw).strip()
            m_in = _INLINE_PAGE_RE.match(clean)
            if m_in:
                n = arabic_digits_to_int(m_in.group(1))
                if n: cur_p = n
                clean = m_in.group(2).strip()
            mh = _MD_HEADING_RE.match(clean)
            if mh:
                lvl = min(3, len(mh.group(1)))
                title = _clean_toc_title(mh.group(2))
                t_norm = normalize_arabic_search(title)
                if (
                    title
                    and 4 <= len(title) <= 80
                    and _is_meaningful_toc_title(title, allow_short_classical=True)
                    and not re.search(r"ص\s*[0-9١٢٣٤٥٦٧٨٩٠]+", title)
                    and "الصفحة" not in title
                    and t_norm != book_norm
                    and t_norm not in seen_titles
                ):
                    seen_titles.add(t_norm)
                    pdf_pg = max(1, min(total_pages, cur_p + printed_offset))
                    struct_entries.append({
                        "level": lvl,
                        "title": title,
                        "pdf_page": pdf_pg,
                        "printed_page": cur_p,
                    })

    if len(struct_entries) < 5:
        struct_entries = []
        seen_titles.clear()
        for pr_pg in sorted(word_pages.keys()):
            lines = word_pages[pr_pg]
            for pos, line in enumerate(lines[:5]):
                title = _clean_toc_title(line)
                t_norm = normalize_arabic_search(title)
                if not title or len(title) < 4 or len(title) > 72:
                    continue
                if t_norm in seen_titles or t_norm == book_norm:
                    continue
                if not _is_meaningful_toc_title(title, allow_short_classical=False):
                    continue
                is_classical = bool(_CLASSICAL_HEADING_RE.match(title))
                # Atau baris singkat berdiri sendiri di awal halaman tanpa tanda titik kalimat
                is_standalone_title = (
                    pr_pg > 1
                    and pos <= 2
                    and 6 <= len(title) <= 55
                    and not re.search(r"[.!؟،؛]$", title)
                    and len(lines) >= 2
                    and len(lines[min(pos + 1, len(lines) - 1)]) > len(title) * 1.4
                )
                if is_classical or is_standalone_title:
                    seen_titles.add(t_norm)
                    pdf_pg = max(1, min(total_pages, pr_pg + printed_offset))
                    struct_entries.append({
                        "level": 1 if is_classical else 2,
                        "title": title,
                        "pdf_page": pdf_pg,
                        "printed_page": pr_pg,
                    })

    # Gabungkan dengan PDF outline dasar jika ada (< 8)
    if not outline_has_mojibake:
        for row in raw_toc:
            title = _clean_toc_title(str(row[1]))
            pdf_pg = max(1, min(total_pages, int(row[2])))
            t_norm = normalize_arabic_search(title)
            if title and _is_meaningful_toc_title(title, allow_short_classical=False) and t_norm not in seen_titles:
                seen_titles.add(t_norm)
                pr_pg = max(1, pdf_pg - printed_offset) if pdf_pg > printed_offset else pdf_pg
                struct_entries.append({
                    "level": 1,
                    "title": title,
                    "pdf_page": pdf_pg,
                    "printed_page": pr_pg,
                })

    struct_entries.sort(key=lambda e: e["pdf_page"])
    if not struct_entries:
        struct_entries = [{
            "level": 1,
            "title": book_title_ar,
            "pdf_page": 1 + printed_offset if total_pages > printed_offset else 1,
            "printed_page": 1,
        }]

    if all(e["level"] >= 2 for e in struct_entries):
        for e in struct_entries:
            e["level"] = 1
    for i, e in enumerate(struct_entries, start=1):
        e["id"] = i
    return struct_entries, "word_structural"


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
        lines = [ln for ln in word_pages[pr_pg] if not _PAGE_LINE_RE.match(ln)]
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
