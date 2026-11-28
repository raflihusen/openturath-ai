"""Unit tests for preprocess (spread split right->left, hasyiyah, streaming PDF) and deterministic Auto-QC."""
from dataclasses import replace
from pathlib import Path

import pymupdf
import pytest
from PIL import Image, ImageDraw

from app.config import load_settings
from worker.auto_qc import (
    MushafIndex,
    count_arabic_words,
    evaluate_page_qc,
    generate_audit_card_html,
    select_audit_pages,
)
from worker.hermes_driver import HermesDriver, TranscriptionResult
from worker.preprocess import detect_complex_hasyiyah, iter_pdf_pages_streaming, split_double_page_spread


def test_double_page_spread_splits_right_then_left():
    # Create wide spread (1600x1000, ratio 1.6 > 1.25) with bright white right half marker and darker left half
    img = Image.new("RGB", (1600, 1000), (245, 245, 245))
    draw = ImageDraw.Draw(img)
    # Dark center gutter spine shadow at x=790..810
    draw.rectangle([790, 0, 810, 1000], fill=(80, 80, 80))
    # Distinct dark blocks: left side = red-ish dark, right side = blue-ish dark
    draw.rectangle([200, 200, 400, 400], fill=(10, 10, 10))
    draw.rectangle([1200, 200, 1400, 400], fill=(30, 30, 30))

    parts = split_double_page_spread(img)
    assert len(parts) == 2
    assert parts[0][1] == "right"  # Arabic reading order: RIGHT page FIRST!
    assert parts[1][1] == "left"   # LEFT page SECOND!
    assert parts[0][0].width > 600 and parts[1][0].width > 600


def test_portrait_page_not_split():
    img = Image.new("RGB", (800, 1200), (255, 255, 255))
    parts = split_double_page_spread(img)
    assert len(parts) == 1
    assert parts[0][1] == "single"


def test_hasyiyah_detection():
    # Plain centered text page -> False
    plain = Image.new("RGB", (600, 900), (255, 255, 255))
    d1 = ImageDraw.Draw(plain)
    d1.rectangle([150, 200, 450, 700], fill=(40, 40, 40))
    assert detect_complex_hasyiyah(plain) is False

    # Matn + writing in all 4 margin bands -> True
    hasy = Image.new("RGB", (600, 900), (255, 255, 255))
    d2 = ImageDraw.Draw(hasy)
    d2.rectangle([160, 200, 440, 700], fill=(40, 40, 40))  # center matn
    d2.rectangle([10, 160, 70, 740], fill=(40, 40, 40))    # left margin
    d2.rectangle([530, 160, 590, 740], fill=(40, 40, 40))  # right margin
    d2.rectangle([140, 10, 460, 80], fill=(40, 40, 40))    # top margin
    d2.rectangle([140, 820, 460, 890], fill=(40, 40, 40))  # bottom margin
    assert detect_complex_hasyiyah(hasy) is True


def test_streaming_pdf_render_and_cleanup(tmp_path: Path):
    pdf_path = tmp_path / "sample.pdf"
    doc = pymupdf.open()
    for i in range(3):
        p = doc.new_page(width=595, height=842)
        p.insert_text((72, 100), f"Page {i + 1}")
    doc.save(str(pdf_path))
    doc.close()

    work = tmp_path / "work"
    seen = []
    for prep in iter_pdf_pages_streaming(pdf_path, work, cleanup_after_yield=True):
        assert prep.image_path.exists()
        assert max(prep.width, prep.height) <= 2000
        seen.append(prep.image_path)

    assert len(seen) == 3
    # Every temp rendered image must be deleted after yield (anti-OOM & disk hygiene)
    assert all(not p.exists() for p in seen)


def test_auto_qc_word_count_mushaf_syair_anomaly_and_audit_card(tmp_path: Path):
    # Harakat & [غير مقروء] must not inflate word count
    text = "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ [غير مقروء] كِتَابُ الْعِلْمِ"
    assert count_arabic_words(text) == 6

    mushaf = MushafIndex(Path(__file__).resolve().parent.parent / "assets" / "quran_mushaf.json")
    assert mushaf.verify_quote("شَهِدَ اللَّهُ أَنَّهُ لَا إِلَٰهَ إِلَّا هُوَ وَالْمَلَائِكَةُ وَأُولُو الْعِلْمِ") is True
    assert mushaf.verify_quote("آية مختلقة غير موجودة في المصحف") is False

    # Low word count (< 25) on dense inked page -> triggers should_retry=True + broken syair + mushaf mismatch
    bad_res = TranscriptionResult(
        paragraphs=["﴿آية مختلقة غير موجودة﴾ [غير مقروء] نص قصير"],
        verses=[["شطر واحد فقط", ""]],
    )
    rep = evaluate_page_qc(bad_res, ink_ratio=0.12, has_hasyiyah=True, mushaf=mushaf)
    assert rep.should_retry is True
    assert rep.unreadable_marks == 1
    assert any(f.startswith("mushaf_mismatch") for f in rep.flags)
    assert any(f.startswith("broken_syair_pair") for f in rep.flags)
    assert "complex_hasyiyah" in rep.flags

    # Paid Tier guard forbids free tier
    free_cfg = replace(load_settings(), ai_studio_billing_tier="free")
    driver = HermesDriver(free_cfg)
    with pytest.raises(RuntimeError, match="PELANGGARAN PRIVASI"):
        driver.assert_paid_tier_privacy_compliance()

    # 30-second audit card selects 3 random clean + ALL flagged pages
    pages_data = [
        {"page_no": i, "spread_side": "single", "word_count": 200, "qc_flags": ["complex_hasyiyah"] if i in (2, 7) else [], "paragraphs": ["نص عربي"], "verses": []}
        for i in range(1, 11)
    ]
    picked = select_audit_pages(pages_data, random_count=3)
    picked_nos = {p["page_no"] for p in picked}
    assert {2, 7}.issubset(picked_nos)
    assert len(picked) == 5  # 2 flagged + 3 random

    card_path = generate_audit_card_html(
        {"id": "OTM-20261202-001", "customer_name": "Ustadz", "estimated_amount_idr": 1_000_000, "ai_token_cost_idr": 80_000},
        "full",
        pages_data,
        tmp_path / "kartu_qc_full.html",
    )
    html_out = card_path.read_text(encoding="utf-8")
    assert "Kartu Audit 30 Detik" in html_out
    assert "Margin: Rp 920,000" in html_out
