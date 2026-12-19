"""OpenTurath Autonomous Core API (Production).

Synchronized with latest OpenTurath client release:
- Cryptographic Firebase/Google/Session Bearer verification on /getAgentUrl & /v1/agent/url
- Zero-drift Master Notebook IDs
- Server-authoritative OTA availability & pricing (ignores client amount)
- Standardized payment status & SHA-512 verified, atomic idempotent Midtrans webhook
- Authoritative /api/user-status contract for replaceEntitlements: true
- Sacred VIP immunity & reliable auto-share with retry + outbox + health alerts
- Multi-worker rate limiting & hardened security headers
"""
from __future__ import annotations

import base64
import datetime
import hashlib
import hmac
import json
import logging
import math
import os
import re
import secrets
import sqlite3
import subprocess
import threading
import time
from typing import Any

import httpx
from fastapi import BackgroundTasks, Depends, FastAPI, Header, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, JSONResponse
from pydantic import BaseModel

from prod.constants import (
    ACTIVE_AGENT_ID_SET,
    ACTIVE_AGENT_IDS,
    FREE_PUBLIC_NOTEBOOKS,
    ALL_AI_SCOPES,
    ALL_SPECIALISTS_SCOPES,
    DB_PATH,
    MASTER_NOTEBOOK_IDS,
    NOTEBOOKLM_STORAGE_PATH,
    OPEN_CHECKOUT_SCOPES,
    OTA_REVISION,
    PRIVATE_EXCLUSIVE_SCOPES,
    PRIVATE_PUBLIC_NOTEBOOKS,
    REFERRAL_CODE_PREFIX,
    REFERRAL_INSTALL_BONUS_DAYS,
    REFERRAL_INSTALL_MAX_365D,
    REFERRAL_MAX_ROLLING_365D,
    REFERRAL_MIN_AMOUNT_IDR,
    RESERVED_REFERRAL_WORDS,
    SERVER_PRICING,
    SHARING_ADAPTER_PATH,
    SHARING_PYTHON_PATH,
    VIRTUAL_BUNDLE_IDS,
    canonical_plan_name,
    daily_price_idr_for_scope,
    duration_days_for_plan,
    escape_tg,
    get_midtrans_server_key,
    get_midtrans_webhook_keys,
    get_service_title,
    get_share_notebooks_for_scope,
    invalidate_vip_cache,
    is_user_vip,
    normalize_canonical_scope,
    notify_owner_telegram,
    parse_iso_utc,
    referee_bonus_days_for_plan,
    resolve_entity_for_agent,
)
from prod.ed25519_utils import (
    canonical_json_bytes,
    load_or_create_signing_key,
    sign_payload_envelope,
)
from prod.fulfillment import (
    PAID_ORDER_STATUSES,
    compute_user_bonus_summary,
    enqueue_refund_revocations_atomic,
    ensure_runtime_schema,
    fulfill_paid_order_atomic,
    get_or_create_referral_code,
    get_user_identifiers,
    normalize_midtrans_status,
    validate_install_referral_for_user,
    validate_referral_for_order,
)
from prod.seat_allocator import (
    CapacityExhaustedError,
    _begin_immediate,
    classify_sharing_error,
    compute_backoff_seconds,
    mark_seat_verified,
    relocate_on_capacity_full,
    reserve_seat_atomic,
    reserve_seats_for_scope_atomic,
)
from prod.security import (
    COMPAT_SUNSET_DATE,
    check_email_rate_limit,
    check_rate_limit,
    check_uid_rate_limit,
    is_strict_bearer_enforced,
    verify_bearer_token,
    verify_firebase_or_google_jwt,
)

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(name)s: %(message)s")
logger = logging.getLogger("openturath_core")

_diag_alert_lock = threading.Lock()
_last_diag_alert_ts = 0.0
_DIAG_ALERT_COOLDOWN_SEC = 300.0

app = FastAPI(
    title="OpenTurath Autonomous Core API (Production)",
    version="2.0.0",
    docs_url=None,
    redoc_url=None,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "https://openturath.id",
        "https://www.openturath.id",
        "https://maktabah.openturath.id",
    ],
    allow_credentials=False,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Accept", "Idempotency-Key", "If-None-Match"],
)


@app.on_event("startup")
def _on_startup_migrate_schema() -> None:
    if os.path.exists(DB_PATH):
        conn = sqlite3.connect(DB_PATH, timeout=15.0)
        conn.row_factory = sqlite3.Row
        try:
            conn.execute("PRAGMA foreign_keys = ON")
            conn.execute("PRAGMA journal_mode = WAL")
            conn.execute("PRAGMA busy_timeout = 10000")
            ensure_runtime_schema(conn)
        finally:
            conn.close()


@app.middleware("http")
async def security_headers_middleware(request: Request, call_next):
    response = await call_next(request)
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("X-Frame-Options", "DENY")
    response.headers.setdefault("Referrer-Policy", "no-referrer")
    response.headers.setdefault("Cache-Control", "private, no-store")
    return response


def get_db():
    conn = sqlite3.connect(DB_PATH, timeout=15.0, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA journal_mode = WAL")
    conn.execute("PRAGMA busy_timeout = 10000")
    try:
        yield conn
    finally:
        conn.close()


def _now_utc() -> datetime.datetime:
    return datetime.datetime.now(datetime.timezone.utc)


def _now_iso() -> str:
    return _now_utc().isoformat()


# Identifier resolution is centralized in prod.fulfillment.get_user_identifiers (SEC-01).


# =============================================================================
# NOTEBOOKLM AUTO-SHARING WITH RETRY + OUTBOX TRACKING + AUTH FAILURE ALERTS
# =============================================================================
def _update_outbox_status(
    outbox_id: str,
    status: str,
    attempts: int,
    last_error: str | None = None,
    next_retry_at_utc: str | None = None,
):
    try:
        conn = sqlite3.connect(DB_PATH, timeout=10.0)
        conn.execute(
            """
            UPDATE provisioning_outbox
            SET status = ?, attempts = ?, last_error = ?, next_retry_at_utc = ?, updated_at_utc = ?
            WHERE id = ?
            """,
            (status, attempts, last_error, next_retry_at_utc, _now_iso(), outbox_id),
        )
        conn.commit()
        conn.close()
    except Exception as exc:
        logger.warning("Failed updating provisioning_outbox %s: %s", outbox_id, exc)


def _record_access_membership(
    email: str,
    notebook_id: str,
    entity: str,
    present: bool,
    user_id: str | None = None,
):
    """Upserts verified Google NotebookLM membership in SQLite access_memberships."""
    try:
        email_clean = (email or "").strip().lower()
        if not email_clean or not notebook_id or not entity:
            return
        now_iso = _now_iso()
        conn = sqlite3.connect(DB_PATH, timeout=10.0)
        conn.row_factory = sqlite3.Row
        c = conn.cursor()
        uid = user_id
        if not uid:
            row = c.execute("SELECT id FROM users WHERE lower(email) = ? LIMIT 1", (email_clean,)).fetchone()
            uid = row["id"] if row else f"user_{email_clean}"
        mem_id = f"mem_{hashlib.sha256(f'{email_clean}_{notebook_id}'.encode()).hexdigest()[:16]}"
        c.execute(
            """
            INSERT OR REPLACE INTO access_memberships (
                id, user_id, email, notebook_id, entity, role, present_on_google, synced_at_utc
            ) VALUES (?, ?, ?, ?, ?, 'reader', ?, ?)
            """,
            (mem_id, uid, email_clean, notebook_id, entity, 1 if present else 0, now_iso),
        )
        conn.commit()
        conn.close()
    except Exception as exc:
        logger.warning("Failed recording access_memberships %s/%s: %s", email, notebook_id[:8], exc)


def share_notebooks_background(
    email: str,
    scope: str = "fiqh_tahawwulat",
    desired: bool = True,
    outbox_ids: dict[str, str] | None = None,
    allocations: list[dict[str, Any]] | None = None,
    user_id: str | None = None,
    is_vip: bool = False,
):
    """Shares allocated notebooks (Master or spillover Clone #01..#13) with:
    - Strict separation of HTTP 429 rate-limit (jittered exponential backoff, NEVER draining!)
      vs actual viewer capacity full (atomic draining + relocation to next healthy clone).
    - Verified membership & seat_assignments updates only after Google confirms presence.
    """
    email_clean = (email or "").strip().lower()
    if not email_clean or "@" not in email_clean:
        return

    work_items: list[dict[str, Any]] = []
    if allocations:
        for a in allocations:
            ent = str(a.get("entity") or "")
            nid = str(a.get("notebook_id") or "")
            if not ent or not nid or ent.lower() in VIRTUAL_BUNDLE_IDS or nid.lower() in VIRTUAL_BUNDLE_IDS:
                continue
            if a.get("already_verified") and not a.get("outbox_id"):
                continue
            work_items.append({
                "entity": ent,
                "notebook_id": nid,
                "outbox_id": a.get("outbox_id"),
            })
    else:
        for ent, nid in get_share_notebooks_for_scope(scope, active_only=False):
            if ent.lower() in VIRTUAL_BUNDLE_IDS or nid.lower() in VIRTUAL_BUNDLE_IDS:
                continue
            work_items.append({
                "entity": ent,
                "notebook_id": nid,
                "outbox_id": (outbox_ids or {}).get(nid),
            })

    if not work_items:
        logger.info("All notebooks already verified or none to share for %s (scope=%s)", email_clean, scope)
        return

    env = {
        "NOTEBOOKLM_STORAGE_PATH": NOTEBOOKLM_STORAGE_PATH,
        "PATH": "/usr/bin:/bin",
    }
    uid_eff = user_id or f"user_{email_clean}"
    logger.info(
        "Starting auto-share for %s (scope=%s, count=%d, desired=%s, vip=%s)",
        email_clean, scope, len(work_items), desired, is_vip,
    )

    auth_alert_sent = False
    for item in work_items:
        entity = item["entity"]
        nid = item["notebook_id"]
        ob_id = item.get("outbox_id")
        relocations = 0

        while relocations <= 3:
            succeeded = False
            relocated_next = False
            last_err = ""
            last_code = "provider_unavailable"
            auth_failed = False

            for attempt in range(1, 4):
                try:
                    req = {"operation": "apply", "notebookId": nid, "email": email_clean, "desired": desired}
                    proc = subprocess.run(
                        [SHARING_PYTHON_PATH, SHARING_ADAPTER_PATH],
                        input=json.dumps(req),
                        text=True,
                        capture_output=True,
                        env=env,
                        timeout=75,
                    )
                    stdout = proc.stdout.strip()
                    parsed = {}
                    try:
                        parsed = json.loads(stdout) if stdout else {}
                    except Exception:
                        pass

                    if proc.returncode == 0 and parsed.get("complete") is True:
                        members = parsed.get("emails") or []
                        verified = (email_clean in members) if desired else (email_clean not in members)
                        if verified:
                            logger.info(
                                "Auto-share verified OK: %s (%s, viewers=%d) -> %s",
                                entity, nid[:8], len(members), email_clean,
                            )
                            if desired:
                                conn = sqlite3.connect(DB_PATH, timeout=15.0)
                                conn.row_factory = sqlite3.Row
                                try:
                                    mark_seat_verified(
                                        conn,
                                        user_id=uid_eff,
                                        email=email_clean,
                                        entity=entity,
                                        notebook_id=nid,
                                        observed_viewers=len(members),
                                        outbox_id=ob_id,
                                        attempts=attempt,
                                    )
                                finally:
                                    conn.close()
                            else:
                                _record_access_membership(email_clean, nid, entity, present=False, user_id=uid_eff)
                                if ob_id:
                                    _update_outbox_status(ob_id, "completed", attempt, None)
                            succeeded = True
                            break
                        last_err = "Share verification mismatch"
                        last_code = "provider_unavailable"
                    else:
                        err_code, observed_v = classify_sharing_error(parsed, proc.stderr)
                        last_code = err_code
                        last_err = f"{err_code}: {parsed.get('category', 'error')}"

                        if err_code == "authentication_unavailable":
                            auth_failed = True
                            if ob_id:
                                _update_outbox_status(ob_id, "retry", attempt, last_err)
                            break

                        if err_code == "notebook_not_found":
                            if ob_id:
                                _update_outbox_status(ob_id, "review_required", attempt, last_err)
                            break

                        # ANTI-DOMINO: ONLY relocate/drain on explicit capacity_full (NEVER on 429 rate_limited!)
                        if err_code == "capacity_full" and desired:
                            conn = sqlite3.connect(DB_PATH, timeout=15.0)
                            conn.row_factory = sqlite3.Row
                            try:
                                new_alloc = relocate_on_capacity_full(
                                    conn,
                                    user_id=uid_eff,
                                    email=email_clean,
                                    entity=entity,
                                    scope=scope,
                                    full_notebook_id=nid,
                                    is_vip=is_vip,
                                    observed_viewers=observed_v,
                                    old_outbox_id=ob_id,
                                )
                            finally:
                                conn.close()
                            if new_alloc:
                                nid = new_alloc["notebook_id"]
                                ob_id = new_alloc["outbox_id"]
                                relocated_next = True
                                relocations += 1
                            else:
                                notify_owner_telegram(
                                    "🚨 <b>[KAPASITAS NOTEBOOK PENUH — BUTUH CLONE BARU]</b>\n"
                                    f"• <b>Entitas:</b> <code>{entity}</code>\n"
                                    f"• <b>Email:</b> <code>{email_clean}</code>\n"
                                    "• <b>Status:</b> Semua Master/Clone aktif penuh; user tertahan di review."
                                )
                            break
                except Exception as exc:
                    err_code, _ = classify_sharing_error(None, "", exc)
                    last_code = err_code
                    last_err = f"{err_code}: {type(exc).__name__}: {str(exc)[:100]}"

                if attempt < 3:
                    delay = compute_backoff_seconds(attempt, is_rate_limited=(last_code == "rate_limited"))
                    logger.warning(
                        "Share attempt %d failed (%s) for %s/%s -> %s; backoff %.2fs (no draining)",
                        attempt, last_code, entity, nid[:8], email_clean, delay,
                    )
                    time.sleep(delay)

            if relocated_next:
                continue

            if not succeeded:
                logger.error("Auto-share deferred for %s (%s) -> %s: %s", entity, nid, email_clean, last_err)
                if ob_id and not auth_failed and last_code not in ("notebook_not_found", "capacity_full"):
                    next_delay = compute_backoff_seconds(3, is_rate_limited=(last_code == "rate_limited"))
                    next_iso = (_now_utc() + datetime.timedelta(seconds=next_delay)).isoformat()
                    _update_outbox_status(ob_id, "retry", 3, last_err, next_retry_at_utc=next_iso)
                if auth_failed and not auth_alert_sent:
                    auth_alert_sent = True
                    notify_owner_telegram(
                        "🚨 <b>[DARURAT: SESI GOOGLE MASTER NOTEBOOKLM KEDALUWARSA]</b>\n"
                        f"• <b>Gagal auto-share untuk:</b> <code>{email_clean}</code>\n"
                        f"• <b>Modul:</b> <code>{scope}</code>\n"
                        f"• <b>Error:</b> <code>{last_err}</code>\n"
                        "• <b>Tindakan:</b> Segera perbarui <code>storage_state.json</code>. "
                        "Antrean <code>provisioning_outbox</code> akan otomatis di-retry oleh worker."
                    )
            break


# =============================================================================
# HEALTH & PAYMENT SUCCESS LANDING PAGE
# =============================================================================
@app.get("/health")
@app.get("/api/health")
def health():
    return {
        "status": "healthy",
        "mode": "production",
        "revision": OTA_REVISION,
        "server_time_utc": _now_iso(),
    }


@app.get("/payment-success", response_class=HTMLResponse)
def payment_success_page(order_id: str | None = None, transaction_status: str | None = None):
    safe_order = "".join(c for c in (order_id or "") if c.isalnum() or c in "-_")[:40]
    status_label = (
        "Pembayaran Diterima"
        if (transaction_status or "").lower() in ("settlement", "capture", "")
        else "Status Pembayaran Diproses"
    )
    order_html = (
        f"<div class='order'><span>Nomor Invoice</span><strong>{escape_tg(safe_order)}</strong></div>"
        if safe_order
        else ""
    )
    deep_link = (
        f"openturath://payment-success?order_id={safe_order}"
        if safe_order
        else "openturath://payment-success"
    )
    return HTMLResponse(
        content=f"""<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>OpenTurath AI — {escape_tg(status_label)}</title>
<style>
  :root {{
    color-scheme: light dark;
    --bg: #FAF9F6;
    --surface: #FFFFFF;
    --border: #E5E2DC;
    --ink: #111111;
    --muted: #5C5952;
    --pill-bg: #111111;
    --pill-fg: #FFFFFF;
  }}
  @media (prefers-color-scheme: dark) {{
    :root {{
      --bg: #111110;
      --surface: #1A1A18;
      --border: #2C2B28;
      --ink: #F4F2ED;
      --muted: #B0ACA3;
      --pill-bg: #F4F2ED;
      --pill-fg: #111110;
    }}
  }}
  body {{
    font-family: -apple-system, BlinkMacSystemFont, 'Inter', 'Segoe UI', Roboto, sans-serif;
    background: var(--bg); color: var(--ink);
    display: flex; align-items: center; justify-content: center;
    min-height: 100vh; margin: 0; padding: 24px;
  }}
  .card {{
    background: var(--surface); border: 1px solid var(--border); border-radius: 14px;
    max-width: 440px; width: 100%; padding: 36px 28px; text-align: center;
  }}
  .badge {{
    display: inline-block; background: var(--pill-bg); color: var(--pill-fg);
    font-weight: 600; letter-spacing: 0.08em; padding: 5px 12px;
    border-radius: 999px; font-size: 11px; margin-bottom: 18px;
  }}
  h1 {{ margin: 0 0 12px; font-size: 22px; font-weight: 600; }}
  p {{ color: var(--muted); line-height: 1.65; font-size: 14px; margin: 10px 0 0; }}
  .order {{
    display: flex; justify-content: space-between; align-items: center; gap: 12px;
    background: var(--bg); border: 1px solid var(--border); border-radius: 8px;
    padding: 10px 14px; margin: 16px 0; font-size: 13px;
  }}
  .order span {{ color: var(--muted); }}
  .order strong {{ font-family: ui-monospace, SFMono-Regular, Menlo, monospace; color: var(--ink); }}
  .btn {{
    display: inline-block; margin-top: 22px; background: var(--pill-bg); color: var(--pill-fg);
    text-decoration: none; font-weight: 600; font-size: 14px; padding: 11px 22px;
    border-radius: 9px;
  }}
</style>
</head>
<body>
  <div class="card">
    <div class="badge">OPENTURATH AI</div>
    <h1>{escape_tg(status_label)}</h1>
    {order_html}
    <p>Terima kasih. Akses modul Anda sedang diaktifkan otomatis dan dapat langsung digunakan di aplikasi <strong>OpenTurath AI</strong>.</p>
    <a class="btn" href="{deep_link}">Kembali ke Aplikasi</a>
  </div>
</body>
</html>""",
        status_code=200,
    )


# =============================================================================
# REQUIREMENT 3: OTA CONFIG & CATALOG OFFERS (SERVER AUTHORITATIVE)
# =============================================================================
def _get_server_price_table(db: sqlite3.Connection) -> dict[str, dict[str, dict[str, int]]]:
    """Builds authoritative server pricing map from DB price_versions + SERVER_PRICING."""
    table: dict[str, dict[str, dict[str, int]]] = {
        scope: {plan: dict(spec) for plan, spec in plans.items()}
        for scope, plans in SERVER_PRICING.items()
    }
    try:
        for r in db.cursor().execute(
            "SELECT product_id, plan, amount_idr, duration_months FROM price_versions WHERE is_active = 1"
        ):
            pid = normalize_canonical_scope(r["product_id"])
            plan = (r["plan"] or "").strip().lower()
            amt = int(r["amount_idr"] or 0)
            months = int(r["duration_months"] or 1)
            if pid in table and plan in table[pid] and amt >= 10000:
                table[pid][plan]["amount"] = amt
                table[pid][plan]["months"] = months
    except Exception as exc:
        logger.warning("Error loading price_versions from DB, using authoritative defaults: %s", exc)
    return table


@app.get("/v1/config/agents")
@app.get("/api/v1/config/agents")
def get_active_agent_config():
    """OTA availability configuration — exact modules currently open."""
    soon_ids = _get_soon_sub_agent_ids()
    return {
        "active_agent_ids": [aid for aid in ACTIVE_AGENT_IDS if aid.lower() not in soon_ids],
        "soon_sub_agent_ids": sorted(soon_ids),
        "locked_comment": "Sedang diperbaiki / Coming Soon",
        "revision": OTA_REVISION,
    }


@app.get("/v1/catalog/offers")
@app.get("/api/v1/catalog/offers")
def get_catalog_offers(db: sqlite3.Connection = Depends(get_db)):
    """Server-authoritative pricing catalog for currently open OTA modules ONLY."""
    price_table = _get_server_price_table(db)
    soon_ids = _get_soon_sub_agent_ids()

    def _build_plans(scope_key: str) -> list[dict[str, Any]]:
        plans_map = price_table[scope_key]
        ordered = ["tholib_1m", "tholib_6m", "bahits_1y"]
        return [
            {
                "plan": p,
                "months": plans_map[p]["months"],
                "amount": plans_map[p]["amount"],
                "regularAmount": plans_map[p]["regularAmount"],
            }
            for p in ordered
            if p in plans_map
        ]

    offers: list[dict[str, Any]] = []
    seen: set[str] = set()

    if "fiqh_tahawwulat" in OPEN_CHECKOUT_SCOPES:
        tahawwulat_plans = _build_plans("fiqh_tahawwulat")
        for aid in [
            "fiqh_tahawwulat",
            "fiqh_tahawwulat_muhaqqiq",
            "fiqh_tahawwulat_bayan",
            "fiqh_tahawwulat_mukhtabir",
            "fiqh_tahawwulat_habib",
            "fiqh_tahawwulat_khatib",
        ]:
            if aid not in seen and aid.lower() not in soon_ids:
                seen.add(aid)
                offers.append({"agentId": aid, "plans": tahawwulat_plans})

    if "all_specialists" in OPEN_CHECKOUT_SCOPES and "all_specialists" in price_table:
        all_spec_plans = _build_plans("all_specialists")
        for aid in ["all_specialists", "all_disciplines", "semua_ai_non_tahawwulat"]:
            if aid not in seen:
                seen.add(aid)
                offers.append({"agentId": aid, "plans": all_spec_plans})

    if "all_ai" in OPEN_CHECKOUT_SCOPES and "all_ai" in price_table:
        all_ai_plans = _build_plans("all_ai")
        for aid in ["all_ai", "all_access", "maktabah_all"]:
            if aid not in seen:
                seen.add(aid)
                offers.append({"agentId": aid, "plans": all_ai_plans})

    specialist_agents = [
        ("fiqh_syafii", "fiqh_syafii"),
        ("fiqh_syafii_muhaqqiq", "fiqh_syafii"),
        ("fiqh_hanafi", "fiqh_hanafi"),
        ("fiqh_hanafi_muhaqqiq", "fiqh_hanafi"),
        ("fiqh_maliki", "fiqh_maliki"),
        ("fiqh_maliki_muhaqqiq", "fiqh_maliki"),
        ("fiqh_hanbali", "fiqh_hanbali"),
        ("fiqh_hanbali_muhaqqiq", "fiqh_hanbali"),
        ("fiqh_muqaran", "fiqh_muqaran"),
        ("fiqh_muqaran_muhaqqiq", "fiqh_muqaran"),
        ("hadits", "hadits"),
        ("hadits_muhaqqiq", "hadits"),
        ("tafsir", "tafsir"),
        ("tafsir_muhaqqiq", "tafsir"),
        ("ushul_fiqh", "ushul_fiqh"),
        ("ushul_muhaqqiq", "ushul_fiqh"),
        ("qawaid_fiqhiyyah", "qawaid_fiqhiyyah"),
        ("nahwu_sharaf", "nahwu"),
        ("nahwu_sharaf_muerib", "nahwu"),
        ("nahwu_sharaf_tashrif", "nahwu"),
        ("bahasa_arab", "nahwu"),
        ("aqidah", "aqidah"),
        ("tarikh", "tarikh"),
        ("tasawwuf", "tasawwuf"),
        ("tajwid_qiraat", "tajwid_qiraat"),
        ("musthalah_hadits", "musthalah_hadits"),
        ("syarah_hadits", "syarah_hadits"),
        ("thabaqat_rijal", "thabaqat_rijal"),
        ("bibliografi_faharis", "bibliografi_faharis"),
        ("fatawa_masail", "fiqh"),
        ("fatawa", "fiqh"),
    ]
    for aid, scope_key in specialist_agents:
        if scope_key in OPEN_CHECKOUT_SCOPES and scope_key in price_table and aid not in seen:
            seen.add(aid)
            offers.append({"agentId": aid, "plans": _build_plans(scope_key)})

    return {
        "schemaVersion": 1,
        "revision": OTA_REVISION,
        "pricingRevision": OTA_REVISION,
        "serverNow": int(_now_utc().timestamp() * 1000),
        "offers": offers,
    }


UPDATE_MANIFEST_PATH = os.environ.get(
    "OT_UPDATE_MANIFEST_PATH",
    os.path.join(os.path.dirname(__file__), "update_manifest.json"),
)
DYNAMIC_CONFIG_DIR = os.environ.get(
    "OT_DYNAMIC_CONFIG_DIR",
    os.path.join(os.path.dirname(__file__), "dynamic_config"),
)


def _sign_if_key_present(payload: dict[str, Any]) -> dict[str, Any]:
    priv, _ = load_or_create_signing_key()
    if priv is None:
        if os.environ.get("OT_ENV", "").strip().lower() in ("prod", "production"):
            raise HTTPException(
                status_code=503,
                detail={"error": {"code": "signing_key_unavailable", "message": "Signing key Ed25519 tidak tersedia."}},
            )
        return payload
    return sign_payload_envelope(payload, priv)


def _load_update_manifest() -> dict[str, Any]:
    data: dict[str, Any] | None = None
    if os.path.exists(UPDATE_MANIFEST_PATH):
        try:
            with open(UPDATE_MANIFEST_PATH, "r", encoding="utf-8") as f:
                raw = json.load(f)
            if isinstance(raw, dict) and raw:
                data = raw
        except Exception as e:
            logger.warning("Failed reading update_manifest.json: %s", e)
    if data is None:
        data = {
            "latest_version": "2.0.0",
            "latest_version_code": 92,
            "min_supported_version_code": 40,
            "apk_url": "https://openturath.id/OpenTurath_AI_Android.apk",
            "sha256": "6be7be06d6289bda867cb02687af9c6cafd2a76e76e1a5b2925bd9caf6fc4f41",
            "release_notes": "Pembaruan versi 2.0.0: kestabilan server mandiri, perbaikan Windows WebView2 & pembagian modul Fatawa serta Qawaid Fiqhiyyah.",
            "platforms": {
                "macos": {
                    "build": 92,
                    "version": "2.0.0",
                    "url": "https://openturath.id/OpenTurath_AI_macOS.dmg",
                    "sha256": "20829548beeee9ae1cc584c22b6cf58aaedbca393f9d088d6fb2f027a851c7c6",
                    "notes": "Pembaruan versi 2.0.0 untuk macOS.",
                },
                "windows": {
                    "build": 92,
                    "version": "2.0.0",
                    "url": "https://openturath.id/OpenTurath_AI_Windows_Setup.exe",
                    "sha256": "107bc26db687de4d3f98c1b4a729da65f35e64d9bd9605f7fb38cd29b5096657",
                    "installer_protocol": 1,
                    "notes": "Pembaruan versi 2.0.0 untuk Windows.",
                },
            },
        }
    data.setdefault("rollout_percent", 100)
    data.setdefault("kill_switch", False)
    data.setdefault("channel", "stable")
    data.setdefault("min_supported_version_code", 40)
    if "signature" not in data:
        data = _sign_if_key_present(data)
    return data


@app.get("/v1/config/update")
@app.get("/api/v1/config/update")
def get_config_update():
    return _load_update_manifest()


def _build_dynamic_config_bundle() -> dict[str, Any]:
    def _read_json(name: str, default: Any) -> Any:
        p = os.path.join(DYNAMIC_CONFIG_DIR, name)
        if os.path.exists(p):
            try:
                with open(p, "r", encoding="utf-8") as f:
                    return json.load(f)
            except Exception as exc:
                logger.warning("Failed reading dynamic config %s: %s", name, exc)
        return default

    def _read_text(name: str, default: str = "") -> str:
        p = os.path.join(DYNAMIC_CONFIG_DIR, name)
        if os.path.exists(p):
            try:
                with open(p, "r", encoding="utf-8") as f:
                    return f.read()
            except Exception as exc:
                logger.warning("Failed reading dynamic config %s: %s", name, exc)
        return default

    selectors_doc = _read_json("selectors.json", {"selectors": {}, "promoPhrases": [], "requestAccessLabels": []})
    flags_doc = _read_json("flags.json", {})
    help_doc = _read_json("help.json", {"overrides": {}})
    bundle: dict[str, Any] = {
        "schemaVersion": 1,
        "revision": int(selectors_doc.get("revision") or 1),
        "minBuild": 90,
        "maxBuild": 999999,
        "rollout_percent": 100,
        "active_agent_ids": [aid for aid in ACTIVE_AGENT_IDS if aid.lower() not in _get_soon_sub_agent_ids()],
        "selectors": selectors_doc.get("selectors") or {},
        "promoPhrases": selectors_doc.get("promoPhrases") or [],
        "requestAccessLabels": selectors_doc.get("requestAccessLabels") or [],
        "skinCss": _read_text("skin.css"),
        "skinDarkCss": _read_text("skin.dark.css"),
        "flags": flags_doc,
        "helpOverrides": help_doc.get("overrides") or {},
        "copyOverrides": {},
    }
    return _sign_if_key_present(bundle)


_CHECKOUT_IDEM_CACHE: dict[str, tuple[float, dict[str, Any]]] = {}
_CHECKOUT_IDEM_TTL_SEC = 1800.0


def _get_soon_sub_agent_ids() -> set[str]:
    """Reads soon_sub_agent_ids from dynamic_config/flags.json + optional env var (P1-3)."""
    ids: set[str] = set()
    env_raw = os.getenv("OPENTURATH_SOON_SUB_AGENT_IDS", "").strip()
    if env_raw:
        for part in env_raw.split(","):
            clean = part.strip().lower()
            if clean:
                ids.add(clean)
    flags_path = os.path.join(DYNAMIC_CONFIG_DIR, "flags.json")
    if os.path.exists(flags_path):
        try:
            with open(flags_path, "r", encoding="utf-8") as f:
                flags_doc = json.load(f)
            raw_soon = flags_doc.get("soon_sub_agent_ids") if isinstance(flags_doc, dict) else None
            if isinstance(raw_soon, list):
                for item in raw_soon:
                    if isinstance(item, str) and item.strip():
                        ids.add(item.strip().lower())
        except Exception as exc:
            logger.warning("Failed reading soon_sub_agent_ids from flags.json: %s", exc)
    return ids


@app.get("/v1/config/bundle")
@app.get("/api/v1/config/bundle")
def get_dynamic_config_bundle(request: Request, response: Response):
    bundle = _build_dynamic_config_bundle()
    etag = f'"{hashlib.sha256(canonical_json_bytes(bundle)).hexdigest()[:24]}"'
    if request.headers.get("if-none-match") == etag:
        return Response(status_code=304, headers={"ETag": etag, "Cache-Control": "public, max-age=300"})
    response.headers["ETag"] = etag
    response.headers["Cache-Control"] = "public, max-age=300"
    return bundle


@app.get("/v1/app/version")
@app.get("/api/v1/app/version")
def get_app_version():
    manifest = _load_update_manifest()
    platforms = manifest.get("platforms") or {}
    mac = platforms.get("macos") or {}
    win = platforms.get("windows") or {}
    lin = platforms.get("linux") or {}
    return {
        "android": {
            "version": manifest.get("latest_version", "2.0.0"),
            "version_code": manifest.get("latest_version_code", 92),
            "min_version_code": manifest.get("min_supported_version_code", 40),
            "apk_url": manifest.get("apk_url", "https://openturath.id/OpenTurath_AI_Android.apk"),
            "sha256": manifest.get("sha256"),
            "notes": manifest.get("release_notes", ""),
        },
        "windows": {
            "version": win.get("version", "2.0.0"),
            "version_code": win.get("build", 92),
            "installer_url": win.get("url", "https://openturath.id/OpenTurath_AI_Windows_Setup.exe"),
            "sha256": win.get("sha256"),
            "protocol": win.get("installer_protocol", 1),
        },
        "linux": {
            "version": lin.get("version", "2.0.0"),
            "version_code": lin.get("build", 0),
            "installer_url": lin.get("url", "https://openturath.id/OpenTurath_AI_Linux_amd64.deb"),
            "sha256": lin.get("sha256"),
            "protocol": lin.get("installer_protocol", 1),
        },
        "macos": {
            "version": mac.get("version", "2.0.0"),
            "version_code": mac.get("build", 92),
            "dmg_url": mac.get("url", "https://openturath.id/OpenTurath_AI_macOS.dmg"),
            "sha256": mac.get("sha256"),
        },
    }


@app.post("/v1/diagnostics/report")
@app.post("/api/v1/diagnostics/report")
async def submit_diagnostic_report_vps(
    request: Request,
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "diag_report", max_requests=20, window_seconds=3600)
    try:
        raw = await request.json()
    except Exception:
        raw = {}
    if not isinstance(raw, dict):
        raw = {}
    ref = f"OT-{secrets.token_hex(3).upper()}"
    platform_s = str(raw.get("platform") or "unknown")[:40]
    stage_s = str(raw.get("stage") or "unknown")[:80]
    code_s = str(raw.get("code") or "unknown")[:80]
    category_s = str(raw.get("category") or "webview")[:40]
    app_ver_s = str(raw.get("appVersion") or "unknown")[:40]
    build_s = str(raw.get("buildNumber") or "unknown")[:20]
    page_s = str(raw.get("page") or "unknown")[:200]
    safe_payload = json.dumps(raw, ensure_ascii=False)[:12000]
    now_iso = _now_iso()
    try:
        db.execute(
            """
            INSERT INTO diagnostic_reports (ref, kind, platform, stage, code, category, app_version, build_number, page, payload_json, created_at_utc)
            VALUES (?, 'diagnostic', ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (ref, platform_s, stage_s, code_s, category_s, app_ver_s, build_s, page_s, safe_payload, now_iso),
        )
        db.commit()
    except Exception as e:
        logger.warning("Failed storing diagnostic report: %s", e)
    global _last_diag_alert_ts
    now_ts = time.time()
    should_notify = False
    with _diag_alert_lock:
        if now_ts - _last_diag_alert_ts >= _DIAG_ALERT_COOLDOWN_SEC:
            _last_diag_alert_ts = now_ts
            should_notify = True
    if should_notify:
        notify_owner_telegram(
            f"🛠️ <b>[LAPORAN DIAGNOSTIK {escape_tg(ref)}]</b>\n"
            f"• <b>Platform:</b> {escape_tg(platform_s)} (v{escape_tg(app_ver_s)}+{escape_tg(build_s)})\n"
            f"• <b>Tahap/Kode:</b> <code>{escape_tg(stage_s)}</code> / <code>{escape_tg(code_s)}</code> ({escape_tg(category_s)})\n"
            f"• <b>Halaman:</b> <code>{escape_tg(page_s[:120])}</code>"
        )
    return {"ok": True, "ref": ref}


@app.post("/v1/diagnostics/auth-failure")
@app.post("/api/v1/diagnostics/auth-failure")
async def report_auth_failure_vps(
    request: Request,
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "auth_failure", max_requests=20, window_seconds=3600)
    try:
        raw = await request.json()
    except Exception:
        raw = {}
    if not isinstance(raw, dict):
        raw = {}
    ref = f"AF-{secrets.token_hex(3).upper()}"
    platform_s = str(raw.get("platform") or "unknown")[:40]
    stage_s = str(raw.get("stage") or "unknown")[:80]
    code_s = str(raw.get("code") or "unknown")[:80]
    category_s = str(raw.get("category") or "webview")[:40]
    app_ver_s = str(raw.get("appVersion") or "unknown")[:40]
    build_s = str(raw.get("buildNumber") or "unknown")[:20]
    now_iso = _now_iso()
    try:
        db.execute(
            """
            INSERT INTO diagnostic_reports (ref, kind, platform, stage, code, category, app_version, build_number, page, payload_json, created_at_utc)
            VALUES (?, 'auth_failure', ?, ?, ?, ?, ?, ?, '', ?, ?)
            """,
            (ref, platform_s, stage_s, code_s, category_s, app_ver_s, build_s, json.dumps(raw, ensure_ascii=False)[:4000], now_iso),
        )
        db.commit()
    except Exception as e:
        logger.warning("Failed storing auth failure: %s", e)
    return {"ok": True, "ref": ref}


@app.post("/v1/diagnostics/telemetry")
@app.post("/api/v1/diagnostics/telemetry")
async def report_telemetry_vps(
    request: Request,
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "telemetry_err", max_requests=30, window_seconds=3600)
    try:
        raw = await request.json()
    except Exception:
        raw = {}
    if not isinstance(raw, dict):
        raw = {}
    ref = f"TM-{secrets.token_hex(3).upper()}"
    platform_s = str(raw.get("platform") or "unknown")[:40]
    stage_s = str(raw.get("context") or "general")[:80]
    code_s = str(raw.get("severity") or "error")[:40]
    try:
        db.execute(
            """
            INSERT INTO diagnostic_reports (ref, kind, platform, stage, code, category, app_version, build_number, page, payload_json, created_at_utc)
            VALUES (?, 'telemetry', ?, ?, ?, 'telemetry', '', '', '', ?, ?)
            """,
            (ref, platform_s, stage_s, code_s, json.dumps(raw, ensure_ascii=False)[:8000], _now_iso()),
        )
        db.commit()
    except Exception as e:
        logger.warning("Failed storing telemetry error: %s", e)
    return {"ok": True, "ref": ref}


@app.get("/v1/app/agents")
@app.get("/api/v1/app/agents")
def get_remote_agents():
    """Active OTA agent metadata (does NOT leak raw URLs for unreleased modules)."""
    agents = [
        {"id": "fiqh_syafii", "title": "AI Fikih Syafi'i", "scope": "fiqh_syafii", "kind": "discipline", "status": "active"},
        {"id": "fiqh_tahawwulat_muhaqqiq", "title": "06.1 Al-Muhaqqiq", "scope": "fiqh_tahawwulat", "kind": "discipline", "status": "active"},
        {"id": "fiqh_tahawwulat_bayan", "title": "06.2 Al-Bayan", "scope": "fiqh_tahawwulat", "kind": "discipline", "status": "active"},
        {"id": "fiqh_tahawwulat_mukhtabir", "title": "06.3 Al-Mukhtabir", "scope": "fiqh_tahawwulat", "kind": "discipline", "status": "active"},
        {"id": "fiqh_tahawwulat_habib", "title": "06.4 Al-Habib", "scope": "fiqh_tahawwulat", "kind": "discipline", "status": "active"},
        {"id": "fiqh_tahawwulat_khatib", "title": "06.5 Al-Khatib", "scope": "fiqh_tahawwulat", "kind": "discipline", "status": "active"},
    ]
    return {
        "schemaVersion": 1,
        "revision": OTA_REVISION,
        "serverNow": int(_now_utc().timestamp() * 1000),
        "total": len(agents),
        "agents": agents,
    }


# =============================================================================
# AUTH EXCHANGE (CRYPTOGRAPHICALLY VERIFIED GOOGLE / FIREBASE ID TOKEN)
# =============================================================================
class TokenExchangeRequest(BaseModel):
    idToken: str
    legacyFirebaseIdToken: str | None = None


@app.post("/v1/auth/google")
@app.post("/api/v1/auth/google")
def exchange_google_token(
    req: TokenExchangeRequest,
    request: Request,
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "auth_google", max_requests=20, window_seconds=60)
    id_token = req.idToken.strip()
    if not id_token or len(id_token) > 16384:
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "invalid_credential", "message": "ID Token Google tidak valid."}},
        )

    try:
        verified = verify_firebase_or_google_jwt(id_token)
    except Exception:
        raise HTTPException(
            status_code=401,
            detail={"error": {"code": "invalid_credential", "message": "Verifikasi kriptografis ID Token Google/Firebase gagal."}},
        )

    google_subject = verified["uid"]
    google_email = verified["email"]
    google_name = verified["name"] or (google_email.split("@")[0] if google_email else "Santri OpenTurath")
    if not google_email:
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "missing_email", "message": "Token Google tidak menyertakan alamat email."}},
        )

    now_dt = _now_utc()
    now_iso = now_dt.isoformat()
    expires_iso = (now_dt + datetime.timedelta(days=30)).isoformat()

    c = db.cursor()
    user = c.execute("SELECT id, email FROM users WHERE lower(email) = ?", (google_email,)).fetchone()
    if user:
        user_id = user["id"]
    else:
        user_id = f"user_{google_subject[:16]}"
        c.execute(
            """
            INSERT INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc)
            VALUES (?, ?, ?, 'user', 0, 'none', NULL, ?, ?)
            """,
            (user_id, google_email, google_name, now_iso, now_iso),
        )

    raw_session_token = secrets.token_urlsafe(32)
    token_hash = hashlib.sha256(raw_session_token.encode("utf-8")).hexdigest()
    c.execute(
        """
        INSERT OR REPLACE INTO user_sessions (token_hash, user_id, email, expires_at_utc, created_at_utc)
        VALUES (?, ?, ?, ?, ?)
        """,
        (token_hash, user_id, google_email, expires_iso, now_iso),
    )
    db.commit()

    return {
        "token": raw_session_token,
        "userId": user_id,
        "expiresAt": expires_iso,
        "provider": {
            "issuer": "https://accounts.google.com",
            "subject": google_subject,
            "email": google_email,
        },
    }


@app.post("/v1/auth/logout")
@app.post("/api/v1/auth/logout")
def logout_vps_session(
    request: Request,
    all_sessions: bool = False,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    """Revokes current VPS session token (or all sessions for the user)."""
    verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
    token_hash = verified.get("token_hash")
    uid = verified.get("uid")
    c = db.cursor()
    if all_sessions and uid:
        u_email = (verified.get("email") or "").strip().lower()
        all_uids = get_user_identifiers(u_email, db, uid=str(uid))
        if all_uids:
            ph = ",".join("?" for _ in all_uids)
            c.execute(f"DELETE FROM user_sessions WHERE user_id IN ({ph})", tuple(all_uids))
        else:
            c.execute("DELETE FROM user_sessions WHERE user_id = ?", (uid,))
    elif token_hash:
        c.execute("DELETE FROM user_sessions WHERE token_hash = ?", (token_hash,))
    db.commit()
    return {"ok": True, "revoked": "all" if all_sessions else "current"}


# =============================================================================
# SHARED ENTITLEMENT EVALUATION (AUTHORITATIVE & PER-MODULE GRANULAR)
# =============================================================================
def _compute_authoritative_entitlements(
    email_clean: str,
    db: sqlite3.Connection,
    uid: str | None = None,
) -> dict[str, Any]:
    """Computes authoritative user status & active-only canonical entitlements.

    Never returns expired or revoked entitlements as active.
    """
    now_dt = _now_utc()
    now_iso = now_dt.isoformat()
    c = db.cursor()

    is_vip = is_user_vip(db, email=email_clean, uid=uid)
    user = c.execute(
        "SELECT id, email, name, role, plan, subscription_expiry_utc, is_vip FROM users WHERE lower(email) = ?",
        (email_clean,),
    ).fetchone()
    if not user and uid:
        user = c.execute(
            "SELECT id, email, name, role, plan, subscription_expiry_utc, is_vip FROM users WHERE id = ?",
            (uid,),
        ).fetchone()
    if user and not email_clean and user["email"]:
        email_clean = str(user["email"]).strip().lower()
        is_vip = is_vip or is_user_vip(db, email=email_clean, uid=user["id"])

    user_ids = get_user_identifiers(email_clean, db, uid=uid or (user["id"] if user else None))

    # Map order_id -> plan for accurate plan labels on payment grants
    order_plan_map: dict[str, str] = {}
    if email_clean:
        for o in c.execute(
            """
            SELECT id, plan, product_id, updated_at_utc, created_at_utc, status
            FROM orders
            WHERE lower(customer_email) = ? AND lower(status) IN ('paid', 'settlement', 'success')
            """,
            (email_clean,),
        ).fetchall():
            order_plan_map[o["id"]] = o["plan"] or ""

    entitlements: dict[str, dict[str, Any]] = {}
    entitlement_exp_dt: dict[str, datetime.datetime] = {}
    active_promo_voucher_scopes: set[str] = set()

    def _consider_entitlement(
        canonical_scope: str,
        plan_val: str,
        starts_iso: str,
        expiry_iso: str | None,
        exp_dt: datetime.datetime,
        kind: str,
        source: str,
    ):
        if not canonical_scope or exp_dt <= now_dt:
            return
        existing_dt = entitlement_exp_dt.get(canonical_scope)
        # Keep the furthest expiry; prefer payment over voucher on tie
        if existing_dt is not None and exp_dt < existing_dt:
            return
        if existing_dt is not None and exp_dt == existing_dt and entitlements[canonical_scope]["kind"] == "payment" and kind != "payment":
            return
        entitlement_exp_dt[canonical_scope] = exp_dt
        entitlements[canonical_scope] = {
            "plan": plan_val,
            "status": "active",
            "expiry": expiry_iso,
            "startsAt": starts_iso,
            "kind": kind,
            "source": source,
        }

    def _build_unlocked_private_agents() -> list[dict[str, Any]]:
        unlocked: list[dict[str, Any]] = []
        for sc, meta in PRIVATE_PUBLIC_NOTEBOOKS.items():
            ent = entitlements.get(sc)
            if ent and ent.get("status") == "active":
                unlocked.append({
                    "id": meta["id"],
                    "title": meta["title"],
                    "titleArabic": meta["titleArabic"],
                    "subtitleAcademic": meta["subtitleAcademic"],
                    "description": meta["description"],
                    "arabicCalligraphy": meta["arabicCalligraphy"],
                    "focusTagId": meta["focusTagId"],
                    "focusTagEn": meta["focusTagEn"],
                    "focusTagAr": meta["focusTagAr"],
                    "badgeLabel": meta["badgeLabel"],
                    "portraitAsset": meta["portraitAsset"],
                    "suggestedPrompts": list(meta.get("suggestedPrompts") or []),
                })
        return unlocked

    # 1. Active grants from access_grants (strict datetime validation)
    if user_ids:
        placeholders = ",".join("?" for _ in user_ids)
        rows = c.execute(
            f"""
            SELECT id, scope, kind, starts_at_utc, expires_at_utc, source_reference
            FROM access_grants
            WHERE user_id IN ({placeholders}) AND is_active = 1
            """,
            tuple(user_ids),
        ).fetchall()
        for g in rows:
            raw_kind = (g["kind"] or "payment").strip().lower()
            norm_kind = "vip" if "vip" in raw_kind else ("voucher" if raw_kind in ("voucher", "trial") else "payment")
            sc = normalize_canonical_scope(g["scope"])
            if not sc:
                continue
            exp_raw = g["expires_at_utc"]
            if norm_kind == "vip":
                exp_dt = datetime.datetime(2099, 12, 31, 23, 59, 59, tzinfo=datetime.timezone.utc)
                exp_iso_str: str | None = "2099-12-31T23:59:59Z"
            elif exp_raw is None:
                exp_dt = datetime.datetime(2099, 12, 31, 23, 59, 59, tzinfo=datetime.timezone.utc)
                exp_iso_str = None if sc in PRIVATE_EXCLUSIVE_SCOPES else "2099-12-31T23:59:59Z"
            else:
                exp_dt = parse_iso_utc(exp_raw)
                if not exp_dt or exp_dt <= now_dt:
                    continue
                exp_iso_str = exp_dt.isoformat()
            st_dt = parse_iso_utc(g["starts_at_utc"]) or now_dt
            st_iso = st_dt.isoformat()
            src = (g["source_reference"] or g["id"] or "").strip()
            src_u = src.upper()
            if norm_kind == "voucher" and not src_u.startswith("REF_INSTALL:") and not src_u.startswith("REF_INVITER:"):
                active_promo_voucher_scopes.add(sc)
            order_plan = order_plan_map.get(src)
            if sc in PRIVATE_EXCLUSIVE_SCOPES and exp_raw is None:
                plan_val = "permanent"
            else:
                plan_val = canonical_plan_name(order_plan, st_iso, exp_iso_str or "2099-12-31T23:59:59Z", kind=norm_kind)
            _consider_entitlement(sc, plan_val, st_iso, exp_iso_str, exp_dt, norm_kind, src)

    # 2. Reconcile paid orders that may not have a grant row yet (excluding refunded/cancelled)
    if email_clean:
        paid_orders = c.execute(
            """
            SELECT id, user_id, plan, product_id, updated_at_utc, created_at_utc
            FROM orders
            WHERE lower(customer_email) = ? AND lower(status) IN ('paid', 'settlement', 'success')
            """,
            (email_clean,),
        ).fetchall()
        for o in paid_orders:
            # Skip if this exact order_id was explicitly revoked/deactivated in access_grants
            revoked = c.execute(
                "SELECT 1 FROM access_grants WHERE source_reference = ? AND is_active = 0 LIMIT 1",
                (o["id"],),
            ).fetchone()
            if revoked:
                continue
            sc = normalize_canonical_scope(o["product_id"])
            if not sc:
                continue
            dur_days = duration_days_for_plan(o["plan"])
            paid_dt = parse_iso_utc(o["updated_at_utc"]) or parse_iso_utc(o["created_at_utc"])
            if not paid_dt:
                continue
            exp_dt = paid_dt + datetime.timedelta(days=dur_days)
            if exp_dt <= now_dt:
                continue
            plan_val = canonical_plan_name(o["plan"], paid_dt.isoformat(), exp_dt.isoformat(), kind="payment")
            _consider_entitlement(sc, plan_val, paid_dt.isoformat(), exp_dt.isoformat(), exp_dt, "payment", o["id"])

    # Compute real NotebookLM provisioning readiness from provisioning_outbox
    pending_share_count = 0
    if email_clean:
        try:
            row_cnt = c.execute(
                """
                SELECT COUNT(*) FROM provisioning_outbox
                WHERE lower(email) = ?
                  AND desired = 1
                  AND status IN ('pending', 'retry', 'processing')
                """,
                (email_clean,),
            ).fetchone()
            pending_share_count = int(row_cnt[0] or 0) if row_cnt else 0
        except Exception as exc:
            logger.warning("Failed checking pending provisioning_outbox for %s: %s", email_clean, exc)
    provisioning_ready = (pending_share_count == 0)

    # 3. VIP authoritative entitlements
    unlocked_private_agents = _build_unlocked_private_agents()
    bonus_summary = compute_user_bonus_summary(
        db, email_clean=email_clean, user_ids=user_ids, now_dt=now_dt, is_vip=is_vip
    )
    for vs in (bonus_summary.pop("activeVoucherScopes", None) or []):
        active_promo_voucher_scopes.add(vs)
    if is_vip:
        vip_exp_str = "2099-12-31T23:59:59Z"
        vip_exp_dt = datetime.datetime(2099, 12, 31, 23, 59, 59, tzinfo=datetime.timezone.utc)
        for sc in ("all_ai", "fiqh_tahawwulat", "fiqh_syafii"):
            _consider_entitlement(sc, "vip_permanent", now_iso, vip_exp_str, vip_exp_dt, "vip", "VIP_PERMANENT")
        return {
            "success": True,
            "email": email_clean,
            "hasActiveAccess": True,
            "isVip": True,
            "expiryIso": vip_exp_str,
            "plan": "all_ai",
            "serviceTitle": "Akses VIP Permanen (Seluruh Modul)",
            "entitlements": entitlements,
            "unlocked_private_agents": unlocked_private_agents,
            "bonusSummary": bonus_summary,
            "activePromoVoucherScopes": sorted(active_promo_voucher_scopes),
            "replaceEntitlements": True,
            "sourceOfTruth": "vps_sqlite",
            "provisioningReady": provisioning_ready,
            "pendingShareCount": pending_share_count,
        }

    # 4. Non-VIP active summary
    if entitlements:
        non_private_scopes = [sc for sc in entitlement_exp_dt if sc not in PRIVATE_EXCLUSIVE_SCOPES]
        summary_pool = non_private_scopes if non_private_scopes else list(entitlement_exp_dt.keys())
        furthest_scope = max(summary_pool, key=lambda k: entitlement_exp_dt[k])
        expiry_iso = entitlements[furthest_scope]["expiry"]

        # Prioritize paid modules over voucher for top-level canonical plan & title
        paid_scopes = [sc for sc in summary_pool if entitlements[sc]["kind"] == "payment"]
        primary_scope = (
            max(paid_scopes, key=lambda k: entitlement_exp_dt[k])
            if paid_scopes
            else furthest_scope
        )
        primary_ent = entitlements[primary_scope]

        if primary_scope in ALL_AI_SCOPES:
            plan_key = "all_ai"
        elif primary_scope in ALL_SPECIALISTS_SCOPES:
            plan_key = "all_specialists"
        else:
            plan_key = primary_scope
        service_title = get_service_title(primary_scope, kind=primary_ent["kind"])

        return {
            "success": True,
            "email": email_clean,
            "hasActiveAccess": True,
            "isVip": False,
            "expiryIso": expiry_iso,
            "plan": plan_key,
            "serviceTitle": service_title,
            "entitlements": entitlements,
            "unlocked_private_agents": unlocked_private_agents,
            "bonusSummary": bonus_summary,
            "activePromoVoucherScopes": sorted(active_promo_voucher_scopes),
            "replaceEntitlements": True,
            "sourceOfTruth": "vps_sqlite",
            "provisioningReady": provisioning_ready,
            "pendingShareCount": pending_share_count,
        }

    return {
        "success": True,
        "email": email_clean,
        "hasActiveAccess": False,
        "isVip": False,
        "expiryIso": None,
        "plan": "none",
        "serviceTitle": "Belum Ada Akses Aktif",
        "entitlements": {},
        "unlocked_private_agents": [],
        "bonusSummary": bonus_summary,
        "replaceEntitlements": True,
        "sourceOfTruth": "vps_sqlite",
        "provisioningReady": provisioning_ready,
        "pendingShareCount": pending_share_count,
    }


def _has_module_access(status_summary: dict[str, Any], canonical_scope: str) -> bool:
    ents = status_summary.get("entitlements") or {}
    sc = normalize_canonical_scope(canonical_scope)
    if sc in PRIVATE_EXCLUSIVE_SCOPES:
        return bool(sc in ents and ents[sc].get("status") == "active")
    if status_summary.get("isVip"):
        return True
    if sc in ents and ents[sc].get("status") == "active":
        return True
    for global_key in ("all_ai", "all_access", "maktabah_all"):
        if global_key in ents and ents[global_key].get("status") == "active":
            return True
    is_tahawwulat = sc == "fiqh_tahawwulat" or sc.startswith("fiqh_tahawwulat")
    if not is_tahawwulat:
        for spec_key in ("all_specialists", "all_disciplines", "semua_ai_non_tahawwulat"):
            if spec_key in ents and ents[spec_key].get("status") == "active":
                return True
    return False


# =============================================================================
# REQUIREMENT 1: SECURE POST /api/getAgentUrl & POST /v1/agent/url
# =============================================================================
def _read_session_healthy_flag() -> bool:
    health_path = os.path.join(os.path.dirname(__file__), ".session_health_state.json")
    try:
        if os.path.exists(health_path):
            with open(health_path, "r", encoding="utf-8") as f:
                st = json.load(f)
            return bool(st.get("healthy", True))
    except Exception:
        pass
    return True


def _resolve_agent_url_core(
    *,
    data: dict[str, Any],
    request: Request,
    response: Response | None,
    authorization: str | None,
    db: sqlite3.Connection,
    legacy_envelope: bool,
) -> Any:
    """Authoritative NotebookLM URL resolver shared by /getAgentUrl and /v1/agent/url."""
    if authorization:
        verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
        check_uid_rate_limit("get_agent_url", str(verified.get("uid") or ""), max_requests=60, window_seconds=60)
        check_rate_limit(request, "get_agent_url_ip", max_requests=300, window_seconds=60)
    else:
        if is_strict_bearer_enforced():
            raise HTTPException(
                status_code=426,
                detail={
                    "error": {
                        "status": "FAILED_PRECONDITION",
                        "code": "app_update_required",
                        "reason": "app_update_required",
                        "message": "Aplikasi Anda perlu diperbarui agar koneksi AI aman dan terautentikasi.",
                    }
                },
            )
        compat_email = str(
            data.get("email") or data.get("userEmail") or data.get("user_email") or ""
        ).strip().lower()
        if not compat_email or "@" not in compat_email or "." not in compat_email.split("@")[-1]:
            verify_bearer_token(None, db, unauthenticated_status=401)
        check_rate_limit(request, "get_agent_url_compat_ip", max_requests=45, window_seconds=60)
        check_email_rate_limit("get_agent_url_compat", compat_email, max_requests=20, window_seconds=60)
        # SEC-01: NEVER inherit uid from unauthenticated client body!
        logger.info("getAgentUrl compat (no Bearer, uid=None) email=%s", compat_email)
        verified = {
            "provider": "desktop_webview_compat",
            "uid": None,
            "email": compat_email,
            "email_verified": False,
        }

    agent_id = str(data.get("agentId") or data.get("agent_id") or data.get("agent") or "").strip().lower()
    if not agent_id:
        raise HTTPException(
            status_code=400,
            detail={"error": {"status": "INVALID_ARGUMENT", "code": "invalid_argument", "message": "agentId wajib disertakan."}},
        )

    if agent_id in FREE_PUBLIC_NOTEBOOKS:
        pub_id = FREE_PUBLIC_NOTEBOOKS[agent_id]
        pub_url = f"https://notebook.google.com/notebook/{pub_id}"
        res_payload = {
            "url": pub_url,
            "status": "ready",
            "is_clone": False,
            "is_free": True,
            "agentId": agent_id,
        }
        return {"result": res_payload, **res_payload} if legacy_envelope else res_payload

    if agent_id in VIRTUAL_BUNDLE_IDS:
        raise HTTPException(
            status_code=400,
            detail={
                "error": {
                    "status": "INVALID_ARGUMENT",
                    "code": "virtual_bundle_id",
                    "message": f"'{agent_id}' adalah ID paket bundel, bukan satu bilik notebook tunggal. Pilih salah satu disiplin AI spesialis.",
                }
            },
        )

    status_summary = _compute_authoritative_entitlements(
        email_clean=verified.get("email") or "",
        db=db,
        uid=verified.get("uid"),
    )
    is_vip = bool(status_summary.get("isVip"))

    scope = normalize_canonical_scope(agent_id)
    if scope in PRIVATE_PUBLIC_NOTEBOOKS:
        if not _has_module_access(status_summary, scope):
            raise HTTPException(
                status_code=403,
                detail={
                    "error": {
                        "status": "PERMISSION_DENIED",
                        "code": "permission-denied",
                        "reason": "entitlement_required",
                        "message": "Akses AI khusus ini memerlukan kode aktivasi resmi di menu Tukar Kode.",
                        "requires_subscription": False,
                        "scope": scope,
                    }
                },
            )
        priv_meta = PRIVATE_PUBLIC_NOTEBOOKS[scope]
        priv_nid = str(priv_meta["notebook_id"])
        if response is not None:
            response.headers["X-OT-Assignment-Rev"] = "1"
        priv_payload = {
            "status": "ready",
            "url": f"https://notebooklm.google.com/notebook/{priv_nid}",
            "notebookId": priv_nid,
            "scope": scope,
            "is_clone": False,
            "is_public_private": True,
            "agentId": agent_id,
        }
        return {"result": priv_payload, **priv_payload} if legacy_envelope else priv_payload

    soon_ids = _get_soon_sub_agent_ids()
    if (agent_id not in ACTIVE_AGENT_ID_SET or agent_id in soon_ids) and not is_vip:
        raise HTTPException(
            status_code=403,
            detail={
                "error": {
                    "status": "PERMISSION_DENIED",
                    "code": "agent_locked",
                    "reason": "agent_locked",
                    "message": "Sub-agen ini segera hadir." if agent_id in soon_ids else "Modul agen ini sedang ditutup / Coming Soon.",
                    "agentId": agent_id,
                }
            },
        )

    if not _has_module_access(status_summary, scope):
        raise HTTPException(
            status_code=403,
            detail={
                "error": {
                    "status": "PERMISSION_DENIED",
                    "code": "permission-denied",
                    "reason": "entitlement_required",
                    "message": "Akses belum aktif untuk modul ini. Silakan berlangganan terlebih dahulu.",
                    "requires_subscription": True,
                    "scope": scope,
                }
            },
        )

    email_clean = (verified.get("email") or "").strip().lower()
    master_id = MASTER_NOTEBOOK_IDS.get(agent_id)
    target_entity = resolve_entity_for_agent(agent_id)
    c = db.cursor()

    def _ready_payload(target_id: str, is_clone: bool, clone_index: int, alloc_status: str, rev: int = 1):
        if response is not None:
            response.headers["X-OT-Assignment-Rev"] = str(rev)
        inner = {
            "status": "ready",
            "url": f"https://notebooklm.google.com/notebook/{target_id}",
            "notebookId": target_id,
            "scope": scope,
            "assignmentRevision": rev,
            "is_clone": is_clone,
            "clone_index": clone_index,
            "allocation_status": alloc_status,
        }
        return {"result": inner} if legacy_envelope else {
            "url": inner["url"],
            "scope": scope,
            "notebook_id": target_id,
            "assignment_revision": rev,
            "is_clone": is_clone,
            "clone_index": clone_index,
            "allocation_status": alloc_status,
        }

    def _provisioning_202(job_row: sqlite3.Row | None = None) -> JSONResponse:
        session_ok = _read_session_healthy_flag()
        if not session_ok:
            stage = "master_unavailable"
            retry_after = 30
            msg = "Koneksi server master NotebookLM sedang dipulihkan. Anda bisa mengirim laporan bila berlanjut."
        elif job_row is not None:
            st = (job_row["status"] or "pending").lower()
            attempts = int(job_row["attempts"] or 0)
            if st == "processing":
                stage = "sharing"
                retry_after = 4
            elif attempts > 0 or st == "retry":
                stage = "verifying"
                retry_after = 8
            else:
                stage = "queued"
                retry_after = 5
            msg = "Akses notebook sedang disiapkan oleh sistem. Silakan tunggu sebentar."
        else:
            stage = "queued"
            retry_after = 5
            msg = "Akses notebook sedang disiapkan oleh sistem. Silakan tunggu sebentar."

        queue_pos = 1
        try:
            q_row = c.execute(
                "SELECT COUNT(*) FROM provisioning_outbox WHERE desired = 1 AND status IN ('pending', 'retry', 'processing')"
            ).fetchone()
            if q_row:
                queue_pos = max(1, int(q_row[0] or 1))
        except Exception:
            pass

        payload = {
            "status": "provisioning",
            "reason": "access_provisioning",
            "stage": stage,
            "retry_after_seconds": retry_after,
            "queue_position": queue_pos,
            "message": msg,
            "scope": scope,
        }
        return JSONResponse(
            status_code=202,
            content={"result": payload, **payload},
        )

    pending_job = None
    if email_clean and (master_id or target_entity):
        if master_id and target_entity:
            pending_job = c.execute(
                """
                SELECT status, attempts FROM provisioning_outbox
                WHERE lower(email) = ? AND (notebook_id = ? OR upper(entity) = upper(?))
                  AND desired = 1 AND status IN ('pending', 'retry', 'processing')
                ORDER BY created_at_utc DESC LIMIT 1
                """,
                (email_clean, master_id, target_entity),
            ).fetchone()
        elif target_entity:
            pending_job = c.execute(
                """
                SELECT status, attempts FROM provisioning_outbox
                WHERE lower(email) = ? AND upper(entity) = upper(?)
                  AND desired = 1 AND status IN ('pending', 'retry', 'processing')
                ORDER BY created_at_utc DESC LIMIT 1
                """,
                (email_clean, target_entity),
            ).fetchone()
        else:
            pending_job = c.execute(
                """
                SELECT status, attempts FROM provisioning_outbox
                WHERE lower(email) = ? AND notebook_id = ?
                  AND desired = 1 AND status IN ('pending', 'retry', 'processing')
                ORDER BY created_at_utc DESC LIMIT 1
                """,
                (email_clean, master_id),
            ).fetchone()

    if pending_job:
        return _provisioning_202(pending_job)

    if email_clean and target_entity:
        sa = c.execute(
            """
            SELECT sa.notebook_id, sa.status, sa.revision, nc.is_master, nc.clone_index, nc.status AS nb_status, nc.is_public, nc.is_active
            FROM seat_assignments sa
            JOIN notebook_catalog nc ON nc.id = sa.notebook_id
            WHERE lower(sa.email) = ? AND upper(sa.entity) = upper(?)
            LIMIT 1
            """,
            (email_clean, target_entity),
        ).fetchone()
        if sa and sa["is_active"] == 1 and sa["is_public"] == 0 and sa["nb_status"] in ("active", "draining"):
            if sa["status"] == "provisioning":
                return _provisioning_202()
            if sa["status"] == "ready" and sa["notebook_id"]:
                target_id = sa["notebook_id"]
                is_clone = bool(master_id and target_id != master_id)
                return _ready_payload(
                    target_id,
                    is_clone,
                    int(sa["clone_index"] or 0),
                    "assigned_member",
                    rev=int(sa["revision"] or 1),
                )

    if email_clean and target_entity:
        assigned = c.execute(
            """
            SELECT am.notebook_id, am.entity, nc.clone_index
            FROM access_memberships am
            JOIN notebook_catalog nc ON nc.id = am.notebook_id
            WHERE lower(am.email) = ?
              AND upper(am.entity) = upper(?)
              AND am.present_on_google = 1
              AND nc.is_active = 1
              AND nc.is_public = 0
              AND nc.status IN ('active', 'draining')
            ORDER BY CASE WHEN am.notebook_id = ? THEN 0 ELSE 1 END, am.synced_at_utc DESC
            LIMIT 1
            """,
            (email_clean, target_entity, master_id or ""),
        ).fetchone()
        if assigned and assigned["notebook_id"]:
            target_id = assigned["notebook_id"]
            is_clone = bool(master_id and target_id != master_id)
            return _ready_payload(
                target_id,
                is_clone,
                int(assigned["clone_index"] or 0),
                "assigned_member",
                rev=1,
            )

    if not is_vip:
        if not target_entity or not email_clean:
            raise HTTPException(
                status_code=404,
                detail={"error": {"status": "NOT_FOUND", "code": "agent_not_found", "message": f"Notebook untuk agen '{agent_id}' tidak ditemukan."}},
            )
        u_row = c.execute("SELECT id FROM users WHERE lower(email) = ? LIMIT 1", (email_clean,)).fetchone()
        uid_eff = (u_row["id"] if u_row else None) or verified.get("uid") or f"user_{email_clean}"
        try:
            alloc = reserve_seat_atomic(
                db,
                user_id=uid_eff,
                email=email_clean,
                entity=target_entity,
                scope=scope,
                is_vip=False,
                outbox_prefix="selfheal",
            )
        except CapacityExhaustedError:
            raise HTTPException(
                status_code=503,
                detail={
                    "error": {
                        "status": "RESOURCE_EXHAUSTED",
                        "code": "paid_waiting_capacity",
                        "reason": "paid_waiting_capacity",
                        "message": "Kapasitas bilik sedang ditambah otomatis. Silakan coba beberapa saat lagi.",
                    }
                },
            )
        if alloc.get("already_verified"):
            target_id = alloc["notebook_id"]
            return _ready_payload(
                target_id,
                bool(master_id and target_id != master_id),
                int(alloc.get("clone_index") or 0),
                "assigned_member",
                rev=1,
            )
        # REL-02: Enqueued atomically in provisioning_outbox; processed by outbox_worker daemon.
        return _provisioning_202()

    target_id = master_id
    if not target_id:
        row = c.execute(
            "SELECT id FROM notebook_catalog WHERE lower(entity) = ? AND is_active = 1 AND is_public = 0 ORDER BY is_master DESC, clone_index ASC LIMIT 1",
            (agent_id,),
        ).fetchone()
        if row:
            target_id = row["id"]

    if not target_id:
        raise HTTPException(
            status_code=404,
            detail={"error": {"status": "NOT_FOUND", "code": "agent_not_found", "message": f"Master Notebook untuk agen '{agent_id}' tidak ditemukan."}},
        )

    return _ready_payload(target_id, False, 0, "master_verified", rev=1)


@app.post("/getAgentUrl")
@app.post("/api/getAgentUrl")
async def get_agent_url(
    request: Request,
    response: Response,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    try:
        body = await request.json()
    except Exception:
        body = {}
    data = body.get("data", body) if isinstance(body, dict) else {}
    return _resolve_agent_url_core(
        data=data,
        request=request,
        response=response,
        authorization=authorization,
        db=db,
        legacy_envelope=True,
    )


class AgentUrlRequest(BaseModel):
    agent_id: str
    user_email: str | None = None
    uid: str | None = None


@app.post("/v1/agent/url")
@app.post("/api/v1/agent/url")
def resolve_agent_url(
    req: AgentUrlRequest,
    request: Request,
    response: Response,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    if not authorization:
        verify_bearer_token(None, db, unauthenticated_status=401)
    return _resolve_agent_url_core(
        data={"agentId": req.agent_id},
        request=request,
        response=response,
        authorization=authorization,
        db=db,
        legacy_envelope=False,
    )


# =============================================================================
# REQUIREMENT 5: AUTHORITATIVE GET /api/user-status & PROFILE ENDPOINTS
# =============================================================================
@app.get("/user-status")
@app.get("/api/user-status")
def get_user_status(
    request: Request,
    response: Response,
    email: str | None = None,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    if authorization:
        verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
        limit, remaining = check_uid_rate_limit("user_status", str(verified.get("uid") or ""), max_requests=60, window_seconds=60)
        response.headers["X-RateLimit-Limit"] = str(limit)
        response.headers["X-RateLimit-Remaining"] = str(remaining)
        email_clean = (verified.get("email") or email or "").strip().lower()
        return _compute_authoritative_entitlements(email_clean=email_clean, db=db, uid=verified.get("uid"))

    if is_strict_bearer_enforced():
        verify_bearer_token(None, db, unauthenticated_status=401)

    limit, remaining = check_rate_limit(request, "user_status_compat", max_requests=30, window_seconds=60)
    response.headers["X-RateLimit-Limit"] = str(limit)
    response.headers["X-RateLimit-Remaining"] = str(remaining)

    email_clean = (email or "").strip().lower()
    if not email_clean or "@" not in email_clean:
        raise HTTPException(status_code=400, detail={"error": {"code": "invalid_email", "message": "Parameter email tidak valid."}})

    return _compute_authoritative_entitlements(email_clean=email_clean, db=db)


class UserProfileResponse(BaseModel):
    uid: str
    email: str
    name: str
    role: str
    is_vip: bool
    plan: str
    subscription_expiry: str | None
    entitlements: dict[str, dict]
    unlocked_private_agents: list[dict[str, Any]] = []


@app.get("/v1/user/profile", response_model=UserProfileResponse)
@app.get("/api/v1/user/profile", response_model=UserProfileResponse)
def get_user_profile(
    request: Request,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    # SEC-02: Require verified Bearer token; never allow arbitrary email/uid enumeration!
    verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
    check_uid_rate_limit("user_profile", str(verified.get("uid") or ""), max_requests=60, window_seconds=60)

    c = db.cursor()
    v_email = (verified.get("email") or "").strip().lower()
    v_uid = verified.get("uid")
    row = (
        c.execute("SELECT * FROM users WHERE lower(email) = ?", (v_email,)).fetchone()
        if v_email
        else c.execute("SELECT * FROM users WHERE id = ?", (v_uid,)).fetchone()
    )
    if not row:
        raise HTTPException(status_code=404, detail="Pengguna tidak ditemukan.")

    summary = _compute_authoritative_entitlements(email_clean=row["email"], db=db, uid=row["id"])
    return UserProfileResponse(
        uid=row["id"],
        email=row["email"],
        name=row["name"] or "-",
        role="vip" if summary["isVip"] else row["role"],
        is_vip=summary["isVip"],
        plan=summary["plan"],
        subscription_expiry=summary["expiryIso"],
        entitlements=summary["entitlements"],
        unlocked_private_agents=summary.get("unlocked_private_agents") or [],
    )


class PublicSummaryRequest(BaseModel):
    email: str | None = None


@app.post("/v1/public/membership-summary")
@app.post("/api/v1/public/membership-summary")
def get_public_membership_summary(
    request: Request,
    req: PublicSummaryRequest | None = None,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    # SEC-02: Require verified Bearer token so third parties cannot harvest user statuses.
    verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
    check_uid_rate_limit("membership_summary", str(verified.get("uid") or ""), max_requests=60, window_seconds=60)
    email = (verified.get("email") or (req.email if req else "") or "").strip().lower()
    now_ms = int(_now_utc().timestamp() * 1000)

    user = db.cursor().execute("SELECT id FROM users WHERE lower(email) = ?", (email,)).fetchone()
    summary = _compute_authoritative_entitlements(email_clean=email, db=db, uid=verified.get("uid"))

    if not user and not summary["hasActiveAccess"]:
        return {
            "schemaVersion": 1,
            "result": "not_found",
            "vip": False,
            "serverNow": now_ms,
            "checkedAt": now_ms,
            "validUntil": now_ms + 60000,
            "modules": [],
        }

    modules = []
    for sc, ent in summary["entitlements"].items():
        st_dt = parse_iso_utc(ent.get("startsAt")) or _now_utc()
        exp_dt = parse_iso_utc(ent.get("expiry")) or _now_utc()
        st_ms = int(st_dt.timestamp() * 1000)
        exp_ms = int(exp_dt.timestamp() * 1000)
        access_type = "admin" if ent["kind"] == "vip" else ("paid" if ent["kind"] == "payment" else "trial")
        modules.append({
            "scope": sc,
            "state": "active",
            "accessTypes": [access_type],
            "periods": [{"startsAt": st_ms, "expiresAt": exp_ms}],
            "sources": [{"type": access_type, "periods": [{"startsAt": st_ms, "expiresAt": exp_ms}]}],
        })

    return {
        "schemaVersion": 1,
        "result": "ready",
        "vip": summary["isVip"],
        "serverNow": now_ms,
        "checkedAt": now_ms,
        "validUntil": now_ms + 60000,
        "modules": modules,
    }


# =============================================================================
# REQUIREMENT 3: SERVER-AUTHORITATIVE CHECKOUT (IGNORE CLIENT AMOUNT, OTA CHECK)
# =============================================================================
@app.post("/v1/payment/checkout")
@app.post("/api/v1/payment/checkout")
async def create_checkout(
    request: Request,
    response: Response,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
    idempotency_key_header: str | None = Header(None, alias="Idempotency-Key"),
):
    if authorization:
        verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
        limit, remaining = check_uid_rate_limit(
            "payment_checkout", str(verified.get("uid") or ""), max_requests=20, window_seconds=60
        )
    else:
        if is_strict_bearer_enforced():
            verify_bearer_token(None, db, unauthenticated_status=401)
        verified = None
        limit, remaining = check_rate_limit(request, "payment_checkout", max_requests=10, window_seconds=60)
    response.headers["X-RateLimit-Limit"] = str(limit)
    response.headers["X-RateLimit-Remaining"] = str(remaining)

    try:
        body = await request.json()
    except Exception:
        body = {}

    data = body.get("data", body) if isinstance(body, dict) else {}

    if verified is not None:
        email = str(verified.get("email") or "").strip().lower()
        uid = str(verified.get("uid") or "").strip() or None
        body_email = str(data.get("customer_email") or data.get("customerEmail") or data.get("email") or "").strip().lower()
        if body_email and email and body_email != email:
            raise HTTPException(
                status_code=403,
                detail={"error": {"code": "identity_link_mismatch", "message": "Email checkout tidak cocok dengan akun yang masuk."}},
            )
    else:
        email = str(data.get("customer_email") or data.get("customerEmail") or data.get("email") or "").strip().lower()
        # SEC-01: NEVER trust uid from unauthenticated client body!
        uid = None

    if not email or "@" not in email or "." not in email.split("@")[-1]:
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "invalid_email", "message": "Email pelanggan wajib disertakan dan valid untuk checkout."}},
        )

    agent_id_raw = str(
        data.get("agent_id") or data.get("agentId") or data.get("module_id") or data.get("moduleId") or ""
    ).strip()
    if not agent_id_raw:
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "missing_agent_id", "message": "agent_id wajib disertakan sesuai modul yang dipilih."}},
        )

    agent_id_lower = agent_id_raw.lower()
    canonical_scope = normalize_canonical_scope(agent_id_lower)

    # Reject closed / coming-soon / soon-sub-agent / private-code-only modules strictly via server config
    if (
        canonical_scope in PRIVATE_EXCLUSIVE_SCOPES
        or agent_id_lower in _get_soon_sub_agent_ids()
        or agent_id_lower not in ACTIVE_AGENT_ID_SET
        or canonical_scope not in OPEN_CHECKOUT_SCOPES
    ):
        raise HTTPException(
            status_code=403,
            detail={
                "error": {
                    "code": "agent_unavailable",
                    "message": f"Modul '{agent_id_raw}' sedang ditutup / hanya tersedia via kode khusus.",
                    "agentId": agent_id_raw,
                }
            },
        )

    plan = str(data.get("plan") or "").strip().lower()
    price_table = _get_server_price_table(db)
    scope_prices = price_table.get(canonical_scope) or {}
    if plan not in scope_prices:
        raise HTTPException(
            status_code=400,
            detail={
                "error": {
                    "code": "invalid_plan",
                    "message": f"Paket '{plan}' tidak valid. Pilihan resmi: {', '.join(sorted(scope_prices.keys()))}.",
                }
            },
        )

    # STRICT: Ignore ANY client-supplied amount/amount_idr! Compute exclusively from server table.
    amount = int(scope_prices[plan]["amount"])
    if amount <= 0:
        raise HTTPException(
            status_code=500,
            detail={"error": {"code": "invalid_server_price", "message": "Konfigurasi harga server tidak valid."}},
        )

    # Referral V1 attachment: requires verified Bearer token if referral_code or use_referral_credit is provided
    raw_referral_code = str(data.get("referral_code") or data.get("referralCode") or "").strip().upper()
    use_referral_credit = bool(data.get("use_referral_credit") or data.get("useReferralCredit"))
    device_id_val = str(data.get("device_id") or data.get("deviceId") or "").strip()[:120] or None
    validated_ref_code: str | None = None
    if raw_referral_code or use_referral_credit:
        if verified is None:
            verify_bearer_token(None, db, unauthenticated_status=401)
        buyer_uids = get_user_identifiers(email, db, uid=uid)
        if raw_referral_code:
            v_ref = validate_referral_for_order(
                db,
                code=raw_referral_code,
                referee_email=email,
                referee_user_ids=buyer_uids,
                referee_plan=plan,
                referee_amount_idr=amount,
            )
            if not v_ref.get("valid"):
                raise HTTPException(
                    status_code=400,
                    detail={"error": {"code": v_ref.get("reason") or "invalid_referral", "message": v_ref.get("message") or "Kode referral tidak valid."}},
                )
            validated_ref_code = str(v_ref["code"]).upper()

    name = str(data.get("customer_name") or data.get("customerName") or data.get("name") or email.split("@")[0]).strip()[:80]
    phone = str(data.get("customer_phone") or data.get("customerPhone") or data.get("phone") or "").strip()[:32]
    idem_key = (idempotency_key_header or data.get("idempotency_key") or data.get("idempotencyKey") or "").strip() or None

    now_dt = _now_utc()
    now_utc = now_dt.isoformat()
    idem_hash = hashlib.sha256(f"idem:{email}:{idem_key}".encode("utf-8")).hexdigest() if idem_key else None
    idem_source = f"idem_{idem_hash[:32]}" if idem_hash else "app"

    # Preserve exact user-selected agent_id (never silently overwritten to fiqh_syafii)
    stored_product_id = agent_id_lower
    c = db.cursor()
    attempt_suffix = ""
    if idem_hash:
        existing_idem = c.execute(
            "SELECT id, status, product_id, plan, amount_idr FROM orders WHERE lower(customer_email) = ? AND source = ? ORDER BY created_at_utc DESC LIMIT 1",
            (email, idem_source),
        ).fetchone()
        if existing_idem:
            ex_status = str(existing_idem["status"] or "").lower()
            if ex_status in {"pending", "paid", "settlement", "capture"}:
                if (
                    str(existing_idem["product_id"] or "").lower() != stored_product_id
                    or str(existing_idem["plan"] or "").lower() != plan
                ):
                    raise HTTPException(
                        status_code=422,
                        detail={
                            "error": {
                                "code": "idempotency_key_payload_mismatch",
                                "message": "Idempotency key sudah digunakan untuk produk atau paket berbeda.",
                            }
                        },
                    )
                raise HTTPException(
                    status_code=409,
                    detail={
                        "error": {
                            "code": "duplicate_idempotency_key",
                            "message": "Permintaan checkout dengan idempotency key ini sudah diproses.",
                            "invoiceNumber": str(existing_idem["id"]),
                            "status": str(existing_idem["status"]),
                        }
                    },
                )
            # Previous attempt failed/expired/cancelled — allocate a fresh invoice id cleanly.
            attempt_suffix = secrets.token_hex(4)

    if idem_hash and not attempt_suffix:
        invoice_number = f"OT-{idem_hash[:12].upper()}"
    else:
        invoice_number = f"OT-{hashlib.sha256(f'{now_utc}{email}{secrets.token_hex(8)}{attempt_suffix}'.encode()).hexdigest()[:12].upper()}"

    # Validate Midtrans key BEFORE inserting pending order so failures never leave orphan rows.
    server_key = get_midtrans_server_key()

    order_uid = uid
    if order_uid:
        u_existing = c.execute(
            "SELECT id FROM users WHERE lower(email) = ? OR id = ? LIMIT 1",
            (email, order_uid),
        ).fetchone()
        if u_existing:
            order_uid = u_existing["id"]
        else:
            c.execute(
                """
                INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc)
                VALUES (?, ?, ?, 'user', 0, 'trial', ?, ?)
                """,
                (order_uid, email, name, now_utc, now_utc),
            )

    # P1-14: Insert pending order atomically BEFORE calling Midtrans Snap.
    try:
        c.execute(
            """
            INSERT INTO orders (
                id, user_id, customer_name, customer_email, customer_phone,
                product_id, plan, amount_idr, status, source, gateway,
                referral_code, device_id, use_referral_credit,
                created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?, 'midtrans', ?, ?, ?, ?, ?)
            """,
            (
                invoice_number,
                order_uid,
                name,
                email,
                phone,
                stored_product_id,
                plan,
                amount,
                idem_source,
                validated_ref_code,
                device_id_val,
                1 if use_referral_credit else 0,
                now_utc,
                now_utc,
            ),
        )
        if validated_ref_code:
            c.execute(
                "INSERT INTO referral_events (code, event_type, created_at_utc) VALUES (?, 'checkout_attached', ?)",
                (validated_ref_code, now_utc),
            )
        db.commit()
    except sqlite3.IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail={
                "error": {
                    "code": "duplicate_idempotency_key",
                    "message": "Permintaan checkout duplikat sedang diproses.",
                    "invoiceNumber": invoice_number,
                }
            },
        ) from exc

    auth_b64 = base64.b64encode((server_key + ":").encode("utf-8")).decode("utf-8")
    headers = {
        "Authorization": f"Basic {auth_b64}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }
    snap_payload = {
        "transaction_details": {
            "order_id": invoice_number,
            "gross_amount": amount,
        },
        "customer_details": {
            "first_name": name,
            "email": email,
            "phone": phone,
        },
        "item_details": [
            {
                "id": plan,
                "price": amount,
                "quantity": 1,
                "name": f"{get_service_title(canonical_scope)} ({plan})"[:50],
            }
        ],
        "callbacks": {
            "finish": "https://maktabah.openturath.id/payment-success",
        },
    }

    snap_data: dict[str, Any] = {}
    redirect_url = None
    token = None
    try:
        async with httpx.AsyncClient() as client:
            snap_resp = await client.post(
                "https://app.midtrans.com/snap/v1/transactions",
                json=snap_payload,
                headers=headers,
                timeout=20.0,
            )
            snap_data = snap_resp.json()
            redirect_url = snap_data.get("redirect_url")
            token = snap_data.get("token")
    except Exception as exc:
        logger.error("Midtrans Snap Error: %s", exc)

    if not redirect_url:
        c.execute(
            "UPDATE orders SET status = 'failed', source = ?, updated_at_utc = ? WHERE id = ? AND status = 'pending'",
            (f"failed_{invoice_number}", _now_utc().isoformat(), invoice_number),
        )
        db.commit()
        logger.error("Failed obtaining redirect_url from Midtrans: status/body=%s", str(snap_data)[:200])
        raise HTTPException(
            status_code=502,
            detail={
                "error": {
                    "code": "payment_gateway_unavailable",
                    "message": "Gagal menghubungi gateway pembayaran Midtrans. Coba lagi beberapa saat.",
                }
            },
        )

    result_payload = {
        "redirect_url": redirect_url,
        "redirectUrl": redirect_url,
        "paymentUrl": redirect_url,
        "order_id": invoice_number,
        "invoiceNumber": invoice_number,
        "agent_id": stored_product_id,
        "scope": canonical_scope,
        "plan": plan,
        "amount": amount,
        "currency": "IDR",
        "token": token,
        "status": "pending",
    }
    return result_payload


# =============================================================================
# REQUIREMENT 4: ATOMIC IDEMPOTENT PAYMENT FULFILLMENT, WEBHOOK & STATUS
# =============================================================================
def _normalize_midtrans_status(tx_status: str | None, fraud_status: str | None = None) -> tuple[str, bool, str | None]:
    return normalize_midtrans_status(tx_status, fraud_status)


def _fulfill_paid_for_api(
    db: sqlite3.Connection,
    order_id: str,
    gross_amount_val: float,
    transaction_id: str | None,
    payment_type: str | None,
    signature_hash: str | None,
    raw_payload: dict[str, Any],
    background_tasks: BackgroundTasks | None = None,
) -> dict[str, Any]:
    def _bg_notify(msg: str) -> None:
        if background_tasks is not None:
            background_tasks.add_task(notify_owner_telegram, msg)
        else:
            notify_owner_telegram(msg)

    try:
        return fulfill_paid_order_atomic(
            db=db,
            order_id=order_id,
            gross_amount_val=gross_amount_val,
            transaction_id=transaction_id,
            payment_type=payment_type,
            signature_hash=signature_hash,
            raw_payload=raw_payload,
            actor="midtrans_payment",
            notif_header="[PEMBAYARAN MASUK BERHASIL]",
            on_notify=_bg_notify,
        )
    except ValueError as exc:
        msg = str(exc)
        code = "amount_mismatch" if "amount_mismatch" in msg else "invalid_amount"
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": code, "message": msg}},
        ) from exc


@app.post("/v1/payment/webhook")
@app.post("/api/v1/payment/webhook")
async def midtrans_webhook(
    request: Request,
    background_tasks: BackgroundTasks,
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "midtrans_webhook", max_requests=120, window_seconds=60)
    try:
        body = await request.json()
    except Exception:
        raise HTTPException(status_code=400, detail="Payload JSON webhook tidak valid.")

    order_id = str(body.get("order_id") or "").strip()
    status_code = str(body.get("status_code") or "").strip()
    gross_amount = str(body.get("gross_amount") or "").strip()
    signature_key = str(body.get("signature_key") or "").strip()
    transaction_status = str(body.get("transaction_status") or "").strip().lower()
    fraud_status = str(body.get("fraud_status") or "").strip().lower()
    transaction_id = str(body.get("transaction_id") or "").strip() or None
    payment_type = str(body.get("payment_type") or "").strip() or None

    if not order_id or not status_code or not gross_amount or not signature_key:
        raise HTTPException(status_code=400, detail="Parameter webhook tidak lengkap.")

    # 1. MANDATORY SHA-512 SIGNATURE VERIFICATION (supports primary API key + Midtrans MAP notification signer key)
    candidate_keys = get_midtrans_webhook_keys()
    matched_key_idx = -1
    sig_lower = signature_key.lower()
    for idx, cand_key in enumerate(candidate_keys):
        expected_sig = hashlib.sha512(
            f"{order_id}{status_code}{gross_amount}{cand_key}".encode("utf-8")
        ).hexdigest()
        if hmac.compare_digest(expected_sig.lower(), sig_lower):
            matched_key_idx = idx
            break
    if matched_key_idx < 0:
        logger.warning("Midtrans webhook signature mismatch for order_id=%s", order_id)
        raise HTTPException(status_code=403, detail="Invalid Midtrans signature_key.")

    # 2. Validate gross_amount numeric, finite & > 0
    try:
        gross_amount_val = float(gross_amount)
    except ValueError:
        raise HTTPException(status_code=400, detail="gross_amount tidak valid.")
    if not math.isfinite(gross_amount_val) or gross_amount_val <= 0:
        raise HTTPException(status_code=400, detail="Transaksi dengan gross_amount tidak valid / <= 0 ditolak.")
    raw_currency = str(body.get("currency") or "IDR").strip().upper()
    if raw_currency != "IDR":
        raise HTTPException(status_code=400, detail="Mata uang transaksi harus IDR.")

    # 3. Webhook inbox idempotency check
    event_key = hashlib.sha256(
        f"midtrans_{order_id}_{transaction_id or ''}_{transaction_status}_{status_code}".encode("utf-8")
    ).hexdigest()
    now_iso = _now_iso()
    c = db.cursor()
    existing_evt = c.execute("SELECT processed FROM webhook_inbox WHERE event_key = ?", (event_key,)).fetchone()
    if existing_evt and existing_evt["processed"] == 1:
        return {"status": "ALREADY_PROCESSED", "order_id": order_id}

    c.execute(
        """
        INSERT OR IGNORE INTO webhook_inbox (event_key, gateway, order_id, status, payload, processed, created_at_utc)
        VALUES (?, 'midtrans', ?, ?, ?, 0, ?)
        """,
        (event_key, order_id, transaction_status, json.dumps(body), now_iso),
    )
    db.commit()

    client_status, is_paid, db_status = _normalize_midtrans_status(transaction_status, fraud_status)

    # Cross-verify state-changing paid/refund events directly against authoritative Midtrans Production API
    if is_paid or transaction_status in ("refund", "chargeback"):
        try:
            api_key = get_midtrans_server_key()
            auth_b64 = base64.b64encode((api_key + ":").encode("utf-8")).decode("utf-8")
            async with httpx.AsyncClient() as client:
                verify_resp = await client.get(
                    f"https://api.midtrans.com/v2/{order_id}/status",
                    headers={"Authorization": f"Basic {auth_b64}", "Accept": "application/json"},
                    timeout=10.0,
                )
            if verify_resp.status_code == 200:
                vdata = verify_resp.json()
                v_code = str(vdata.get("status_code") or "").strip()
                v_tx = str(vdata.get("transaction_status") or "").strip().lower()
                v_fraud = str(vdata.get("fraud_status") or "").strip().lower()
                v_oid = str(vdata.get("order_id") or "").strip()
                v_cur = str(vdata.get("currency") or "IDR").strip().upper()
                if v_oid and v_oid != order_id:
                    raise HTTPException(status_code=400, detail="order_id mismatch pada verifikasi Midtrans.")
                if v_cur != "IDR":
                    raise HTTPException(status_code=400, detail="currency mismatch pada verifikasi Midtrans.")
                if v_tx and v_code != "404":
                    client_status, is_paid, db_status = _normalize_midtrans_status(v_tx, v_fraud)
                    transaction_status = v_tx
                    if vdata.get("gross_amount"):
                        gross_amount_val = float(vdata.get("gross_amount"))
            else:
                logger.warning("Midtrans live verify HTTP %s for %s; asking Midtrans to retry", verify_resp.status_code, order_id)
                raise HTTPException(status_code=503, detail="Midtrans verification temporarily unavailable.")
        except HTTPException:
            raise
        except Exception as verify_err:
            logger.warning("Midtrans live status cross-check error for %s: %s", order_id, verify_err)
            raise HTTPException(status_code=503, detail="Midtrans verification temporarily unavailable.")

    if is_paid:
        result = _fulfill_paid_for_api(
            db=db,
            order_id=order_id,
            gross_amount_val=gross_amount_val,
            transaction_id=transaction_id,
            payment_type=payment_type,
            signature_hash=signature_key,
            raw_payload=body,
            background_tasks=background_tasks,
        )
        c.execute("UPDATE webhook_inbox SET processed = 1 WHERE event_key = ?", (event_key,))
        db.commit()
        return {"status": result["status"], "order_id": order_id}

    # Handle non-paid / terminal statuses (expire, cancel, deny, refund, chargeback, etc.)
    if db_status:
        c.execute(
            "UPDATE orders SET status = ?, updated_at_utc = ? WHERE id = ? AND lower(status) NOT IN ('paid', 'settlement', 'success')",
            (db_status, now_iso, order_id),
        )
        # On full refund / chargeback, deactivate ONLY that specific order's grant AND enqueue Google revocation!
        if transaction_status in ("refund", "chargeback"):
            order = c.execute("SELECT customer_email, user_id, product_id FROM orders WHERE id = ?", (order_id,)).fetchone()
            if order and not is_user_vip(db, email=order["customer_email"], uid=order["user_id"]):
                c.execute("UPDATE orders SET status = ?, updated_at_utc = ? WHERE id = ?", (db_status, now_iso, order_id))
                c.execute(
                    "UPDATE access_grants SET is_active = 0, updated_at_utc = ? WHERE id = ? OR source_reference = ?",
                    (now_iso, f"grant_{order_id}", order_id),
                )
                enqueue_refund_revocations_atomic(
                    db=db,
                    order_id=order_id,
                    customer_email=order["customer_email"] or "",
                    user_id=order["user_id"],
                    scope=order["product_id"] or "",
                    in_existing_tx=True,
                )
    c.execute("UPDATE webhook_inbox SET processed = 1 WHERE event_key = ?", (event_key,))
    db.commit()

    return {"status": client_status, "order_id": order_id}


@app.get("/v1/payment/status")
@app.get("/api/v1/payment/status")
async def get_payment_status(
    request: Request,
    response: Response,
    background_tasks: BackgroundTasks,
    invoiceNumber: str | None = None,
    order_id: str | None = None,
    email: str | None = None,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    verified = None
    if authorization:
        verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
        limit, remaining = check_uid_rate_limit(
            "payment_status", str(verified.get("uid") or ""), max_requests=30, window_seconds=60
        )
    else:
        if is_strict_bearer_enforced():
            raise HTTPException(
                status_code=426,
                detail={"error": {"code": "app_update_required", "message": "Aplikasi Anda perlu diperbarui untuk memeriksa status pembayaran."}},
            )
        limit, remaining = check_rate_limit(request, "payment_status", max_requests=15, window_seconds=60)
    response.headers["X-RateLimit-Limit"] = str(limit)
    response.headers["X-RateLimit-Remaining"] = str(remaining)

    inv = (invoiceNumber or order_id or "").strip()
    if not inv:
        raise HTTPException(status_code=400, detail="invoiceNumber is required")

    from prod.security import check_bucket_rate_limit
    check_bucket_rate_limit(f"midtrans_poll_inv:{inv}", max_requests=6, window_seconds=60)

    c = db.cursor()
    order = c.execute("SELECT * FROM orders WHERE id = ?", (inv,)).fetchone()
    if not order:
        return {"status": "NOT_FOUND", "success": False, "order_id": inv, "invoiceNumber": inv}

    o_email = (order["customer_email"] or "").strip().lower()
    if verified is not None:
        v_email = (verified.get("email") or "").strip().lower()
        v_role_row = c.execute("SELECT lower(role) FROM users WHERE lower(email) = ? LIMIT 1", (v_email,)).fetchone() if v_email else None
        is_admin = bool(v_role_row and (v_role_row[0] or "") == "admin")
        if not v_email or (o_email and v_email != o_email and not is_admin):
            raise HTTPException(status_code=403, detail={"error": {"code": "forbidden", "message": "Invoice bukan milik akun ini."}})
    else:
        # P1-14: Tanpa Bearer, wajib cocokkan email pemilik invoice agar tidak bocor/di-enumerate
        req_email = (email or "").strip().lower()
        if not req_email or not o_email or req_email != o_email:
            raise HTTPException(status_code=403, detail={"error": {"code": "forbidden", "message": "Autentikasi atau email pemilik invoice diperlukan."}})

    current_status = (order["status"] or "pending").strip().lower()
    client_status, is_paid, _ = _normalize_midtrans_status(current_status)
    canonical_scope = normalize_canonical_scope(order["product_id"])

    if is_paid:
        return {
            "status": "SUCCESS",
            "success": True,
            "order_id": inv,
            "invoiceNumber": inv,
            "scope": canonical_scope,
            "agent_id": order["product_id"],
            "plan": order["plan"],
            "amount": order["amount_idr"],
        }

    # If already terminal in DB, return immediately (stops client polling)
    terminal_statuses = {
        "EXPIRE", "EXPIRED", "CANCEL", "CANCELLED", "DENY", "DENIED",
        "FAILED", "REFUND", "PARTIAL_REFUND", "CHARGEBACK", "PARTIAL_CHARGEBACK",
    }
    if client_status in terminal_statuses:
        return {
            "status": client_status,
            "success": False,
            "order_id": inv,
            "invoiceNumber": inv,
            "scope": canonical_scope,
            "plan": order["plan"],
            "amount": order["amount_idr"],
        }

    # Otherwise check Midtrans live status API
    try:
        server_key = get_midtrans_server_key()
        auth_b64 = base64.b64encode((server_key + ":").encode("utf-8")).decode("utf-8")
        headers = {"Authorization": f"Basic {auth_b64}", "Accept": "application/json"}
        async with httpx.AsyncClient() as client:
            resp = await client.get(f"https://api.midtrans.com/v2/{inv}/status", headers=headers, timeout=10.0)
            if resp.status_code == 200:
                mdata = resp.json()
                tx_status = mdata.get("transaction_status")
                fraud_status = mdata.get("fraud_status")
                m_client_status, m_is_paid, m_db_status = _normalize_midtrans_status(tx_status, fraud_status)

                m_oid = str(mdata.get("order_id") or "").strip()
                m_cur = str(mdata.get("currency") or "IDR").strip().upper()
                if (m_oid and m_oid != inv) or m_cur != "IDR":
                    raise HTTPException(status_code=400, detail="Invalid Midtrans status response.")
                if m_is_paid:
                    gross_val = float(mdata.get("gross_amount") or 0)
                    if math.isfinite(gross_val) and gross_val > 0:
                        _fulfill_paid_for_api(
                            db=db,
                            order_id=inv,
                            gross_amount_val=gross_val,
                            transaction_id=mdata.get("transaction_id"),
                            payment_type=mdata.get("payment_type"),
                            signature_hash=mdata.get("signature_key"),
                            raw_payload=mdata,
                            background_tasks=background_tasks,
                        )
                        return {
                            "status": "SUCCESS",
                            "success": True,
                            "order_id": inv,
                            "invoiceNumber": inv,
                            "scope": canonical_scope,
                            "agent_id": order["product_id"],
                            "plan": order["plan"],
                            "amount": order["amount_idr"],
                        }
                else:
                    if m_db_status and m_client_status in terminal_statuses:
                        c.execute("UPDATE orders SET status = ?, updated_at_utc = ? WHERE id = ?", (m_db_status, _now_iso(), inv))
                        if (tx_status or "").strip().lower() in ("refund", "chargeback") and not is_user_vip(db, email=o_email, uid=order["user_id"]):
                            c.execute(
                                "UPDATE access_grants SET is_active = 0, updated_at_utc = ? WHERE id = ? OR source_reference = ?",
                                (_now_iso(), f"grant_{inv}", inv),
                            )
                            enqueue_refund_revocations_atomic(
                                db=db,
                                order_id=inv,
                                customer_email=o_email,
                                user_id=order["user_id"],
                                scope=order["product_id"] or "",
                                in_existing_tx=True,
                            )
                        db.commit()
                    return {
                        "status": m_client_status,
                        "success": False,
                        "order_id": inv,
                        "invoiceNumber": inv,
                        "scope": canonical_scope,
                        "plan": order["plan"],
                        "amount": order["amount_idr"],
                    }
    except HTTPException:
        raise
    except Exception as exc:
        logger.warning("Error checking Midtrans status for %s: %s", inv, exc)

    return {
        "status": client_status,
        "success": False,
        "order_id": inv,
        "invoiceNumber": inv,
        "scope": canonical_scope,
        "plan": order["plan"],
        "amount": order["amount_idr"],
    }


# =============================================================================
# VOUCHER REDEMPTION (VIP-SAFE, LATEST MASTERS, RATE-LIMITED)
# =============================================================================
class RedeemCodeRequest(BaseModel):
    code: str
    email: str | None = None
    device_id: str | None = None
    device_model: str | None = None


_EXPLICIT_SEED_VOUCHER_SCOPES: dict[str, str] = {
    "TURATH7": "all_access",
    "COBA7H": "all_access",
    "COBA5M": "all_access",
    "TURATH5M": "all_access",
    "COBA7M": "all_access",
    "TURATH7M": "all_access",
    "COBA10M": "all_access",
    "TURATH10M": "all_access",
    "RIBATHANNAMATULAWSAT": "fiqh_syafii",
    "MAXNET": "fiqh_syafii",
}

_SEED_VOUCHER_MINUTES: dict[str, int] = {
    "COBA5M": 5,
    "TURATH5M": 5,
    "COBA7M": 7,
    "TURATH7M": 7,
    "COBA10M": 10,
    "TURATH10M": 10,
}


def _resolve_voucher_scope(voucher_row: sqlite3.Row, raw_code: str) -> str:
    """Resolves explicit entitlementKey for a voucher from DB without substring heuristics (DEBT-02)."""
    try:
        explicit = (voucher_row["entitlement_scope"] or "").strip().lower()
    except (KeyError, IndexError):
        explicit = ""
    if explicit:
        return explicit
    return _EXPLICIT_SEED_VOUCHER_SCOPES.get(raw_code, "")


def _resolve_voucher_duration(
    voucher_row: sqlite3.Row,
    raw_code: str,
    now_dt: datetime.datetime,
) -> tuple[int, int, datetime.datetime]:
    """Resolves exact duration (never turning 0-day trial into 7 days: SEC-05)."""
    try:
        db_minutes = int(voucher_row["duration_minutes"] or 0)
    except (KeyError, IndexError, TypeError, ValueError):
        db_minutes = 0
    if db_minutes <= 0:
        db_minutes = _SEED_VOUCHER_MINUTES.get(raw_code, 0)
    if db_minutes > 0:
        return 0, db_minutes, now_dt + datetime.timedelta(minutes=db_minutes)

    raw_days = voucher_row["duration_days"]
    days = int(raw_days) if raw_days is not None else 7
    if days == 0:
        # Unknown 0-day voucher defaults safely to 10 minutes instead of 7 days!
        return 0, 10, now_dt + datetime.timedelta(minutes=10)
    return days, 0, now_dt + datetime.timedelta(days=days)


def _voucher_service_title(
    entitlement_scope: str,
    duration_days: int,
    duration_minutes: int,
    raw_code: str,
    *,
    permanent_grant: bool = False,
) -> str:
    """Clean, duplication-free serviceTitle for voucher redemption responses."""
    sc = normalize_canonical_scope(entitlement_scope)
    if duration_minutes > 0:
        base_min_title = "Semua AI" if sc in (ALL_AI_SCOPES | ALL_SPECIALISTS_SCOPES) else get_service_title(entitlement_scope, kind="payment")
        return f"{base_min_title} (Percobaan {duration_minutes} Menit)"
    if sc in ALL_SPECIALISTS_SCOPES:
        return f"Semua AI (Tanpa Fikih Tahawwulat · {duration_days} Hari)"
    if sc in ALL_AI_SCOPES:
        return f"Semua AI (+ Fikih Tahawwulat · {duration_days} Hari)"
    base = get_service_title(entitlement_scope, kind="payment")
    if permanent_grant or sc in PRIVATE_EXCLUSIVE_SCOPES:
        return f"{base} (Tanpa Batas Waktu)" if permanent_grant else f"{base} ({duration_days} Hari)"
    return f"{base} ({duration_days} Hari)"


def _check_voucher_anti_downgrade(
    status_summary: dict[str, Any],
    entitlement_scope: str,
    voucher_exp_dt: datetime.datetime,
    now_dt: datetime.datetime,
) -> tuple[bool, str, str]:
    """Sacred VIP Law & Anti-Downgrade check for voucher redemption."""
    norm_scope = normalize_canonical_scope(entitlement_scope)
    ents = status_summary.get("entitlements") or {}

    # Private code-gated scholars (e.g. hasyim_asyari / KHHA83) NEVER inherit VIP or all_ai;
    # allow VIP and active subscribers to redeem them unless they already hold this exact private scope.
    if norm_scope in PRIVATE_EXCLUSIVE_SCOPES:
        existing_priv = ents.get(norm_scope)
        if existing_priv and existing_priv.get("status") == "active":
            exp_raw = existing_priv.get("expiry")
            exp_parsed = parse_iso_utc(exp_raw) if exp_raw else None
            if exp_raw is None or (exp_parsed and exp_parsed > now_dt):
                return (
                    True,
                    "already_redeemed",
                    "AI khusus ini sudah aktif di akun Anda.",
                )
        return False, "", ""

    if status_summary.get("isVip"):
        return (
            True,
            "trial_active",
            "Akun Anda sudah memiliki akses VIP permanen.",
        )

    if not ents:
        return False, "", ""

    def _active_exp(scope_key: str, kind_filter: str | None = None) -> datetime.datetime | None:
        ent = ents.get(scope_key)
        if not ent or ent.get("status") != "active":
            return None
        if kind_filter and ent.get("kind") != kind_filter:
            return None
        dt = parse_iso_utc(ent.get("expiry"))
        return dt if (dt and dt > now_dt) else None

    # 1. Check active PAID coverage with expiry longer than the voucher (anti-downgrade)
    paid_all_ai = _active_exp("all_ai", "payment")
    paid_all_spec = _active_exp("all_specialists", "payment")
    paid_tahawwulat = _active_exp("fiqh_tahawwulat", "payment")

    paid_covers_longer = False
    if norm_scope == "all_ai":
        if (paid_all_ai and paid_all_ai > voucher_exp_dt) or (
            paid_tahawwulat
            and paid_tahawwulat > voucher_exp_dt
            and paid_all_spec
            and paid_all_spec > voucher_exp_dt
        ):
            paid_covers_longer = True
    elif norm_scope == "all_specialists":
        if (paid_all_ai and paid_all_ai > voucher_exp_dt) or (
            paid_all_spec and paid_all_spec > voucher_exp_dt
        ):
            paid_covers_longer = True
    else:
        paid_same = _active_exp(norm_scope, "payment")
        if (
            (paid_same and paid_same > voucher_exp_dt)
            or (paid_all_ai and paid_all_ai > voucher_exp_dt)
            or (norm_scope != "fiqh_tahawwulat" and paid_all_spec and paid_all_spec > voucher_exp_dt)
        ):
            paid_covers_longer = True

    if paid_covers_longer:
        return (
            True,
            "trial_active",
            "Akun Anda sudah memiliki langganan aktif dengan masa berlaku lebih panjang dari voucher ini.",
        )

    # 2. Check if user already has an active non-referral promo voucher covering this scope
    promo_scopes = set(status_summary.get("activePromoVoucherScopes") or [])

    def _non_ref_voucher_exp(scope_key: str) -> datetime.datetime | None:
        if scope_key in promo_scopes:
            return now_dt + datetime.timedelta(seconds=1)
        ent = ents.get(scope_key)
        if not ent or ent.get("status") != "active" or ent.get("kind") != "voucher":
            return None
        src = str(ent.get("source") or "").strip().upper()
        if src.startswith("REF_INSTALL:") or src.startswith("REF_INVITER:"):
            return None
        dt = parse_iso_utc(ent.get("expiry"))
        return dt if (dt and dt > now_dt) else None

    v_all_ai = _non_ref_voucher_exp("all_ai")
    v_all_spec = _non_ref_voucher_exp("all_specialists")
    v_same = _non_ref_voucher_exp(norm_scope)
    voucher_active = bool(
        v_all_ai
        or v_same
        or (norm_scope not in ("fiqh_tahawwulat", "all_ai") and v_all_spec)
    )
    # Block short promo vouchers while an active REF_INSTALL grant exists (prevents Day-9 COBA7H bypass).
    inst_ref_ent = ents.get("all_access")
    if (
        norm_scope in (ALL_AI_SCOPES | ALL_SPECIALISTS_SCOPES)
        and inst_ref_ent
        and inst_ref_ent.get("status") == "active"
        and str(inst_ref_ent.get("source") or "").strip().upper().startswith("REF_INSTALL:")
        and (parse_iso_utc(inst_ref_ent.get("expiry")) or now_dt) > now_dt
    ):
        return (
            True,
            "trial_active",
            "Masa percobaan referral pasang aplikasi pada akun Anda masih aktif.",
        )
    if voucher_active:
        return (
            True,
            "trial_active",
            "Masa percobaan voucher pada akun Anda masih aktif.",
        )

    return False, "", ""


def _rate_limit_redeem_response(exc: HTTPException) -> JSONResponse:
    retry_after = 60
    if isinstance(exc.detail, dict):
        retry_after = int(exc.detail.get("error", {}).get("retry_after_seconds") or 60)
    return JSONResponse(
        status_code=429,
        headers=exc.headers or {"Retry-After": str(retry_after)},
        content={
            "success": False,
            "reason": "rate_limited",
            "code": "rate_limited",
            "message": "Terlalu banyak percobaan penukaran kode. Silakan tunggu beberapa saat.",
            "retryAfterSeconds": retry_after,
        },
    )


def _enqueue_voucher_outbox(
    c: sqlite3.Cursor,
    raw_code: str,
    user_id: str,
    email: str,
    share_targets: list[tuple[str, str]],
    now_iso: str,
) -> dict[str, str]:
    outbox_ids: dict[str, str] = {}
    if not email or "@" not in email:
        return outbox_ids
    for entity, nid in share_targets:
        if entity.lower() in VIRTUAL_BUNDLE_IDS or nid.lower() in VIRTUAL_BUNDLE_IDS:
            continue
        ob_id = f"outbox_v_{raw_code}_{hashlib.sha256(f'{email}_{nid}'.encode()).hexdigest()[:12]}"
        outbox_ids[nid] = ob_id
        c.execute(
            """
            INSERT OR REPLACE INTO provisioning_outbox (
                id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, ?, ?, 1, 0, 'pending', NULL, ?, ?)
            """,
            (ob_id, user_id, email, nid, entity, now_iso, now_iso),
        )
    return outbox_ids


def _redeem_voucher_core(
    *,
    raw_code: str,
    email: str,
    device_id: str,
    verified: dict[str, Any] | None,
    request: Request,
    background_tasks: BackgroundTasks,
    db: sqlite3.Connection,
) -> dict[str, Any]:
    if not raw_code:
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "not_found", "reason": "not_found", "message": "Kode voucher tidak boleh kosong."}},
        )

    if verified is not None:
        token_email = (verified.get("email") or "").strip().lower()
        if token_email and email and token_email != email:
            raise HTTPException(
                status_code=403,
                detail={"error": {"code": "identity_link_mismatch", "reason": "misconfigured", "message": "Email tidak cocok dengan token autentikasi."}},
            )
        email = token_email or email
        uid: str | None = verified.get("uid")
    else:
        uid = None  # SEC-01: never inherit uid from unauthenticated body

    if not email or "@" not in email or "." not in email.split("@")[-1]:
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "misconfigured", "reason": "misconfigured", "message": "Email akun wajib valid untuk menukarkan voucher."}},
        )

    check_email_rate_limit("voucher_redeem", email, max_requests=5, window_seconds=60)

    c = db.cursor()
    # Friendly guard: catch referral codes pasted into voucher input
    is_ref_row = c.execute(
        "SELECT 1 FROM referral_codes WHERE replace(code, '-', '') = ? COLLATE NOCASE LIMIT 1",
        (raw_code,),
    ).fetchone()
    if raw_code.startswith("OTR") or is_ref_row:
        raise HTTPException(
            status_code=400,
            detail={
                "error": {
                    "code": "is_referral_code",
                    "reason": "is_referral_code",
                    "message": "Ini adalah kode referral teman. Silakan tempel di halaman Langganan saat memilih paket untuk bonus ekstra hari.",
                }
            },
        )

    voucher = c.execute("SELECT * FROM redeem_codes WHERE code = ? COLLATE NOCASE", (raw_code,)).fetchone()
    if not voucher:
        raise HTTPException(status_code=404, detail={"error": {"code": "not_found", "reason": "not_found", "message": "Kode voucher tidak ditemukan."}})
    if voucher["is_active"] == 0:
        raise HTTPException(status_code=400, detail={"error": {"code": "inactive", "reason": "inactive", "message": "Kode voucher sudah tidak aktif."}})
    raw_max_uses = voucher["max_uses"]
    unlimited_uses = raw_max_uses is None or int(raw_max_uses) < 0
    if not unlimited_uses and int(voucher["current_uses"] or 0) >= int(raw_max_uses):
        raise HTTPException(status_code=400, detail={"error": {"code": "quota", "reason": "quota", "message": "Kuota voucher sudah habis."}})

    now_dt = _now_utc()
    now_iso = now_dt.isoformat()
    v_exp_dt = parse_iso_utc(voucher["expires_at_utc"])
    if v_exp_dt and v_exp_dt < now_dt:
        raise HTTPException(status_code=400, detail={"error": {"code": "expired", "reason": "expired", "message": "Masa berlaku kode voucher telah berakhir."}})

    v_keys = set(voucher.keys())
    bypass_device_limit = bool(voucher["bypass_device_limit"]) if "bypass_device_limit" in v_keys else False
    permanent_grant = bool(voucher["permanent_grant"]) if "permanent_grant" in v_keys else False
    canonical_code = str(voucher["code"])

    entitlement_scope = normalize_canonical_scope(_resolve_voucher_scope(voucher, canonical_code))
    is_public_private = entitlement_scope in PRIVATE_PUBLIC_NOTEBOOKS
    share_targets = [] if is_public_private else get_share_notebooks_for_scope(entitlement_scope, active_only=False)
    if not entitlement_scope or (not is_public_private and not share_targets):
        logger.error("Voucher %s misconfigured: entitlement_scope=%s", canonical_code, entitlement_scope)
        raise HTTPException(status_code=500, detail={"error": {"code": "misconfigured", "reason": "misconfigured", "message": "Konfigurasi cakupan voucher tidak valid."}})

    if permanent_grant:
        duration_days = 0
        duration_minutes = 0
        exp_dt = datetime.datetime(2099, 12, 31, 23, 59, 59, tzinfo=datetime.timezone.utc)
        exp_iso: str | None = None
    else:
        duration_days, duration_minutes, exp_dt = _resolve_voucher_duration(voucher, canonical_code, now_dt)
        exp_iso = exp_dt.isoformat()
    service_title = _voucher_service_title(
        entitlement_scope, duration_days, duration_minutes, canonical_code, permanent_grant=permanent_grant
    )

    is_owner_qa = (
        os.environ.get("OT_ALLOW_OWNER_QA_BYPASS", "").strip().lower() in ("1", "true", "yes")
        and email == "openturath@gmail.com"
    )
    if not is_owner_qa:
        status_summary = _compute_authoritative_entitlements(email_clean=email, db=db, uid=uid)
        blocked, reason_code, reason_msg = _check_voucher_anti_downgrade(
            status_summary, entitlement_scope, exp_dt, now_dt
        )
        if blocked:
            raise HTTPException(status_code=409, detail={"error": {"code": reason_code, "reason": reason_code, "message": reason_msg}})

        all_uids = get_user_identifiers(email, db, uid=uid)
        if all_uids:
            ph = ",".join("?" for _ in all_uids)
            if c.execute(
                f"SELECT 1 FROM voucher_claims WHERE code = ? COLLATE NOCASE AND user_id IN ({ph}) LIMIT 1",
                (canonical_code, *all_uids),
            ).fetchone():
                raise HTTPException(status_code=409, detail={"error": {"code": "already_redeemed", "reason": "already_redeemed", "message": "Akun ini sudah pernah menukarkan kode tersebut."}})

        if device_id and not bypass_device_limit:
            if c.execute(
                "SELECT 1 FROM voucher_claims WHERE code = ? COLLATE NOCASE AND device_id = ? LIMIT 1",
                (canonical_code, device_id),
            ).fetchone():
                raise HTTPException(status_code=409, detail={"error": {"code": "device_used", "reason": "device_used", "message": "Perangkat ini sudah pernah menukarkan kode voucher tersebut."}})

        # Preserve ONLY active +3d install-referral days (or matching all_access grants) when redeeming TURATH7.
        # Never promote isolated REF_INVITER all_specialists days into free all_access / fiqh_tahawwulat!
        if not permanent_grant and not is_public_private and all_uids:
            ph_ref = ",".join("?" for _ in all_uids)
            ref_rows = c.execute(
                f"""
                SELECT scope, expires_at_utc FROM access_grants
                WHERE user_id IN ({ph_ref})
                  AND is_active = 1
                  AND lower(kind) IN ('voucher', 'trial')
                  AND (
                    upper(source_reference) LIKE 'REF_INSTALL:%'
                    OR (upper(source_reference) LIKE 'REF_INVITER:%' AND lower(scope) IN ('all_access', 'all_ai'))
                  )
                """,
                tuple(all_uids),
            ).fetchall()
            max_ref_exp: datetime.datetime | None = None
            for rr in ref_rows:
                rdt = parse_iso_utc(rr["expires_at_utc"])
                if rdt and rdt > now_dt and (max_ref_exp is None or rdt > max_ref_exp):
                    max_ref_exp = rdt
            if max_ref_exp is not None:
                exp_dt = exp_dt + (max_ref_exp - now_dt)
                exp_iso = exp_dt.isoformat()

    is_vip = is_user_vip(db, email=email, uid=uid)
    _begin_immediate(db)
    try:
        # SEC-04: Atomic quota check & increment inside BEGIN IMMEDIATE (supports max_uses < 0 / NULL unlimited)
        quota_row = c.execute(
            """
            UPDATE redeem_codes
            SET current_uses = current_uses + 1
            WHERE code = ? COLLATE NOCASE
              AND is_active = 1
              AND (max_uses IS NULL OR max_uses < 0 OR current_uses < max_uses)
            RETURNING code
            """,
            (canonical_code,),
        ).fetchone()
        if quota_row is None:
            db.rollback()
            raise HTTPException(status_code=400, detail={"error": {"code": "quota", "reason": "quota", "message": "Kuota voucher sudah habis."}})

        u = c.execute("SELECT id, subscription_expiry_utc FROM users WHERE lower(email) = ?", (email,)).fetchone()
        if u:
            user_id = u["id"]
            if not is_vip and exp_iso is not None:
                cur_dt = parse_iso_utc(u["subscription_expiry_utc"])
                effective_exp = exp_iso if (not cur_dt or exp_dt > cur_dt) else cur_dt.isoformat()
                c.execute(
                    "UPDATE users SET subscription_expiry_utc = ?, updated_at_utc = ? WHERE id = ?",
                    (effective_exp, now_iso, user_id),
                )
        else:
            user_id = uid or f"user_{email}"
            c.execute(
                """
                INSERT INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc)
                VALUES (?, ?, ?, 'subscriber', 0, 'trial', ?, ?, ?)
                """,
                (user_id, email, email.split("@")[0], exp_iso, now_iso, now_iso),
            )

        claim_id = f"claim_{hashlib.sha256(f'{canonical_code}_{user_id}_{now_iso}'.encode()).hexdigest()[:16]}"
        stored_device_id = None if bypass_device_limit else (device_id or None)
        c.execute(
            "INSERT INTO voucher_claims (id, code, user_id, device_id, claimed_at_utc) VALUES (?, ?, ?, ?, ?)",
            (claim_id, canonical_code, user_id, stored_device_id, now_iso),
        )
        grant_id = f"grant_voucher_{canonical_code}_{user_id}"
        c.execute(
            """
            INSERT OR REPLACE INTO access_grants (
                id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, 'voucher', ?, ?, ?, 1, ?, ?)
            """,
            (grant_id, user_id, entitlement_scope, canonical_code, now_iso, exp_iso, now_iso, now_iso),
        )
        if is_public_private:
            allocations = []
        else:
            allocations = reserve_seats_for_scope_atomic(
                db,
                user_id=user_id,
                email=email,
                scope=entitlement_scope,
                is_vip=is_vip,
                outbox_prefix=f"outbox_v_{canonical_code}",
                in_existing_tx=True,
            )
        db.commit()
    except HTTPException:
        raise
    except sqlite3.IntegrityError as exc:
        db.rollback()
        err_msg = str(exc).lower()
        code_err = "device_used" if "device_id" in err_msg else "already_redeemed"
        msg_err = (
            "Perangkat ini sudah pernah menukarkan kode voucher tersebut."
            if code_err == "device_used"
            else "Akun ini sudah pernah menukarkan kode tersebut."
        )
        raise HTTPException(
            status_code=409,
            detail={"error": {"code": code_err, "reason": code_err, "message": msg_err}},
        ) from exc
    except Exception:
        try:
            db.rollback()
        except Exception:
            pass
        raise

    pending_cnt = sum(1 for a in allocations if a.get("outbox_id"))
    validity_txt = "Tanpa Batas Waktu" if exp_iso is None else f"{exp_iso[:19].replace('T', ' ')} UTC"
    nb_count_txt = "Public Link Privat" if is_public_private else f"{len(allocations)} notebook"
    notif_msg = (
        "🎟️ <b>[KLAIM KODE BERHASIL]</b>\n"
        f"• <b>Kode:</b> <code>{escape_tg(canonical_code)}</code>\n"
        f"• <b>Email:</b> <code>{escape_tg(email)}</code>\n"
        f"• <b>Paket/Layanan:</b> {escape_tg(service_title)}\n"
        f"• <b>Cakupan:</b> <code>{escape_tg(entitlement_scope)}</code> ({nb_count_txt})\n"
        f"• <b>Berlaku Hingga:</b> {escape_tg(validity_txt)}"
    )
    background_tasks.add_task(notify_owner_telegram, notif_msg)

    refreshed_summary = _compute_authoritative_entitlements(email_clean=email, db=db, uid=user_id)
    return {
        "success": True,
        "message": f"Kode {canonical_code} berhasil diaktifkan!",
        "serviceTitle": service_title,
        "entitlementKey": entitlement_scope,
        "durationDays": duration_days,
        "durationMinutes": duration_minutes,
        "expiryIso": exp_iso,
        "expiresAt": exp_iso,
        "permanent": permanent_grant,
        "isPrivateScholar": is_public_private,
        "unlocked_private_agents": refreshed_summary.get("unlocked_private_agents") or [],
        "bonusSummary": refreshed_summary.get("bonusSummary"),
        "provisioningReady": pending_cnt == 0,
        "email": email,
    }


@app.post("/v1/voucher/redeem")
@app.post("/api/v1/voucher/redeem")
def redeem_voucher(
    req: RedeemCodeRequest,
    request: Request,
    background_tasks: BackgroundTasks,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "voucher_redeem", max_requests=8, window_seconds=60)
    verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
    raw_code = req.code.strip().upper().replace(" ", "").replace("-", "")
    email = (req.email or verified.get("email") or "").strip().lower()
    return _redeem_voucher_core(
        raw_code=raw_code,
        email=email,
        device_id=(req.device_id or "").strip(),
        verified=verified,
        request=request,
        background_tasks=background_tasks,
        db=db,
    )


@app.post("/redeem-code")
@app.post("/api/redeem-code")
async def flutter_redeem_code(
    request: Request,
    response: Response,
    background_tasks: BackgroundTasks,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    try:
        limit, remaining = check_rate_limit(request, "voucher_redeem", max_requests=8, window_seconds=60)
        response.headers["X-RateLimit-Limit"] = str(limit)
        response.headers["X-RateLimit-Remaining"] = str(remaining)
    except HTTPException as rl_exc:
        return _rate_limit_redeem_response(rl_exc)

    verified = None
    if authorization:
        try:
            verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
        except HTTPException as auth_exc:
            err = (auth_exc.detail or {}).get("error", {}) if isinstance(auth_exc.detail, dict) else {}
            response.status_code = auth_exc.status_code
            return {
                "success": False,
                "reason": err.get("code", "unauthenticated"),
                "code": err.get("code", "unauthenticated"),
                "message": err.get("message", "Sesi akun tidak valid."),
            }
    elif is_strict_bearer_enforced():
        response.status_code = 401
        return {
            "success": False,
            "reason": "unauthenticated",
            "code": "unauthenticated",
            "message": "Silakan masuk kembali sebelum menukarkan voucher.",
        }

    try:
        body = await request.json()
    except Exception:
        body = {}
    data = body.get("data", body) if isinstance(body, dict) else {}
    raw_code = str(data.get("code") or "").strip().upper().replace(" ", "").replace("-", "")
    email = str(data.get("email") or (verified.get("email") if verified else "") or "").strip().lower()
    device_id = str(data.get("deviceId") or data.get("device_id") or "").strip()

    try:
        return _redeem_voucher_core(
            raw_code=raw_code,
            email=email,
            device_id=device_id,
            verified=verified,
            request=request,
            background_tasks=background_tasks,
            db=db,
        )
    except HTTPException as exc:
        if exc.status_code == 429:
            return _rate_limit_redeem_response(exc)
        err = (exc.detail or {}).get("error", {}) if isinstance(exc.detail, dict) else {}
        code_val = err.get("code") or "misconfigured"
        reason_val = err.get("reason") or code_val
        response.status_code = exc.status_code
        return {
            "success": False,
            "reason": reason_val,
            "code": code_val,
            "message": err.get("message") or "Penukaran kode gagal.",
        }
    except Exception as err:
        logger.exception("Voucher redemption error: %s", err)
        response.status_code = 500
        return {
            "success": False,
            "reason": "misconfigured",
            "code": "misconfigured",
            "message": "Terjadi kendala saat memproses voucher.",
        }


@app.post("/redeemCode")
@app.post("/api/redeemCode")
async def callable_redeem_code(
    request: Request,
    response: Response,
    background_tasks: BackgroundTasks,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "voucher_redeem", max_requests=10, window_seconds=60)
    verified = verify_bearer_token(authorization, db, unauthenticated_status=401)
    try:
        body = await request.json()
    except Exception:
        body = {}
    data = body.get("data", body) if isinstance(body, dict) else {}
    res = _redeem_voucher_core(
        raw_code=str(data.get("code") or "").strip().upper().replace(" ", "").replace("-", ""),
        email=str(data.get("email") or verified.get("email") or "").strip().lower(),
        device_id=str(data.get("deviceId") or data.get("device_id") or "").strip(),
        verified=verified,
        request=request,
        background_tasks=background_tasks,
        db=db,
    )
    return {"result": res}


# =============================================================================
# REFERRAL V1 API ENDPOINTS + PUBLIC WEB LANDING (/r/{code})
# =============================================================================
class ReferralValidateRequest(BaseModel):
    code: str
    agent_id: str | None = None
    plan: str | None = None
    email: str | None = None


class ReferralRenameRequest(BaseModel):
    code: str
    email: str | None = None


class InstallReferralClaimRequest(BaseModel):
    code: str
    email: str | None = None
    device_id: str | None = None


class ReferralEventRequest(BaseModel):
    code: str
    event_type: str = "landing_view"


def _resolve_referral_caller(
    request: Request,
    authorization: str | None,
    compat_email: str | None,
    db: sqlite3.Connection,
    *,
    rate_scope: str,
) -> dict[str, Any]:
    if authorization and authorization.strip():
        return verify_bearer_token(authorization, db, unauthenticated_status=401)
    if is_strict_bearer_enforced():
        return verify_bearer_token(None, db, unauthenticated_status=401)
    clean_email = (compat_email or "").strip().lower()
    if clean_email and "@" in clean_email and "." in clean_email.split("@")[-1]:
        check_rate_limit(request, f"{rate_scope}_compat_ip", max_requests=20, window_seconds=60)
        check_email_rate_limit(f"{rate_scope}_compat", clean_email, max_requests=15, window_seconds=60)
        return {
            "provider": "desktop_webview_compat",
            "uid": None,
            "email": clean_email,
            "email_verified": False,
        }
    return verify_bearer_token(None, db, unauthenticated_status=401)


@app.get("/v1/referral/me")
@app.get("/api/v1/referral/me")
def get_my_referral_profile(
    request: Request,
    email: str | None = None,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    verified = _resolve_referral_caller(request, authorization, email, db, rate_scope="referral_me")
    email = (verified.get("email") or "").strip().lower()
    uid = str(verified.get("uid") or f"user_{email}")
    check_uid_rate_limit("referral_me", uid, max_requests=60, window_seconds=60)
    if not email or "@" not in email:
        raise HTTPException(status_code=400, detail={"error": {"code": "invalid_email", "message": "Email akun wajib valid."}})

    c = db.cursor()
    u_row = c.execute("SELECT name FROM users WHERE lower(email) = ?", (email,)).fetchone()
    ref_row = get_or_create_referral_code(
        db,
        user_id=uid,
        email=email,
        name=(u_row["name"] if u_row else None) or verified.get("name"),
    )
    code = str(ref_row["code"])
    now_dt = _now_utc()
    cutoff_365 = (now_dt - datetime.timedelta(days=365)).isoformat()

    rolling_used = int(
        (
            c.execute(
                """
                SELECT COUNT(*) FROM referral_redemptions
                WHERE lower(referrer_email) = ?
                  AND status IN ('pending_settlement', 'credited')
                  AND created_at_utc >= ?
                """,
                (email, cutoff_365),
            ).fetchone()
            or [0]
        )[0]
        or 0
    )

    credits_rows = c.execute(
        """
        SELECT amount_idr, remaining_idr, status, available_at_utc, expires_at_utc
        FROM referral_credits
        WHERE lower(owner_email) = ? AND status IN ('pending', 'available') AND remaining_idr > 0
        ORDER BY expires_at_utc ASC
        """,
        (email,),
    ).fetchall()
    available_credit_idr = 0
    pending_credit_idr = 0
    earliest_exp: str | None = None
    for cr in credits_rows:
        exp_dt = parse_iso_utc(cr["expires_at_utc"])
        if not exp_dt or exp_dt <= now_dt:
            continue
        rem = int(cr["remaining_idr"] or 0)
        if cr["status"] == "available":
            available_credit_idr += rem
            if earliest_exp is None:
                earliest_exp = cr["expires_at_utc"]
        elif cr["status"] == "pending":
            pending_credit_idr += rem

    clicks_row = c.execute(
        "SELECT COUNT(*) FROM referral_events WHERE code = ? COLLATE NOCASE AND event_type IN ('landing_view', 'copy_click')",
        (code,),
    ).fetchone()
    history_rows = c.execute(
        """
        SELECT referee_plan, referee_amount_idr, referrer_bonus_days, referrer_credit_idr,
               referrer_reward_mode, status, release_at_utc, credited_at_utc, created_at_utc
        FROM referral_redemptions
        WHERE lower(referrer_email) = ?
        ORDER BY created_at_utc DESC
        LIMIT 25
        """,
        (email,),
    ).fetchall()

    stats_row = c.execute(
        """
        SELECT
            COUNT(*),
            COALESCE(SUM(CASE WHEN status = 'pending_settlement' THEN 1 ELSE 0 END), 0),
            COALESCE(SUM(CASE WHEN status = 'credited' THEN 1 ELSE 0 END), 0)
        FROM referral_redemptions
        WHERE lower(referrer_email) = ?
        """,
        (email,),
    ).fetchone()
    total_claims_cnt = int((stats_row[0] if stats_row else 0) or 0)
    pending_cnt = int((stats_row[1] if stats_row else 0) or 0)
    credited_cnt = int((stats_row[2] if stats_row else 0) or 0)
    inst_row = c.execute(
        "SELECT COUNT(*), COALESCE(SUM(referrer_bonus_days), 0) FROM install_referral_claims WHERE lower(referrer_email) = ?",
        (email,),
    ).fetchone()
    install_claims_count = int((inst_row[0] if inst_row else 0) or 0)
    install_bonus_days = int((inst_row[1] if inst_row else 0) or 0)
    is_vip = is_user_vip(db, email=email, uid=uid)

    return {
        "success": True,
        "code": code,
        "share_url": f"https://openturath.id/r/{code}",
        "first_name": ref_row["first_name"],
        "custom_renamed": bool(ref_row["custom_renamed"]),
        "is_active": bool(ref_row["is_active"]),
        "is_vip": is_vip,
        "rolling_365d_used": rolling_used,
        "rolling_365d_limit": int(ref_row["max_rolling_365d"] or REFERRAL_MAX_ROLLING_365D),
        "available_credit_idr": available_credit_idr,
        "pending_credit_idr": pending_credit_idr,
        "credit_expires_at_utc": earliest_exp,
        "stats": {
            "clicks": int((clicks_row[0] if clicks_row else 0) or 0),
            "total_claims": total_claims_cnt,
            "pending_count": pending_cnt,
            "credited_count": credited_cnt,
            "install_claims_count": install_claims_count,
            "install_bonus_days": install_bonus_days,
        },
        "history": [
            {
                "plan": h["referee_plan"],
                "reward_mode": h["referrer_reward_mode"],
                "bonus_days": int(h["referrer_bonus_days"] or 0),
                "credit_idr": int(h["referrer_credit_idr"] or 0),
                "status": h["status"],
                "release_at_utc": h["release_at_utc"],
                "credited_at_utc": h["credited_at_utc"],
                "created_at_utc": h["created_at_utc"],
            }
            for h in history_rows
        ],
    }


@app.post("/v1/referral/rename")
@app.post("/api/v1/referral/rename")
def rename_my_referral_code(
    req: ReferralRenameRequest,
    request: Request,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    verified = _resolve_referral_caller(request, authorization, req.email, db, rate_scope="referral_rename")
    email = (verified.get("email") or "").strip().lower()
    uid = str(verified.get("uid") or f"user_{email}")
    check_uid_rate_limit("referral_rename", uid, max_requests=10, window_seconds=3600)

    c = db.cursor()
    current = get_or_create_referral_code(db, user_id=uid, email=email, name=verified.get("name"))
    if int(current["custom_renamed"] or 0) >= 1:
        raise HTTPException(
            status_code=409,
            detail={"error": {"code": "already_renamed", "message": "Kode referral hanya dapat diubah 1 kali."}},
        )

    raw_tail = req.code.strip().upper().replace(" ", "")
    if raw_tail.startswith(REFERRAL_CODE_PREFIX):
        raw_tail = raw_tail[len(REFERRAL_CODE_PREFIX):]
    if not re.fullmatch(r"[A-Z0-9]{4,10}", raw_tail):
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "invalid_format", "message": "Gunakan 4–10 huruf/angka tanpa spasi atau simbol."}},
        )
    if raw_tail in RESERVED_REFERRAL_WORDS or any(w in raw_tail for w in ("OPENTURATH", "ADMIN", "OFFICIAL")):
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": "reserved_word", "message": "Kata tersebut dicadangkan oleh sistem."}},
        )
    new_code = f"{REFERRAL_CODE_PREFIX}{raw_tail}"

    try:
        cur_ren = c.execute(
            "UPDATE referral_codes SET code = ?, custom_renamed = 1 WHERE owner_email = ? COLLATE NOCASE AND custom_renamed = 0",
            (new_code, email),
        )
        if cur_ren.rowcount != 1:
            db.rollback()
            raise HTTPException(
                status_code=409,
                detail={"error": {"code": "already_renamed", "message": "Kode referral hanya dapat diubah 1 kali."}},
            )
        db.commit()
    except sqlite3.IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail={"error": {"code": "code_taken", "message": f"Kode {new_code} sudah dipakai pengguna lain."}},
        ) from exc

    return {"success": True, "code": new_code, "share_url": f"https://openturath.id/r/{new_code}", "custom_renamed": True}


@app.post("/v1/referral/validate")
@app.post("/api/v1/referral/validate")
def validate_referral_code_endpoint(
    req: ReferralValidateRequest,
    request: Request,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    verified = _resolve_referral_caller(request, authorization, req.email, db, rate_scope="referral_validate")
    email = (verified.get("email") or "").strip().lower()
    uid = str(verified.get("uid") or f"user_{email}")
    check_uid_rate_limit("referral_validate", uid, max_requests=10, window_seconds=900)

    raw_code = req.code.strip().upper().replace(" ", "")
    buyer_uids = get_user_identifiers(email, db, uid=uid)
    plan = (req.plan or "tholib_1m").strip().lower()
    scope = normalize_canonical_scope(req.agent_id or "fiqh_syafii")
    price_table = _get_server_price_table(db)
    amount = int(((price_table.get(scope) or {}).get(plan) or {}).get("amount") or REFERRAL_MIN_AMOUNT_IDR)

    res = validate_referral_for_order(
        db,
        code=raw_code,
        referee_email=email,
        referee_user_ids=buyer_uids,
        referee_plan=plan,
        referee_amount_idr=amount,
    )
    if not res.get("valid"):
        raise HTTPException(
            status_code=400,
            detail={"error": {"code": res.get("reason") or "invalid_referral", "message": res.get("message") or "Kode referral tidak sah."}},
        )

    db.cursor().execute(
        "INSERT INTO referral_events (code, event_type, created_at_utc) VALUES (?, 'validate_ok', ?)",
        (res["code"], _now_iso()),
    )
    db.commit()

    return {
        "valid": True,
        "code": res["code"],
        "referrer_first_name": res["referrer_first_name"],
        "bonus_days": res["referee_bonus_days"],
        "bonuses": {"tholib_1m": 7, "tholib_6m": 14, "bahits_1y": 30},
    }


@app.post("/v1/referral/claim-install")
@app.post("/api/v1/referral/claim-install")
def claim_install_referral_endpoint(
    req: InstallReferralClaimRequest,
    request: Request,
    authorization: str | None = Header(None),
    db: sqlite3.Connection = Depends(get_db),
):
    verified = _resolve_referral_caller(request, authorization, req.email, db, rate_scope="referral_install_claim")
    if verified.get("provider") == "desktop_webview_compat":
        check_rate_limit(request, "referral_install_claim_compat_ip", max_requests=5, window_seconds=3600)
    email = (verified.get("email") or "").strip().lower()
    uid = str(verified.get("uid") or f"user_{email}")
    check_uid_rate_limit("referral_install_claim", uid, max_requests=10, window_seconds=900)
    check_rate_limit(request, "referral_install_claim_ip", max_requests=20, window_seconds=600)

    raw_code = req.code.strip().upper().replace(" ", "")
    if raw_code.startswith("OTR") and not raw_code.startswith("OTR-") and len(raw_code) > 3:
        raw_code = f"OTR-{raw_code[3:]}"
    dev_id = (req.device_id or "").strip()[:120]
    if len(dev_id) < 4:
        raise HTTPException(
            status_code=400,
            detail={
                "error": {
                    "code": "device_required",
                    "message": "Identitas perangkat wajib disertakan untuk mengklaim bonus referral pasang aplikasi.",
                }
            },
        )

    buyer_uids = get_user_identifiers(email, db, uid=uid)
    c = db.cursor()
    now_dt = _now_utc()
    now_iso = now_dt.isoformat()

    _begin_immediate(db)
    try:
        v_res = validate_install_referral_for_user(
            db,
            code=raw_code,
            referee_email=email,
            referee_user_ids=buyer_uids,
            device_id=dev_id,
        )
        if not v_res.get("valid"):
            db.rollback()
            reason = str(v_res.get("reason") or "invalid_referral")
            status_code = 409 if reason in ("already_claimed_install", "already_paid_user", "device_used") else 400
            raise HTTPException(
                status_code=status_code,
                detail={"error": {"code": reason, "message": str(v_res.get("message") or "Kode referral tidak valid.")}},
            )

        ref_code = str(v_res["code"])
        ref_email = str(v_res["referrer_email"])
        ref_uid = str(v_res["referrer_user_id"] or f"user_{ref_email}")
        ref_bonus = int(v_res["referee_bonus_days"])
        inviter_bonus = int(v_res["referrer_bonus_days"])
        inviter_is_vip = bool(v_res.get("referrer_is_vip"))
        inviter_capped = bool(v_res.get("referrer_capped"))
        claim_id = f"instref_{hashlib.sha256(f'{email}_{ref_code}_{now_iso}'.encode()).hexdigest()[:16]}"

        inviter_uids = get_user_identifiers(ref_email, db, uid=ref_uid)
        inviter_mode = "vip_noop" if inviter_is_vip else ("capped" if inviter_capped else "granted_trial")
        inviter_target_grant: sqlite3.Row | None = None

        if not inviter_is_vip and not inviter_capped and inviter_bonus > 0:
            if inviter_uids:
                ph_i = ",".join("?" for _ in inviter_uids)
                ig_rows = c.execute(
                    f"""
                    SELECT id, scope, kind, expires_at_utc
                    FROM access_grants
                    WHERE user_id IN ({ph_i}) AND is_active = 1
                    """,
                    tuple(inviter_uids),
                ).fetchall()
                # STRICT RULE 5: NEVER extend fiqh_tahawwulat OR all_ai/all_access from install referrals!
                # Only extend existing isolated all_specialists or non-Tahawwulat module grants.
                best_tier = -1
                best_exp: datetime.datetime | None = None
                for ig in ig_rows:
                    sc_norm = normalize_canonical_scope(ig["scope"])
                    if sc_norm in PRIVATE_EXCLUSIVE_SCOPES:
                        continue
                    if sc_norm in ALL_AI_SCOPES or sc_norm == "fiqh_tahawwulat" or sc_norm.startswith("fiqh_tahawwulat"):
                        continue
                    exp_dt_i = parse_iso_utc(ig["expires_at_utc"])
                    if not exp_dt_i or exp_dt_i <= now_dt:
                        continue
                    tier = 2 if sc_norm in ALL_SPECIALISTS_SCOPES else 1
                    if tier > best_tier or (tier == best_tier and (best_exp is None or exp_dt_i < best_exp)):
                        best_tier = tier
                        best_exp = exp_dt_i
                        inviter_target_grant = ig
                if inviter_target_grant is not None:
                    inviter_mode = "extended_active"

        c.execute(
            """
            INSERT INTO install_referral_claims (
                id, code, referrer_email, referee_email, referee_user_id,
                referee_device_id, referee_bonus_days, referrer_bonus_days,
                referrer_reward_mode, created_at_utc
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (claim_id, ref_code, ref_email, email, uid, dev_id, ref_bonus, inviter_bonus, inviter_mode, now_iso),
        )

        u_ref = c.execute("SELECT id, subscription_expiry_utc FROM users WHERE lower(email) = ?", (email,)).fetchone()
        referee_user_id = u_ref["id"] if u_ref else uid
        base_referee_dt = now_dt
        # Only carry over remaining active all_access/TURATH7 voucher time into all_access;
        # never upgrade isolated REF_INVITER all_specialists days into free fiqh_tahawwulat!
        if buyer_uids:
            ph_b = ",".join("?" for _ in buyer_uids)
            for bg in c.execute(
                f"SELECT scope, kind, expires_at_utc FROM access_grants WHERE user_id IN ({ph_b}) AND is_active = 1",
                tuple(buyer_uids),
            ).fetchall():
                sc_b = normalize_canonical_scope(bg["scope"])
                k_b = (bg["kind"] or "").strip().lower()
                if sc_b not in ALL_AI_SCOPES or k_b not in ("voucher", "trial"):
                    continue
                b_exp = parse_iso_utc(bg["expires_at_utc"])
                if b_exp and b_exp > base_referee_dt:
                    base_referee_dt = b_exp
        referee_new_exp_dt = base_referee_dt + datetime.timedelta(days=ref_bonus)
        referee_new_exp_iso = referee_new_exp_dt.isoformat()

        if u_ref:
            c.execute(
                "UPDATE users SET subscription_expiry_utc = ?, updated_at_utc = ? WHERE id = ?",
                (referee_new_exp_iso, now_iso, referee_user_id),
            )
        else:
            c.execute(
                """
                INSERT INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc)
                VALUES (?, ?, ?, 'subscriber', 0, 'trial', ?, ?, ?)
                """,
                (referee_user_id, email, email.split("@")[0], referee_new_exp_iso, now_iso, now_iso),
            )

        referee_grant_id = f"grant_instref_{referee_user_id}"
        c.execute(
            """
            INSERT OR REPLACE INTO access_grants (
                id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc
            ) VALUES (?, ?, 'all_access', 'voucher', ?, ?, ?, 1, ?, ?)
            """,
            (referee_grant_id, referee_user_id, f"REF_INSTALL:{ref_code}", now_iso, referee_new_exp_iso, now_iso, now_iso),
        )
        reserve_seats_for_scope_atomic(
            db,
            user_id=referee_user_id,
            email=email,
            scope="all_access",
            is_vip=False,
            outbox_prefix=f"outbox_iref_{claim_id}",
            in_existing_tx=True,
        )

        if not inviter_is_vip and not inviter_capped and inviter_bonus > 0:
            u_inv = c.execute("SELECT id, subscription_expiry_utc FROM users WHERE lower(email) = ?", (ref_email,)).fetchone()
            inv_user_id = u_inv["id"] if u_inv else ref_uid
            if inviter_mode == "extended_active" and inviter_target_grant is not None:
                prev_exp = parse_iso_utc(inviter_target_grant["expires_at_utc"]) or now_dt
                inv_new_exp_iso = (prev_exp + datetime.timedelta(days=inviter_bonus)).isoformat()
                c.execute(
                    "UPDATE access_grants SET expires_at_utc = ?, updated_at_utc = ? WHERE id = ?",
                    (inv_new_exp_iso, now_iso, inviter_target_grant["id"]),
                )
                if u_inv:
                    cur_inv_dt = parse_iso_utc(u_inv["subscription_expiry_utc"])
                    if not cur_inv_dt or (prev_exp + datetime.timedelta(days=inviter_bonus)) > cur_inv_dt:
                        c.execute(
                            "UPDATE users SET subscription_expiry_utc = ?, updated_at_utc = ? WHERE id = ?",
                            (inv_new_exp_iso, now_iso, inv_user_id),
                        )
            else:
                # Grants 19 specialist AIs (+all_specialists, isolating fiqh_tahawwulat paid plans)
                inv_scope = "all_specialists"
                inv_new_exp_dt = now_dt + datetime.timedelta(days=inviter_bonus)
                inv_new_exp_iso = inv_new_exp_dt.isoformat()
                if u_inv:
                    cur_inv_dt = parse_iso_utc(u_inv["subscription_expiry_utc"])
                    eff_inv_exp = inv_new_exp_iso if (not cur_inv_dt or inv_new_exp_dt > cur_inv_dt) else cur_inv_dt.isoformat()
                    c.execute(
                        "UPDATE users SET subscription_expiry_utc = ?, updated_at_utc = ? WHERE id = ?",
                        (eff_inv_exp, now_iso, inv_user_id),
                    )
                else:
                    c.execute(
                        """
                        INSERT INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc)
                        VALUES (?, ?, ?, 'subscriber', 0, 'trial', ?, ?, ?)
                        """,
                        (inv_user_id, ref_email, ref_email.split("@")[0], inv_new_exp_iso, now_iso, now_iso),
                    )
                c.execute(
                    """
                    INSERT INTO access_grants (
                        id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc
                    ) VALUES (?, ?, ?, 'voucher', ?, ?, ?, 1, ?, ?)
                    """,
                    (f"grant_inviter_{claim_id}", inv_user_id, inv_scope, f"REF_INVITER:{claim_id}", now_iso, inv_new_exp_iso, now_iso, now_iso),
                )
                reserve_seats_for_scope_atomic(
                    db,
                    user_id=inv_user_id,
                    email=ref_email,
                    scope=inv_scope,
                    is_vip=False,
                    outbox_prefix=f"outbox_iinv_{claim_id}",
                    in_existing_tx=True,
                )

        c.execute(
            "INSERT INTO referral_events (code, event_type, created_at_utc) VALUES (?, 'install_claim_ok', ?)",
            (ref_code, now_iso),
        )
        db.commit()
    except HTTPException:
        raise
    except sqlite3.IntegrityError as exc:
        db.rollback()
        err_l = str(exc).lower()
        code_err = "device_used" if "device" in err_l else "already_claimed_install"
        msg_err = (
            "Perangkat ini sudah pernah mengklaim bonus pasang aplikasi."
            if code_err == "device_used"
            else "Akun ini sudah pernah mengklaim bonus pasang aplikasi dari kode referral."
        )
        raise HTTPException(
            status_code=409,
            detail={"error": {"code": code_err, "message": msg_err}},
        ) from exc
    except Exception:
        try:
            db.rollback()
        except Exception:
            pass
        raise

    refreshed_summary = _compute_authoritative_entitlements(email_clean=email, db=db, uid=referee_user_id)
    success_msg = (
        f"Berhasil! Anda dan {v_res['referrer_first_name']} sama-sama mendapat +{ref_bonus} hari akses."
        if inviter_bonus > 0
        else f"Berhasil! Anda mendapat +{ref_bonus} hari akses tambahan dari kode {ref_code}."
    )
    return {
        "success": True,
        "code": ref_code,
        "referrer_first_name": v_res["referrer_first_name"],
        "referee_bonus_days": ref_bonus,
        "referrer_bonus_days": inviter_bonus,
        "expiryIso": referee_new_exp_iso,
        "serviceTitle": f"Bonus Pasang Aplikasi (+{ref_bonus} Hari)",
        "bonusSummary": refreshed_summary.get("bonusSummary"),
        "message": success_msg,
    }


@app.post("/v1/referral/event")
@app.post("/api/v1/referral/event")
def record_referral_event(
    req: ReferralEventRequest,
    request: Request,
    db: sqlite3.Connection = Depends(get_db),
):
    check_rate_limit(request, "referral_event_ip", max_requests=30, window_seconds=60)
    ev_type = req.event_type.strip().lower()
    if ev_type not in ("landing_view", "copy_click"):
        raise HTTPException(status_code=400, detail="Unsupported event_type")
    code = req.code.strip().upper()
    if not code or len(code) > 32:
        return {"recorded": False}
    c = db.cursor()
    exists = c.execute("SELECT code FROM referral_codes WHERE code = ? COLLATE NOCASE AND is_active = 1", (code,)).fetchone()
    if not exists:
        return {"recorded": False}
    c.execute(
        "INSERT INTO referral_events (code, event_type, created_at_utc) VALUES (?, ?, ?)",
        (exists["code"], ev_type, _now_iso()),
    )
    db.commit()
    return {"recorded": True}


@app.get("/r/{code}", response_class=HTMLResponse)
def referral_landing_route(code: str, db: sqlite3.Connection = Depends(get_db)):
    clean_code = re.sub(r"[^A-Za-z0-9-]", "", code.strip().upper())[:24] or "OTR-TURATH"
    c = db.cursor()
    ref_row = c.execute(
        "SELECT code, first_name FROM referral_codes WHERE code = ? COLLATE NOCASE AND is_active = 1",
        (clean_code,),
    ).fetchone()
    if ref_row:
        clean_code = str(ref_row["code"])
        sender_label = f"Undangan dari {escape_tg(ref_row['first_name'])}"
    else:
        sender_label = "Undangan dari Sahabat OpenTurath"

    repo_r_html = os.path.abspath(
        os.path.join(os.path.dirname(__file__), "..", "..", "openturath_ai", "public", "r.html")
    )
    if os.path.exists(repo_r_html):
        try:
            with open(repo_r_html, "r", encoding="utf-8") as f:
                raw_html = f.read()
            rendered = raw_html.replace("__REF_CODE__", escape_tg(clean_code)).replace(
                "__REF_SENDER_LABEL__", sender_label
            )
            return HTMLResponse(content=rendered, status_code=200)
        except Exception:
            pass
    fallback_html = (
        "<!doctype html><html lang='id'><head><meta charset='utf-8'>"
        "<meta name='viewport' content='width=device-width,initial-scale=1'>"
        f"<title>{sender_label} — OpenTurath AI</title>"
        "</head><body style='font-family:sans-serif;max-width:560px;margin:48px auto;padding:20px;color:#111;background:#fff;'>"
        f"<p style='font-size:13px;letter-spacing:.08em;text-transform:uppercase;color:#666'>{sender_label}</p>"
        "<h1>Ekstra +3 Hari Langsung (+10 Hari dengan TURATH7) di OpenTurath AI</h1>"
        f"<p>1. Klaim <strong>TURATH7</strong> (+7 hari) &amp; masukkan kode referral di bawah (+3 hari pasang aplikasi untuk Anda &amp; teman) di menu Tukar Kode.<br>2. Dapatkan lagi ekstra <strong>+7 s/d +30 hari</strong> saat berlangganan pertama kali:</p>"
        f"<div style='padding:16px;border:1.5px solid #111;font-size:24px;font-weight:700;letter-spacing:2px;text-align:center'>{escape_tg(clean_code)}</div>"
        "<p style='margin-top:20px'><a href='https://openturath.id/id/unduh' style='display:inline-block;padding:12px 20px;background:#111;color:#fff;text-decoration:none'>Unduh OpenTurath AI</a></p>"
        "</body></html>"
    )
    return HTMLResponse(content=fallback_html, status_code=200)
