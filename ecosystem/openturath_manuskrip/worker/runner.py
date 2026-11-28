"""Daemon worker orchestrator: trial 3 pages, 5-page sampling, checkpointed full transcription, Auto-QC, revision loop."""
from __future__ import annotations

import json
import logging
import time
from pathlib import Path
from typing import Any

from app.config import Settings, load_settings
from app.db import Database
from app.pricing import (
    compute_estimate_quote,
    compute_final_settlement,
    evaluate_sampling_deviation,
    pick_sample_page_numbers,
)
from app.telegram_bot import TelegramOwnerBot
from worker.auto_qc import MushafIndex, evaluate_page_qc, generate_audit_card_html
from worker.compiler import package_order_zip
from worker.hermes_driver import HermesDriver, HermesPauseError
from worker.preprocess import PreparedPage, count_pdf_pages, iter_pdf_pages_streaming, prepare_image_file

logger = logging.getLogger("openturath.manuskrip.worker")

MAX_PAGE_AUTO_RETRIES = 2


class ManuskripWorker:
    def __init__(self, settings: Settings | None = None):
        self.settings = settings or load_settings()
        self.db = Database(self.settings.db_path)
        self.tg_bot = TelegramOwnerBot(self.settings)
        self.hermes = HermesDriver(self.settings, tg_bot=self.tg_bot)
        self.mushaf = MushafIndex(self.settings.assets_dir / "quran_mushaf.json")

    def _order_dir(self, order_id: str) -> Path:
        d = self.settings.orders_dir / order_id
        d.mkdir(parents=True, exist_ok=True)
        return d

    def _process_single_prepared_page(
        self,
        order: dict[str, Any],
        stage: str,
        prep: PreparedPage,
        prev_tail: list[str],
    ) -> dict[str, Any]:
        oid = order["id"]
        ckpt_dir = self._order_dir(oid) / "pages"
        ckpt_dir.mkdir(parents=True, exist_ok=True)
        ckpt_file = ckpt_dir / f"{stage}_p{prep.page_no:04d}_{prep.spread_side}.json"

        # Resume from checkpoint if already completed cleanly (saves AI tokens on restart)
        if stage == "full" and ckpt_file.exists():
            saved = json.loads(ckpt_file.read_text(encoding="utf-8"))
            if saved.get("status") in {"done", "flagged"}:
                return saved

        self.db.upsert_page_checkpoint(oid, stage, prep.page_no, prep.spread_side, status="running")

        retry_hint = ""
        result = None
        qc = None
        retries = 0
        for attempt in range(MAX_PAGE_AUTO_RETRIES + 1):
            result = self.hermes.transcribe_page(
                prep.image_path,
                include_complete=bool(order["include_complete"]),
                prev_page_tail=prev_tail,
                retry_hint=retry_hint,
            )
            qc = evaluate_page_qc(result, prep.ink_ratio, prep.has_hasyiyah, self.mushaf)
            if not qc.should_retry or attempt >= MAX_PAGE_AUTO_RETRIES:
                retries = attempt
                break
            retries = attempt + 1
            retry_hint = "Halaman ini berisi teks padat namun hasil sebelumnya terlalu sedikit (<25 kata). Baca ulang seluruh baris dengan teliti."

        assert result is not None and qc is not None
        page_status = "flagged" if qc.flags else "done"
        self.db.upsert_page_checkpoint(
            oid,
            stage,
            prep.page_no,
            prep.spread_side,
            status=page_status,
            word_count=qc.word_count,
            unreadable_marks=qc.unreadable_marks,
            has_hasyiyah=prep.has_hasyiyah,
            qc_flags=qc.flags,
            retry_count=retries,
        )

        record = {
            "page_no": prep.page_no,
            "spread_side": prep.spread_side,
            "status": page_status,
            "word_count": qc.word_count,
            "unreadable_marks": qc.unreadable_marks,
            "has_hasyiyah": prep.has_hasyiyah,
            "qc_flags": qc.flags,
            "paragraphs": result.paragraphs,
            "verses": result.verses,
            "footnotes": result.footnotes,
            "notes": result.notes,
            "tail_lines": result.tail_lines,
            "token_cost_idr": result.token_cost_idr,
        }
        ckpt_file.write_text(json.dumps(record, ensure_ascii=False, indent=2), encoding="utf-8")
        return record

    def _iter_input_pages(self, input_dir: Path, work_dir: Path, page_numbers: list[int] | None = None):
        pdfs = sorted(input_dir.glob("*.pdf"))
        if pdfs:
            yield from iter_pdf_pages_streaming(pdfs[0], work_dir, page_numbers=page_numbers)
            return
        imgs = sorted([p for p in input_dir.iterdir() if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}])
        for idx, img_path in enumerate(imgs, start=1):
            if page_numbers is not None and idx not in page_numbers:
                continue
            for prep in prepare_image_file(img_path, work_dir, idx):
                yield prep

    def process_trial(self, order: dict[str, Any]) -> dict[str, Any]:
        oid = order["id"]
        odir = self._order_dir(oid)
        self.db.transition_order(oid, "TRIAL_PROCESSING")

        pages_data: list[dict[str, Any]] = []
        prev_tail: list[str] = []
        total_cost = int(order.get("ai_token_cost_idr") or 0)

        for prep in self._iter_input_pages(odir / "trial_in", odir / "trial_work", page_numbers=[1, 2, 3]):
            rec = self._process_single_prepared_page(order, "trial", prep, prev_tail)
            pages_data.append(rec)
            prev_tail = rec.get("tail_lines") or prev_tail
            total_cost += int(rec.get("token_cost_idr") or 0)

        avg_words = round(sum(p["word_count"] for p in pages_data) / max(1, len(pages_data)))
        updated = self.db.transition_order(
            oid,
            "TRIAL_AWAITING_ACC",
            trial_avg_words=avg_words,
            ai_token_cost_idr=total_cost,
        )
        package_order_zip(updated, pages_data, odir / "trial_out", f"{oid}_trial.zip", include_receipt=False)
        audit_card = generate_audit_card_html(updated, "trial", pages_data, odir / "trial_out" / "kartu_qc_trial.html")
        flagged = [p["page_no"] for p in pages_data if p.get("qc_flags")]
        self.tg_bot.send_audit_card(
            updated,
            stage="trial",
            page_count=len(pages_data),
            flagged_pages=flagged,
            audit_card_url=f"{self.settings.base_url}/audit/{oid}/trial",
        )
        return {"order_id": oid, "trial_avg_words": avg_words, "audit_card": str(audit_card)}

    def process_full_sampling(self, order: dict[str, Any]) -> dict[str, Any]:
        """Take 5 random pages (10%, 30%, 50%, 70%, 90%) before issuing DP 50% invoice."""
        oid = order["id"]
        odir = self._order_dir(oid)
        pdfs = sorted((odir / "full_in").glob("*.pdf"))
        if not pdfs:
            raise FileNotFoundError(f"Berkas kitab penuh tidak ditemukan untuk {oid}")

        total_pages = count_pdf_pages(pdfs[0])
        sample_nums = pick_sample_page_numbers(total_pages)
        sample_counts: list[int] = []
        total_cost = int(order.get("ai_token_cost_idr") or 0)

        for prep in iter_pdf_pages_streaming(pdfs[0], odir / "sample_work", page_numbers=sample_nums):
            rec = self._process_single_prepared_page(order, "sample", prep, prev_tail=[])
            sample_counts.append(rec["word_count"])
            total_cost += int(rec.get("token_cost_idr") or 0)

        eval_res = evaluate_sampling_deviation(int(order.get("trial_avg_words") or 0), sample_counts)
        quote = compute_estimate_quote(
            estimated_pages=total_pages,
            avg_words_per_page=eval_res.adopted_avg_words,
            script_type=order["script_type"],
            include_complete=bool(order["include_complete"]),
        )
        self.db.transition_order(
            oid,
            "FULL_AWAITING_DP",
            estimated_pages=total_pages,
            full_sample_avg_words=eval_res.sample_avg_words,
            sampling_deviation_pct=eval_res.deviation_pct,
            estimated_amount_idr=quote.estimated_amount_idr,
            cap_amount_idr=quote.cap_amount_idr,
            ai_token_cost_idr=total_cost,
        )
        return {
            "order_id": oid,
            "total_pages": total_pages,
            "sample_pages": sample_nums,
            "deviation_pct": eval_res.deviation_pct,
            "estimated_amount_idr": quote.estimated_amount_idr,
            "dp_amount_idr": quote.dp_amount_idr,
        }

    def process_full_book(self, order: dict[str, Any]) -> dict[str, Any]:
        oid = order["id"]
        odir = self._order_dir(oid)
        if order["status"] == "FULL_QUEUED":
            order = self.db.transition_order(oid, "FULL_PROCESSING")

        pages_data: list[dict[str, Any]] = []
        prev_tail: list[str] = []
        total_cost = int(order.get("ai_token_cost_idr") or 0)

        for prep in self._iter_input_pages(odir / "full_in", odir / "full_work"):
            rec = self._process_single_prepared_page(order, "full", prep, prev_tail)
            pages_data.append(rec)
            prev_tail = rec.get("tail_lines") or prev_tail
            total_cost += int(rec.get("token_cost_idr") or 0)

        self.db.transition_order(oid, "FULL_QC")
        actual_words = sum(int(p["word_count"]) for p in pages_data)
        dp_paid = self.db.get_paid_dp_amount(oid)
        settlement = compute_final_settlement(
            actual_word_count=actual_words,
            script_type=order["script_type"],
            include_complete=bool(order["include_complete"]),
            cap_amount_idr=int(order.get("cap_amount_idr") or 0),
            dp_paid_idr=dp_paid,
        )
        updated = self.db.transition_order(
            oid,
            "FULL_AWAITING_ACC",
            actual_word_count=actual_words,
            final_amount_idr=settlement.final_amount_idr,
            ai_token_cost_idr=total_cost,
        )
        package_order_zip(updated, pages_data, odir / "final", f"{oid}.zip", include_receipt=True, dp_paid_idr=dp_paid)
        audit_card = generate_audit_card_html(updated, "full", pages_data, odir / "final" / "kartu_qc_full.html")
        flagged = [p["page_no"] for p in pages_data if p.get("qc_flags")]
        self.tg_bot.send_audit_card(
            updated,
            stage="full",
            page_count=len(pages_data),
            flagged_pages=flagged,
            audit_card_url=f"{self.settings.base_url}/audit/{oid}/full",
        )
        return {"order_id": oid, "actual_word_count": actual_words, "final_amount_idr": settlement.final_amount_idr, "audit_card": str(audit_card)}

    def process_revision(self, order: dict[str, Any]) -> dict[str, Any]:
        oid = order["id"]
        odir = self._order_dir(oid)
        with self.db.connect() as conn:
            rev = conn.execute(
                "SELECT * FROM revisions WHERE order_id = ? AND status = 'queued' ORDER BY id DESC LIMIT 1",
                (oid,),
            ).fetchone()
        if not rev:
            return {"order_id": oid, "status": "no_queued_revision"}

        target_pages: list[int] = json.loads(rev["page_numbers_json"])
        note = rev["customer_note"]
        ckpt_dir = odir / "pages"
        reprocessed: list[dict[str, Any]] = []

        for prep in self._iter_input_pages(odir / "full_in", odir / "revisions", page_numbers=target_pages):
            result = self.hermes.transcribe_page(
                prep.image_path,
                include_complete=bool(order["include_complete"]),
                retry_hint=f"Revisi laporan pelanggan: {note}",
            )
            qc = evaluate_page_qc(result, prep.ink_ratio, prep.has_hasyiyah, self.mushaf)
            rec = {
                "page_no": prep.page_no,
                "spread_side": prep.spread_side,
                "status": "done",
                "word_count": qc.word_count,
                "unreadable_marks": qc.unreadable_marks,
                "has_hasyiyah": prep.has_hasyiyah,
                "qc_flags": qc.flags,
                "paragraphs": result.paragraphs,
                "verses": result.verses,
                "footnotes": result.footnotes,
                "notes": result.notes,
                "tail_lines": result.tail_lines,
                "token_cost_idr": result.token_cost_idr,
            }
            (ckpt_dir / f"full_p{prep.page_no:04d}_{prep.spread_side}.json").write_text(
                json.dumps(rec, ensure_ascii=False, indent=2), encoding="utf-8"
            )
            self.db.upsert_page_checkpoint(oid, "revision", prep.page_no, prep.spread_side, status="done", word_count=qc.word_count)
            reprocessed.append(rec)

        # Reload all checkpoints to recompile full ZIP
        all_pages = [
            json.loads(p.read_text(encoding="utf-8"))
            for p in sorted(ckpt_dir.glob("full_p*.json"))
        ]
        dp_paid = self.db.get_paid_dp_amount(oid)
        package_order_zip(order, all_pages, odir / "final", f"{oid}.zip", include_receipt=True, dp_paid_idr=dp_paid)
        generate_audit_card_html(order, "revision", reprocessed, odir / "final" / "kartu_qc_revision.html")
        updated = self.db.transition_order(oid, "FULL_AWAITING_ACC")
        self.tg_bot.send_audit_card(
            updated,
            stage="revision",
            page_count=len(reprocessed),
            flagged_pages=target_pages,
            audit_card_url=f"{self.settings.base_url}/audit/{oid}/revision",
        )
        return {"order_id": oid, "revised_pages": target_pages}

    def run_once(self) -> int:
        processed = 0
        with self.db.connect() as conn:
            rows = conn.execute(
                """
                SELECT * FROM orders
                WHERE status IN ('TRIAL_QUEUED', 'FULL_SAMPLING', 'FULL_QUEUED', 'REVISION_PROCESSING')
                ORDER BY created_at ASC
                """
            ).fetchall()
        for row in rows:
            order = dict(row)
            st = order["status"]
            try:
                if st == "TRIAL_QUEUED":
                    self.process_trial(order)
                elif st == "FULL_SAMPLING":
                    self.process_full_sampling(order)
                elif st == "FULL_QUEUED":
                    self.process_full_book(order)
                elif st == "REVISION_PROCESSING":
                    self.process_revision(order)
                processed += 1
            except HermesPauseError:
                logger.error("Worker paused by circuit breaker after 5 consecutive AI errors.")
                raise
            except Exception as exc:
                logger.exception("Failed processing order %s (%s): %s", order["id"], st, exc)
        return processed

    def run_forever(self, poll_interval_sec: float = 5.0) -> None:
        logger.info("OpenTurath Manuskrip worker started (model=%s, bot=@%s)", self.settings.ai_studio_model, self.settings.telegram_bot_username)
        while True:
            try:
                n = self.run_once()
                if n == 0:
                    time.sleep(poll_interval_sec)
            except HermesPauseError:
                logger.error("Worker paused for 300s after consecutive AI errors.")
                time.sleep(300)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    ManuskripWorker().run_forever()
