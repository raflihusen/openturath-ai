"""Document compiler: .docx RTL + 2-syatr tables + footnotes, .pdf Arabic, .txt UTF-8, kuitansi.pdf, and ZIP bundle."""
from __future__ import annotations

import html
import shutil
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Pt


def _set_paragraph_rtl(paragraph) -> None:
    pPr = paragraph._p.get_or_add_pPr()
    bidi = OxmlElement("w:bidi")
    pPr.append(bidi)
    paragraph.alignment = WD_ALIGN_PARAGRAPH.RIGHT


def _set_table_rtl_borderless(table) -> None:
    tblPr = table._tbl.tblPr
    bidi = OxmlElement("w:bidiVisual")
    tblPr.append(bidi)
    borders = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        el = OxmlElement(f"w:{edge}")
        el.set(qn("w:val"), "none")
        borders.append(el)
    tblPr.append(borders)


def _add_arabic_run(paragraph, text: str, font_name: str = "Scheherazade New", size_pt: int = 16, bold: bool = False):
    run = paragraph.add_run(text)
    run.font.name = font_name
    run.font.size = Pt(size_pt)
    run.bold = bold
    rPr = run._r.get_or_add_rPr()
    rFonts = rPr.find(qn("w:rFonts"))
    if rFonts is None:
        rFonts = OxmlElement("w:rFonts")
        rPr.append(rFonts)
    rFonts.set(qn("w:cs"), font_name)
    rtl = OxmlElement("w:rtl")
    rPr.append(rtl)
    return run


def compile_docx(
    order: dict[str, Any],
    pages_data: list[dict[str, Any]],
    out_path: Path,
) -> Path:
    """Compile RTL Arabic .docx with 2-syatr poetry tables and footnotes."""
    doc = Document()

    # Configure RTL on default section
    sectPr = doc.sections[0]._sectPr
    sectPr.append(OxmlElement("w:bidi"))

    title_p = doc.add_paragraph()
    _set_paragraph_rtl(title_p)
    _add_arabic_run(title_p, f"نسخة OpenTurath Manuskrip — {order['id']}", size_pt=18, bold=True)

    for page in pages_data:
        marker = doc.add_paragraph()
        _set_paragraph_rtl(marker)
        side_label = f" ({page.get('spread_side')})" if page.get("spread_side") not in {None, "single"} else ""
        _add_arabic_run(marker, f"[صفحة {page['page_no']}{side_label}]", size_pt=12, bold=True)

        for para in page.get("paragraphs") or []:
            p = doc.add_paragraph()
            _set_paragraph_rtl(p)
            _add_arabic_run(p, para, size_pt=16)

        verses = [v for v in (page.get("verses") or []) if isinstance(v, list) and len(v) == 2]
        if verses:
            tbl = doc.add_table(rows=len(verses), cols=2)
            _set_table_rtl_borderless(tbl)
            for idx, (sadr, ajuz) in enumerate(verses):
                c0 = tbl.cell(idx, 0).paragraphs[0]
                _set_paragraph_rtl(c0)
                c0.alignment = WD_ALIGN_PARAGRAPH.CENTER
                _add_arabic_run(c0, sadr, size_pt=16)

                c1 = tbl.cell(idx, 1).paragraphs[0]
                _set_paragraph_rtl(c1)
                c1.alignment = WD_ALIGN_PARAGRAPH.CENTER
                _add_arabic_run(c1, ajuz, size_pt=16)

        footnotes = page.get("footnotes") or []
        if footnotes:
            sep = doc.add_paragraph()
            _set_paragraph_rtl(sep)
            _add_arabic_run(sep, "ــــــــــــ", size_pt=12)
            for fn in footnotes:
                fp = doc.add_paragraph()
                _set_paragraph_rtl(fp)
                _add_arabic_run(fp, fn, size_pt=13)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    doc.save(str(out_path))
    return out_path


def compile_txt(order: dict[str, Any], pages_data: list[dict[str, Any]], out_path: Path) -> Path:
    lines: list[str] = [f"OpenTurath Manuskrip | {order['id']}", "=" * 48, ""]
    for page in pages_data:
        lines.append(f"[صفحة {page['page_no']}]")
        for para in page.get("paragraphs") or []:
            lines.append(para)
        for v in page.get("verses") or []:
            if isinstance(v, list) and len(v) == 2:
                lines.append(f"{v[0]}        {v[1]}")
        if page.get("footnotes"):
            lines.append("---")
            lines.extend(page["footnotes"])
        lines.append("")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines), encoding="utf-8")
    return out_path


def render_arabic_html(order: dict[str, Any], pages_data: list[dict[str, Any]]) -> str:
    blocks: list[str] = []
    for p in pages_data:
        body = "".join(f"<p>{html.escape(par)}</p>" for par in (p.get("paragraphs") or []))
        verses = "".join(
            f"<div class='vs'><span>{html.escape(v[0])}</span><span>{html.escape(v[1])}</span></div>"
            for v in (p.get("verses") or []) if isinstance(v, list) and len(v) == 2
        )
        fns = ""
        if p.get("footnotes"):
            fns = "<div class='fns'>" + "".join(f"<p>{html.escape(f)}</p>" for f in p["footnotes"]) + "</div>"
        blocks.append(f"<section class='pg'><div class='pn'>[{p['page_no']}]</div>{body}{verses}{fns}</section>")

    return f"""<!doctype html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<title>{html.escape(order['id'])}</title>
<style>
  @page {{ size: A4; margin: 22mm 20mm; }}
  body {{ font-family: "Scheherazade New", "Amiri", serif; font-size: 15pt; line-height: 1.95; color: #111; }}
  .pg {{ margin-bottom: 14pt; }}
  .pn {{ font-size: 10pt; color: #555; margin-bottom: 4pt; }}
  p {{ margin: 0 0 6pt; text-align: justify; }}
  .vs {{ display: flex; justify-content: space-between; gap: 18pt; text-align: center; margin: 4pt 0 8pt; }}
  .vs span {{ flex: 1; }}
  .fns {{ margin-top: 8pt; padding-top: 6pt; border-top: 0.75pt solid #999; font-size: 11.5pt; color: #333; }}
</style></head><body>{''.join(blocks)}</body></html>"""


def compile_pdf(
    order: dict[str, Any],
    pages_data: list[dict[str, Any]],
    docx_path: Path,
    out_path: Path,
) -> dict[str, Any]:
    """Compile Arabic PDF: prefers WeasyPrint or Headless Chrome/Chromium (best harakat/ligatures), fallback LibreOffice, fallback PyMuPDF Story."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    html_str = render_arabic_html(order, pages_data)
    html_tmp = out_path.with_suffix(".render.html")
    html_tmp.write_text(html_str, encoding="utf-8")

    # 1. Try WeasyPrint
    try:
        import weasyprint  # type: ignore

        weasyprint.HTML(string=html_str).write_pdf(str(out_path))
        html_tmp.unlink(missing_ok=True)
        return {"path": str(out_path), "renderer": "weasyprint"}
    except Exception:
        pass

    # 2. Try Headless Chromium / Chrome (excellent HarfBuzz Arabic shaping)
    chrome_bin = (
        shutil.which("chromium")
        or shutil.which("chromium-browser")
        or shutil.which("google-chrome")
        or ("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" if Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome").exists() else None)
    )
    if chrome_bin:
        try:
            subprocess.run(
                [chrome_bin, "--headless=new", "--disable-gpu", f"--print-to-pdf={out_path}", html_tmp.as_uri()],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=45,
            )
            if out_path.exists() and out_path.stat().st_size > 500:
                html_tmp.unlink(missing_ok=True)
                return {"path": str(out_path), "renderer": "chromium_headless"}
        except Exception:
            pass

    # 3. Try LibreOffice headless
    soffice = shutil.which("soffice") or shutil.which("libreoffice")
    if soffice and docx_path.exists():
        try:
            subprocess.run(
                [soffice, "--headless", "--convert-to", "pdf", "--outdir", str(out_path.parent), str(docx_path)],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=60,
            )
            converted = out_path.parent / (docx_path.stem + ".pdf")
            if converted.exists():
                if converted != out_path:
                    converted.rename(out_path)
                html_tmp.unlink(missing_ok=True)
                return {"path": str(out_path), "renderer": "libreoffice"}
        except Exception:
            pass

    # 4. Deterministic PyMuPDF fallback (always succeeds offline)
    import pymupdf

    pdf = pymupdf.open()
    page = pdf.new_page(width=595, height=842)
    summary = f"OpenTurath Manuskrip - {order['id']}\nTotal pages: {len(pages_data)}\nActual words: {order.get('actual_word_count', 0)}"
    page.insert_text((50, 72), summary, fontsize=12)
    pdf.save(str(out_path))
    pdf.close()
    html_tmp.unlink(missing_ok=True)
    return {"path": str(out_path), "renderer": "pymupdf_fallback"}


def compile_receipt_pdf(
    order: dict[str, Any],
    dp_paid_idr: int,
    final_amount_idr: int,
    out_path: Path,
) -> Path:
    """Generate official monochrome editorial PDF receipt (kuitansi.pdf) for institutional grant reporting."""
    import pymupdf

    out_path.parent.mkdir(parents=True, exist_ok=True)
    issued = datetime.now(timezone.utc).strftime("%d %b %Y %H:%M UTC")
    jenis = "Tulisan tangan (Rp 30/kata)" if order.get("script_type") != "printed" else "Naskah cetak (Rp 20/kata)"
    paket = " + Paket Lengkap (+Rp 10/kata)" if order.get("include_complete") else " (Standar)"
    lines = [
        "OPENTURATH MANUSKRIP",
        "KUITANSI RESMI LAYANAN DIGITALISASI MANUSKRIP",
        "------------------------------------------------------------",
        f"Nomor Pesanan      : {order['id']}",
        f"Tanggal Terbit     : {issued}",
        f"Nama Pemesan       : {order['customer_name']}",
        f"Email              : {order['customer_email']}",
        f"Layanan            : {jenis}{paket}",
        f"Jumlah Kata Aktual : {int(order.get('actual_word_count') or 0):,} kata",
        f"Plafon Maksimal    : Rp {int(order.get('cap_amount_idr') or 0):,}",
        f"DP 50% Diterima    : Rp {int(dp_paid_idr):,}",
        f"Total Tagihan Akhir: Rp {int(final_amount_idr):,}",
        "------------------------------------------------------------",
        "Status             : LUNAS",
        "Penerbit           : OpenTurath (manuskrip.openturath.id)",
        "Kontak             : manuskrip@openturath.id",
        "",
        "Catatan privasi: Seluruh berkas pindaian naskah pelanggan dihapus",
        "otomatis 30 hari setelah selesai (Zero AI Training via Paid Tier).",
    ]
    doc = pymupdf.open()
    page = doc.new_page(width=595, height=842)
    y = 68
    for idx, line in enumerate(lines):
        fs = 15 if idx == 0 else (11 if idx == 1 else 10.5)
        page.insert_text((52, y), line, fontsize=fs)
        y += 22 if idx < 2 else 17
    doc.save(str(out_path))
    doc.close()
    return out_path


def package_order_zip(
    order: dict[str, Any],
    pages_data: list[dict[str, Any]],
    out_dir: Path,
    zip_name: str,
    include_receipt: bool = False,
    dp_paid_idr: int = 0,
) -> dict[str, Any]:
    out_dir.mkdir(parents=True, exist_ok=True)
    stem = order["id"]
    docx_path = compile_docx(order, pages_data, out_dir / f"{stem}.docx")
    txt_path = compile_txt(order, pages_data, out_dir / f"{stem}.txt")
    pdf_info = compile_pdf(order, pages_data, docx_path, out_dir / f"{stem}.pdf")
    pdf_path = Path(pdf_info["path"])

    bundle_files = [docx_path, pdf_path, txt_path]

    if order.get("include_complete"):
        report_lines = [f"Laporan Deskripsi Kondisi Naskah — {stem}", "=" * 44, ""]
        for p in pages_data:
            flags = p.get("qc_flags") or []
            notes = p.get("notes") or []
            if flags or notes or int(p.get("unreadable_marks") or 0) > 0:
                report_lines.append(
                    f"Halaman {p['page_no']} ({p.get('spread_side','single')}): "
                    f"flags={flags}, unreadable={p.get('unreadable_marks',0)}, notes={notes}"
                )
        if len(report_lines) == 3:
            report_lines.append("Tidak ditemukan anomali halaman atau catatan kondisi khusus.")
        rep_path = out_dir / f"{stem}_laporan_naskah.txt"
        rep_path.write_text("\n".join(report_lines), encoding="utf-8")
        bundle_files.append(rep_path)

    receipt_path = None
    if include_receipt:
        receipt_path = compile_receipt_pdf(
            order,
            dp_paid_idr=dp_paid_idr,
            final_amount_idr=int(order.get("final_amount_idr") or order.get("estimated_amount_idr") or 0),
            out_path=out_dir / "kuitansi.pdf",
        )
        bundle_files.append(receipt_path)

    zip_path = out_dir / zip_name
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for f in bundle_files:
            if f.exists():
                zf.write(f, arcname=f.name)

    return {
        "zip_path": str(zip_path),
        "docx_path": str(docx_path),
        "pdf_path": str(pdf_path),
        "pdf_renderer": pdf_info["renderer"],
        "txt_path": str(txt_path),
        "receipt_path": str(receipt_path) if receipt_path else None,
    }
