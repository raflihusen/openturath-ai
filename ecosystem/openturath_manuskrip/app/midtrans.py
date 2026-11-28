"""Midtrans Snap integration (prefix OTM-, X-Override-Notification, 24h expiry, SHA-512 idempotent webhook)."""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import secrets
from datetime import datetime, timedelta, timezone
from typing import Any

import httpx

from app.config import Settings
from app.db import Database, utc_now_iso

QRIS_PRIORITY_SMALL_THRESHOLD_IDR = 500_000


def build_midtrans_order_id(order_id: str, phase: str) -> str:
    """Prefix OTM- for isolating Manuskrip orders from existing subscription account."""
    clean = order_id if order_id.startswith("OTM-") else f"OTM-{order_id}"
    tag = "DP" if phase == "dp_50" else "BAL"
    suffix = secrets.token_hex(2).upper()
    return f"{clean}-{tag}-{suffix}"


def verify_midtrans_signature(
    midtrans_order_id: str,
    status_code: str,
    gross_amount: str,
    server_key: str,
    provided_signature: str,
) -> bool:
    if not server_key or not provided_signature:
        return False
    raw = f"{midtrans_order_id}{status_code}{gross_amount}{server_key}"
    expected = hashlib.sha512(raw.encode("utf-8")).hexdigest()
    return hmac.compare_digest(expected.lower(), provided_signature.strip().lower())


def _is_expired(expires_at_iso: str) -> bool:
    try:
        exp = datetime.strptime(expires_at_iso, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        return datetime.now(timezone.utc) >= exp
    except ValueError:
        return True


async def create_or_get_snap_session(
    db: Database,
    settings: Settings,
    order: dict[str, Any],
    phase: str,
    amount_idr: int,
    force_regenerate: bool = False,
) -> dict[str, Any]:
    if phase not in {"dp_50", "balance_50"}:
        raise ValueError("Fase pembayaran tidak valid.")
    if amount_idr <= 0:
        raise ValueError("Nominal pembayaran harus lebih dari Rp 0.")

    # Reuse active non-expired pending payment unless force_regenerate
    if not force_regenerate:
        with db.connect() as conn:
            existing = conn.execute(
                """
                SELECT * FROM payments
                WHERE order_id = ? AND phase = ? AND status = 'pending'
                ORDER BY id DESC LIMIT 1
                """,
                (order["id"], phase),
            ).fetchone()
            if existing and not _is_expired(existing["expires_at"]) and existing["snap_token"]:
                return {
                    "midtrans_order_id": existing["midtrans_order_id"],
                    "snap_token": existing["snap_token"],
                    "redirect_url": existing["redirect_url"],
                    "amount_idr": existing["amount_idr"],
                    "expires_at": existing["expires_at"],
                    "reused": True,
                }

    mid_order_id = build_midtrans_order_id(order["id"], phase)
    expires_at = (datetime.now(timezone.utc) + timedelta(hours=24)).strftime("%Y-%m-%dT%H:%M:%SZ")

    # Prioritize QRIS for small amounts to minimize MDR
    enabled_payments = (
        ["qris", "gopay", "shopeepay", "bca_va", "bni_va", "bri_va", "other_va"]
        if amount_idr <= QRIS_PRIORITY_SMALL_THRESHOLD_IDR
        else ["qris", "bca_va", "bni_va", "bri_va", "echannel", "permata_va", "other_va", "gopay"]
    )

    payload = {
        "transaction_details": {
            "order_id": mid_order_id,
            "gross_amount": int(amount_idr),
        },
        "item_details": [
            {
                "id": f"{order['id']}-{phase}",
                "price": int(amount_idr),
                "quantity": 1,
                "name": f"OpenTurath Manuskrip ({'DP 50%' if phase == 'dp_50' else 'Pelunasan'}) {order['id']}"[:50],
            }
        ],
        "customer_details": {
            "first_name": order["customer_name"][:50],
            "email": order["customer_email"],
            "phone": order.get("customer_wa") or "",
        },
        "enabled_payments": enabled_payments,
        "expiry": {
            "unit": "hour",
            "duration": 24,
        },
    }

    if settings.midtrans_server_key:
        auth_b64 = base64.b64encode(f"{settings.midtrans_server_key}:".encode("utf-8")).decode("ascii")
        headers = {
            "Accept": "application/json",
            "Content-Type": "application/json",
            "Authorization": f"Basic {auth_b64}",
            "X-Override-Notification": settings.midtrans_webhook_override_url,
        }
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(settings.midtrans_snap_api_url, headers=headers, json=payload)
            if resp.status_code not in {200, 201}:
                raise RuntimeError(f"Midtrans Snap error ({resp.status_code}): {resp.text[:240]}")
            data = resp.json()
            snap_token = data["token"]
            redirect_url = data.get("redirect_url", "")
    else:
        if settings.env == "production":
            raise RuntimeError("MIDTRANS_SERVER_KEY wajib dikonfigurasi di produksi.")
        snap_token = f"dev-snap-{secrets.token_hex(8)}"
        redirect_url = f"{settings.base_url}/order.html?id={order['id']}"

    with db.connect() as conn:
        conn.execute(
            """
            INSERT INTO payments
                (order_id, phase, midtrans_order_id, amount_idr, status, snap_token, redirect_url, expires_at, created_at)
            VALUES (?, ?, ?, ?, 'pending', ?, ?, ?, ?)
            """,
            (order["id"], phase, mid_order_id, int(amount_idr), snap_token, redirect_url, expires_at, utc_now_iso()),
        )

    return {
        "midtrans_order_id": mid_order_id,
        "snap_token": snap_token,
        "redirect_url": redirect_url,
        "amount_idr": int(amount_idr),
        "expires_at": expires_at,
        "reused": False,
    }


def process_midtrans_webhook(
    db: Database,
    settings: Settings,
    payload: dict[str, Any],
) -> dict[str, Any]:
    """Verify SHA-512 signature, reject amount <= 0, deduplicate by UNIQUE midtrans_tx_id, transition order."""
    mid_order_id = str(payload.get("order_id", "")).strip()
    status_code = str(payload.get("status_code", "")).strip()
    gross_amount_str = str(payload.get("gross_amount", "")).strip()
    signature_key = str(payload.get("signature_key", "")).strip()
    tx_id = str(payload.get("transaction_id", "")).strip()
    tx_status = str(payload.get("transaction_status", "")).strip().lower()
    fraud_status = str(payload.get("fraud_status", "accept")).strip().lower()
    payment_type = str(payload.get("payment_type", "")).strip()

    if not mid_order_id.startswith("OTM-"):
        return {"status": "ignored_non_manuskrip_prefix"}

    if settings.midtrans_server_key:
        ok = verify_midtrans_signature(
            mid_order_id,
            status_code,
            gross_amount_str,
            settings.midtrans_server_key,
            signature_key,
        )
        if not ok:
            raise PermissionError("Tanda tangan webhook Midtrans tidak valid.")

    try:
        gross_amount = int(round(float(gross_amount_str)))
    except ValueError as exc:
        raise ValueError("gross_amount tidak valid.") from exc

    if gross_amount <= 0:
        raise ValueError("Transaksi dengan amount <= 0 ditolak (aturan idempotensi & keamanan).")

    if not tx_id:
        raise ValueError("transaction_id Midtrans kosong.")

    is_paid = tx_status in {"settlement", "capture"} and fraud_status not in {"deny", "challenge"}
    is_failed = tx_status in {"deny", "cancel", "expire"}

    with db.connect() as conn:
        # Strict idempotency check on midtrans_tx_id
        dup = conn.execute(
            "SELECT id, order_id, status FROM payments WHERE midtrans_tx_id = ?",
            (tx_id,),
        ).fetchone()
        if dup and dup["status"] == "paid":
            return {"status": "duplicate_ignored", "order_id": dup["order_id"], "transaction_id": tx_id}

        pay_row = conn.execute(
            "SELECT * FROM payments WHERE midtrans_order_id = ?",
            (mid_order_id,),
        ).fetchone()
        if not pay_row:
            raise KeyError(f"Midtrans order_id tidak ditemukan: {mid_order_id}")

        order_id = pay_row["order_id"]
        phase = pay_row["phase"]
        now = utc_now_iso()

        if is_paid:
            if gross_amount < int(pay_row["amount_idr"]):
                raise ValueError("Nominal pembayaran kurang dari tagihan invoice.")
            conn.execute(
                """
                UPDATE payments
                SET midtrans_tx_id = ?, payment_type = ?, status = 'paid', paid_at = ?, raw_webhook_json = ?
                WHERE id = ?
                """,
                (tx_id, payment_type, now, json.dumps(payload, ensure_ascii=False), pay_row["id"]),
            )
        elif is_failed:
            conn.execute(
                """
                UPDATE payments
                SET midtrans_tx_id = COALESCE(midtrans_tx_id, ?), payment_type = ?, status = ?, raw_webhook_json = ?
                WHERE id = ?
                """,
                (tx_id, payment_type, tx_status, json.dumps(payload, ensure_ascii=False), pay_row["id"]),
            )
            return {"status": f"recorded_{tx_status}", "order_id": order_id}
        else:
            conn.execute(
                "UPDATE payments SET payment_type = ?, raw_webhook_json = ? WHERE id = ?",
                (payment_type, json.dumps(payload, ensure_ascii=False), pay_row["id"]),
            )
            return {"status": f"recorded_{tx_status or 'pending'}", "order_id": order_id}

    # Transition order outside payment commit
    order = db.get_order(order_id)
    if not order:
        return {"status": "paid_order_missing", "order_id": order_id}

    if phase == "dp_50" and order["status"] == "FULL_AWAITING_DP":
        db.transition_order(order_id, "FULL_QUEUED")
        return {"status": "dp_settled", "order_id": order_id, "new_order_status": "FULL_QUEUED"}

    if phase == "balance_50" and order["status"] == "AWAITING_BALANCE":
        db.transition_order(order_id, "DELIVERED", completed_at=utc_now_iso())
        return {"status": "balance_settled", "order_id": order_id, "new_order_status": "DELIVERED"}

    return {"status": "paid_no_transition_needed", "order_id": order_id, "order_status": order["status"]}
