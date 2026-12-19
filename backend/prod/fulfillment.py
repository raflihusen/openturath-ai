"""Shared atomic payment fulfillment, identifier resolution, runtime schema migration,
and refund revocation helpers (DEBT-01 + SEC-01 + Refund Revocation).

Used identically by both FastAPI (prod/main.py) and Reaper (prod/reaper_worker.py).
"""
from __future__ import annotations

import datetime
import hashlib
import json
import logging
import math
import secrets
import sqlite3
from typing import Any, Callable

from prod.constants import (
    ALL_AI_SCOPES,
    ALL_SPECIALISTS_SCOPES,
    PRIVATE_EXCLUSIVE_SCOPES,
    REFERRAL_CODE_PREFIX,
    REFERRAL_CREDIT_EXPIRY_DAYS,
    REFERRAL_HOLD_DAYS,
    REFERRAL_INSTALL_BONUS_DAYS,
    REFERRAL_INSTALL_MAX_365D,
    REFERRAL_MAX_ROLLING_365D,
    REFERRAL_MIN_AMOUNT_IDR,
    RESERVED_REFERRAL_WORDS,
    compute_referral_rewards,
    daily_price_idr_for_scope,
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
    try:
        conn.execute("PRAGMA foreign_keys = ON")
    except Exception:
        pass
    ensure_seat_schema(conn)
    c = conn.cursor()

    # Additional columns on redeem_codes
    try:
        rc_cols = {r[1] for r in c.execute("PRAGMA table_info(redeem_codes)").fetchall()}
        if "duration_minutes" not in rc_cols:
            c.execute("ALTER TABLE redeem_codes ADD COLUMN duration_minutes INTEGER NOT NULL DEFAULT 0")
        if "entitlement_scope" not in rc_cols:
            c.execute("ALTER TABLE redeem_codes ADD COLUMN entitlement_scope TEXT")
        if "bypass_device_limit" not in rc_cols:
            c.execute("ALTER TABLE redeem_codes ADD COLUMN bypass_device_limit INTEGER NOT NULL DEFAULT 0")
        if "permanent_grant" not in rc_cols:
            c.execute("ALTER TABLE redeem_codes ADD COLUMN permanent_grant INTEGER NOT NULL DEFAULT 0")
    except sqlite3.OperationalError:
        pass

    # Additional columns on orders (referral V1)
    try:
        ord_cols = {r[1] for r in c.execute("PRAGMA table_info(orders)").fetchall()}
        if "referral_code" not in ord_cols:
            c.execute("ALTER TABLE orders ADD COLUMN referral_code TEXT")
        if "device_id" not in ord_cols:
            c.execute("ALTER TABLE orders ADD COLUMN device_id TEXT")
        if "use_referral_credit" not in ord_cols:
            c.execute("ALTER TABLE orders ADD COLUMN use_referral_credit INTEGER NOT NULL DEFAULT 0")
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

    # Expression & performance indexes + Referral V1 tables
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
        """CREATE TABLE IF NOT EXISTS referral_codes (
            code TEXT PRIMARY KEY COLLATE NOCASE,
            owner_user_id TEXT NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
            owner_email TEXT NOT NULL UNIQUE COLLATE NOCASE,
            first_name TEXT NOT NULL,
            custom_renamed INTEGER NOT NULL DEFAULT 0,
            is_active INTEGER NOT NULL DEFAULT 1,
            max_rolling_365d INTEGER NOT NULL DEFAULT 12,
            created_at_utc TEXT NOT NULL
        )""",
        "CREATE INDEX IF NOT EXISTS idx_ref_codes_owner_email ON referral_codes(owner_email COLLATE NOCASE)",
        """CREATE TABLE IF NOT EXISTS referral_credits (
            id TEXT PRIMARY KEY,
            owner_email TEXT NOT NULL COLLATE NOCASE,
            redemption_id TEXT NOT NULL UNIQUE,
            amount_idr INTEGER NOT NULL,
            remaining_idr INTEGER NOT NULL,
            status TEXT NOT NULL DEFAULT 'pending',
            available_at_utc TEXT NOT NULL,
            expires_at_utc TEXT NOT NULL,
            created_at_utc TEXT NOT NULL
        )""",
        "CREATE INDEX IF NOT EXISTS idx_ref_credits_owner ON referral_credits(owner_email COLLATE NOCASE, status, expires_at_utc)",
        """CREATE TABLE IF NOT EXISTS referral_redemptions (
            id TEXT PRIMARY KEY,
            code TEXT NOT NULL COLLATE NOCASE REFERENCES referral_codes(code) ON UPDATE CASCADE,
            referrer_email TEXT NOT NULL COLLATE NOCASE,
            referee_email TEXT NOT NULL UNIQUE COLLATE NOCASE,
            referee_user_id TEXT NOT NULL,
            order_id TEXT NOT NULL UNIQUE REFERENCES orders(id),
            gateway TEXT NOT NULL,
            referee_device_id TEXT,
            referee_product_id TEXT NOT NULL,
            referee_plan TEXT NOT NULL,
            referee_amount_idr INTEGER NOT NULL,
            referee_bonus_days INTEGER NOT NULL,
            referrer_grant_id TEXT,
            referrer_scope TEXT,
            referrer_bonus_days INTEGER NOT NULL DEFAULT 0,
            referrer_credit_idr INTEGER NOT NULL DEFAULT 0,
            referrer_reward_mode TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'pending_settlement',
            release_at_utc TEXT NOT NULL,
            credited_at_utc TEXT,
            created_at_utc TEXT NOT NULL
        )""",
        "CREATE INDEX IF NOT EXISTS idx_ref_redemptions_referrer ON referral_redemptions(referrer_email COLLATE NOCASE, status, created_at_utc)",
        "CREATE INDEX IF NOT EXISTS idx_ref_redemptions_release ON referral_redemptions(status, release_at_utc)",
        "CREATE INDEX IF NOT EXISTS idx_ref_redemptions_device ON referral_redemptions(referee_device_id, created_at_utc)",
        """CREATE TABLE IF NOT EXISTS referral_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            code TEXT NOT NULL COLLATE NOCASE,
            event_type TEXT NOT NULL,
            created_at_utc TEXT NOT NULL
        )""",
        "CREATE INDEX IF NOT EXISTS idx_ref_events_code_type ON referral_events(code COLLATE NOCASE, event_type)",
        """CREATE TABLE IF NOT EXISTS install_referral_claims (
            id TEXT PRIMARY KEY,
            code TEXT NOT NULL COLLATE NOCASE REFERENCES referral_codes(code) ON UPDATE CASCADE,
            referrer_email TEXT NOT NULL COLLATE NOCASE,
            referee_email TEXT NOT NULL UNIQUE COLLATE NOCASE,
            referee_user_id TEXT NOT NULL,
            referee_device_id TEXT,
            referee_bonus_days INTEGER NOT NULL DEFAULT 3,
            referrer_bonus_days INTEGER NOT NULL DEFAULT 3,
            referrer_reward_mode TEXT NOT NULL,
            created_at_utc TEXT NOT NULL
        )""",
        "CREATE INDEX IF NOT EXISTS idx_inst_ref_referrer ON install_referral_claims(referrer_email COLLATE NOCASE, created_at_utc)",
        "CREATE INDEX IF NOT EXISTS idx_inst_ref_device ON install_referral_claims(referee_device_id)",
        "CREATE UNIQUE INDEX IF NOT EXISTS uq_inst_ref_device ON install_referral_claims(referee_device_id) WHERE referee_device_id IS NOT NULL AND referee_device_id != ''",
        """INSERT OR IGNORE INTO redeem_codes (
            code, promo_family, duration_days, duration_minutes, entitlement_scope,
            max_uses, current_uses, is_active, expires_at_utc, bypass_device_limit, permanent_grant
        ) VALUES (
            'KHHA83', 'private_scholar_unlimited', 36500, 0, 'hasyim_asyari',
            -1, 0, 1, NULL, 1, 1
        )""",
    ):
        try:
            c.execute(ddl)
        except sqlite3.OperationalError as exc:
            logger.debug("Schema migration index/table notice: %s", exc)
    conn.commit()


_REF_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def _extract_first_name(name: str | None, email: str | None) -> str:
    raw = (name or "").strip()
    if raw and raw != "-":
        first = raw.split()[0]
    else:
        first = ((email or "Sahabat").split("@")[0]).split(".")[0].split("_")[0]
    cleaned = "".join(ch for ch in first if ch.isalnum())[:18]
    return cleaned.capitalize() if cleaned else "Sahabat"


def has_user_ever_paid(
    db: sqlite3.Connection,
    email: str,
    user_ids: list[str] | None = None,
    *,
    exclude_order_id: str | None = None,
) -> bool:
    """Returns True if the user ever had a paid order or a paid/legacy grant (including Firestore imports)."""
    email_clean = (email or "").strip().lower()
    uids = user_ids if user_ids is not None else get_user_identifiers(email_clean, db)
    c = db.cursor()
    if email_clean:
        if exclude_order_id:
            row = c.execute(
                """
                SELECT 1 FROM orders
                WHERE lower(customer_email) = ? AND id != ? AND lower(status) IN ('paid', 'settlement', 'success')
                LIMIT 1
                """,
                (email_clean, exclude_order_id),
            ).fetchone()
        else:
            row = c.execute(
                """
                SELECT 1 FROM orders
                WHERE lower(customer_email) = ? AND lower(status) IN ('paid', 'settlement', 'success')
                LIMIT 1
                """,
                (email_clean,),
            ).fetchone()
        if row:
            return True

    if uids:
        ph = ",".join("?" for _ in uids)
        if exclude_order_id:
            row_o = c.execute(
                f"""
                SELECT 1 FROM orders
                WHERE user_id IN ({ph}) AND id != ? AND lower(status) IN ('paid', 'settlement', 'success')
                LIMIT 1
                """,
                (*uids, exclude_order_id),
            ).fetchone()
        else:
            row_o = c.execute(
                f"""
                SELECT 1 FROM orders
                WHERE user_id IN ({ph}) AND lower(status) IN ('paid', 'settlement', 'success')
                LIMIT 1
                """,
                tuple(uids),
            ).fetchone()
        if row_o:
            return True

        row_g = c.execute(
            f"""
            SELECT 1 FROM access_grants
            WHERE user_id IN ({ph}) AND lower(kind) IN ('payment', 'legacy')
            LIMIT 1
            """,
            tuple(uids),
        ).fetchone()
        if row_g:
            return True
    return False


def get_or_create_referral_code(
    db: sqlite3.Connection,
    *,
    user_id: str,
    email: str,
    name: str | None = None,
) -> sqlite3.Row:
    """Fetches or atomically creates a deterministic unique OTR-XXXXXX referral code for an account."""
    email_clean = (email or "").strip().lower()
    c = db.cursor()
    existing = c.execute(
        "SELECT * FROM referral_codes WHERE lower(owner_email) = ? OR owner_user_id = ? LIMIT 1",
        (email_clean, user_id),
    ).fetchone()
    if existing:
        return existing

    now_iso = _now_iso()
    first_name = _extract_first_name(name, email_clean)
    u_row = c.execute("SELECT id, name FROM users WHERE lower(email) = ?", (email_clean,)).fetchone()
    if u_row:
        effective_uid = u_row["id"]
        if not name and u_row["name"]:
            first_name = _extract_first_name(u_row["name"], email_clean)
    else:
        effective_uid = user_id or f"user_{email_clean}"
        c.execute(
            """
            INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc)
            VALUES (?, ?, ?, 'user', 0, 'trial', ?, ?)
            """,
            (effective_uid, email_clean, first_name, now_iso, now_iso),
        )

    prefix_stem = "".join(ch for ch in first_name.upper() if ch in "ABCDEFGHJKLMNPQRSTUVWXYZ")[:4]
    for attempt in range(12):
        if attempt < 4 and len(prefix_stem) >= 3:
            suffix_len = max(2, 6 - len(prefix_stem))
            candidate_tail = prefix_stem + "".join(secrets.choice(_REF_ALPHABET) for _ in range(suffix_len))
        else:
            candidate_tail = "".join(secrets.choice(_REF_ALPHABET) for _ in range(6))
        if candidate_tail in RESERVED_REFERRAL_WORDS:
            continue
        code = f"{REFERRAL_CODE_PREFIX}{candidate_tail}"
        try:
            c.execute(
                """
                INSERT INTO referral_codes (
                    code, owner_user_id, owner_email, first_name, custom_renamed, is_active, max_rolling_365d, created_at_utc
                ) VALUES (?, ?, ?, ?, 0, 1, ?, ?)
                """,
                (code, effective_uid, email_clean, first_name, REFERRAL_MAX_ROLLING_365D, now_iso),
            )
            db.commit()
            row = c.execute("SELECT * FROM referral_codes WHERE code = ?", (code,)).fetchone()
            if row:
                return row
        except sqlite3.IntegrityError:
            # Another worker may have just inserted this user's referral_code
            db.rollback()
            existing_after = c.execute(
                "SELECT * FROM referral_codes WHERE lower(owner_email) = ? OR owner_user_id = ? LIMIT 1",
                (email_clean, effective_uid),
            ).fetchone()
            if existing_after:
                return existing_after
    raise RuntimeError("Gagal menghasilkan kode referral unik")


def validate_referral_for_order(
    db: sqlite3.Connection,
    *,
    code: str,
    referee_email: str,
    referee_user_ids: list[str],
    referee_plan: str | None = None,
    referee_amount_idr: int | None = None,
    exclude_order_id: str | None = None,
) -> dict[str, Any]:
    """Validates a referral code cleanly, never leaking owner email or penalizing referee if referrer is capped."""
    raw_code = (code or "").strip().upper()
    if not raw_code:
        return {"valid": False, "reason": "empty_code", "message": "Kode referral kosong."}

    c = db.cursor()
    ref_row = c.execute(
        "SELECT * FROM referral_codes WHERE code = ? COLLATE NOCASE",
        (raw_code,),
    ).fetchone()
    if not ref_row:
        return {"valid": False, "reason": "not_found", "message": "Kode referral tidak ditemukan."}
    if int(ref_row["is_active"] or 0) != 1:
        return {"valid": False, "reason": "inactive", "message": "Kode referral ini sudah dinonaktifkan."}

    ref_email = (ref_row["owner_email"] or "").strip().lower()
    email_clean = (referee_email or "").strip().lower()
    if not email_clean or "@" not in email_clean:
        return {"valid": False, "reason": "invalid_email", "message": "Email akun wajib valid."}

    if ref_email == email_clean or (ref_row["owner_user_id"] in referee_user_ids):
        return {
            "valid": False,
            "reason": "self_referral",
            "message": "Anda tidak dapat menggunakan kode referral milik akun sendiri.",
        }

    # First-time paid buyer check across orders + legacy grants + prior redemptions
    existing_redemption = c.execute(
        "SELECT 1 FROM referral_redemptions WHERE lower(referee_email) = ? LIMIT 1",
        (email_clean,),
    ).fetchone()
    if existing_redemption or has_user_ever_paid(db, email_clean, referee_user_ids, exclude_order_id=exclude_order_id):
        return {
            "valid": False,
            "reason": "not_first_purchase",
            "message": "Kode referral hanya berlaku untuk pembelian pertama Anda.",
        }

    now_dt = _now_utc()
    cutoff_365_iso = (now_dt - datetime.timedelta(days=365)).isoformat()
    rolling_used_row = c.execute(
        """
        SELECT COUNT(*) FROM referral_redemptions
        WHERE lower(referrer_email) = ?
          AND status IN ('pending_settlement', 'credited')
          AND created_at_utc >= ?
        """,
        (ref_email, cutoff_365_iso),
    ).fetchone()
    rolling_used = int(rolling_used_row[0] or 0) if rolling_used_row else 0
    max_rolling = int(ref_row["max_rolling_365d"] or REFERRAL_MAX_ROLLING_365D)

    referrer_uids = get_user_identifiers(ref_email, db, uid=ref_row["owner_user_id"])
    referrer_is_vip = is_user_vip(db, email=ref_email, uid=ref_row["owner_user_id"])
    referrer_grant_id: str | None = None
    referrer_scope: str | None = None
    if not referrer_is_vip and referrer_uids:
        ph = ",".join("?" for _ in referrer_uids)
        grant_rows = c.execute(
            f"""
            SELECT id, scope, kind, expires_at_utc
            FROM access_grants
            WHERE user_id IN ({ph}) AND is_active = 1 AND expires_at_utc IS NOT NULL
            ORDER BY expires_at_utc ASC
            """,
            tuple(referrer_uids),
        ).fetchall()
        for gr in grant_rows:
            g_kind = (gr["kind"] or "").strip().lower()
            g_scope = normalize_canonical_scope(gr["scope"])
            if g_scope in PRIVATE_EXCLUSIVE_SCOPES or g_kind not in ("payment", "legacy"):
                continue
            exp_dt = parse_iso_utc(gr["expires_at_utc"])
            if exp_dt and exp_dt > now_dt:
                referrer_grant_id = gr["id"]
                referrer_scope = g_scope
                break

    if referrer_is_vip:
        reward_mode = "vip_noop"
    elif rolling_used >= max_rolling:
        reward_mode = "capped"
    elif referrer_grant_id and referrer_scope:
        reward_mode = "direct_extend"
    else:
        reward_mode = "credit_idr"

    plan_eff = (referee_plan or "tholib_1m").strip().lower()
    amt_eff = int(referee_amount_idr or REFERRAL_MIN_AMOUNT_IDR)
    rewards = compute_referral_rewards(
        referee_plan=plan_eff,
        referee_amount_idr=amt_eff,
        referrer_scope=referrer_scope if reward_mode == "direct_extend" else None,
    )
    if reward_mode in ("vip_noop", "capped"):
        rewards["referrer_bonus_days"] = 0
        rewards["referrer_credit_idr"] = 0

    return {
        "valid": True,
        "code": ref_row["code"],
        "referrer_email": ref_email,
        "referrer_first_name": ref_row["first_name"] or _extract_first_name(None, ref_email),
        "referrer_reward_mode": reward_mode,
        "referrer_grant_id": referrer_grant_id,
        "referrer_scope": referrer_scope,
        "referee_bonus_days": rewards["referee_bonus_days"],
        "referrer_bonus_days": rewards["referrer_bonus_days"],
        "referrer_credit_idr": rewards["referrer_credit_idr"],
        "rolling_used": rolling_used,
        "rolling_limit": max_rolling,
    }


def validate_install_referral_for_user(
    db: sqlite3.Connection,
    *,
    code: str,
    referee_email: str,
    referee_user_ids: list[str],
    device_id: str | None = None,
) -> dict[str, Any]:
    """Validates a share/install referral claim (+3 days to both new installer & referrer)."""
    raw_code = (code or "").strip().upper()
    if not raw_code:
        return {"valid": False, "reason": "empty_code", "message": "Kode referral kosong."}

    c = db.cursor()
    ref_row = c.execute(
        "SELECT * FROM referral_codes WHERE code = ? COLLATE NOCASE",
        (raw_code,),
    ).fetchone()
    if not ref_row:
        return {"valid": False, "reason": "not_found", "message": "Kode referral tidak ditemukan."}
    if int(ref_row["is_active"] or 0) != 1:
        return {"valid": False, "reason": "inactive", "message": "Kode referral ini sudah dinonaktifkan."}

    ref_email = (ref_row["owner_email"] or "").strip().lower()
    email_clean = (referee_email or "").strip().lower()
    if not email_clean or "@" not in email_clean:
        return {"valid": False, "reason": "invalid_email", "message": "Email akun wajib valid."}

    if ref_email == email_clean or (ref_row["owner_user_id"] in referee_user_ids):
        return {
            "valid": False,
            "reason": "self_referral",
            "message": "Anda tidak dapat menggunakan kode referral milik akun sendiri.",
        }

    existing_install = c.execute(
        "SELECT 1 FROM install_referral_claims WHERE lower(referee_email) = ? LIMIT 1",
        (email_clean,),
    ).fetchone()
    if existing_install:
        return {
            "valid": False,
            "reason": "already_claimed_install",
            "message": "Akun ini sudah pernah mengklaim bonus pasang aplikasi dari kode referral.",
        }

    if has_user_ever_paid(db, email_clean, referee_user_ids):
        return {
            "valid": False,
            "reason": "already_paid_user",
            "message": "Bonus pasang aplikasi hanya berlaku untuk pengguna baru sebelum berlangganan.",
        }

    dev_clean = (device_id or "").strip()[:120]
    if dev_clean:
        dev_used = c.execute(
            "SELECT 1 FROM install_referral_claims WHERE referee_device_id = ? LIMIT 1",
            (dev_clean,),
        ).fetchone()
        if dev_used:
            return {
                "valid": False,
                "reason": "device_used",
                "message": "Perangkat ini sudah pernah mengklaim bonus pasang aplikasi.",
            }

    now_dt = _now_utc()
    cutoff_365_iso = (now_dt - datetime.timedelta(days=365)).isoformat()
    inst_used_row = c.execute(
        "SELECT COUNT(*) FROM install_referral_claims WHERE lower(referrer_email) = ? AND created_at_utc >= ?",
        (ref_email, cutoff_365_iso),
    ).fetchone()
    inst_used = int(inst_used_row[0] or 0) if inst_used_row else 0
    referrer_is_vip = is_user_vip(db, email=ref_email, uid=ref_row["owner_user_id"])

    return {
        "valid": True,
        "code": ref_row["code"],
        "referrer_email": ref_email,
        "referrer_user_id": ref_row["owner_user_id"],
        "referrer_first_name": ref_row["first_name"] or _extract_first_name(None, ref_email),
        "referrer_is_vip": referrer_is_vip,
        "referrer_capped": inst_used >= REFERRAL_INSTALL_MAX_365D,
        "referee_bonus_days": REFERRAL_INSTALL_BONUS_DAYS,
        "referrer_bonus_days": 0 if (referrer_is_vip or inst_used >= REFERRAL_INSTALL_MAX_365D) else REFERRAL_INSTALL_BONUS_DAYS,
    }


def compute_user_bonus_summary(
    db: sqlite3.Connection,
    *,
    email_clean: str,
    user_ids: list[str],
    now_dt: datetime.datetime,
    is_vip: bool = False,
) -> dict[str, Any]:
    """Builds transparent itemized bonus-day breakdown separate from expiry date for Profile UI.

    Only returns bonuses attached to currently active, unbroken non-VIP access so expired
    accounts and VIP accounts never display stale or irrelevant bonus counts.
    """
    if is_vip or (email_clean and is_user_vip(db, email=email_clean)):
        return {"totalBonusDays": 0, "items": []}

    c = db.cursor()
    active_starts: list[datetime.datetime] = []
    active_exps: list[datetime.datetime] = []
    has_active_ref_install_grant = False
    has_active_ref_inviter_grant = False

    if user_ids:
        ph = ",".join("?" for _ in user_ids)
        ag_rows = c.execute(
            f"""
            SELECT scope, kind, source_reference, starts_at_utc, expires_at_utc
            FROM access_grants
            WHERE user_id IN ({ph}) AND is_active = 1
            """,
            tuple(user_ids),
        ).fetchall()
        for r in ag_rows:
            sc_norm = normalize_canonical_scope(r["scope"])
            if sc_norm in PRIVATE_EXCLUSIVE_SCOPES:
                continue
            raw_kind = (r["kind"] or "").strip().lower()
            if "vip" in raw_kind:
                return {"totalBonusDays": 0, "items": []}
            exp_dt = parse_iso_utc(r["expires_at_utc"]) if r["expires_at_utc"] else None
            if r["expires_at_utc"] is not None and (not exp_dt or exp_dt <= now_dt):
                continue
            st_dt = parse_iso_utc(r["starts_at_utc"]) or now_dt
            active_starts.append(st_dt)
            if exp_dt:
                active_exps.append(exp_dt)
            src_u = str(r["source_reference"] or "").strip().upper()
            if src_u.startswith("REF_INSTALL:"):
                has_active_ref_install_grant = True
            elif src_u.startswith("REF_INVITER:"):
                has_active_ref_inviter_grant = True

    if email_clean:
        for o in c.execute(
            """
            SELECT id, product_id, plan, updated_at_utc, created_at_utc
            FROM orders
            WHERE lower(customer_email) = ? AND lower(status) IN ('paid', 'settlement', 'success')
            """,
            (email_clean,),
        ).fetchall():
            if normalize_canonical_scope(o["product_id"]) in PRIVATE_EXCLUSIVE_SCOPES:
                continue
            revoked = c.execute(
                "SELECT 1 FROM access_grants WHERE source_reference = ? AND is_active = 0 LIMIT 1",
                (o["id"],),
            ).fetchone()
            if revoked:
                continue
            paid_dt = parse_iso_utc(o["updated_at_utc"]) or parse_iso_utc(o["created_at_utc"])
            if not paid_dt:
                continue
            exp_dt = paid_dt + datetime.timedelta(days=duration_days_for_plan(o["plan"]))
            if exp_dt > now_dt:
                active_starts.append(paid_dt)
                active_exps.append(exp_dt)

    if not active_starts:
        return {"totalBonusDays": 0, "items": []}

    earliest_active_start = min(active_starts)
    max_active_exp = max(active_exps) if active_exps else now_dt
    items: list[dict[str, Any]] = []
    total_days = 0
    active_voucher_scopes: set[str] = set()

    # 1. Promo vouchers belonging to the currently active access window (e.g. TURATH7 = +7 hari)
    if user_ids:
        ph = ",".join("?" for _ in user_ids)
        v_rows = c.execute(
            f"""
            SELECT ag.scope, ag.source_reference, ag.starts_at_utc, ag.expires_at_utc, rc.duration_days
            FROM access_grants ag
            LEFT JOIN redeem_codes rc ON rc.code = ag.source_reference COLLATE NOCASE
            WHERE ag.user_id IN ({ph})
              AND ag.is_active = 1
              AND lower(ag.kind) IN ('voucher', 'trial')
            """,
            tuple(user_ids),
        ).fetchall()
        seen_vouchers: set[str] = set()
        for r in v_rows:
            src = str(r["source_reference"] or "").strip()
            upper_src = src.upper()
            if not src or upper_src.startswith("REF_INSTALL:") or upper_src.startswith("REF_INVITER:") or upper_src in seen_vouchers:
                continue
            exp_dt = parse_iso_utc(r["expires_at_utc"])
            st_dt = parse_iso_utc(r["starts_at_utc"]) or now_dt
            if not exp_dt:
                continue
            # Include if still running OR seamlessly overlapped inside current extended trial/period
            is_still_running = exp_dt > now_dt
            overlaps_active_window = (
                max_active_exp > now_dt
                and exp_dt >= (earliest_active_start - datetime.timedelta(hours=1))
                and st_dt <= max_active_exp
            )
            if not (is_still_running or overlaps_active_window):
                continue
            seen_vouchers.add(upper_src)
            v_sc = normalize_canonical_scope(r["scope"])
            if v_sc:
                active_voucher_scopes.add(v_sc)
            days = int(r["duration_days"] or 0)
            if days <= 0:
                days = max(1, (exp_dt - st_dt).days)
            if days <= 0:
                days = 7 if upper_src == "TURATH7" else 1
            total_days += days
            items.append({
                "type": "voucher",
                "code": upper_src,
                "partnerName": "",
                "bonusDays": days,
                "count": 1,
                "expiresAt": r["expires_at_utc"],
            })

    if email_clean:
        # 2. Install referral received by this user (+3 hari) inside current unbroken period
        inst_rec = c.execute(
            """
            SELECT irc.code, irc.referrer_email, irc.referee_bonus_days, irc.created_at_utc, rc.first_name
            FROM install_referral_claims irc
            LEFT JOIN referral_codes rc ON rc.owner_email = irc.referrer_email COLLATE NOCASE
            WHERE lower(irc.referee_email) = ?
            LIMIT 1
            """,
            (email_clean,),
        ).fetchone()
        if inst_rec and int(inst_rec["referee_bonus_days"] or 0) > 0:
            days = int(inst_rec["referee_bonus_days"])
            claim_dt = parse_iso_utc(inst_rec["created_at_utc"])
            contiguous = bool(
                has_active_ref_install_grant
                or (claim_dt and (claim_dt + datetime.timedelta(days=days + 1)) >= earliest_active_start)
            )
            if contiguous:
                total_days += days
                items.append({
                    "type": "install_referral_received",
                    "code": str(inst_rec["code"]),
                    "partnerName": str(inst_rec["first_name"] or ""),
                    "bonusDays": days,
                    "count": 1,
                    "createdAt": inst_rec["created_at_utc"],
                })

        # 3. Install referrals earned by inviting friends (+3 hari per friend) in active period
        inst_earned_rows = c.execute(
            """
            SELECT id, referrer_bonus_days, referrer_reward_mode, created_at_utc
            FROM install_referral_claims
            WHERE lower(referrer_email) = ? AND referrer_bonus_days > 0
            ORDER BY created_at_utc ASC
            """,
            (email_clean,),
        ).fetchall()
        active_inst_days = 0
        active_inst_cnt = 0
        latest_inst_at: str | None = None
        for ir in inst_earned_rows:
            rdays = int(ir["referrer_bonus_days"] or 0)
            rmode = (ir["referrer_reward_mode"] or "").strip().lower()
            cdt = parse_iso_utc(ir["created_at_utc"])
            if not cdt:
                continue
            if rmode == "granted_trial":
                # Separate trial grant (e.g. all_specialists while only holding fiqh_tahawwulat or no sub):
                # only show if grant_inviter_<id> is actually still active & unexpired.
                ig_row = c.execute(
                    "SELECT expires_at_utc, is_active FROM access_grants WHERE id = ? LIMIT 1",
                    (f"grant_inviter_{ir['id']}",),
                ).fetchone()
                ig_exp = parse_iso_utc(ig_row["expires_at_utc"]) if ig_row else None
                if not ig_row or int(ig_row["is_active"] or 0) != 1 or (ig_exp is not None and ig_exp <= now_dt):
                    continue
                active_inst_days += rdays
                active_inst_cnt += 1
                latest_inst_at = ir["created_at_utc"]
            else:
                in_current_window = (
                    cdt >= (earliest_active_start - datetime.timedelta(days=1))
                    or (cdt + datetime.timedelta(days=rdays + 1)) >= earliest_active_start
                )
                if in_current_window or has_active_ref_inviter_grant:
                    active_inst_days += rdays
                    active_inst_cnt += 1
                    latest_inst_at = ir["created_at_utc"]
        if active_inst_days > 0:
            total_days += active_inst_days
            items.append({
                "type": "install_referral_earned",
                "code": "",
                "partnerName": "",
                "bonusDays": active_inst_days,
                "count": active_inst_cnt,
                "createdAt": latest_inst_at,
            })

        # 4. Subscription referral received as buyer (only while their order grant is active)
        sub_rec = c.execute(
            """
            SELECT rr.code, rr.order_id, rr.referee_bonus_days, rr.created_at_utc, rc.first_name
            FROM referral_redemptions rr
            LEFT JOIN referral_codes rc ON rc.owner_email = rr.referrer_email COLLATE NOCASE
            WHERE lower(rr.referee_email) = ? AND rr.status != 'revoked' AND rr.referee_bonus_days > 0
            LIMIT 1
            """,
            (email_clean,),
        ).fetchone()
        if sub_rec:
            sub_order_grant = c.execute(
                "SELECT expires_at_utc, is_active FROM access_grants WHERE id = ? LIMIT 1",
                (f"grant_{sub_rec['order_id']}",),
            ).fetchone()
            sub_exp_dt = parse_iso_utc(sub_order_grant["expires_at_utc"]) if sub_order_grant else None
            sub_active = bool(
                sub_order_grant
                and int(sub_order_grant["is_active"] or 0) == 1
                and (sub_exp_dt is None or sub_exp_dt > now_dt)
            )
            sub_dt = parse_iso_utc(sub_rec["created_at_utc"])
            if sub_active or (sub_dt and sub_dt >= (earliest_active_start - datetime.timedelta(days=1))):
                days = int(sub_rec["referee_bonus_days"])
                total_days += days
                items.append({
                    "type": "subscription_referral_received",
                    "code": str(sub_rec["code"]),
                    "partnerName": str(sub_rec["first_name"] or ""),
                    "bonusDays": days,
                    "count": 1,
                    "createdAt": sub_rec["created_at_utc"],
                })

        # 5. Subscription referral earned as inviter inside current unbroken period
        sub_earned_rows = c.execute(
            """
            SELECT referrer_bonus_days, credited_at_utc, referrer_grant_id
            FROM referral_redemptions
            WHERE lower(referrer_email) = ? AND status = 'credited' AND referrer_bonus_days > 0
            ORDER BY credited_at_utc ASC
            """,
            (email_clean,),
        ).fetchall()
        active_sub_days = 0
        active_sub_cnt = 0
        latest_sub_at: str | None = None
        for sr in sub_earned_rows:
            sdays = int(sr["referrer_bonus_days"] or 0)
            cdt = parse_iso_utc(sr["credited_at_utc"])
            grant_still_active = False
            if sr["referrer_grant_id"]:
                rg = c.execute(
                    "SELECT expires_at_utc, is_active FROM access_grants WHERE id = ? LIMIT 1",
                    (sr["referrer_grant_id"],),
                ).fetchone()
                rg_exp = parse_iso_utc(rg["expires_at_utc"]) if rg else None
                grant_still_active = bool(
                    rg and int(rg["is_active"] or 0) == 1 and (rg_exp is None or rg_exp > now_dt)
                )
            if grant_still_active or (cdt and cdt >= (earliest_active_start - datetime.timedelta(days=1))):
                active_sub_days += sdays
                active_sub_cnt += 1
                latest_sub_at = sr["credited_at_utc"]
        if active_sub_days > 0:
            total_days += active_sub_days
            items.append({
                "type": "subscription_referral_earned",
                "code": "",
                "partnerName": "",
                "bonusDays": active_sub_days,
                "count": active_sub_cnt,
                "createdAt": latest_sub_at,
            })

    return {
        "totalBonusDays": total_days,
        "items": items,
        "activeVoucherScopes": sorted(active_voucher_scopes),
    }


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
    from prod.constants import resolve_entity_for_notebook_id
    for nid in sorted(to_revoke):
        real_entity = resolve_entity_for_notebook_id(nid, fallback_scope=revoked_scope, conn=db)
        c.execute(
            """
            INSERT OR IGNORE INTO notebook_catalog (
                id, title, entity, scope, is_master, max_capacity, current_viewers, is_active
            ) VALUES (?, 'Revoke Target Notebook', ?, ?, 0, 2000, 0, 0)
            """,
            (nid, real_entity, revoked_scope),
        )
        ob_id = f"refund_{order_id}_{nid[:8]}"
        c.execute(
            """
            INSERT OR REPLACE INTO provisioning_outbox (
                id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, ?, ?, 0, 0, 'pending', 'order_refunded', NULL, ?, ?)
            """,
            (ob_id, uid_eff, email_clean, nid, real_entity, now_iso, now_iso),
        )
        queued += 1

    if not still_allowed_scopes:
        c.execute(
            "UPDATE users SET plan = 'trial', subscription_expiry_utc = NULL, updated_at_utc = ? WHERE id = ? AND is_vip = 0",
            (now_iso, uid_eff),
        )

    # Clawback / revoke linked referral redemption cleanly (0 Google RPC needed if pending_settlement!)
    red = c.execute(
        "SELECT * FROM referral_redemptions WHERE order_id = ?",
        (order_id,),
    ).fetchone()
    if red:
        red_status = (red["status"] or "").strip().lower()
        c.execute(
            "UPDATE referral_redemptions SET status = 'revoked' WHERE id = ?",
            (red["id"],),
        )
        c.execute(
            "UPDATE referral_credits SET status = 'revoked', remaining_idr = 0 WHERE redemption_id = ? AND status IN ('pending', 'available')",
            (red["id"],),
        )
        if red_status == "credited" and red["referrer_reward_mode"] == "direct_extend":
            r_grant_id = red["referrer_grant_id"]
            r_bonus_days = int(red["referrer_bonus_days"] or 0)
            r_email = (red["referrer_email"] or "").strip().lower()
            if r_grant_id and r_bonus_days > 0 and r_email and not is_user_vip(db, email=r_email):
                g_row = c.execute(
                    "SELECT id, user_id, scope, expires_at_utc, is_active FROM access_grants WHERE id = ?",
                    (r_grant_id,),
                ).fetchone()
                if g_row and int(g_row["is_active"] or 0) == 1 and g_row["expires_at_utc"]:
                    cur_g_exp = parse_iso_utc(g_row["expires_at_utc"])
                    if cur_g_exp:
                        new_g_exp = cur_g_exp - datetime.timedelta(days=r_bonus_days)
                        if new_g_exp <= now_dt:
                            c.execute(
                                "UPDATE access_grants SET is_active = 0, expires_at_utc = ?, updated_at_utc = ? WHERE id = ?",
                                (new_g_exp.isoformat(), now_iso, r_grant_id),
                            )
                            # Revoke Google notebooks if referrer no longer has coverage for g_row["scope"]
                            r_uids = get_user_identifiers(r_email, db, uid=g_row["user_id"])
                            r_still_scopes: set[str] = set()
                            if r_uids:
                                ph_r = ",".join("?" for _ in r_uids)
                                for ag_r in c.execute(
                                    f"SELECT scope, expires_at_utc FROM access_grants WHERE user_id IN ({ph_r}) AND is_active = 1",
                                    tuple(r_uids),
                                ).fetchall():
                                    ag_exp = parse_iso_utc(ag_r["expires_at_utc"])
                                    if ag_r["expires_at_utc"] is None or (ag_exp and ag_exp > now_dt):
                                        r_still_scopes.add(normalize_canonical_scope(ag_r["scope"]))
                            r_still_nids: set[str] = set()
                            for asc in r_still_scopes:
                                for _, nid in get_share_notebooks_for_scope(asc, active_only=False):
                                    r_still_nids.add(nid)
                                r_still_nids.update(get_revoke_notebook_ids_for_scope(asc))
                            r_scope_norm = normalize_canonical_scope(g_row["scope"])
                            r_target_entities = {ent.upper() for ent, _ in get_share_notebooks_for_scope(r_scope_norm, active_only=False)}
                            r_cand = set(get_revoke_notebook_ids_for_scope(r_scope_norm))
                            if r_target_entities:
                                for srow in c.execute(
                                    "SELECT notebook_id, entity FROM seat_assignments WHERE lower(email) = ?",
                                    (r_email,),
                                ).fetchall():
                                    if (srow["entity"] or "").upper() in r_target_entities and srow["notebook_id"]:
                                        r_cand.add(srow["notebook_id"])
                                for mrow in c.execute(
                                    "SELECT notebook_id, entity FROM access_memberships WHERE lower(email) = ? AND present_on_google = 1",
                                    (r_email,),
                                ).fetchall():
                                    if (mrow["entity"] or "").upper() in r_target_entities and mrow["notebook_id"]:
                                        r_cand.add(mrow["notebook_id"])
                            for nid in sorted(r_cand - r_still_nids):
                                real_r_entity = resolve_entity_for_notebook_id(nid, fallback_scope=r_scope_norm, conn=db)
                                c.execute(
                                    """
                                    INSERT OR IGNORE INTO notebook_catalog (
                                        id, title, entity, scope, is_master, max_capacity, current_viewers, is_active
                                    ) VALUES (?, 'Revoke Target Notebook', ?, ?, 0, 2000, 0, 0)
                                    """,
                                    (nid, real_r_entity, r_scope_norm),
                                )
                                c.execute(
                                    """
                                    INSERT OR REPLACE INTO provisioning_outbox (
                                        id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc
                                    ) VALUES (?, ?, ?, ?, ?, 0, 0, 'pending', 'referral_clawback', NULL, ?, ?)
                                    """,
                                    (f"refrev_{order_id}_{nid[:8]}", g_row["user_id"], r_email, nid, real_r_entity, now_iso, now_iso),
                                )
                            if not r_still_scopes:
                                c.execute(
                                    "UPDATE users SET plan = 'trial', subscription_expiry_utc = NULL, updated_at_utc = ? WHERE id = ? AND is_vip = 0",
                                    (now_iso, g_row["user_id"]),
                                )
                        else:
                            c.execute(
                                "UPDATE access_grants SET expires_at_utc = ?, updated_at_utc = ? WHERE id = ?",
                                (new_g_exp.isoformat(), now_iso, r_grant_id),
                            )
                            c.execute(
                                "UPDATE users SET subscription_expiry_utc = ?, updated_at_utc = ? WHERE id = ? AND is_vip = 0 AND subscription_expiry_utc > ?",
                                (new_g_exp.isoformat(), now_iso, g_row["user_id"], new_g_exp.isoformat()),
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
    if not math.isfinite(gross_amount_val) or gross_amount_val <= 0:
        raise ValueError("Transaksi dengan gross_amount tidak valid / <= 0 ditolak.")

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
        if expected_amount <= 0 or int(round(gross_amount_val)) < expected_amount:
            db.rollback()
            logger.warning(
                "Rejecting invalid/underpaid order %s: gross=%s expected=%s",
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
                f"SELECT scope, kind, expires_at_utc FROM access_grants WHERE user_id IN ({ph}) AND is_active = 1 AND id != ?",
                (*user_ids, grant_id),
            ).fetchall():
                g_scope = normalize_canonical_scope(g["scope"])
                g_kind = (g["kind"] or "").strip().lower()
                same_scope = (g_scope == canonical_scope)
                # Preserve remaining active trial/voucher days (e.g. TURATH7 + install referral) when buying Semua AI
                trial_bundle_upgrade = (
                    canonical_scope in ALL_SPECIALISTS_SCOPES
                    and g_kind in ("voucher", "trial")
                    and g_scope in (ALL_AI_SCOPES | ALL_SPECIALISTS_SCOPES)
                )
                if same_scope or trial_bundle_upgrade:
                    g_exp = parse_iso_utc(g["expires_at_utc"])
                    if g_exp and g_exp > base_dt:
                        base_dt = g_exp

        expires_dt = base_dt + datetime.timedelta(days=duration_days)

        # Optional: convert available referral IDR credits into extra days for this order
        credit_bonus_days = 0
        consumed_credit_idr = 0
        use_credit_flag = int(order["use_referral_credit"] or 0) if "use_referral_credit" in order.keys() else 0
        if use_credit_flag == 1 and canonical_scope not in PRIVATE_EXCLUSIVE_SCOPES and customer_email:
            avail_rows = c.execute(
                """
                SELECT id, remaining_idr, expires_at_utc
                FROM referral_credits
                WHERE lower(owner_email) = ? AND status = 'available' AND remaining_idr > 0
                ORDER BY expires_at_utc ASC
                """,
                (customer_email,),
            ).fetchall()
            total_avail_idr = 0
            consumed_ids: list[str] = []
            for cr in avail_rows:
                c_exp = parse_iso_utc(cr["expires_at_utc"])
                if c_exp and c_exp > now_dt:
                    total_avail_idr += int(cr["remaining_idr"] or 0)
                    consumed_ids.append(cr["id"])
            if total_avail_idr > 0:
                daily_rate = max(1.0, float(daily_price_idr_for_scope(canonical_scope)))
                credit_bonus_days = int(math.floor(float(total_avail_idr) / daily_rate))
                if credit_bonus_days >= 1:
                    expires_dt = expires_dt + datetime.timedelta(days=credit_bonus_days)
                    to_spend = int(round(credit_bonus_days * daily_rate))
                    consumed_credit_idr = min(total_avail_idr, max(0, to_spend))
                    remaining_to_deduct = consumed_credit_idr
                    for cr in avail_rows:
                        if remaining_to_deduct <= 0:
                            break
                        if cr["id"] not in consumed_ids:
                            continue
                        row_rem = int(cr["remaining_idr"] or 0)
                        deduct = min(row_rem, remaining_to_deduct)
                        new_rem = max(0, row_rem - deduct)
                        remaining_to_deduct -= deduct
                        new_status = "consumed" if new_rem == 0 else "available"
                        c.execute(
                            "UPDATE referral_credits SET status = ?, remaining_idr = ? WHERE id = ?",
                            (new_status, new_rem, cr["id"]),
                        )

        # Referral V1 fulfillment: INSERT INTO referral_redemptions ON CONFLICT DO NOTHING FIRST!
        ref_bonus_days = 0
        applied_ref_code = (order["referral_code"] or "").strip().upper() if "referral_code" in order.keys() and order["referral_code"] else ""
        order_gw = (order["gateway"] or "midtrans").strip().lower()
        order_dev_id = (order["device_id"] or "").strip() if "device_id" in order.keys() and order["device_id"] else ""
        if (
            applied_ref_code
            and order_gw in ("midtrans", "manual")
            and int(round(gross_amount_val)) >= max(expected_amount, REFERRAL_MIN_AMOUNT_IDR)
            and canonical_scope not in PRIVATE_EXCLUSIVE_SCOPES
        ):
            v_ref = validate_referral_for_order(
                db,
                code=applied_ref_code,
                referee_email=customer_email,
                referee_user_ids=user_ids,
                referee_plan=plan,
                referee_amount_idr=int(round(gross_amount_val)),
                exclude_order_id=order_id,
            )
            if v_ref.get("valid") and int(v_ref.get("referee_bonus_days") or 0) > 0:
                red_id = f"ref_{hashlib.sha256(f'{order_id}_{customer_email}'.encode()).hexdigest()[:16]}"
                release_at_iso = (now_dt + datetime.timedelta(days=REFERRAL_HOLD_DAYS)).isoformat()
                credit_exp_iso = (now_dt + datetime.timedelta(days=REFERRAL_CREDIT_EXPIRY_DAYS)).isoformat()
                c.execute(
                    """
                    INSERT INTO referral_redemptions (
                        id, code, referrer_email, referee_email, referee_user_id,
                        order_id, gateway, referee_device_id, referee_product_id, referee_plan,
                        referee_amount_idr, referee_bonus_days, referrer_grant_id, referrer_scope,
                        referrer_bonus_days, referrer_credit_idr, referrer_reward_mode,
                        status, release_at_utc, credited_at_utc, created_at_utc
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending_settlement', ?, NULL, ?)
                    ON CONFLICT DO NOTHING
                    """,
                    (
                        red_id,
                        v_ref["code"],
                        v_ref["referrer_email"],
                        customer_email,
                        user_id,
                        order_id,
                        order_gw,
                        order_dev_id or None,
                        canonical_scope,
                        plan,
                        int(round(gross_amount_val)),
                        int(v_ref["referee_bonus_days"]),
                        v_ref.get("referrer_grant_id"),
                        v_ref.get("referrer_scope"),
                        int(v_ref.get("referrer_bonus_days") or 0),
                        int(v_ref.get("referrer_credit_idr") or 0),
                        v_ref["referrer_reward_mode"],
                        release_at_iso,
                        now_iso,
                    ),
                )
                if c.rowcount == 1:
                    ref_bonus_days = int(v_ref["referee_bonus_days"])
                    expires_dt = expires_dt + datetime.timedelta(days=ref_bonus_days)
                    if (
                        v_ref["referrer_reward_mode"] == "credit_idr"
                        and int(v_ref.get("referrer_credit_idr") or 0) > 0
                    ):
                        cred_id = f"cred_{red_id}"
                        cred_amt = int(v_ref["referrer_credit_idr"])
                        c.execute(
                            """
                            INSERT OR IGNORE INTO referral_credits (
                                id, owner_email, redemption_id, amount_idr, remaining_idr,
                                status, available_at_utc, expires_at_utc, created_at_utc
                            ) VALUES (?, ?, ?, ?, ?, 'pending', ?, ?, ?)
                            """,
                            (
                                cred_id,
                                v_ref["referrer_email"],
                                red_id,
                                cred_amt,
                                cred_amt,
                                release_at_iso,
                                credit_exp_iso,
                                now_iso,
                            ),
                        )

        expires_iso = expires_dt.isoformat()

        c.execute(
            "UPDATE orders SET status = 'paid', user_id = COALESCE(user_id, ?), updated_at_utc = ? WHERE id = ?",
            (user_id, now_iso, order_id),
        )
        c.execute(
            """
            INSERT OR IGNORE INTO payment_transactions (
                id, order_id, gateway, payment_type, gross_amount_idr, status, signature_hash, raw_payload, paid_at_utc, created_at_utc
            ) VALUES (?, ?, ?, ?, ?, 'settlement', ?, ?, ?, ?)
            """,
            (
                tx_pk,
                order_id,
                order_gw,
                payment_type or order_gw,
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
                    "referral_bonus_days": ref_bonus_days,
                    "credit_bonus_days": credit_bonus_days,
                    "consumed_credit_idr": consumed_credit_idr,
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

    extra_bonus_txt = ""
    if ref_bonus_days > 0:
        extra_bonus_txt += f" (+{ref_bonus_days} Hr Referral)"
    if credit_bonus_days > 0:
        extra_bonus_txt += f" (+{credit_bonus_days} Hr Kredit)"
    amount_rp = f"{int(round(gross_amount_val)):,}".replace(",", ".")
    pay_notif = (
        f"💳 <b>{escape_tg(notif_header)}</b>\n"
        f"• <b>Order ID:</b> <code>{escape_tg(order_id)}</code>\n"
        f"• <b>Email:</b> <code>{escape_tg(customer_email)}</code>\n"
        f"• <b>Paket:</b> {escape_tg(plan)} (<code>{escape_tg(canonical_scope)}</code>)\n"
        f"• <b>Nominal:</b> Rp {amount_rp}\n"
        f"• <b>Durasi:</b> +{duration_days} Hari{escape_tg(extra_bonus_txt)}\n"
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
        "referral_bonus_days": ref_bonus_days,
        "credit_bonus_days": credit_bonus_days,
    }
