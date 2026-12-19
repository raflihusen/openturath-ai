#!/usr/bin/env python3
"""Idempotent re-share utility for all active subscribers & VIPs on hus180402@gmail.com Master IDs.

- Collects all VIPs (Sacred VIP Law) + all currently active, non-expired subscribers
  for fiqh_syafii and fiqh_tahawwulat (including all_ai/all_access).
- Additive ONLY: never revokes any user or VIP.
- Uses verified_sharing.py batch_add (observe-first, skips already-shared emails, verifies after).
"""
from __future__ import annotations

import datetime
import json
import logging
import os
import re
import sqlite3
import subprocess
import sys

_BACKEND_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _BACKEND_ROOT not in sys.path:
    sys.path.insert(0, _BACKEND_ROOT)

from prod.constants import (
    ALL_ACTIVE_MASTER_IDS,
    DB_PATH,
    MASTER_OWNER_EMAIL,
    MODULE_SHARE_NOTEBOOKS,
    NOTEBOOKLM_STORAGE_PATH,
    SHARING_ADAPTER_PATH,
    SHARING_PYTHON_PATH,
    duration_days_for_plan,
    escape_tg,
    get_vip_email_set,
    normalize_canonical_scope,
    notify_owner_telegram,
    parse_iso_utc,
)

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(name)s: %(message)s")
logger = logging.getLogger("reshare_active_vip")

EMAIL_RE = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
PENDING_MARKER = "/home/ubuntu/openturath-backend/prod/.reshare_hus180402_pending"


def collect_target_emails(conn: sqlite3.Connection) -> dict[str, set[str]]:
    """Returns canonical scope -> set of valid lowercase emails (VIPs + active subscribers)."""
    now = datetime.datetime.now(datetime.timezone.utc)
    vips = {e for e in get_vip_email_set(conn) if EMAIL_RE.fullmatch(e)}

    all_scopes = tuple(MODULE_SHARE_NOTEBOOKS.keys())
    specialist_scopes = tuple(k for k in all_scopes if k != "fiqh_tahawwulat")
    targets: dict[str, set[str]] = {sc: set(vips) for sc in all_scopes}

    def _add_for_scope(sc: str, em: str):
        if sc in ("all_ai", "all_access", "all", "trial"):
            for k in all_scopes:
                targets[k].add(em)
        elif sc == "all_specialists":
            for k in specialist_scopes:
                targets[k].add(em)
        elif sc in targets:
            targets[sc].add(em)

    c = conn.cursor()
    # 1. Active grants from access_grants
    for g in c.execute("""
        SELECT ag.user_id, ag.scope, ag.kind, ag.expires_at_utc, u.email
        FROM access_grants ag
        LEFT JOIN users u ON ag.user_id = u.id
        WHERE ag.is_active = 1
    """).fetchall():
        exp = parse_iso_utc(g["expires_at_utc"])
        is_vip_grant = (g["kind"] or "").upper() == "VIP_PERMANENT"
        if not is_vip_grant and g["expires_at_utc"] is not None and (not exp or exp <= now):
            continue
        em = (g["email"] or "").strip().lower()
        if not em and "@" in (g["user_id"] or ""):
            em = g["user_id"].replace("user_", "").replace("web_", "").strip().lower()
        if not em or not EMAIL_RE.fullmatch(em):
            continue
        _add_for_scope(normalize_canonical_scope(g["scope"]), em)

    # 2. Reconcile paid orders still within duration (and not explicitly revoked)
    for o in c.execute("""
        SELECT id, customer_email, product_id, plan, updated_at_utc, created_at_utc
        FROM orders
        WHERE lower(status) IN ('paid', 'settlement', 'success')
    """).fetchall():
        em = (o["customer_email"] or "").strip().lower()
        if not em or not EMAIL_RE.fullmatch(em):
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
        if paid_dt + datetime.timedelta(days=duration_days_for_plan(o["plan"])) <= now:
            continue
        _add_for_scope(normalize_canonical_scope(o["product_id"]), em)

    # Exclude master owner email itself (owner cannot be added as viewer to own notebook)
    for sc in targets:
        targets[sc].discard(MASTER_OWNER_EMAIL.lower())

    return targets


def _call_adapter(payload: dict, timeout: int = 240) -> tuple[int, dict]:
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
    try:
        parsed = json.loads(out) if out else {}
    except Exception:
        parsed = {"raw_stdout": out[:200]}
    return proc.returncode, parsed


def run_reshare(apply: bool = False, notify: bool = True) -> dict:
    conn = sqlite3.connect(DB_PATH, timeout=15.0)
    conn.row_factory = sqlite3.Row
    targets = collect_target_emails(conn)
    conn.close()

    plan_summary = {
        "apply": apply,
        "owner_account": MASTER_OWNER_EMAIL,
        "counts": {sc: len(emails) for sc, emails in targets.items()},
        "notebooks": [],
        "all_ok": True,
    }

    if not apply:
        for sc in MODULE_SHARE_NOTEBOOKS:
            for entity, nid in MODULE_SHARE_NOTEBOOKS[sc]:
                plan_summary["notebooks"].append({
                    "entity": entity,
                    "notebookId": nid,
                    "scope": sc,
                    "targetUsers": len(targets[sc]),
                    "mode": "dry_run",
                })
        return plan_summary

    # Verify session health on the active Master IDs first
    rc_h, health = _call_adapter({"operation": "healthcheck", "notebookIds": ALL_ACTIVE_MASTER_IDS}, timeout=60)
    if rc_h != 0 or not health.get("ok"):
        plan_summary["all_ok"] = False
        plan_summary["error"] = health.get("code") or "session_unhealthy"
        plan_summary["health"] = health
        logger.error("Aborting re-share: master session unhealthy (%s)", health)
        return plan_summary

    total_added = 0
    total_already = 0
    total_failed = 0

    for sc in MODULE_SHARE_NOTEBOOKS:
        emails = sorted(targets[sc])
        for entity, nid in MODULE_SHARE_NOTEBOOKS[sc]:
            logger.info("Re-sharing %d active/VIP emails to %s (%s)...", len(emails), entity, nid)
            rc, res = _call_adapter({"operation": "batch_add", "notebookId": nid, "emails": emails}, timeout=240)
            ok = (rc == 0 and res.get("ok") is True)
            if not ok:
                plan_summary["all_ok"] = False
            added = int(res.get("addedCount") or 0)
            already = int(res.get("alreadyPresent") or 0)
            failed = int(res.get("failedCount") or 0)
            total_added += added
            total_already += already
            total_failed += failed
            plan_summary["notebooks"].append({
                "entity": entity,
                "notebookId": nid,
                "scope": sc,
                "ok": ok,
                "alreadyPresent": already,
                "addedCount": added,
                "failedCount": failed,
                "totalMembers": res.get("totalMembers"),
                "error": res.get("code") if rc != 0 else None,
            })
            if res.get("code") == "authentication_unavailable":
                plan_summary["all_ok"] = False
                plan_summary["error"] = "authentication_unavailable"
                break
        if plan_summary.get("error") == "authentication_unavailable":
            break

    plan_summary["totals"] = {
        "added": total_added,
        "alreadyPresent": total_already,
        "failed": total_failed,
    }

    if plan_summary["all_ok"] and os.path.exists(PENDING_MARKER):
        try:
            os.remove(PENDING_MARKER)
        except OSError:
            pass

    if notify:
        icon = "🟢" if plan_summary["all_ok"] else "🟡"
        lines = [
            f"{icon} <b>[RE-SHARE MASTER BARU hus180402 SELESAI]</b>",
            f"• <b>Target Fikih Syafi'i (Aktif + VIP):</b> {len(targets['fiqh_syafii'])} akun",
            f"• <b>Target Fikih Tahawwulat (Aktif + VIP):</b> {len(targets['fiqh_tahawwulat'])} akun",
            f"• <b>Baru Dibagikan:</b> {total_added} | <b>Sudah Ada:</b> {total_already} | <b>Gagal:</b> {total_failed}",
        ]
        for nb in plan_summary["notebooks"]:
            st = "OK" if nb.get("ok") else f"ERR({escape_tg(nb.get('error') or nb.get('failedCount'))})"
            lines.append(f"  - <code>{escape_tg(nb['entity'])}</code>: {st} (+{nb.get('addedCount', 0)}, total={nb.get('totalMembers', '?')})")
        notify_owner_telegram("\n".join(lines))

    return plan_summary


if __name__ == "__main__":
    do_apply = "--apply" in sys.argv
    quiet_tg = "--no-notify" in sys.argv
    res = run_reshare(apply=do_apply, notify=not quiet_tg)
    print(json.dumps(res, indent=2))
    sys.exit(0 if res.get("all_ok") else 1)
