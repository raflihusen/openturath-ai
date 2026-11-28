"""Deterministic Python Auto-QC (cost Rp 0) + 30-Second Visual Audit Card generator."""
from __future__ import annotations

import html
import json
import random
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from worker.hermes_driver import TranscriptionResult

_ARABIC_DIACRITICS_RE = re.compile(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]")
_QURAN_QUOTE_RE = re.compile(r"﴿([^﴾]+)﴾")
_UNREADABLE_TOKEN = "[غير مقروء]"
_PURE_WORD_RE = re.compile(r"[\u0621-\u063A\u0641-\u064A]+")


def normalize_arabic_skeleton(text: str) -> str:
    """Strip harakat, tatweel, and unify alef/ya/ta-marbuta forms for deterministic mushaf verification."""
    s = _ARABIC_DIACRITICS_RE.sub("", text or "")
    s = s.replace("أ", "ا").replace("إ", "ا").replace("آ", "ا").replace("ٱ", "ا")
    s = s.replace("ى", "ي").replace("ة", "ه")
    s = re.sub(r"[^\u0621-\u064A\s]", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def count_arabic_words(text: str) -> int:
    """Count pure Arabic words without harakat, [غير مقروء] markers, or page numbers (matches MS Word)."""
    cleaned = (text or "").replace(_UNREADABLE_TOKEN, " ")
    cleaned = _ARABIC_DIACRITICS_RE.sub("", cleaned)
    return len(_PURE_WORD_RE.findall(cleaned))


def count_unreadable_marks(text: str) -> int:
    return (text or "").count(_UNREADABLE_TOKEN)


class MushafIndex:
    def __init__(self, json_path: Path):
        self.normalized_verses: set[str] = set()
        if json_path.exists():
            data = json.loads(json_path.read_text(encoding="utf-8"))
            for item in data.get("verses", []):
                norm = normalize_arabic_skeleton(item.get("text", ""))
                if norm:
                    self.normalized_verses.add(norm)

    def verify_quote(self, quote: str) -> bool:
        if not self.normalized_verses:
            return True
        norm = normalize_arabic_skeleton(quote)
        if not norm:
            return False
        if norm in self.normalized_verses:
            return True
        # Allow substring match when manuscript quotes part of a longer ayah
        return any(norm in full or full in norm for full in self.normalized_verses)


@dataclass
class PageQCReport:
    word_count: int
    unreadable_marks: int
    flags: list[str] = field(default_factory=list)
    should_retry: bool = False


def evaluate_page_qc(
    result: TranscriptionResult,
    ink_ratio: float,
    has_hasyiyah: bool,
    mushaf: MushafIndex,
) -> PageQCReport:
    full_text = result.full_arabic_text()
    words = count_arabic_words(full_text)
    unreadable = count_unreadable_marks(full_text)
    flags: list[str] = []
    should_retry = False

    # 1. Verify every ﴿...﴾ Quran quote against local mushaf index
    for quote in _QURAN_QUOTE_RE.findall(full_text):
        if not mushaf.verify_quote(quote):
            flags.append(f"mushaf_mismatch:{quote[:40]}")

    # 2. Verify 2-syatr poetry integrity ([sadr, ajuz])
    for idx, pair in enumerate(result.verses, start=1):
        if not isinstance(pair, list) or len(pair) != 2 or not pair[0].strip() or not pair[1].strip():
            flags.append(f"broken_syair_pair:{idx}")
        else:
            w1 = count_arabic_words(pair[0])
            w2 = count_arabic_words(pair[1])
            if w1 < 2 or w2 < 2:
                flags.append(f"short_syair_half:{idx}")

    # 3. Ink density vs low word count anomaly (< 25 words on inked page -> trigger retry)
    if ink_ratio >= 0.04 and words < 25:
        flags.append(f"low_word_anomaly:words={words},ink={ink_ratio:.3f}")
        should_retry = True

    if has_hasyiyah:
        flags.append("complex_hasyiyah")

    if unreadable > 0:
        flags.append(f"unreadable_marks:{unreadable}")

    return PageQCReport(
        word_count=words,
        unreadable_marks=unreadable,
        flags=flags,
        should_retry=should_retry,
    )


def select_audit_pages(pages_data: list[dict[str, Any]], random_count: int = 3, seed: int = 1369) -> list[dict[str, Any]]:
    """Select 3 random pages + ALL pages with qc_flags, has_hasyiyah, or unreadable_marks."""
    flagged = [
        p for p in pages_data
        if p.get("qc_flags") or p.get("has_hasyiyah") or int(p.get("unreadable_marks") or 0) > 0
    ]
    flagged_keys = {(p["page_no"], p.get("spread_side", "single")) for p in flagged}
    clean = [p for p in pages_data if (p["page_no"], p.get("spread_side", "single")) not in flagged_keys]

    rng = random.Random(seed)
    picked_random = rng.sample(clean, min(random_count, len(clean))) if clean else []
    combined = flagged + picked_random
    combined.sort(key=lambda x: (x["page_no"], 0 if x.get("spread_side") == "right" else 1))
    return combined


def generate_audit_card_html(
    order: dict[str, Any],
    stage: str,
    pages_data: list[dict[str, Any]],
    out_path: Path,
) -> Path:
    """Build standalone 30-Second Visual Audit Card (side-by-side scan vs RTL Arabic output)."""
    selected = select_audit_pages(pages_data)
    revenue = int(order.get("final_amount_idr") or order.get("estimated_amount_idr") or 0)
    token_cost = int(order.get("ai_token_cost_idr") or 0)
    margin = revenue - token_cost

    cards_html: list[str] = []
    for p in selected:
        flags = p.get("qc_flags") or []
        badge = ", ".join(flags) if flags else "Sampel acak (bersih)"
        text_html = "".join(f"<p>{html.escape(par)}</p>" for par in (p.get("paragraphs") or []))
        verses_html = "".join(
            f"<div class='vs'><span>{html.escape(v[0])}</span><span>{html.escape(v[1])}</span></div>"
            for v in (p.get("verses") or []) if len(v) == 2
        )
        fns_html = ""
        if p.get("footnotes"):
            fns_html = "<div class='fns'>" + "".join(f"<p>{html.escape(f)}</p>" for f in p["footnotes"]) + "</div>"

        img_tag = (
            f"<img src='{html.escape(str(p.get('scan_preview_uri', '')))}' alt='Scan hal {p['page_no']}'>"
            if p.get("scan_preview_uri")
            else "<div class='noscan'>Pratinjau scan tersedia di storage VPS</div>"
        )
        cards_html.append(
            f"""
            <article class="card">
              <header class="chead">
                <strong>Halaman {p['page_no']} ({html.escape(str(p.get('spread_side', 'single')))}) · {int(p.get('word_count') or 0)} kata</strong>
                <span class="flag">{html.escape(badge)}</span>
              </header>
              <div class="pair">
                <div class="scan">{img_tag}</div>
                <div class="out" lang="ar" dir="rtl">{text_html}{verses_html}{fns_html}</div>
              </div>
            </article>
            """
        )

    doc = f"""<!doctype html>
<html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Kartu Audit 30 Detik: {html.escape(order['id'])} ({html.escape(stage)})</title>
<style>
  body{{font-family:system-ui,-apple-system,sans-serif;background:#FAFAFA;color:#111113;margin:0;padding:20px;line-height:1.55}}
  .top{{max-width:1100px;margin:0 auto 20px;background:#111113;color:#FAFAFA;padding:20px 24px;border-radius:16px}}
  .top h1{{margin:0 0 6px;font-size:20px}} .meta{{font-size:14px;color:#C7C8CE}}
  .wrap{{max-width:1100px;margin:0 auto;display:grid;gap:18px}}
  .card{{background:#FFF;border:1px solid #D4D4D8;border-radius:16px;overflow:hidden}}
  .chead{{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:12px 18px;background:#F4F4F5;border-bottom:1px solid #D4D4D8;font-size:14px}}
  .flag{{background:#111113;color:#FFF;padding:3px 10px;border-radius:999px;font-size:12px}}
  .pair{{display:grid;grid-template-columns:1fr 1fr;gap:0}}
  .scan{{padding:16px;background:#F4F4F5;border-right:1px solid #E4E4E7;display:grid;place-items:center}}
  .scan img{{max-width:100%;height:auto;border-radius:8px;border:1px solid #D4D4D8}}
  .noscan{{color:#59595E;font-size:13px}}
  .out{{padding:20px 24px;font-family:"Scheherazade New","Amiri",serif;font-size:21px;line-height:1.95}}
  .vs{{display:flex;justify-content:space-between;gap:16px;text-align:center;margin:8px 0}}
  .vs span{{flex:1}}
  .fns{{margin-top:12px;padding-top:8px;border-top:1px solid #D4D4D8;font-size:16px;color:#4B4C52}}
  @media(max-width:800px){{.pair{{grid-template-columns:1fr}}.scan{{border-right:0;border-bottom:1px solid #E4E4E7}}}}
</style></head><body>
<div class="top">
  <h1>Kartu Audit 30 Detik · {html.escape(order['id'])} ({html.escape(stage.upper())})</h1>
  <div class="meta">Pemesan: {html.escape(order['customer_name'])} · Total diperiksa: {len(selected)}/{len(pages_data)} hal · Omzet: Rp {revenue:,} · Biaya AI: Rp {token_cost:,} · Margin: Rp {margin:,}</div>
</div>
<main class="wrap">{''.join(cards_html) or '<p>Tidak ada halaman untuk ditampilkan.</p>'}</main>
</body></html>"""

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(doc, encoding="utf-8")
    return out_path
