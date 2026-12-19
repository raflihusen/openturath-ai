#!/usr/bin/env python3
"""OpenTurath Autonomous Access Reaper, Outbox Retry & Session Healthcheck Daemon.

- Enforces Absolute Sacred VIP Law (STATIC_VIP_WHITELIST, vip_registry, is_vip, role=vip, VIP_PERMANENT)
- Evaluates and revokes expired entitlements independently per module (never touches active modules)
- Monitors latest Master Notebook IDs + legacy Fikih Syafi'i IDs for complete revocation cleanup
- Automatically retries pending/failed NotebookLM provisioning_outbox shares
- Periodically checks Google Master NotebookLM session (storage_state.json) and alerts owner via Telegram
"""
from __future__ import annotations

import base64
import datetime
import hashlib
import json
import logging
import os
import sqlite3
import subprocess
import sys
import time
import urllib.request

_BACKEND_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _BACKEND_ROOT not in sys.path:
    sys.path.insert(0, _BACKEND_ROOT)

from prod.constants import (
    ALL_24_MASTER_IDS,
    ALL_ACTIVE_MASTER_IDS,
    DB_PATH,
    MASTER_OWNER_EMAIL,
    NOTEBOOKLM_STORAGE_PATH,
    PRIVATE_EXCLUSIVE_SCOPES,
    SHARING_ADAPTER_PATH,
    SHARING_PYTHON_PATH,
    VIRTUAL_BUNDLE_IDS,
    duration_days_for_plan,
    escape_tg,
    flush_pending_telegram_notifications,
    get_midtrans_server_key,
    get_revoke_notebook_ids_for_scope,
    get_share_notebooks_for_scope,
    get_vip_email_set,
    is_user_vip,
    normalize_canonical_scope,
    notify_owner_telegram,
    parse_iso_utc,
)
from prod.fulfillment import (
    ensure_runtime_schema,
    fulfill_paid_order_atomic,
    get_user_identifiers,
)
from prod.seat_allocator import (
    _begin_immediate,
    classify_sharing_error,
    compute_backoff_seconds,
    mark_seat_revoked,
    mark_seat_verified,
    reconcile_draining_notebook_result,
    relocate_on_capacity_full,
    reserve_seats_for_scope_atomic,
)

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger("access_reaper")

HEALTH_STATE_PATH = "/home/ubuntu/openturath-backend/prod/.session_health_state.json"
DRAINING_RECONCILE_INTERVAL_SEC = 15 * 60
_last_draining_reconcile_ts = 0.0
GHOST_SEAT_RECONCILE_INTERVAL_SEC = 24 * 3600
_last_ghost_reconcile_ts = 0.0
PENDING_RECONCILE_INTERVAL_SEC = 120
_last_pending_reconcile_ts = 0.0
HEALTH_CHECK_INTERVAL_SEC = 15 * 60
HEALTH_RETRY_INTERVAL_SEC = 2 * 60
HEALTH_REMIND_INTERVAL_SEC = 2 * 3600
DEDICATED_OUTBOX_WORKER_ACTIVE = os.environ.get("OT_EXTERNAL_OUTBOX_WORKER", "1").strip().lower() in ("1", "true", "yes")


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
    out = proc.stdout.strip()
    parsed = {}
    try:
        parsed = json.loads(out) if out else {}
    except Exception:
        parsed = {"raw_stdout": out[:200]}
    return proc.returncode, parsed, proc.stderr.strip()


def run_session_healthcheck(force_alert: bool = False, bypass_cache: bool = False) -> dict:
    """Checks Google Master NotebookLM session (hus180402@gmail.com storage_state.json)
    against the 6 active OTA Master IDs (required) and all 24 official Master IDs.

    Sends deduplicated Telegram alert to owner if expired/broken, and recovery alert when healthy.
    """
    now_ts = time.time()
    prev = {}
    if os.path.exists(HEALTH_STATE_PATH):
        try:
            with open(HEALTH_STATE_PATH, "r", encoding="utf-8") as f:
                prev = json.load(f)
        except Exception:
            prev = {}

    # Also auto-bypass cache if storage_state.json mtime changed since last check!
    storage_mtime = os.path.getmtime(NOTEBOOKLM_STORAGE_PATH) if os.path.exists(NOTEBOOKLM_STORAGE_PATH) else 0.0
    storage_updated = storage_mtime > float(prev.get("storage_mtime") or 0.0)
    prev_healthy = prev.get("healthy", True)
    cache_interval = HEALTH_CHECK_INTERVAL_SEC if prev_healthy else HEALTH_RETRY_INTERVAL_SEC

    if (
        not bypass_cache
        and not force_alert
        and not storage_updated
        and prev.get("last_checked_ts")
        and (now_ts - float(prev["last_checked_ts"]) < cache_interval)
    ):
        return prev

    def _run_hc_once() -> tuple[int, dict]:
        return _call_adapter(
            {
                "operation": "healthcheck",
                "notebookIds": ALL_24_MASTER_IDS,
                "allNotebookIds": ALL_24_MASTER_IDS,
            },
            timeout=120,
        )[:2]

    rc = 1
    parsed: dict = {}
    for attempt in range(1, 3):
        try:
            rc, parsed = _run_hc_once()
            # Jika sesi kedaluwarsa (auth failure), coba otomatis perbarui dari browser Chrome VPS (DISPLAY :10)
            # Jangan timpa storage_state.json yang masih valid saat gangguan jaringan sementara (provider_unavailable).
            if rc != 0 and parsed.get("code") == "authentication_unavailable":
                logger.info("Mencoba auto-refresh storage_state.json dari Chrome VPS...")
                ref_cmd = [
                    "/home/ubuntu/openturath-access/venv/bin/notebooklm",
                    "login",
                    "--browser-cookies",
                    "chrome",
                    "--include-domains=all",
                    "--account",
                    MASTER_OWNER_EMAIL,
                    "--storage",
                    NOTEBOOKLM_STORAGE_PATH,
                ]
                ref_env = os.environ.copy()
                ref_env["DISPLAY"] = ref_env.get("DISPLAY") or ":10"
                sub_res = subprocess.run(ref_cmd, env=ref_env, capture_output=True, text=True, timeout=45)
                if sub_res.returncode == 0:
                    os.chmod(NOTEBOOKLM_STORAGE_PATH, 0o600)
                    storage_mtime = os.path.getmtime(NOTEBOOKLM_STORAGE_PATH)
                    rc, parsed = _run_hc_once()
            break
        except subprocess.TimeoutExpired as exc:
            rc = 1
            parsed = {"code": "healthcheck_timeout", "category": "TimeoutExpired", "error": str(exc)[:120]}
            if attempt < 2:
                logger.warning("Healthcheck attempt %d timed out (90s); retrying once in 5s...", attempt)
                time.sleep(5)
        except Exception as exc:
            rc = 1
            parsed = {"code": "healthcheck_error", "category": type(exc).__name__, "error": str(exc)[:120]}
            if attempt < 2:
                logger.warning("Healthcheck attempt %d error (%s); retrying once in 5s...", attempt, type(exc).__name__)
                time.sleep(5)

    healthy = (rc == 0 and parsed.get("ok") is True and not parsed.get("missingMasters"))
    code = "ok" if healthy else (
        "missing_master_notebooks" if (rc == 0 and parsed.get("missingMasters")) else (parsed.get("code") or "provider_unavailable")
    )

    consecutive_failures = 0 if healthy else (int(prev.get("consecutive_failures") or 0) + 1)
    was_healthy = prev.get("healthy", True)
    was_alerted_down = bool(prev.get("alerted_down", False))
    last_alert_ts = float(prev.get("last_alert_ts") or 0)

    # For transient timeouts, require 2 consecutive failed cycles before alerting Telegram
    is_transient_timeout = code in ("healthcheck_timeout", "healthcheck_error")
    eligible_to_alert = force_alert or (not is_transient_timeout) or (consecutive_failures >= 2)
    should_alert_down = (
        (not healthy)
        and eligible_to_alert
        and ((not was_alerted_down) or force_alert or (now_ts - last_alert_ts >= HEALTH_REMIND_INTERVAL_SEC))
    )
    should_alert_recovered = healthy and (not was_healthy) and was_alerted_down

    alerted_down = was_alerted_down
    if should_alert_down:
        missing = parsed.get("missingMasters") or []
        detail_line = (
            f"• <b>Master aktif tidak terlihat ({len(missing)}/6):</b> <code>{', '.join(m[:8] for m in missing)}</code>\n"
            if missing else ""
        )
        if is_transient_timeout:
            solution_line = (
                "• <b>Penyebab:</b> Koneksi RPC Google NotebookLM atau beban CPU/RAM VPS melambat (timeout 90s beruntun).\n"
                "• <b>Tindakan:</b> Sistem akan otomatis retry setiap 2 menit; cek jaringan/RAM VPS bila berlanjut."
            )
        else:
            solution_line = (
                "• <b>Solusi:</b> Pasang <code>storage_state.json</code> baru untuk <code>hus180402@gmail.com</code> (single-account / authuser 0)."
            )
        notify_owner_telegram(
            "🚨 <b>[HEALTHCHECK: SESI GOOGLE MASTER NOTEBOOKLM BERMASALAH]</b>\n"
            f"• <b>Akun Master Target:</b> <code>{MASTER_OWNER_EMAIL}</code>\n"
            f"• <b>Status:</b> <code>{code}</code> (gagal beruntun: {consecutive_failures}x)\n"
            f"• <b>File:</b> <code>{NOTEBOOKLM_STORAGE_PATH}</code>\n"
            f"{detail_line}"
            "• <b>Dampak:</b> Auto-share pembeli baru & pencabutan akses sementara tertahan di antrean retry.\n"
            f"{solution_line}"
        )
        last_alert_ts = now_ts
        alerted_down = True
    elif should_alert_recovered:
        notify_owner_telegram(
            "🟢 <b>[PULIH: SESI GOOGLE MASTER NOTEBOOKLM AKTIF KEMBALI]</b>\n"
            f"• <b>Akun Master:</b> <code>{MASTER_OWNER_EMAIL}</code>\n"
            f"• <b>Visible Notebooks:</b> {parsed.get('visibleNotebookCount', 0)}\n"
            f"• <b>Master Aktif:</b> 6/6 OK | <b>Total Katalog 24 Master:</b> {parsed.get('presentAll24', '?')}/24\n"
            "• Re-share pengguna aktif/VIP & antrean <code>provisioning_outbox</code> otomatis dilanjutkan."
        )
        alerted_down = False
    elif healthy:
        alerted_down = False

    state = {
        "healthy": healthy,
        "code": code,
        "consecutive_failures": consecutive_failures,
        "alerted_down": alerted_down,
        "owner_account": MASTER_OWNER_EMAIL,
        "storage_mtime": storage_mtime,
        "last_checked_ts": now_ts,
        "last_checked_utc": _now_iso(),
        "last_alert_ts": last_alert_ts,
        "last_result": parsed,
    }
    try:
        tmp_path = f"{HEALTH_STATE_PATH}.tmp.{os.getpid()}"
        fd = os.open(tmp_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(state, f, indent=2)
        os.replace(tmp_path, HEALTH_STATE_PATH)
    except Exception as exc:
        logger.warning("Could not write health state: %s", exc)

    if healthy:
        logger.info("NotebookLM master session healthcheck OK (%d notebooks visible)", parsed.get("visibleNotebookCount", 0))
    else:
        logger.warning("NotebookLM master session healthcheck FAILED: code=%s detail=%s", code, parsed)

    return state


def get_all_user_ids_for_email(c: sqlite3.Cursor, email: str, user_id: str) -> list[str]:
    # Delegate to SEC-01 hardened identifier resolution (paid orders only)
    ids = set(get_user_identifiers(email, c.connection, uid=user_id))
    if user_id:
        ids.add(user_id)
    return list(ids)


def revoke_google_access(email: str, notebook_ids: set[str]) -> tuple[dict[str, int | None], set[str], bool]:
    """Revokes viewer access from specified notebooks (Master & Clones).

    Returns: (verified_revoked_map[nid -> observed_viewers], failed_ids, auth_unavailable)
    """
    if not notebook_ids or not email or "@" not in email:
        return {}, set(), False

    revoked_map: dict[str, int | None] = {}
    failed_ids: set[str] = set()
    for nid in sorted(notebook_ids):
        try:
            rc, parsed, stderr = _call_adapter(
                {"operation": "apply", "notebookId": nid, "email": email, "desired": False},
                timeout=60,
            )
            if rc == 0 and parsed.get("complete") is True:
                members = parsed.get("emails") or []
                if email not in members:
                    logger.info("Revoked %s from notebook %s (remaining viewers=%d)", email, nid, len(members))
                    revoked_map[nid] = len(members)
                else:
                    logger.warning("Revoke verification mismatch for %s on %s", email, nid)
                    failed_ids.add(nid)
            else:
                code, _ = classify_sharing_error(parsed, stderr)
                if code == "notebook_not_found":
                    logger.info("Skipping legacy/absent notebook %s for %s (notebook_not_found)", nid, email)
                    revoked_map[nid] = None
                    continue
                if code == "authentication_unavailable":
                    logger.error("Stopping revocation loop: master session expired (authentication_unavailable)")
                    failed_ids.update(n for n in notebook_ids if n not in revoked_map)
                    return revoked_map, failed_ids, True
                logger.warning("Failed revoking %s from %s: code=%s stderr=%s", email, nid, code, stderr[:120])
                failed_ids.add(nid)
        except Exception as exc:
            logger.error("Exception revoking %s from %s: %s", email, nid, exc)
            failed_ids.add(nid)
    return revoked_map, failed_ids, False


def _entities_for_scope(scope: str) -> set[str]:
    return {ent.upper() for ent, _ in get_share_notebooks_for_scope(scope, active_only=False)}


def _collect_assigned_notebooks_for_scope(c: sqlite3.Cursor, email: str, scope: str) -> set[str]:
    """Returns ALL notebooks (Master + Clone #01..#13 + history) assigned to email for a scope."""
    nids: set[str] = set()
    email_clean = (email or "").strip().lower()
    if not email_clean:
        return nids
    target_entities = _entities_for_scope(scope)
    if not target_entities:
        return nids

    try:
        for row in c.execute(
            "SELECT entity, notebook_id, history_json FROM seat_assignments WHERE lower(email) = ?",
            (email_clean,),
        ).fetchall():
            if (row["entity"] or "").upper() in target_entities:
                if row["notebook_id"]:
                    nids.add(row["notebook_id"])
                try:
                    for h in json.loads(row["history_json"] or "[]"):
                        if h:
                            nids.add(h)
                except Exception:
                    pass
    except sqlite3.OperationalError:
        pass

    try:
        for row in c.execute(
            "SELECT entity, notebook_id FROM access_memberships WHERE lower(email) = ? AND present_on_google = 1",
            (email_clean,),
        ).fetchall():
            if (row["entity"] or "").upper() in target_entities and row["notebook_id"]:
                nids.add(row["notebook_id"])
    except sqlite3.OperationalError:
        pass

    return nids


def _compute_active_scopes_and_notebooks(
    c: sqlite3.Cursor,
    email: str,
    user_id: str,
    now_dt: datetime.datetime,
) -> tuple[set[str], set[str], datetime.datetime | None]:
    """Returns (still_active_scopes, still_allowed_notebooks, furthest_exp_dt) for a user.

    Recognizes all_specialists / all_disciplines (protects all non-fiqh_tahawwulat modules),
    all_ai / all_access (protects all modules), individual module grants/paid orders,
    AND protects assigned sticky Clones (#01..#13) for all remaining active scopes!
    """
    all_uids = get_all_user_ids_for_email(c, email, user_id)
    ph = ",".join("?" for _ in all_uids)
    remaining_rows = c.execute(
        f"""
        SELECT scope, kind, expires_at_utc
        FROM access_grants
        WHERE user_id IN ({ph}) AND is_active = 1
        """,
        tuple(all_uids),
    ).fetchall()

    still_active_scopes: set[str] = set()
    furthest_exp_dt: datetime.datetime | None = None

    for rg in remaining_rows:
        r_exp_dt = parse_iso_utc(rg["expires_at_utc"])
        if rg["expires_at_utc"] is None or (r_exp_dt and r_exp_dt > now_dt):
            still_active_scopes.add(normalize_canonical_scope(rg["scope"]))
            if r_exp_dt and (furthest_exp_dt is None or r_exp_dt > furthest_exp_dt):
                furthest_exp_dt = r_exp_dt

    if email:
        for o in c.execute(
            """
            SELECT id, plan, product_id, updated_at_utc, created_at_utc
            FROM orders
            WHERE lower(status) IN ('paid', 'settlement', 'success') AND lower(customer_email) = ?
            """,
            (email,),
        ).fetchall():
            revoked = c.execute(
                "SELECT 1 FROM access_grants WHERE source_reference = ? AND is_active = 0 LIMIT 1",
                (o["id"],),
            ).fetchone()
            if revoked:
                continue
            dur_days = duration_days_for_plan(o["plan"])
            paid_dt = parse_iso_utc(o["updated_at_utc"]) or parse_iso_utc(o["created_at_utc"])
            if not paid_dt:
                continue
            o_exp_dt = paid_dt + datetime.timedelta(days=dur_days)
            if o_exp_dt > now_dt:
                o_scope = normalize_canonical_scope(o["product_id"])
                still_active_scopes.add(o_scope)
                if furthest_exp_dt is None or o_exp_dt > furthest_exp_dt:
                    furthest_exp_dt = o_exp_dt

    still_allowed_notebooks: set[str] = set()
    for active_sc in still_active_scopes:
        for _, nid in get_share_notebooks_for_scope(active_sc, active_only=False):
            still_allowed_notebooks.add(nid)
        still_allowed_notebooks.update(get_revoke_notebook_ids_for_scope(active_sc))
        still_allowed_notebooks.update(_collect_assigned_notebooks_for_scope(c, email, active_sc))

    return still_active_scopes, still_allowed_notebooks, furthest_exp_dt


def reconcile_draining_notebooks(conn: sqlite3.Connection, session_healthy: bool, force: bool = False) -> list[dict]:
    """Periodically observes 'draining' notebooks on Google and restores them to 'active'
    when observed viewers drop below DRAINING_RECOVERY_THRESHOLD (1900) and notebook is private.
    """
    global _last_draining_reconcile_ts
    if not session_healthy:
        return []
    now_ts = time.time()
    if not force and (now_ts - _last_draining_reconcile_ts < DRAINING_RECONCILE_INTERVAL_SEC):
        return []
    _last_draining_reconcile_ts = now_ts

    c = conn.cursor()
    try:
        rows = c.execute(
            "SELECT id, entity, current_viewers FROM notebook_catalog WHERE is_active = 1 AND status = 'draining'"
        ).fetchall()
    except sqlite3.OperationalError:
        return []
    if not rows:
        return []

    results = []
    for row in rows:
        nid = row["id"]
        try:
            rc, parsed, _ = _call_adapter({"operation": "observe", "notebookId": nid}, timeout=60)
            if rc == 0 and parsed.get("complete") is True:
                is_pub = bool(parsed.get("isPublic"))
                cnt = len(parsed.get("emails") or [])
                new_status = reconcile_draining_notebook_result(conn, nid, is_public=is_pub, observed_viewers=cnt)
                logger.info(
                    "Draining reconcile %s (%s): viewers=%d public=%s -> status=%s",
                    row["entity"], nid[:8], cnt, is_pub, new_status,
                )
                results.append({"notebook_id": nid, "entity": row["entity"], "viewers": cnt, "status": new_status})
        except Exception as exc:
            logger.warning("Draining reconcile failed for %s: %s", nid[:8], exc)
    return results


def reconcile_ghost_seats_daily(conn: sqlite3.Connection, session_healthy: bool, force: bool = False) -> list[dict]:
    """Daily reconciliation of current_viewers against live Google observe() to clear ghost seats."""
    global _last_ghost_reconcile_ts
    if not session_healthy:
        return []
    now_ts = time.time()
    if not force and (now_ts - _last_ghost_reconcile_ts < GHOST_SEAT_RECONCILE_INTERVAL_SEC):
        return []
    _last_ghost_reconcile_ts = now_ts

    c = conn.cursor()
    rows = c.execute(
        """
        SELECT id, entity, current_viewers
        FROM notebook_catalog
        WHERE is_active = 1 AND is_public = 0 AND current_viewers > 0
        ORDER BY current_viewers DESC
        LIMIT 10
        """
    ).fetchall()
    reconciled = []
    for row in rows:
        nid = row["id"]
        try:
            rc, parsed, _ = _call_adapter({"operation": "observe", "notebookId": nid}, timeout=60)
            if rc == 0 and parsed.get("complete") is True:
                cnt = len(parsed.get("emails") or [])
                is_pub = bool(parsed.get("isPublic"))
                st = reconcile_draining_notebook_result(conn, nid, is_public=is_pub, observed_viewers=cnt)
                reconciled.append({"notebook_id": nid, "entity": row["entity"], "observed": cnt, "status": st})
        except Exception as exc:
            logger.debug("Ghost seat reconcile skipped for %s: %s", nid[:8], exc)
    return reconciled


def process_provisioning_outbox(conn: sqlite3.Connection, session_healthy: bool):
    """Automatically processes outbox via atomic lease claim (REL-03 safe).

    When external outbox_worker systemd daemon is running (default), only recovers
    expired leases here so there is zero double-execution against Google.
    """
    if not session_healthy:
        return
    from prod.outbox_worker import recover_expired_leases, run_worker_batch
    if DEDICATED_OUTBOX_WORKER_ACTIVE:
        recover_expired_leases(conn)
        return
    run_worker_batch(conn, worker_id=f"reaper:{os.getpid()}", max_jobs=25)


def run_reaper_cycle():
    if not os.path.exists(DB_PATH):
        logger.error("Database not found at %s", DB_PATH)
        return

    health_state = run_session_healthcheck(force_alert=False)
    session_healthy = bool(health_state.get("healthy", False))

    # Auto-trigger pending bulk re-share onto new hus180402 Master IDs as soon as session is healthy!
    pending_reshare_marker = "/home/ubuntu/openturath-backend/prod/.reshare_hus180402_pending"
    if session_healthy and os.path.exists(pending_reshare_marker):
        try:
            # Hapus file marker terlebih dahulu agar tidak terus memicu loop setiap tick
            try:
                os.remove(pending_reshare_marker)
            except Exception:
                pass
            from prod.reshare_active_and_vip import run_reshare
            logger.info("Master session hus180402 is healthy! Running automatic active/VIP re-share (once)...")
            run_reshare(apply=True, notify=True)
        except Exception as exc:
            logger.error("Automatic hus180402 re-share error: %s", exc)

    conn = sqlite3.connect(DB_PATH, timeout=15.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA journal_mode = WAL")
    conn.execute("PRAGMA busy_timeout = 10000")
    ensure_runtime_schema(conn)
    try:
        _run_reaper_db_work(conn, session_healthy)
    finally:
        try:
            conn.rollback()
        except Exception:
            pass
        conn.close()


def _fetch_midtrans_order_status(order_id: str, server_key: str, timeout: int = 10) -> dict | None:
    auth_b64 = base64.b64encode((server_key + ":").encode("utf-8")).decode("utf-8")
    req = urllib.request.Request(
        f"https://api.midtrans.com/v2/{order_id}/status",
        headers={"Authorization": f"Basic {auth_b64}", "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        if resp.status != 200:
            return None
        return json.loads(resp.read().decode("utf-8"))


def reconcile_pending_midtrans_orders(
    conn: sqlite3.Connection,
    force: bool = False,
    status_fetcher=None,
) -> dict:
    """Self-healing Midtrans reconciliation for recent pending orders (< 24h).

    - Runs every 2 minutes to recover any paid order whose webhook was delayed/dropped.
    - Respects Paten Rule (24 Nov 2026): NEVER mutates or cancels an order on HTTP 200 / status_code == '404'.
    - Atomically activates paid orders and queues NotebookLM sharing in provisioning_outbox
      so process_provisioning_outbox() immediately shares them in the same reaper cycle.
    """
    global _last_pending_reconcile_ts
    now_ts = time.time()
    if not force and (now_ts - _last_pending_reconcile_ts < PENDING_RECONCILE_INTERVAL_SEC):
        return {"skipped": True, "activated": 0, "closed": 0}
    _last_pending_reconcile_ts = now_ts

    try:
        server_key = get_midtrans_server_key()
    except Exception as exc:
        logger.warning("Skipping pending Midtrans reconcile: %s", exc)
        return {"skipped": True, "activated": 0, "closed": 0}

    now_dt = _now_utc()
    cutoff_iso = (now_dt - datetime.timedelta(hours=48)).isoformat()
    c = conn.cursor()
    # SEC-15: Keyset cursor pagination across ALL <48h pending Midtrans orders (no LIMIT truncation!)
    pending_orders = []
    last_created = ""
    last_id = ""
    while True:
        batch = c.execute(
            """
            SELECT * FROM orders
            WHERE lower(status) = 'pending'
              AND lower(gateway) = 'midtrans'
              AND created_at_utc >= ?
              AND (created_at_utc > ? OR (created_at_utc = ? AND id > ?))
            ORDER BY created_at_utc ASC, id ASC
            LIMIT 100
            """,
            (cutoff_iso, last_created, last_created, last_id),
        ).fetchall()
        if not batch:
            break
        pending_orders.extend(batch)
        last_created = batch[-1]["created_at_utc"]
        last_id = batch[-1]["id"]

    if not pending_orders:
        return {"checked": 0, "activated": 0, "closed": 0}

    fetch_fn = status_fetcher or _fetch_midtrans_order_status
    activated = 0
    closed = 0
    terminal_map = {
        "expire": "expired",
        "expired": "expired",
        "cancel": "cancelled",
        "cancelled": "cancelled",
        "canceled": "cancelled",
        "deny": "denied",
        "denied": "denied",
        "failure": "failed",
        "failed": "failed",
    }

    for order in pending_orders:
        order_id = order["id"]
        try:
            mdata = fetch_fn(order_id, server_key)
        except Exception as exc:
            logger.debug("Midtrans reconcile fetch skipped for %s: %s", order_id, exc)
            continue

        if not isinstance(mdata, dict):
            continue
        v_code = str(mdata.get("status_code") or "").strip()
        v_tx = str(mdata.get("transaction_status") or "").strip().lower()
        v_fraud = str(mdata.get("fraud_status") or "").strip().lower()

        # Paten Rule: ignore 404 / empty status cleanly without modifying order
        if not v_tx or v_code == "404":
            continue

        is_paid = (v_tx in ("settlement", "paid", "success")) or (
            v_tx == "capture" and v_fraud in ("", "accept")
        )
        if is_paid:
            try:
                gross_val = float(mdata.get("gross_amount") or 0)
            except (TypeError, ValueError):
                gross_val = 0.0
            try:
                res = fulfill_paid_order_atomic(
                    db=conn,
                    order_id=order_id,
                    gross_amount_val=gross_val,
                    transaction_id=str(mdata.get("transaction_id") or "").strip() or None,
                    payment_type=str(mdata.get("payment_type") or "midtrans").strip(),
                    signature_hash=str(mdata.get("signature_key") or "").strip(),
                    raw_payload=mdata,
                    actor="reaper_midtrans_reconcile",
                    notif_header="[AUTO-RECONCILE PEMBAYARAN MIDTRANS]",
                )
                if res.get("status") == "SUCCESS" and not res.get("already_processed"):
                    activated += 1
                    logger.info("Auto-reconciled paid Midtrans order %s", order_id)
            except ValueError as val_err:
                logger.warning("Midtrans reconcile skipped for %s: %s", order_id, val_err)
            except Exception as exc:
                logger.error("Failed auto-reconciling paid order %s: %s", order_id, exc)
        elif v_tx in terminal_map:
            new_st = terminal_map[v_tx]
            try:
                c.execute(
                    "UPDATE orders SET status = ?, updated_at_utc = ? WHERE id = ? AND lower(status) = 'pending'",
                    (new_st, _now_iso(), order_id),
                )
                conn.commit()
                closed += 1
                logger.info("Closed stale pending Midtrans order %s -> %s", order_id, new_st)
            except Exception as exc:
                logger.warning("Failed closing stale pending order %s: %s", order_id, exc)

    return {"checked": len(pending_orders), "activated": activated, "closed": closed}


def settle_pending_referral_rewards(conn: sqlite3.Connection) -> dict[str, int]:
    """Releases 7-day held referral rewards (direct_extend or credit_idr) and expires 12m credits."""
    now_dt = _now_utc()
    now_iso = now_dt.isoformat()
    c = conn.cursor()

    expired_credits = 0
    for cr in c.execute(
        "SELECT id, expires_at_utc FROM referral_credits WHERE status IN ('available', 'pending')",
    ).fetchall():
        c_exp = parse_iso_utc(cr["expires_at_utc"])
        if c_exp and c_exp <= now_dt:
            c.execute("UPDATE referral_credits SET status = 'expired' WHERE id = ?", (cr["id"],))
            expired_credits += 1
    if expired_credits:
        conn.commit()

    due_rows = c.execute(
        """
        SELECT r.*
        FROM referral_redemptions r
        WHERE r.status = 'pending_settlement'
          AND r.release_at_utc <= ?
        ORDER BY r.release_at_utc ASC
        LIMIT 100
        """,
        (now_iso,),
    ).fetchall()
    credited_count = 0
    revoked_count = 0

    for row in due_rows:
        red_id = row["id"]
        _begin_immediate(conn)
        try:
            fresh = c.execute("SELECT * FROM referral_redemptions WHERE id = ?", (red_id,)).fetchone()
            if not fresh or (fresh["status"] or "").lower() != "pending_settlement":
                conn.rollback()
                continue
            ord_row = c.execute("SELECT status FROM orders WHERE id = ?", (fresh["order_id"],)).fetchone()
            if not ord_row or (ord_row["status"] or "").lower() not in ("paid", "settlement", "success"):
                c.execute("UPDATE referral_redemptions SET status = 'revoked' WHERE id = ?", (red_id,))
                c.execute(
                    "UPDATE referral_credits SET status = 'revoked', remaining_idr = 0 WHERE redemption_id = ?",
                    (red_id,),
                )
                conn.commit()
                revoked_count += 1
                continue

            mode = (fresh["referrer_reward_mode"] or "").strip().lower()
            r_email = (fresh["referrer_email"] or "").strip().lower()
            if (
                mode == "direct_extend"
                and int(fresh["referrer_bonus_days"] or 0) > 0
                and r_email
                and not is_user_vip(conn, email=r_email)
            ):
                bonus_days = int(fresh["referrer_bonus_days"])
                r_grant_id = fresh["referrer_grant_id"]
                g_row = (
                    c.execute(
                        "SELECT id, user_id, scope, expires_at_utc, is_active FROM access_grants WHERE id = ?",
                        (r_grant_id,),
                    ).fetchone()
                    if r_grant_id
                    else None
                )
                g_exp_check = parse_iso_utc(g_row["expires_at_utc"]) if g_row else None
                if not g_row or int(g_row["is_active"] or 0) != 1 or not g_exp_check or g_exp_check <= now_dt:
                    r_uids = get_user_identifiers(r_email, conn)
                    g_row = None
                    if r_uids:
                        ph = ",".join("?" for _ in r_uids)
                        for cand in c.execute(
                            f"""
                            SELECT id, user_id, scope, kind, expires_at_utc, is_active
                            FROM access_grants
                            WHERE user_id IN ({ph}) AND is_active = 1 AND expires_at_utc IS NOT NULL
                            ORDER BY expires_at_utc ASC
                            """,
                            tuple(r_uids),
                        ).fetchall():
                            c_exp = parse_iso_utc(cand["expires_at_utc"])
                            c_kind = (cand["kind"] or "").strip().lower()
                            c_scope = normalize_canonical_scope(cand["scope"])
                            # Never extend free trial/voucher grants (especially TURATH7/all_access) with paid referral rewards.
                            if (
                                c_exp
                                and c_exp > now_dt
                                and c_kind in ("payment", "legacy")
                                and c_scope not in PRIVATE_EXCLUSIVE_SCOPES
                            ):
                                g_row = cand
                                break
                if g_row:
                    cur_exp = parse_iso_utc(g_row["expires_at_utc"]) or now_dt
                    new_exp = max(now_dt, cur_exp) + datetime.timedelta(days=bonus_days)
                    new_exp_iso = new_exp.isoformat()
                    c.execute(
                        "UPDATE access_grants SET expires_at_utc = ?, updated_at_utc = ? WHERE id = ?",
                        (new_exp_iso, now_iso, g_row["id"]),
                    )
                    c.execute(
                        """
                        UPDATE users
                        SET subscription_expiry_utc = CASE
                            WHEN subscription_expiry_utc IS NULL OR subscription_expiry_utc < ? THEN ?
                            ELSE subscription_expiry_utc
                        END,
                        updated_at_utc = ?
                        WHERE id = ? AND is_vip = 0
                        """,
                        (new_exp_iso, new_exp_iso, now_iso, g_row["user_id"]),
                    )
                    c.execute(
                        "UPDATE referral_redemptions SET referrer_grant_id = ?, referrer_scope = ? WHERE id = ?",
                        (g_row["id"], normalize_canonical_scope(g_row["scope"]), red_id),
                    )
                else:
                    import math
                    fallback_idr = int(math.floor(0.25 * float(fresh["referee_amount_idr"] or 0)))
                    credit_exp_iso = (now_dt + datetime.timedelta(days=365)).isoformat()
                    c.execute(
                        """
                        INSERT OR IGNORE INTO referral_credits (
                            id, owner_email, redemption_id, amount_idr, remaining_idr,
                            status, available_at_utc, expires_at_utc, created_at_utc
                        ) VALUES (?, ?, ?, ?, ?, 'available', ?, ?, ?)
                        """,
                        (f"cred_{red_id}", r_email, red_id, fallback_idr, fallback_idr, now_iso, credit_exp_iso, now_iso),
                    )
                    c.execute(
                        "UPDATE referral_redemptions SET referrer_reward_mode = 'credit_idr', referrer_bonus_days = 0, referrer_credit_idr = ? WHERE id = ?",
                        (fallback_idr, red_id),
                    )
            elif mode == "credit_idr":
                c.execute(
                    "UPDATE referral_credits SET status = 'available' WHERE redemption_id = ? AND status = 'pending'",
                    (red_id,),
                )

            c.execute(
                "UPDATE referral_redemptions SET status = 'credited', credited_at_utc = ? WHERE id = ?",
                (now_iso, red_id),
            )
            c.execute(
                "INSERT INTO audit_logs (actor, action, target_id, details, created_at_utc) VALUES ('reaper_daemon', 'settle_referral', ?, ?, ?)",
                (red_id, json.dumps({"referrer": r_email, "mode": mode}), now_iso),
            )
            conn.commit()
            credited_count += 1
        except Exception as exc:
            try:
                conn.rollback()
            except Exception:
                pass
            logger.error("Failed settling referral %s: %s", red_id, exc)

    return {"credited": credited_count, "revoked": revoked_count, "expired_credits": expired_credits}


def _run_reaper_db_work(conn: sqlite3.Connection, session_healthy: bool):
    c = conn.cursor()

    # 00. Flush any queued Telegram alerts that failed during transient network blips
    try:
        flush_pending_telegram_notifications()
    except Exception as exc:
        logger.error("Telegram retry queue flush error: %s", exc)

    # 0. Self-healing Midtrans reconciliation for recent pending orders (catches dropped/delayed webhooks!)
    try:
        reconcile_pending_midtrans_orders(conn)
    except Exception as exc:
        logger.error("Pending Midtrans reconcile error: %s", exc)

    # 0b. Settle 7-day held referral rewards & expire 12-month referral credits
    try:
        settle_pending_referral_rewards(conn)
    except Exception as exc:
        logger.error("Referral settlement error: %s", exc)

    # 1. Process pending provisioning_outbox retries first (so paying users get instant access!)
    try:
        process_provisioning_outbox(conn, session_healthy=session_healthy)
    except Exception as exc:
        logger.error("Outbox retry error: %s", exc)

    # 1b. Periodic reconciliation: recover draining notebooks whose observed viewers dropped < 1900
    try:
        reconcile_draining_notebooks(conn, session_healthy=session_healthy)
    except Exception as exc:
        logger.error("Draining reconciliation error: %s", exc)

    # 1c. Daily ghost seat cleanup across highest-occupancy active notebooks
    try:
        reconcile_ghost_seats_daily(conn, session_healthy=session_healthy)
    except Exception as exc:
        logger.error("Ghost seat reconciliation error: %s", exc)

    now_dt = _now_utc()
    now_iso = now_dt.isoformat()
    vips = get_vip_email_set(conn)

    # 2. Scan active grants with non-NULL expires_at_utc and strictly parse datetime
    active_rows = c.execute(
        """
        SELECT ag.id, ag.user_id, ag.scope, ag.kind, ag.source_reference, ag.expires_at_utc, u.email
        FROM access_grants ag
        LEFT JOIN users u ON ag.user_id = u.id
        WHERE ag.is_active = 1 AND ag.expires_at_utc IS NOT NULL
        """
    ).fetchall()

    expired_grants = []
    for g in active_rows:
        if "vip" in (g["kind"] or "").lower():
            continue
        exp_dt = parse_iso_utc(g["expires_at_utc"])
        if exp_dt and exp_dt <= now_dt:
            expired_grants.append(g)

    if not expired_grants:
        return

    logger.info("Found %d expired grant(s) to evaluate per-module", len(expired_grants))

    for g in expired_grants:
        grant_id = g["id"]
        user_id = g["user_id"]
        expired_scope = normalize_canonical_scope(g["scope"])
        email = (g["email"] or "").strip().lower()
        if not email and "@" in user_id:
            cleaned_em = user_id.strip().lower()
            if cleaned_em.startswith("user_"):
                cleaned_em = cleaned_em.removeprefix("user_")
            elif cleaned_em.startswith("web_"):
                cleaned_em = cleaned_em.removeprefix("web_")
            email = cleaned_em

        # ABSOLUTE SACRED VIP LAW: NEVER touch VIP accounts
        if email in vips or is_user_vip(conn, email=email, uid=user_id):
            logger.info("SKIP VIP: %s (%s) is protected by Sacred VIP Law", email, user_id)
            continue

        logger.info("Evaluating expired grant %s (scope=%s) for %s (%s)", grant_id, expired_scope, email, user_id)

        # 1. Mark ONLY this expired grant inactive & commit immediately (never hold DB write lock during Google RPC!)
        c.execute(
            "UPDATE access_grants SET is_active = 0, updated_at_utc = ? WHERE id = ?",
            (now_iso, grant_id),
        )
        conn.commit()

        # 2. Re-evaluate ALL remaining active grants & active paid orders across all user identifiers
        # (including all_specialists -> all non-fiqh_tahawwulat modules, and all_ai -> all modules)
        still_active_scopes, still_allowed_notebooks, furthest_exp_dt = _compute_active_scopes_and_notebooks(
            c, email, user_id, now_dt
        )

        # 3. Granular per-module NotebookLM revocation via provisioning_outbox (REL-04 non-blocking!)
        # Compute Master + Legacy + Assigned Clones for expired scope MINUS notebooks still allowed by active scopes.
        # Writing desired=0 into provisioning_outbox lets dedicated outbox_worker process revokes behind desired=1 buyers!
        assigned_for_expired = _collect_assigned_notebooks_for_scope(c, email, expired_scope)
        expired_notebooks = get_revoke_notebook_ids_for_scope(expired_scope) | assigned_for_expired
        notebooks_to_revoke = expired_notebooks - still_allowed_notebooks

        # Resolve valid FK user_id in users(id) for legacy grants whose user_id stored raw email / user_<email>
        u_match = c.execute(
            """
            SELECT id FROM users
            WHERE id = ? OR (lower(email) = ? AND ? != '')
            ORDER BY CASE WHEN id = ? THEN 0 ELSE 1 END
            LIMIT 1
            """,
            (user_id, email, email, user_id),
        ).fetchone()
        if u_match:
            fk_user_id = u_match["id"]
        else:
            fk_user_id = user_id or f"user_{email or grant_id}"
            fallback_email = email if (email and "@" in email) else f"{fk_user_id}@legacy.openturath.local"
            c.execute(
                """
                INSERT OR IGNORE INTO users (
                    id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc
                ) VALUES (?, ?, ?, 'user', 0, 'trial', NULL, ?, ?)
                """,
                (fk_user_id, fallback_email, fallback_email.split("@")[0], now_iso, now_iso),
            )

        if notebooks_to_revoke and email and "@" in email:
            from prod.constants import resolve_entity_for_notebook_id
            logger.info("Queueing %d asynchronous revocation outbox job(s) for %s (scope=%s)", len(notebooks_to_revoke), email, expired_scope)
            for nid in sorted(notebooks_to_revoke):
                real_entity = resolve_entity_for_notebook_id(nid, fallback_scope=expired_scope, conn=conn)
                c.execute(
                    """
                    INSERT OR IGNORE INTO notebook_catalog (
                        id, title, entity, scope, is_master, max_capacity, current_viewers, is_active
                    ) VALUES (?, 'Revoke Target Notebook', ?, ?, 0, 2000, 0, 0)
                    """,
                    (nid, real_entity, expired_scope),
                )
                c.execute(
                    """
                    INSERT OR REPLACE INTO provisioning_outbox (
                        id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc
                    ) VALUES (?, ?, ?, ?, ?, 0, 0, 'pending', NULL, NULL, ?, ?)
                    """,
                    (f"revoke_{grant_id}_{nid[:8]}", fk_user_id, email, nid, real_entity, now_iso, now_iso),
                )

        # 4. Update users summary row cleanly (never touch VIPs!)
        if not still_active_scopes:
            c.execute(
                """
                UPDATE users
                SET plan = 'trial', subscription_expiry_utc = NULL, updated_at_utc = ?
                WHERE id = ? AND is_vip = 0
                """,
                (now_iso, fk_user_id),
            )
            logger.info("User %s (%s) has no remaining active modules -> reset to trial", fk_user_id, email)
        else:
            c.execute(
                """
                UPDATE users
                SET subscription_expiry_utc = ?, updated_at_utc = ?
                WHERE id = ? AND is_vip = 0
                """,
                (furthest_exp_dt.isoformat() if furthest_exp_dt else None, now_iso, fk_user_id),
            )
            logger.info(
                "User %s (%s) expired scope=%s revoked ONLY (%d notebooks), active scopes PRESERVED: %s",
                fk_user_id, email, expired_scope, len(notebooks_to_revoke), sorted(still_active_scopes),
            )

        # 5. Audit log & Telegram notification (fixed scope variable bug!)
        c.execute(
            """
            INSERT INTO audit_logs (actor, action, target_id, details, created_at_utc)
            VALUES ('reaper_daemon', 'revoke_expired_module', ?, ?, ?)
            """,
            (
                grant_id,
                json.dumps({
                    "user_id": user_id,
                    "email": email,
                    "expired_scope": expired_scope,
                    "remaining_active_scopes": sorted(still_active_scopes),
                    "revoked_notebooks_count": len(notebooks_to_revoke),
                }),
                now_iso,
            ),
        )
        conn.commit()

        preserved_txt = ", ".join(sorted(still_active_scopes)) if still_active_scopes else "Tidak ada (reset ke trial)"
        notify_owner_telegram(
            "⛔ <b>[AKSES MODUL BERAKHIR / DICABUT]</b>\n"
            f"• <b>Email:</b> <code>{escape_tg(email or user_id)}</code>\n"
            f"• <b>Grant ID:</b> <code>{escape_tg(grant_id)}</code>\n"
            f"• <b>Modul Dicabut:</b> <code>{escape_tg(expired_scope)}</code> ({len(notebooks_to_revoke)} notebook)\n"
            f"• <b>Modul Tetap Aktif:</b> <code>{escape_tg(preserved_txt)}</code>\n"
            f"• <b>Waktu:</b> {now_iso[:19].replace('T', ' ')} UTC"
        )

    logger.info("Reaper cycle finished cleanly")


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--daemon":
        logger.info("Autonomous Reaper & Healthcheck Daemon running (poll=30s, healthcheck=15m)...")
        while True:
            try:
                run_reaper_cycle()
            except Exception as exc:
                logger.error("Error in reaper cycle: %s", exc)
            time.sleep(30)
    else:
        run_reaper_cycle()
