"""Integrasi Midtrans Snap untuk Ngaji Tahawwulat (prefix OTB-, SHA-512 webhook, idempotensi)."""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import secrets
from typing import Any

import httpx

from app.config import Settings
from app.db import Database, utc_now_iso


def build_midtrans_order_id(item_id: str) -> str:
    tag = "".join(c for c in item_id.upper() if c.isalnum())[:10] or "BOOK"
    suffix = secrets.token_hex(4).upper()
    return f"OTB-{tag}-{suffix}"


def verify_midtrans_signature(
    order_id: str,
    status_code: str,
    gross_amount: str,
    server_key: str,
    provided_signature: str,
) -> bool:
    if not server_key or not provided_signature:
        return False
    raw = f"{order_id}{status_code}{gross_amount}{server_key}"
    expected = hashlib.sha512(raw.encode("utf-8")).hexdigest()
    return hmac.compare_digest(expected.lower(), provided_signature.strip().lower())


def verify_midtrans_signature_any(
    order_id: str,
    status_code: str,
    gross_amount: str,
    candidate_keys: tuple[str, ...] | list[str],
    provided_signature: str,
) -> bool:
    if not provided_signature:
        return False
    for key in candidate_keys:
        if key and verify_midtrans_signature(order_id, status_code, gross_amount, key, provided_signature):
            return True
    return False


async def reconcile_order_with_midtrans(
    *,
    db: Database,
    settings: Settings,
    midtrans_order_id: str,
) -> dict[str, Any] | None:
    """Kueri langsung Midtrans Status API v2 untuk merekonsiliasi pesanan yang masih pending."""
    if not settings.midtrans_server_key or not midtrans_order_id:
        return None
    auth_b64 = base64.b64encode(f"{settings.midtrans_server_key}:".encode("utf-8")).decode("ascii")
    url = f"{settings.midtrans_status_api_base}/v2/{midtrans_order_id}/status"
    try:
        async with httpx.AsyncClient(timeout=8.0) as client:
            resp = await client.get(
                url,
                headers={
                    "Authorization": f"Basic {auth_b64}",
                    "Accept": "application/json",
                },
            )
            if resp.status_code != 200:
                return None
            data = resp.json()
    except Exception:
        return None

    tx_status = str(data.get("transaction_status") or "").strip().lower()
    fraud_status = str(data.get("fraud_status") or "accept").strip().lower()
    tx_id = str(data.get("transaction_id") or "").strip()
    gross_raw = str(data.get("gross_amount") or "0").strip()

    if tx_status in {"settlement", "capture"} and fraud_status in {"accept", ""}:
        try:
            return fulfill_paid_order(db, midtrans_order_id, tx_id, float(gross_raw))
        except Exception:
            return None

    if tx_status in {"expire", "cancel", "deny"}:
        with db.connect() as conn:
            conn.execute(
                "UPDATE orders SET status = ? WHERE midtrans_order_id = ? AND status = 'pending'",
                ("expired" if tx_status == "expire" else "failed", midtrans_order_id),
            )
        return {"status": "expired" if tx_status == "expire" else "failed"}
    return None


async def create_checkout_session(
    *,
    db: Database,
    settings: Settings,
    user_email: str,
    user_name: str,
    user_phone: str,
    item_type: str,
    item_id: str,
    item_title: str,
    amount_idr: int,
    book_ids_snapshot: list[str] | None = None,
) -> dict[str, Any]:
    if amount_idr <= 0:
        raise ValueError("Nominal pembayaran harus lebih dari Rp 0.")

    order_id = f"ORD-{secrets.token_hex(6).upper()}"
    mid_order_id = build_midtrans_order_id(item_id)
    now = utc_now_iso()

    snap_token = ""
    redirect_url = ""

    payload = {
        "transaction_details": {
            "order_id": mid_order_id,
            "gross_amount": int(amount_idr),
        },
        "item_details": [
            {
                "id": item_id[:48],
                "price": int(amount_idr),
                "quantity": 1,
                "name": f"Maktabah Fikih Tahawwulat: {item_title}"[:50],
            }
        ],
        "customer_details": {
            "first_name": (user_name or user_email.split("@")[0])[:50],
            "email": user_email,
            "phone": user_phone,
        },
        "enabled_payments": ["qris", "gopay", "shopeepay", "bca_va", "bni_va", "bri_va", "echannel", "other_va"],
        "expiry": {"unit": "hour", "duration": 24},
    }

    if settings.midtrans_server_key:
        auth_b64 = base64.b64encode(f"{settings.midtrans_server_key}:".encode("utf-8")).decode("ascii")
        headers = {
            "Authorization": f"Basic {auth_b64}",
            "Content-Type": "application/json",
            "Accept": "application/json",
            "X-Override-Notification": settings.midtrans_webhook_override_url,
        }
        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.post(settings.midtrans_snap_api_url, json=payload, headers=headers)
            resp.raise_for_status()
            data = resp.json()
            snap_token = str(data.get("token") or "")
            redirect_url = str(data.get("redirect_url") or "")
    else:
        snap_token = f"dev-snap-{mid_order_id}"
        redirect_url = f"{settings.base_url}/maktabah/dev-checkout/{mid_order_id}"

    snap_json = json.dumps(
        book_ids_snapshot or ([item_id] if item_type == "book" else []),
        ensure_ascii=False,
    )
    with db.connect() as conn:
        conn.execute(
            """
            INSERT INTO orders (
                order_id, midtrans_order_id, user_email, item_type, item_id,
                book_ids_snapshot_json, amount_idr, status, snap_token, redirect_url, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', ?, ?, ?)
            """,
            (order_id, mid_order_id, user_email, item_type, item_id, snap_json, int(amount_idr), snap_token, redirect_url, now),
        )

    return {
        "order_id": order_id,
        "midtrans_order_id": mid_order_id,
        "snap_token": snap_token,
        "redirect_url": redirect_url,
        "amount_idr": int(amount_idr),
        "status": "pending",
    }


def fulfill_paid_order(db: Database, midtrans_order_id: str, midtrans_tx_id: str, paid_amount: float) -> dict[str, Any]:
    """Idempoten: memenuhi pesanan hanya jika belum lunas & nominal > 0."""
    if paid_amount <= 0:
        raise ValueError("Transaksi nominal <= 0 ditolak.")

    with db.connect() as conn:
        conn.execute("BEGIN IMMEDIATE;")
        try:
            row = conn.execute(
                "SELECT * FROM orders WHERE midtrans_order_id = ?",
                (midtrans_order_id,),
            ).fetchone()
            if not row:
                conn.execute("ROLLBACK;")
                raise KeyError("Order tidak ditemukan.")
            if row["status"] == "paid":
                conn.execute("COMMIT;")
                return {"status": "already_paid", "order_id": row["order_id"]}

            if int(round(paid_amount)) < int(row["amount_idr"]):
                conn.execute("ROLLBACK;")
                raise ValueError("Nominal pembayaran kurang dari harga order.")

            if midtrans_tx_id:
                dup = conn.execute(
                    "SELECT order_id FROM orders WHERE midtrans_tx_id = ?",
                    (midtrans_tx_id,),
                ).fetchone()
                if dup:
                    conn.execute("COMMIT;")
                    return {"status": "duplicate_tx", "order_id": dup["order_id"]}

            now = utc_now_iso()
            user_email = str(row["user_email"])
            item_type = str(row["item_type"])
            item_id = str(row["item_id"])
            snap_raw = row["book_ids_snapshot_json"] if "book_ids_snapshot_json" in row.keys() else "[]"
            snap_ids = [str(x) for x in json.loads(snap_raw or "[]")]
            if item_type == "bundle":
                if snap_ids:
                    for bid in snap_ids:
                        Database.grant_book_in_conn(conn, user_email, bid, "midtrans", midtrans_order_id)
                    granted = snap_ids
                else:
                    granted = Database.grant_bundle_in_conn(conn, user_email, item_id, "midtrans", midtrans_order_id)
            else:
                Database.grant_book_in_conn(conn, user_email, item_id, "midtrans", midtrans_order_id)
                granted = [item_id]

            conn.execute(
                """
                UPDATE orders
                SET status = 'paid', midtrans_tx_id = ?, paid_at = ?
                WHERE order_id = ?
                """,
                (midtrans_tx_id or None, now, row["order_id"]),
            )
            conn.execute("COMMIT;")
        except Exception:
            conn.execute("ROLLBACK;")
            raise

    return {"status": "paid", "order_id": row["order_id"], "granted_books": granted}
