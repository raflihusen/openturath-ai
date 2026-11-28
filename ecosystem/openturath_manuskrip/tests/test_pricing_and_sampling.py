"""Unit tests for official tariffs, uniform DP 50% (min Rp 50.000), +10% cap, and 5-page sampling."""
from app.pricing import (
    compute_estimate_quote,
    compute_final_settlement,
    evaluate_sampling_deviation,
    pick_sample_page_numbers,
    rate_per_word_idr,
)


def test_official_rates():
    assert rate_per_word_idr("printed", False) == 20
    assert rate_per_word_idr("printed", True) == 30
    assert rate_per_word_idr("handwritten", False) == 30
    assert rate_per_word_idr("handwritten", True) == 40


def test_uniform_dp_50_and_min_50k():
    # Standard 400-page handwritten book (250 words/page = 100,000 words * Rp 30 = Rp 3,000,000)
    q = compute_estimate_quote(400, 250, "handwritten", False)
    assert q.estimated_amount_idr == 3_000_000
    assert q.cap_amount_idr == 3_300_000
    assert q.dp_amount_idr == 1_500_000
    assert q.estimated_balance_idr == 1_500_000

    # Small order (Rp 60,000 total -> min DP Rp 50,000, balance Rp 10,000)
    q_small = compute_estimate_quote(4, 500, "handwritten", False)
    assert q_small.estimated_amount_idr == 60_000
    assert q_small.dp_amount_idr == 50_000
    assert q_small.estimated_balance_idr == 10_000

    # Tiny order under Rp 50,000 -> DP capped at total (never exceeds total)
    q_tiny = compute_estimate_quote(2, 200, "printed", False)
    assert q_tiny.estimated_amount_idr == 8_000
    assert q_tiny.dp_amount_idr == 8_000
    assert q_tiny.estimated_balance_idr == 0


def test_final_settlement_cap_and_zero_refund():
    # Case A: actual words denser (+25%) -> clamped at cap (+10%)
    s_dense = compute_final_settlement(
        actual_word_count=125_000,
        script_type="handwritten",
        include_complete=False,
        cap_amount_idr=3_300_000,
        dp_paid_idr=1_500_000,
    )
    assert s_dense.raw_amount_idr == 3_750_000
    assert s_dense.cap_applied is True
    assert s_dense.final_amount_idr == 3_300_000
    assert s_dense.remaining_balance_idr == 1_800_000

    # Case B: actual words lighter (-15%) -> balance drops automatically, zero refund needed
    s_light = compute_final_settlement(
        actual_word_count=85_000,
        script_type="handwritten",
        include_complete=False,
        cap_amount_idr=3_300_000,
        dp_paid_idr=1_500_000,
    )
    assert s_light.cap_applied is False
    assert s_light.final_amount_idr == 2_550_000
    assert s_light.remaining_balance_idr == 1_050_000


def test_sampling_5_pages_and_deviation_over_20_pct():
    assert pick_sample_page_numbers(400) == [40, 120, 200, 280, 360]
    assert pick_sample_page_numbers(3) == [1, 2, 3]

    # Within 20% -> keeps trial average
    ev_ok = evaluate_sampling_deviation(200, [210, 215, 220, 205, 210])
    assert ev_ok.exceeded_threshold is False
    assert ev_ok.adopted_avg_words == 200

    # Above 20% (anti-cherry-picking) -> adopts sample average transparently before DP
    ev_high = evaluate_sampling_deviation(150, [240, 250, 260, 250, 250])
    assert ev_high.exceeded_threshold is True
    assert ev_high.sample_avg_words == 250
    assert ev_high.deviation_pct > 20.0
    assert ev_high.adopted_avg_words == 250
