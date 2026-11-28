"""Telegram Owner Bot (@claudehus_bot) — 30-Second Visual Audit Card + 1-Click ACC."""
from __future__ import annotations

import logging
from typing import Any

import httpx

from app.config import Settings
from app.db import Database, utc_now_iso
from app.mailer import Mailer

logger = logging.getLogger("openturath.manuskrip.telegram")


def build_acc_inline_keyboard(order_id: str, stage: str) -> dict[str, Any]:
    return {
        "inline_keyboard": [
            [
                {"text": "ACC & Kirim", "callback_data": f"acc:{order_id}:{stage}"},
                {"text": "Ulangi Halaman Flag", "callback_data": f"retry_flags:{order_id}:{stage}"},
            ],
            [
                {"text": "Tahan / Hubungi WA", "callback_data": f"hold:{order_id}:{stage}"},
            ],
        ]
    }


def format_audit_summary_text(
    order: dict[str, Any],
    stage: str,
    page_count: int,
    flagged_pages: list[int],
    audit_card_url: str,
) -> str:
    revenue = int(order.get("final_amount_idr") or order.get("estimated_amount_idr") or 0)
    token_cost = int(order.get("ai_token_cost_idr") or 0)
    margin = revenue - token_cost
    flags_str = ", ".join(str(p) for p in flagged_pages) if flagged_pages else "Tidak ada (bersih)"
    return (
        f"Kartu Audit 30 Detik ({stage.upper()})\n"
        f"Order: {order['id']}\n"
        f"Pemesan: {order['customer_name']} ({order['customer_email']})\n"
        f"Halaman: {page_count} hal | Kata aktual: {int(order.get('actual_word_count') or 0):,}\n"
        f"Omzet: Rp {revenue:,} | Biaya AI: Rp {token_cost:,} | Margin: Rp {margin:,}\n"
        f"Halaman Flag/QC: {flags_str}\n"
        f"Kartu Audit: {audit_card_url}"
    )


class TelegramOwnerBot:
    """Dedicated Manuskrip Owner Bot using @claudehus_bot."""

    def __init__(self, settings: Settings):
        self.settings = settings
        self.sent_messages: list[dict[str, Any]] = []  # Captured in dev/test

    @property
    def api_base(self) -> str:
        return f"https://api.telegram.org/bot{self.settings.telegram_bot_token}"

    def send_audit_card(
        self,
        order: dict[str, Any],
        stage: str,
        page_count: int,
        flagged_pages: list[int],
        audit_card_url: str,
    ) -> dict[str, Any]:
        text = format_audit_summary_text(order, stage, page_count, flagged_pages, audit_card_url)
        reply_markup = build_acc_inline_keyboard(order["id"], stage)
        payload = {
            "chat_id": self.settings.telegram_owner_chat_id,
            "text": text,
            "reply_markup": reply_markup,
            "disable_web_page_preview": True,
        }
        return self._send_message(payload)

    def send_alert(self, message: str) -> dict[str, Any]:
        payload = {
            "chat_id": self.settings.telegram_owner_chat_id,
            "text": f"[ALERT @claudehus_bot / Manuskrip]\n{message}",
        }
        return self._send_message(payload)

    def _send_message(self, payload: dict[str, Any]) -> dict[str, Any]:
        if not self.settings.telegram_bot_token or not self.settings.telegram_owner_chat_id:
            self.sent_messages.append(payload)
            logger.info("[TG-DEV @%s] %s", self.settings.telegram_bot_username, payload["text"].splitlines()[0])
            return {"ok": True, "dev_captured": True}
        with httpx.Client(timeout=15.0) as client:
            resp = client.post(f"{self.api_base}/sendMessage", json=payload)
            resp.raise_for_status()
            return resp.json()

    def handle_callback(
        self,
        db: Database,
        mailer: Mailer,
        update: dict[str, Any],
    ) -> dict[str, Any]:
        cb = update.get("callback_query") or {}
        data = str(cb.get("data", ""))
        msg = cb.get("message") or {}
        chat_id = str((msg.get("chat") or {}).get("id", ""))
        msg_id = str(msg.get("message_id", ""))

        if self.settings.telegram_owner_chat_id and chat_id != str(self.settings.telegram_owner_chat_id):
            raise PermissionError("Callback Telegram bukan dari pemilik resmi.")

        parts = data.split(":")
        if len(parts) != 3:
            raise ValueError("Format callback_data tidak valid.")
        action, order_id, stage = parts
        order = db.get_order(order_id)
        if not order:
            raise KeyError(f"Order tidak ditemukan: {order_id}")

        db.record_owner_action(order_id, f"{action}:{stage}", telegram_msg_id=msg_id)

        if action == "acc":
            if stage == "trial" and order["status"] == "TRIAL_AWAITING_ACC":
                db.transition_order(order_id, "TRIAL_DELIVERED", owner_acc_at=utc_now_iso())
                mailer.send_trial_delivered(
                    order["customer_email"],
                    order["customer_name"],
                    order_id,
                    f"{self.settings.base_url}/order/{order_id}",
                    int(order.get("trial_avg_words") or 0),
                )
                return {"ok": True, "order_id": order_id, "new_status": "TRIAL_DELIVERED"}

            if stage == "revision" and order["status"] == "FULL_AWAITING_ACC":
                db.transition_order(order_id, "DELIVERED", owner_acc_at=utc_now_iso())
                with db.connect() as conn:
                    conn.execute(
                        "UPDATE revisions SET status = 'resolved', resolved_at = ? WHERE order_id = ? AND status != 'resolved'",
                        (utc_now_iso(), order_id),
                    )
                mailer.send(
                    order["customer_email"],
                    f"Revisi Selesai & ZIP Diperbarui: {order_id}",
                    f"Assalamualaikum {order['customer_name']},\n\nRevisi halaman untuk pesanan {order_id} telah selesai diaudit dan paket ZIP telah diperbarui di halaman status Anda.",
                )
                return {"ok": True, "order_id": order_id, "new_status": "DELIVERED"}

            if order["status"] == "FULL_AWAITING_ACC":
                dp_paid = db.get_paid_dp_amount(order_id)
                final_amt = int(order.get("final_amount_idr") or order.get("estimated_amount_idr") or 0)
                remaining = max(0, final_amt - dp_paid)
                if remaining <= 0:
                    db.transition_order(order_id, "DELIVERED", owner_acc_at=utc_now_iso(), completed_at=utc_now_iso())
                    return {"ok": True, "order_id": order_id, "new_status": "DELIVERED"}
                db.transition_order(order_id, "AWAITING_BALANCE", owner_acc_at=utc_now_iso())
                mailer.send_balance_invoice(
                    order["customer_email"],
                    order["customer_name"],
                    order_id,
                    f"{self.settings.base_url}/order/{order_id}",
                    int(order.get("actual_word_count") or 0),
                    remaining,
                )
                return {"ok": True, "order_id": order_id, "new_status": "AWAITING_BALANCE"}

            return {"ok": True, "order_id": order_id, "new_status": order["status"], "note": "already_processed"}

        if action == "retry_flags":
            with db.connect() as conn:
                conn.execute(
                    "UPDATE order_pages SET status = 'pending', retry_count = retry_count + 1 WHERE order_id = ? AND status = 'flagged'",
                    (order_id,),
                )
            if order["status"] == "TRIAL_AWAITING_ACC":
                db.transition_order(order_id, "TRIAL_PROCESSING")
            elif order["status"] == "FULL_AWAITING_ACC":
                db.transition_order(order_id, "FULL_PROCESSING")
            return {"ok": True, "order_id": order_id, "action": "flagged_pages_requeued"}

        if action == "hold":
            return {"ok": True, "order_id": order_id, "action": "held_for_manual_wa"}

        raise ValueError(f"Aksi callback tidak dikenal: {action}")
