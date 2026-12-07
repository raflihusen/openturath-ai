"""Shared atomic payment fulfillment, identifier resolution, runtime schema migration,
and refund revocation helpers (DEBT-01 + SEC-01 + Refund Revocation).

Used identically by both FastAPI (prod/main.py) and Reaper (prod/reaper_worker.py).
"""
from __future__ import annotations

import datetime
import hashlib
import json
import logging
import sqlite3
from typing import Any, Callable

from prod.constants import (
    duration_days_for_plan,
    escape_tg,
    get_revoke_notebook_ids_for_scope,
    get_share_notebooks_for_scope,
    get_vip_email_set,
    is_user_vip,
    normalize_canonical_scope,
    notify_owner_telegram,
    parse_iso_utc,
)
from prod.seat_allocator import (
    _begin_immediate,
    ensure_seat_schema,
    reserve_seats_for_scope_atomic,
)

logger = logging.getLogger("openturath_fulfillment")

PAID_ORDER_STATUSES = ("paid", "settlement", "success")


def _now_utc() -> datetime.datetime:
    return datetime.datetime.now(datetime.timezone.utc)


def _now_iso() -> str:
    return _now_utc().isoformat()


def ensure_runtime_schema(conn: sqlite3.Connection) -> None:
    """Idempotently creates missing runtime tables, columns, and expression indexes."""
    ensure_seat_schema(conn)
    c = conn.cursor()

    # Additional columns on redeem_codes
    try:
        rc_cols = {r[1] for r in c.execute("PRAGMA table_info(redeem_codes)").fetchall()}
        if "duration_minutes" not in rc_cols:
            c.execute("ALTER TABLE redeem_codes ADD COLUMN duration_minutes INTEGER NOT NULL DEFAULT 0")
        if "entitlement_scope" not in rc_cols:
            c.execute("ALTER TABLE redeem_codes ADD COLUMN entitlement_scope TEXT")
    except sqlite3.OperationalError:
        pass

    # Additional lease columns on provisioning_outbox
    try:
        po_cols = {r[1] for r in c.execute("PRAGMA table_info(provisioning_outbox)").fetchall()}
        if "claimed_by" not in po_cols:
            c.execute("ALTER TABLE provisioning_outbox ADD COLUMN claimed_by TEXT")
        if "claimed_at_utc" not in po_cols:
            c.execute("ALTER TABLE provisioning_outbox ADD COLUMN claimed_at_utc TEXT")
    except sqlite3.OperationalError:
        pass

    # Expression & performance indexes (DEBT-04 + SEC-04)
    for ddl in (
        "CREATE INDEX IF NOT EXISTS idx_users_email_lower ON users(lower(email))",
        "CREATE INDEX IF NOT EXISTS idx_orders_email_lower ON orders(lower(customer_email))",
        "CREATE INDEX IF NOT EXISTS idx_orders_status_created ON orders(lower(status), created_at_utc)",
        "CREATE INDEX IF NOT EXISTS idx_grants_user_active ON access_grants(user_id, is_active)",
        "CREATE INDEX IF NOT EXISTS idx_outbox_pending_priority ON provisioning_outbox(status, desired, next_retry_at_utc, created_at_utc)",
        "CREATE UNIQUE INDEX IF NOT EXISTS idx_voucher_claims_code_device ON voucher_claims(code, device_id) WHERE device_id IS NOT NULL AND device_id != ''",
        """CREATE TABLE IF NOT EXISTS user_sessions (
            token_hash TEXT PRIMARY KEY,
            user_id TEXT NOT NULL,
            email TEXT NOT NULL,
            expires_at_utc TEXT NOT NULL,
            created_at_utc TEXT NOT NULL
        )""",
        "CREATE INDEX IF NOT EXISTS idx_user_sessions_user ON user_sessions(user_id)",
        """CREATE TABLE IF NOT EXISTS diagnostic_reports (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ref TEXT NOT NULL,
            kind TEXT NOT NULL,
            platform TEXT,
            stage TEXT,
            code TEXT,
            category TEXT,
            app_version TEXT,
            build_number TEXT,
            page TEXT,
            payload_json TEXT,
            created_at_utc TEXT NOT NULL
        )""",
        "CREATE INDEX IF NOT EXISTS idx_diag_kind_created ON diagnostic_reports(kind, created_at_utc)",
    ):
        try:
            c.execute(ddl)
        except sqlite3.OperationalError as exc:
            logger.debug("Schema migration index/table notice: %s", exc)
    conn.commit()


def get_user_identifiers(
    email: str,
    db: sqlite3.Connection,
    uid: str | None = None,
) -> list[str]:
    """Resolves all authoritative user IDs for an email.

    SEC-01: NEVER inherits user_id from unpaid/pending orders!
    Only queries orders whose status is genuinely paid/settlement/success.
    """
    email_clean = (email or "").strip().lower()
    ids: set[str] = set()
    if uid and uid.strip():
        ids.add(uid.strip())
    if email_clean:
        ids.update({email_clean, f"web_{email_clean}", f"user_{email_clean}"})
    c = db.cursor()
    if email_clean:
        try:
            for row in c.execute("SELECT id FROM users WHERE lower(email) = ?", (email_clean,)):
                if row["id"]:
                    ids.add(row["id"])
        except Exception:
            pass
        try:
            for row in c.execute(
                """
                SELECT user_id FROM orders
                WHERE lower(customer_email) = ?
                  AND user_id IS NOT NULL
                  AND lower(status) IN ('paid', 'settlement', 'success')
                """,
                (email_clean,),
            ):
                if row["user_id"]:
                    ids.add(row["user_id"])
        except Exception:
            pass
        try:
            for row in c.execute(
                """
                SELECT user_id FROM access_grants
                WHERE lower(user_id) = ? OR lower(user_id) = ? OR lower(user_id) = ?
                """,
                (email_clean, f"user_{email_clean}", f"web_{email_clean}"),
            ):
                if row["user_id"]:
                    ids.add(row["user_id"])
        except Exception:
            pass
    return list(ids)


def normalize_midtrans_status(
    tx_status: str | None,
    fraud_status: str | None = None,
) -> tuple[str, bool, str | None]:
    """Maps Midtrans/DB transaction status into (client_status, is_paid, db_status)."""
    st = (tx_status or "").strip().lower()
    fraud = (fraud_status or "").strip().lower()

    if st in ("paid", "success", "settlement"):
        return ("SUCCESS", True, "paid")
    if st == "capture":
        if fraud == "challenge":
            return ("CHALLENGE", False, "challenge")
        if fraud == "deny":
            return ("DENIED", False, "denied")
        if fraud == "accept" or not fraud:
            return ("SUCCESS", True, "paid")
        return ("CAPTURE", False, "capture")
    if st == "authorize":
        return ("AUTHORIZE", False, "authorize")
    if st == "challenge":
        return ("CHALLENGE", False, "challenge")
    if st == "pending":
        return ("PENDING", False, None)
    if st in ("expire", "expired"):
        return ("EXPIRED", False, "expired")
    if st in ("cancel", "cancelled", "canceled"):
        return ("CANCELLED", False, "cancelled")
    if st in ("deny", "denied"):
        return ("DENIED", False, "denied")
    if st in ("failure", "failed"):
        return ("FAILED", False, "failed")
    if st == "refund":
        return ("REFUND", False, "refunded")
    if st == "partial_refund":
        return ("PARTIAL_REFUND", False, "partial_refund")
    if st == "chargeback":
        return ("CHARGEBACK", False, "chargeback")
    if st == "partial_chargeback":
        return ("PARTIAL_CHARGEBACK", False, "partial_chargeback")
    return ("PENDING", False, None)


def enqueue_refund_revocations_atomic(
    db: sqlite3.Connection,
    order_id: str,
    customer_email: str,
    user_id: str | None,
    scope: str,
    *,
    in_existing_tx: bool = True,
) -> int:
    """Enqueues desired=0 revocation outbox jobs on Midtrans refund/chargeback.

    Respects Sacred VIP Law and preserves notebooks covered by any OTHER active grant.
    """
    email_clean = (customer_email or "").strip().lower()
    if not email_clean or "@" not in email_clean:
        return 0
    if is_user_vip(db, email=email_clean, uid=user_id):
        logger.warning("Refund revocation skipped for VIP account %s", email_clean)
        return 0

    now_dt = _now_utc()
    now_iso = now_dt.isoformat()
    if not in_existing_tx:
        _begin_immediate(db)

    c = db.cursor()
    # Compute notebooks still protected by OTHER active grants/paid orders
    uid_eff = user_id or f"user_{email_clean}"
    all_uids = get_user_identifiers(email_clean, db, uid=uid_eff)
    still_allowed_scopes: set[str] = set()
    if all_uids:
        ph = ",".join("?" for _ in all_uids)
        for row in c.execute(
            f"SELECT scope, expires_at_utc FROM access_grants WHERE user_id IN ({ph}) AND is_active = 1",
            tuple(all_uids),
        ).fetchall():
            exp_dt = parse_iso_utc(row["expires_at_utc"])
            if row["expires_at_utc"] is None or (exp_dt and exp_dt > now_dt):
                still_allowed_scopes.add(normalize_canonical_scope(row["scope"]))

    still_allowed_nids: set[str] = set()
    for active_sc in still_allowed_scopes:
        for _, nid in get_share_notebooks_for_scope(active_sc, active_only=False):
            still_allowed_nids.add(nid)
        still_allowed_nids.update(get_revoke_notebook_ids_for_scope(active_sc))

    revoked_scope = normalize_canonical_scope(scope)
    target_entities = {ent.upper() for ent, _ in get_share_notebooks_for_scope(revoked_scope, active_only=False)}
    candidate_nids = set(get_revoke_notebook_ids_for_scope(revoked_scope))
    if target_entities:
        for row in c.execute(
            "SELECT notebook_id, entity FROM seat_assignments WHERE lower(email) = ?",
            (email_clean,),
        ).fetchall():
            if (row["entity"] or "").upper() in target_entities and row["notebook_id"]:
                candidate_nids.add(row["notebook_id"])
        for row in c.execute(
            "SELECT notebook_id, entity FROM access_memberships WHERE lower(email) = ? AND present_on_google = 1",
            (email_clean,),
        ).fetchall():
            if (row["entity"] or "").upper() in target_entities and row["notebook_id"]:
                candidate_nids.add(row["notebook_id"])

    to_revoke = candidate_nids - still_allowed_nids
    queued = 0
    for nid in sorted(to_revoke):
        ob_id = f"refund_{order_id}_{nid[:8]}"
        c.execute(
            """
            INSERT OR REPLACE INTO provisioning_outbox (
                id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, ?, ?, 0, 0, 'pending', 'order_refunded', NULL, ?, ?)
            """,
            (ob_id, uid_eff, email_clean, nid, revoked_scope, now_iso, now_iso),
        )
        queued += 1

    if not still_allowed_scopes:
        c.execute(
            "UPDATE users SET plan = 'trial', subscription_expiry_utc = NULL, updated_at_utc = ? WHERE id = ? AND is_vip = 0",
            (now_iso, uid_eff),
        )

    if not in_existing_tx:
        db.commit()
    return queued


def fulfill_paid_order_atomic(
    db: sqlite3.Connection,
    order_id: str,
    gross_amount_val: float,
    transaction_id: str | None,
    payment_type: str | None,
    signature_hash: str | None,
    raw_payload: dict[str, Any],
    *,
    actor: str = "midtrans_payment",
    notif_header: str = "[PEMBAYARAN BERHASIL]",
    on_notify: Callable[[str], Any] | None = None,
) -> dict[str, Any]:
    """Atomically & idempotently activates a paid order inside BEGIN IMMEDIATE.

    Shared by Midtrans webhook, Midtrans status poll, and Reaper reconciliation (DEBT-01).
    """
    if gross_amount_val <= 0:
        raise ValueError("Transaksi dengan gross_amount <= 0 ditolak.")

    now_dt = _now_utc()
    now_iso = now_dt.isoformat()
    tx_pk = (transaction_id or f"tx_{order_id}").strip()

    # Pre-load cached VIP set BEFORE acquiring BEGIN IMMEDIATE write lock (PERF-01)
    cached_vips = get_vip_email_set(db, use_cache=True)

    c = db.cursor()
    _begin_immediate(db)
    try:
        order = c.execute("SELECT * FROM orders WHERE id = ?", (order_id,)).fetchone()
        if not order:
            db.rollback()
            return {"status": "ORDER_NOT_FOUND", "already_processed": False}

        expected_amount = int(order["amount_idr"] or 0)
        if expected_amount > 0 and int(round(gross_amount_val)) < expected_amount:
            db.rollback()
            logger.warning(
                "Rejecting underpaid order %s: gross=%s expected=%s",
                order_id, gross_amount_val, expected_amount,
            )
            raise ValueError(f"amount_mismatch: gross={gross_amount_val} expected={expected_amount}")

        grant_id = f"grant_{order_id}"
        existing_grant = c.execute("SELECT id FROM access_grants WHERE id = ?", (grant_id,)).fetchone()
        existing_tx = c.execute(
            "SELECT id FROM payment_transactions WHERE id = ? AND status IN ('settlement', 'capture', 'paid')",
            (tx_pk,),
        ).fetchone()

        if (order["status"] or "").lower() in PAID_ORDER_STATUSES or existing_grant or existing_tx:
            db.commit()
            return {"status": "ALREADY_PROCESSED", "already_processed": True}

        customer_email = (order["customer_email"] or "").strip().lower()
        customer_name = order["customer_name"] or (customer_email.split("@")[0] if customer_email else "-")
        plan = order["plan"] or "tholib_1m"
        canonical_scope = normalize_canonical_scope(order["product_id"])
        duration_days = duration_days_for_plan(plan)

        user_row = c.execute(
            "SELECT id, is_vip, role, plan, subscription_expiry_utc FROM users WHERE lower(email) = ?",
            (customer_email,),
        ).fetchone()
        if user_row:
            user_id = user_row["id"]
        else:
            user_id = order["user_id"] or f"user_{customer_email}"
            c.execute(
                """
                INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc)
                VALUES (?, ?, ?, 'subscriber', 0, ?, NULL, ?, ?)
                """,
                (user_id, customer_email, customer_name, plan, now_iso, now_iso),
            )

        user_ids = get_user_identifiers(customer_email, db, uid=user_id)
        base_dt = now_dt
        if user_ids:
            ph = ",".join("?" for _ in user_ids)
            for g in c.execute(
                f"SELECT scope, expires_at_utc FROM access_grants WHERE user_id IN ({ph}) AND is_active = 1 AND id != ?",
                (*user_ids, grant_id),
            ).fetchall():
                if normalize_canonical_scope(g["scope"]) == canonical_scope:
                    g_exp = parse_iso_utc(g["expires_at_utc"])
                    if g_exp and g_exp > base_dt:
                        base_dt = g_exp

        expires_dt = base_dt + datetime.timedelta(days=duration_days)
        expires_iso = expires_dt.isoformat()

        c.execute(
            "UPDATE orders SET status = 'paid', user_id = COALESCE(user_id, ?), updated_at_utc = ? WHERE id = ?",
            (user_id, now_iso, order_id),
        )
        c.execute(
            """
            INSERT OR IGNORE INTO payment_transactions (
                id, order_id, gateway, payment_type, gross_amount_idr, status, signature_hash, raw_payload, paid_at_utc, created_at_utc
            ) VALUES (?, ?, 'midtrans', ?, ?, 'settlement', ?, ?, ?, ?)
            """,
            (
                tx_pk,
                order_id,
                payment_type or "midtrans",
                int(round(gross_amount_val)),
                signature_hash or "",
                json.dumps(raw_payload),
                now_iso,
                now_iso,
            ),
        )
        c.execute(
            """
            INSERT INTO access_grants (
                id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, 'payment', ?, ?, ?, 1, ?, ?)
            """,
            (grant_id, user_id, canonical_scope, order_id, now_iso, expires_iso, now_iso, now_iso),
        )

        buyer_is_vip = (
            (customer_email in cached_vips)
            or bool(user_row and (user_row["is_vip"] or (user_row["role"] or "").lower() in ("vip", "admin", "guru", "special") or (user_row["plan"] or "").lower() == "vip_permanent"))
        )
        if not buyer_is_vip:
            cur_exp_dt = parse_iso_utc(user_row["subscription_expiry_utc"]) if user_row else None
            best_exp = expires_iso if (not cur_exp_dt or expires_dt > cur_exp_dt) else cur_exp_dt.isoformat()
            c.execute(
                """
                UPDATE users
                SET role = CASE WHEN role = 'user' THEN 'subscriber' ELSE role END,
                    plan = ?, subscription_expiry_utc = ?, updated_at_utc = ?
                WHERE id = ?
                """,
                (plan, best_exp, now_iso, user_id),
            )

        allocations = reserve_seats_for_scope_atomic(
            db,
            user_id=user_id,
            email=customer_email,
            scope=canonical_scope,
            is_vip=buyer_is_vip,
            outbox_prefix=f"outbox_{order_id}",
            in_existing_tx=True,
        )

        c.execute(
            """
            INSERT INTO audit_logs (actor, action, target_id, details, created_at_utc)
            VALUES (?, 'activate_order', ?, ?, ?)
            """,
            (
                actor,
                order_id,
                json.dumps({
                    "email": customer_email,
                    "scope": canonical_scope,
                    "plan": plan,
                    "amount_idr": int(round(gross_amount_val)),
                    "transaction_id": tx_pk,
                    "expires_at_utc": expires_iso,
                    "allocated_seats": len(allocations),
                }),
                now_iso,
            ),
        )
        db.commit()
    except Exception:
        try:
            db.rollback()
        except Exception:
            pass
        raise

    amount_rp = f"{int(round(gross_amount_val)):,}".replace(",", ".")
    pay_notif = (
        f"💳 <b>{escape_tg(notif_header)}</b>\n"
        f"• <b>Order ID:</b> <code>{escape_tg(order_id)}</code>\n"
        f"• <b>Email:</b> <code>{escape_tg(customer_email)}</code>\n"
        f"• <b>Paket:</b> {escape_tg(plan)} (<code>{escape_tg(canonical_scope)}</code>)\n"
        f"• <b>Nominal:</b> Rp {amount_rp}\n"
        f"• <b>Durasi:</b> +{duration_days} Hari\n"
        f"• <b>Masa Aktif:</b> {expires_iso[:19].replace('T', ' ')} UTC"
    )
    if on_notify:
        on_notify(pay_notif)
    else:
        notify_owner_telegram(pay_notif)

    return {
        "status": "SUCCESS",
        "already_processed": False,
        "expires_at_utc": expires_iso,
        "email": customer_email,
        "user_id": user_id,
        "scope": canonical_scope,
        "is_vip": buyer_is_vip,
        "allocations": allocations,
    }
