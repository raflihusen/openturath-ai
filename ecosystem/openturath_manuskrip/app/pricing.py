"""Official tariff engine, uniform DP 50% (min Rp 50.000), +10% cap, and 5-page sampling verifier."""
from __future__ import annotations

from dataclasses import dataclass

RATE_PRINTED_IDR = 20
RATE_HANDWRITTEN_IDR = 30
ADDON_COMPLETE_IDR = 10
MIN_DP_IDR = 50_000
CAP_MULTIPLIER = 1.10
SAMPLING_DEVIATION_THRESHOLD_PCT = 20.0
SAMPLE_PERCENTILES = (0.10, 0.30, 0.50, 0.70, 0.90)


def rate_per_word_idr(script_type: str, include_complete: bool) -> int:
    base = RATE_PRINTED_IDR if script_type == "printed" else RATE_HANDWRITTEN_IDR
    return base + (ADDON_COMPLETE_IDR if include_complete else 0)


@dataclass(frozen=True)
class EstimateQuote:
    rate_idr: int
    estimated_words: int
    estimated_amount_idr: int
    cap_amount_idr: int
    dp_amount_idr: int
    estimated_balance_idr: int


def compute_estimate_quote(
    estimated_pages: int,
    avg_words_per_page: int,
    script_type: str,
    include_complete: bool,
) -> EstimateQuote:
    pages = max(0, int(estimated_pages))
    avg_w = max(0, int(avg_words_per_page))
    rate = rate_per_word_idr(script_type, include_complete)
    est_words = pages * avg_w
    est_amount = est_words * rate
    cap_amount = round(est_amount * CAP_MULTIPLIER)
    if est_amount <= 0:
        dp = 0
    else:
        dp = min(est_amount, max(MIN_DP_IDR, round(est_amount * 0.5)))
    balance = max(0, est_amount - dp)
    return EstimateQuote(
        rate_idr=rate,
        estimated_words=est_words,
        estimated_amount_idr=est_amount,
        cap_amount_idr=cap_amount,
        dp_amount_idr=dp,
        estimated_balance_idr=balance,
    )


@dataclass(frozen=True)
class FinalSettlement:
    actual_word_count: int
    raw_amount_idr: int
    cap_amount_idr: int
    final_amount_idr: int
    cap_applied: bool
    dp_paid_idr: int
    remaining_balance_idr: int


def compute_final_settlement(
    actual_word_count: int,
    script_type: str,
    include_complete: bool,
    cap_amount_idr: int,
    dp_paid_idr: int,
) -> FinalSettlement:
    """Actual words * rate, capped at estimate * 1.10; never negative balance (zero manual refund)."""
    words = max(0, int(actual_word_count))
    rate = rate_per_word_idr(script_type, include_complete)
    raw_amount = words * rate
    cap = max(0, int(cap_amount_idr))
    cap_applied = cap > 0 and raw_amount > cap
    final_amount = min(raw_amount, cap) if cap > 0 else raw_amount
    dp_paid = max(0, int(dp_paid_idr))
    remaining = max(0, final_amount - dp_paid)
    return FinalSettlement(
        actual_word_count=words,
        raw_amount_idr=raw_amount,
        cap_amount_idr=cap,
        final_amount_idr=final_amount,
        cap_applied=cap_applied,
        dp_paid_idr=dp_paid,
        remaining_balance_idr=remaining,
    )


def pick_sample_page_numbers(total_pages: int) -> list[int]:
    """Select 5 pages at 10%, 30%, 50%, 70%, 90% (1-based, deduplicated)."""
    if total_pages <= 0:
        return []
    if total_pages <= 5:
        return list(range(1, total_pages + 1))
    picked: list[int] = []
    for p in SAMPLE_PERCENTILES:
        idx = max(1, min(total_pages, round(total_pages * p)))
        if idx not in picked:
            picked.append(idx)
    # Fill if rounding collided on small books
    cand = 1
    while len(picked) < 5 and cand <= total_pages:
        if cand not in picked:
            picked.append(cand)
        cand += 1
    return sorted(picked)


@dataclass(frozen=True)
class SamplingEvaluation:
    trial_avg_words: int
    sample_avg_words: int
    deviation_pct: float
    exceeded_threshold: bool
    adopted_avg_words: int


def evaluate_sampling_deviation(trial_avg_words: int, sample_word_counts: list[int]) -> SamplingEvaluation:
    """Anti-cherry-picking check: if 5-page sample deviates > 20% from trial avg, adopt sample avg."""
    valid = [max(0, int(w)) for w in sample_word_counts]
    sample_avg = round(sum(valid) / len(valid)) if valid else max(1, int(trial_avg_words))
    trial_avg = max(0, int(trial_avg_words))
    if trial_avg <= 0:
        return SamplingEvaluation(
            trial_avg_words=trial_avg,
            sample_avg_words=sample_avg,
            deviation_pct=0.0,
            exceeded_threshold=False,
            adopted_avg_words=sample_avg,
        )
    deviation_pct = ((sample_avg - trial_avg) / trial_avg) * 100.0
    exceeded = abs(deviation_pct) > SAMPLING_DEVIATION_THRESHOLD_PCT
    adopted = sample_avg if exceeded else trial_avg
    return SamplingEvaluation(
        trial_avg_words=trial_avg,
        sample_avg_words=sample_avg,
        deviation_pct=round(deviation_pct, 2),
        exceeded_threshold=exceeded,
        adopted_avg_words=adopted,
    )
