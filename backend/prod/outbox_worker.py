#!/usr/bin/env python3
"""Dedicated Outbox Provisioning Worker Daemon (REL-02 + REL-03 + REL-04).

Separates slow Google NotebookLM share/revoke RPC subprocesses completely from
the FastAPI Uvicorn threadpool and from Reaper's expiry/Midtrans scans:
- Atomic job claim using UPDATE ... RETURNING with claimed_by + claimed_at_utc.
- Automatic 10-minute lease recovery if a worker crashes mid-job.
- Strict priority ordering: desired=1 (new buyers) ALWAYS ahead of desired=0 (revokes).
- Throttles revocations per cycle so Google master quota stays healthy for buyers.
"""
from __future__ import annotations

import datetime
import json
import logging
import os
import socket
import sqlite3
import subprocess
import sys
import time
import uuid

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from prod.constants import (
    DB_PATH,
    MASTER_OWNER_EMAIL,
    NOTEBOOKLM_STORAGE_PATH,
    SHARING_ADAPTER_PATH,
    SHARING_PYTHON_PATH,
    VIRTUAL_BUNDLE_IDS,
    escape_tg,
    get_vip_email_set,
    is_user_vip,
    notify_owner_telegram,
    parse_iso_utc,
)
from prod.fulfillment import ensure_runtime_schema, get_user_identifiers
from prod.seat_allocator import (
    _begin_immediate,
    classify_sharing_error,
    compute_backoff_seconds,
    mark_seat_revoked,
    mark_seat_verified,
    relocate_on_capacity_full,
)

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger("outbox_worker")

HEALTH_STATE_PATH = "/home/ubuntu/openturath-backend/prod/.session_health_state.json"
LEASE_TIMEOUT_MINUTES = 10
MAX_ATTEMPTS = 20
MAX_REVOKES_PER_BATCH = 8


def _now_utc() -> datetime.datetime:
    return datetime.datetime.now(datetime.timezone.utc)


def _now_iso() -> str:
    return _now_utc().isoformat()


def _call_adapter(payload: dict, timeout: int = 75) -> tuple[int, dict, str]:
    env = {
        "NOTEBOOKLM_STORAGE_PATH": NOTEBOOKLM_STORAGE_PATH,
        "PATH": "/usr/bin:/bin",
    }
    proc = subprocess.run(
        [SHARING_PYTHON_PATH, SHARING_ADAPTER_PATH],
        input=json.dumps(payload),
        text=True,
        capture_output=True,
        env=env,
        timeout=timeout,
    )
    parsed: dict = {}
    if proc.stdout and proc.stdout.strip():
        try:
            parsed = json.loads(proc.stdout.strip())
        except Exception:
            pass
    return proc.returncode, parsed, (proc.stderr or "").strip()


def recover_expired_leases(conn: sqlite3.Connection, lease_minutes: int = LEASE_TIMEOUT_MINUTES) -> int:
    """Returns stuck 'processing' outbox rows older than lease_minutes back to 'retry'."""
    cutoff_iso = (_now_utc() - datetime.timedelta(minutes=lease_minutes)).isoformat()
    now_iso = _now_iso()
    _begin_immediate(conn)
    try:
        cur = conn.execute(
            """
            UPDATE provisioning_outbox
            SET status = 'retry',
                claimed_by = NULL,
                claimed_at_utc = NULL,
                last_error = COALESCE(last_error, 'lease_expired_recovered'),
                updated_at_utc = ?
            WHERE status = 'processing'
              AND claimed_at_utc IS NOT NULL
              AND claimed_at_utc <= ?
            """,
            (now_iso, cutoff_iso),
        )
        conn.commit()
        count = cur.rowcount or 0
        if count:
            logger.warning("Recovered %d stuck provisioning_outbox lease(s)", count)
        return count
    except Exception:
        conn.rollback()
        raise


def claim_next_outbox_job(
    conn: sqlite3.Connection,
    worker_id: str,
    *,
    allow_revokes: bool = True,
) -> sqlite3.Row | None:
    """Atomically claims one highest-priority eligible outbox job."""
    now_iso = _now_iso()
    desired_filter = "" if allow_revokes else "AND desired = 1"
    _begin_immediate(conn)
    try:
        row = conn.execute(
            f"""
            UPDATE provisioning_outbox
            SET status = 'processing',
                claimed_by = ?,
                claimed_at_utc = ?,
                updated_at_utc = ?
            WHERE id = (
                SELECT id FROM provisioning_outbox
                WHERE status IN ('pending', 'retry')
                  AND attempts < ?
                  {desired_filter}
                  AND (next_retry_at_utc IS NULL OR next_retry_at_utc <= ?)
                ORDER BY desired DESC, created_at_utc ASC
                LIMIT 1
            )
            RETURNING *
            """,
            (worker_id, now_iso, now_iso, MAX_ATTEMPTS, now_iso),
        ).fetchone()
        conn.commit()
        return row
    except Exception:
        conn.rollback()
        raise


_auth_alert_last_ts: float = 0.0
_AUTH_ALERT_COOLDOWN_SEC: float = 900.0
_UUID_RE = __import__("re").compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
    __import__("re").IGNORECASE,
)


def _still_covered_by_active_grant(
    conn: sqlite3.Connection,
    email: str,
    user_id: str,
    notebook_id: str,
) -> bool:
    from prod.constants import (
        duration_days_for_plan,
        get_revoke_notebook_ids_for_scope,
        get_share_notebooks_for_scope,
        normalize_canonical_scope,
    )
    from prod.fulfillment import PAID_ORDER_STATUSES

    now_dt = _now_utc()
    all_uids = get_user_identifiers(email, conn, uid=user_id)
    c = conn.cursor()
    active_scopes: set[str] = set()
    if all_uids:
        ph = ",".join("?" for _ in all_uids)
        for rg in c.execute(
            f"SELECT scope, expires_at_utc FROM access_grants WHERE user_id IN ({ph}) AND is_active = 1",
            tuple(all_uids),
        ).fetchall():
            exp_dt = parse_iso_utc(rg["expires_at_utc"])
            if rg["expires_at_utc"] is None or (exp_dt and exp_dt > now_dt):
                active_scopes.add(normalize_canonical_scope(rg["scope"]))

    # Also protect active paid orders even if their access_grants row temporarily drifted.
    if email:
        paid_ph = ",".join("?" for _ in PAID_ORDER_STATUSES)
        for ord_row in c.execute(
            f"SELECT product_id, plan, created_at_utc, updated_at_utc FROM orders WHERE lower(customer_email) = ? AND lower(status) IN ({paid_ph})",
            (email, *tuple(s.lower() for s in PAID_ORDER_STATUSES)),
        ).fetchall():
            base_dt = parse_iso_utc(ord_row["updated_at_utc"] or ord_row["created_at_utc"])
            if base_dt is not None:
                exp_dt = base_dt + datetime.timedelta(days=duration_days_for_plan(ord_row["plan"] or ""))
                if exp_dt > now_dt:
                    active_scopes.add(normalize_canonical_scope(ord_row["product_id"]))

    allowed: set[str] = set()
    active_entities: set[str] = set()
    for sc in active_scopes:
        for ent, nid in get_share_notebooks_for_scope(sc, active_only=False):
            allowed.add(nid)
            active_entities.add(ent.upper())
        allowed.update(get_revoke_notebook_ids_for_scope(sc))
    if email and active_entities:
        for row in c.execute(
            "SELECT entity, notebook_id FROM seat_assignments WHERE lower(email) = ? AND status IN ('ready', 'provisioning')",
            (email,),
        ).fetchall():
            if row["notebook_id"] and (row["entity"] or "").upper() in active_entities:
                allowed.add(row["notebook_id"])
    return notebook_id in allowed


def process_claimed_job(
    conn: sqlite3.Connection,
    row: sqlite3.Row,
    *,
    adapter_fn=_call_adapter,
) -> str:
    """Executes one claimed provisioning_outbox job. Returns resulting status."""
    ob_id = row["id"]
    email = (row["email"] or "").strip().lower()
    nid = row["notebook_id"]
    entity = row["entity"]
    desired = bool(row["desired"])
    attempts = int(row["attempts"] or 0) + 1
    user_id = row["user_id"] or f"user_{email}"

    vips = get_vip_email_set(conn, use_cache=True)
    user_is_vip = (email in vips) or is_user_vip(conn, email=email, uid=user_id)

    # Only skip if notebook_id itself is a virtual bundle id (or non-UUID placeholder).
    # NEVER skip solely because legacy rows stored a bundle scope name in `entity`!
    nid_lower = (nid or "").strip().lower()
    if not nid_lower or nid_lower in VIRTUAL_BUNDLE_IDS or not _UUID_RE.match(nid_lower):
        conn.execute(
            "UPDATE provisioning_outbox SET status = 'completed', claimed_by = NULL, last_error = 'skipped_virtual_bundle', updated_at_utc = ? WHERE id = ?",
            (_now_iso(), ob_id),
        )
        conn.commit()
        return "completed"

    if (entity or "").strip().lower() in VIRTUAL_BUNDLE_IDS:
        from prod.constants import resolve_entity_for_notebook_id
        entity = resolve_entity_for_notebook_id(nid, fallback_scope="", conn=conn)

    if not desired and user_is_vip:
        conn.execute(
            "UPDATE provisioning_outbox SET status = 'completed', claimed_by = NULL, last_error = 'vip_protected', updated_at_utc = ? WHERE id = ?",
            (_now_iso(), ob_id),
        )
        conn.commit()
        return "completed"

    if not desired and _still_covered_by_active_grant(conn, email, user_id, nid):
        conn.execute(
            "UPDATE provisioning_outbox SET status = 'completed', claimed_by = NULL, last_error = 'still_active_protected', updated_at_utc = ? WHERE id = ?",
            (_now_iso(), ob_id),
        )
        conn.commit()
        return "completed"

    try:
        rc, parsed, stderr = adapter_fn(
            {"operation": "apply", "notebookId": nid, "email": email, "desired": desired},
            timeout=75,
        )
        if rc == 0 and parsed.get("complete") is True:
            members = parsed.get("emails") or []
            verified = (email in members) if desired else (email not in members)
            if verified:
                if desired:
                    mark_seat_verified(
                        conn,
                        user_id=user_id,
                        email=email,
                        entity=entity,
                        notebook_id=nid,
                        observed_viewers=len(members),
                        outbox_id=ob_id,
                        attempts=attempts,
                    )
                else:
                    mark_seat_revoked(conn, email=email, notebook_id=nid, observed_viewers=len(members))
                    conn.execute(
                        "UPDATE provisioning_outbox SET status = 'completed', attempts = ?, claimed_by = NULL, last_error = NULL, next_retry_at_utc = NULL, updated_at_utc = ? WHERE id = ?",
                        (attempts, _now_iso(), ob_id),
                    )
                    conn.commit()
                return "completed"
            code, obs = "verification_mismatch", len(members)
        else:
            code, obs = classify_sharing_error(parsed, stderr)
    except Exception as exc:
        code, obs = classify_sharing_error({}, str(exc), exc=exc)

    if not desired and code == "notebook_not_found":
        mark_seat_revoked(conn, email=email, notebook_id=nid, observed_viewers=None)
        conn.execute(
            "UPDATE provisioning_outbox SET status = 'completed', attempts = ?, claimed_by = NULL, last_error = 'notebook_not_found', updated_at_utc = ? WHERE id = ?",
            (attempts, _now_iso(), ob_id),
        )
        conn.commit()
        return "completed"

    if desired and code == "capacity_full":
        from prod.constants import OFFICIAL_24_MASTERS
        real_scope = str(OFFICIAL_24_MASTERS.get((entity or "").upper(), {}).get("scope") or entity)
        reloc = relocate_on_capacity_full(
            conn,
            user_id=user_id,
            email=email,
            entity=entity,
            scope=real_scope,
            full_notebook_id=nid,
            is_vip=user_is_vip,
            observed_viewers=obs,
            old_outbox_id=ob_id,
        )
        if not reloc:
            notify_owner_telegram(
                "🚨 <b>[KAPASITAS PENUH / BUTUH KLONING BARU]</b>\n"
                f"• <b>Email:</b> <code>{escape_tg(email)}</code>\n"
                f"• <b>Entitas:</b> <code>{escape_tg(entity)}</code>\n"
                f"• <b>Notebook Penuh:</b> <code>{escape_tg(nid)}</code>"
            )
            return "review_required"
        return "superseded"

    is_rate_limit = code == "rate_limited"
    delay_sec = compute_backoff_seconds(attempts, is_rate_limited=is_rate_limit)
    next_retry = (_now_utc() + datetime.timedelta(seconds=delay_sec)).isoformat()
    next_status = "failed" if attempts >= MAX_ATTEMPTS else "retry"
    conn.execute(
        """
        UPDATE provisioning_outbox
        SET status = ?, attempts = ?, claimed_by = NULL, claimed_at_utc = NULL,
            last_error = ?, next_retry_at_utc = ?, updated_at_utc = ?
        WHERE id = ?
        """,
        (next_status, attempts, code[:120], next_retry, _now_iso(), ob_id),
    )
    conn.commit()

    if next_status == "failed":
        notify_owner_telegram(
            "🚨 <b>[OUTBOX DEAD-LETTER: BUTUH CEK MANUAL]</b>\n"
            f"• <b>Job:</b> <code>{escape_tg(ob_id)}</code>\n"
            f"• <b>Email:</b> <code>{escape_tg(email)}</code>\n"
            f"• <b>Entitas:</b> <code>{escape_tg(entity)}</code> (desired={desired})\n"
            f"• <b>Error terakhir:</b> <code>{escape_tg(code)}</code>"
        )
    elif code == "authentication_unavailable":
        global _auth_alert_last_ts
        now_ts = time.time()
        if (now_ts - _auth_alert_last_ts) >= _AUTH_ALERT_COOLDOWN_SEC:
            _auth_alert_last_ts = now_ts
            notify_owner_telegram(
                "🚨 <b>[OUTBOX WORKER: SESI MASTER BERMASALAH]</b>\n"
                f"• <b>Akun:</b> <code>{escape_tg(MASTER_OWNER_EMAIL)}</code>\n"
                f"• <b>Error:</b> <code>{escape_tg(code)}</code> (job <code>{escape_tg(ob_id)}</code>)"
            )
    return next_status


def run_worker_batch(conn: sqlite3.Connection, worker_id: str, max_jobs: int = 30) -> int:
    recover_expired_leases(conn)
    processed = 0
    revokes_done = 0
    while processed < max_jobs:
        allow_revokes = revokes_done < MAX_REVOKES_PER_BATCH
        job = claim_next_outbox_job(conn, worker_id, allow_revokes=allow_revokes)
        if not job:
            break
        if not bool(job["desired"]):
            revokes_done += 1
        process_claimed_job(conn, job)
        processed += 1
    return processed


def main() -> None:
    worker_id = f"{socket.gethostname()}:{os.getpid()}:{uuid.uuid4().hex[:6]}"
    logger.info("Starting dedicated outbox worker %s", worker_id)
    while True:
        conn = None
        try:
            conn = sqlite3.connect(DB_PATH, timeout=30.0)
            conn.row_factory = sqlite3.Row
            conn.execute("PRAGMA foreign_keys = ON")
            conn.execute("PRAGMA journal_mode = WAL")
            conn.execute("PRAGMA busy_timeout = 10000")
            ensure_runtime_schema(conn)
            handled = run_worker_batch(conn, worker_id)
            time.sleep(1.5 if handled > 0 else 5.0)
        except Exception as exc:
            logger.error("Outbox worker loop error: %s", exc, exc_info=True)
            time.sleep(5.0)
        finally:
            if conn is not None:
                try:
                    conn.close()
                except Exception:
                    pass


if __name__ == "__main__":
    main()
