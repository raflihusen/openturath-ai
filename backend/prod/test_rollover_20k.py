#!/usr/bin/env python3
"""Comprehensive verification suite for OpenTurath 20,000-User Rollover Architecture.

Runs against an isolated temp copy of openturath_prod.db (ZERO mutation to prod DB),
plus read-only live checks against https://maktabah.openturath.id.
"""
from __future__ import annotations

import concurrent.futures
import datetime
import json
import os
import shutil
import sqlite3
import sys
import tempfile
import httpx
from fastapi.testclient import TestClient

sys.path.insert(0, "/home/ubuntu/openturath-backend")
sys.path.insert(0, "/home/ubuntu/openturath-access/releases/current")

import prod.main as pm
import prod.reaper_worker as rw
import verified_sharing as vs
from prod.seat_allocator import (
    CAPACITY_FULL_THRESHOLD,
    DRAINING_RECOVERY_THRESHOLD,
    MASTER_REGULAR_LIMIT,
    MASTER_VIP_LIMIT,
    classify_sharing_error,
    compute_backoff_seconds,
    mark_seat_revoked,
    mark_seat_verified,
    reconcile_draining_notebook_result,
    relocate_on_capacity_full,
    reserve_seat_atomic,
)


def main():
    print("======================================================================")
    print("1. LIVE DATABASE POOL AUDIT (24 Masters + Live Private Clones)")
    print("======================================================================")
    prod_conn = sqlite3.connect("/home/ubuntu/openturath-backend/prod/openturath_prod.db")
    prod_conn.row_factory = sqlite3.Row
    c = prod_conn.cursor()

    masters_cnt = c.execute("SELECT COUNT(*) FROM notebook_catalog WHERE is_master=1 AND is_active=1").fetchone()[0]
    masters_priv = c.execute("SELECT COUNT(*) FROM notebook_catalog WHERE is_master=1 AND is_active=1 AND is_public=0").fetchone()[0]
    clones_total = c.execute("SELECT COUNT(*) FROM notebook_catalog WHERE is_master=0 AND is_active=1").fetchone()[0]
    clones_active = c.execute("SELECT COUNT(*) FROM notebook_catalog WHERE is_master=0 AND is_active=1 AND status='active'").fetchone()[0]
    clones_needs_sync = c.execute("SELECT COUNT(*) FROM notebook_catalog WHERE is_master=0 AND is_active=1 AND status='needs_sync'").fetchone()[0]
    clones_pub = c.execute("SELECT COUNT(*) FROM notebook_catalog WHERE is_master=0 AND is_active=1 AND is_public=1").fetchone()[0]
    dup_uuids = c.execute("SELECT COUNT(*) FROM (SELECT id FROM notebook_catalog WHERE is_active=1 GROUP BY id HAVING COUNT(*)>1)").fetchone()[0]

    print(f"  Masters active: {masters_cnt}/24 (private={masters_priv}/24)")
    print(f"  Live Clones in DB: {clones_total} total (active={clones_active}, needs_sync={clones_needs_sync}, public={clones_pub})")
    print(f"  Duplicate active UUIDs: {dup_uuids}")
    assert masters_cnt == 24 and masters_priv == 24
    assert clones_pub == 0 and dup_uuids == 0
    prod_conn.close()

    # Build isolated temporary DB copy for all write/simulation tests
    tmp_dir = tempfile.mkdtemp(prefix="ot_rollover_test_")
    tmp_db = os.path.join(tmp_dir, "test.db")
    shutil.copy2("/home/ubuntu/openturath-backend/prod/openturath_prod.db", tmp_db)

    try:
        conn = sqlite3.connect(tmp_db, timeout=15.0)
        conn.row_factory = sqlite3.Row

        # Pick 02_HADITS (has 1 Master + 13 active private Clones #01..#13)
        hadits_rows = conn.execute(
            "SELECT id, is_master, clone_index, status FROM notebook_catalog WHERE entity='02_HADITS' AND is_active=1 AND status='active' ORDER BY is_master DESC, clone_index ASC"
        ).fetchall()
        master_id = hadits_rows[0]["id"]
        clone1_id = hadits_rows[1]["id"]
        clone2_id = hadits_rows[2]["id"]
        clone3_id = hadits_rows[3]["id"]
        assert hadits_rows[0]["is_master"] == 1 and hadits_rows[1]["clone_index"] == 1 and hadits_rows[3]["clone_index"] == 3

        print("\n======================================================================")
        print("2. TEST (a) & (b): ATOMIC SPILLOVER 1800/1995 + VIP MASTER RESERVE + RACE LOCK")
        print("======================================================================")
        # Set Master to 1799 viewers, Clone #01 to 0
        conn.execute("UPDATE notebook_catalog SET current_viewers = 1799, status = 'active' WHERE id = ?", (master_id,))
        conn.execute("UPDATE notebook_catalog SET current_viewers = 0, status = 'active' WHERE id IN (?, ?, ?)", (clone1_id, clone2_id, clone3_id))
        conn.commit()

        # Regular user #1,800 -> MUST get Master (current_viewers becomes 1800)
        a1800 = reserve_seat_atomic(conn, "u_reg_1800", "reg1800@example.com", "02_HADITS", "hadits", is_vip=False)
        print(f"  [Regular #1800] -> notebook={a1800['notebook_id'][:8]} is_master={a1800['is_master']} clone_index={a1800['clone_index']}")
        assert a1800["notebook_id"] == master_id and a1800["is_master"] is True

        # Regular user #1,801 -> MUST spill over to Clone #01!
        a1801 = reserve_seat_atomic(conn, "u_reg_1801", "reg1801@example.com", "02_HADITS", "hadits", is_vip=False)
        print(f"  [Regular #1801] -> notebook={a1801['notebook_id'][:8]} is_master={a1801['is_master']} clone_index={a1801['clone_index']}")
        assert a1801["notebook_id"] == clone1_id and a1801["is_master"] is False and a1801["clone_index"] == 1

        # VIP user when Master is at 1,800 -> MUST still get Master (uses 195-seat VIP reserve!)
        avip = reserve_seat_atomic(conn, "u_vip_1801", "vip1801@example.com", "02_HADITS", "hadits", is_vip=True)
        print(f"  [VIP at Master=1800] -> notebook={avip['notebook_id'][:8]} is_master={avip['is_master']} clone_index={avip['clone_index']}")
        assert avip["notebook_id"] == master_id and avip["is_master"] is True

        # VIP user when Master reaches 1,995 -> smoothly spills over to Clone #01!
        conn.execute("UPDATE notebook_catalog SET current_viewers = 1995 WHERE id = ?", (master_id,))
        conn.commit()
        avip_spill = reserve_seat_atomic(conn, "u_vip_1996", "vip1996@example.com", "02_HADITS", "hadits", is_vip=True)
        print(f"  [VIP at Master=1995] -> notebook={avip_spill['notebook_id'][:8]} is_master={avip_spill['is_master']} clone_index={avip_spill['clone_index']}")
        assert avip_spill["notebook_id"] == clone1_id and avip_spill["clone_index"] == 1

        # Concurrency Race Test: Master at 1795, 20 concurrent threads reserve simultaneously
        conn.execute("UPDATE notebook_catalog SET current_viewers = 1795 WHERE id = ?", (master_id,))
        conn.execute("UPDATE notebook_catalog SET current_viewers = 0 WHERE id = ?", (clone1_id,))
        conn.commit()

        def _worker_reserve(idx: int):
            wconn = sqlite3.connect(tmp_db, timeout=15.0)
            wconn.row_factory = sqlite3.Row
            try:
                return reserve_seat_atomic(wconn, f"u_race_{idx}", f"race{idx}@example.com", "02_HADITS", "hadits", is_vip=False)
            finally:
                wconn.close()

        with concurrent.futures.ThreadPoolExecutor(max_workers=20) as ex:
            race_res = list(ex.map(_worker_reserve, range(20)))
        on_master = sum(1 for x in race_res if x["notebook_id"] == master_id)
        on_clone1 = sum(1 for x in race_res if x["notebook_id"] == clone1_id)
        m_occ = conn.execute("SELECT current_viewers FROM notebook_catalog WHERE id = ?", (master_id,)).fetchone()[0]
        c1_occ = conn.execute("SELECT current_viewers FROM notebook_catalog WHERE id = ?", (clone1_id,)).fetchone()[0]
        print(f"  [20-Thread Race at Master=1795] on_master={on_master}, on_clone1={on_clone1}, db_master={m_occ}, db_clone1={c1_occ}")
        assert on_master == 5 and on_clone1 == 15 and m_occ == 1800 and c1_occ == 15

        print("\n======================================================================")
        print("3. TEST (c): HTTP 429 ANTI-DOMINO vs CAPACITY FULL RELOCATION & RECOVERY")
        print("======================================================================")
        # Verify verified_sharing.classify_provider_exception & seat_allocator.classify_sharing_error
        for msg in [
            "HTTP 429 Too Many Requests",
            "Rate limit exceeded, try again later",
            "8 RESOURCE_EXHAUSTED: Quota exceeded.",
            "Service temporarily unavailable",
        ]:
            code_vs, _ = vs.classify_provider_exception(RuntimeError(msg))
            code_sa, _ = classify_sharing_error({"error": msg})
            assert code_vs == "rate_limited" and code_sa == "rate_limited", (msg, code_vs, code_sa)
        print("  [HTTP 429 / Rate Limit / Quota Exceeded] -> ALL classified as 'rate_limited' (NEVER 'capacity_full'!)")

        # Verify adapter CapacityFullError -> 'capacity_full'
        code_cap, obs_cap = vs.classify_provider_exception(vs.CapacityFullError("Hard viewer capacity reached", observed_viewers=1992))
        assert code_cap == "capacity_full" and obs_cap == 1992
        print(f"  [Observed 1992 viewers] -> classified as '{code_cap}' (observed={obs_cap})")

        # Simulate HTTP 429 on Clone #01 inside reaper_worker.process_provisioning_outbox -> Clone #01 MUST stay 'active'!
        orig_call = rw._call_adapter
        rw._call_adapter = lambda payload, timeout=75: (1, {"code": "rate_limited", "error": "HTTP 429 Too Many Requests"}, "429 Too Many Requests")
        try:
            conn.execute("UPDATE provisioning_outbox SET status='completed'")
            conn.execute(
                "INSERT INTO provisioning_outbox (id, user_id, email, notebook_id, entity, desired, attempts, status, created_at_utc, updated_at_utc) VALUES ('ob_429_test', 'u_reg_1801', 'reg1801@example.com', ?, '02_HADITS', 1, 0, 'pending', ?, ?)",
                (clone1_id, datetime.datetime.now(datetime.timezone.utc).isoformat(), datetime.datetime.now(datetime.timezone.utc).isoformat()),
            )
            conn.commit()
            rw.process_provisioning_outbox(conn, session_healthy=True)
            c1_st = conn.execute("SELECT status FROM notebook_catalog WHERE id = ?", (clone1_id,)).fetchone()[0]
            ob_row = dict(conn.execute("SELECT status, last_error, next_retry_at_utc FROM provisioning_outbox WHERE id = 'ob_429_test'").fetchone())
            print(f"  [Sim 429 in Outbox Worker] clone1_status={c1_st} (MUST be 'active'), outbox={ob_row}")
            assert c1_st == "active"
            assert ob_row["status"] == "retry" and ob_row["last_error"] == "rate_limited" and ob_row["next_retry_at_utc"] is not None
        finally:
            rw._call_adapter = orig_call

        # Simulate REAL capacity_full on Clone #01 -> marks Clone #01 'draining' & relocates user to Clone #02 without seat leak!
        conn.execute("UPDATE notebook_catalog SET current_viewers = 1995, status = 'active' WHERE id = ?", (clone1_id,))
        conn.execute("UPDATE notebook_catalog SET current_viewers = 0, status = 'active' WHERE id = ?", (clone2_id,))
        conn.commit()
        reloc = relocate_on_capacity_full(
            conn, "u_reg_1801", "reg1801@example.com", "02_HADITS", "hadits",
            full_notebook_id=clone1_id, is_vip=False, observed_viewers=1994, old_outbox_id="ob_429_test",
        )
        c1_after = dict(conn.execute("SELECT status, current_viewers FROM notebook_catalog WHERE id = ?", (clone1_id,)).fetchone())
        c2_after = dict(conn.execute("SELECT status, current_viewers FROM notebook_catalog WHERE id = ?", (clone2_id,)).fetchone())
        print(f"  [Sim capacity_full] relocated_to={reloc['notebook_id'][:8]} (clone #{reloc['clone_index']}), clone1={c1_after}, clone2={c2_after}")
        assert reloc["notebook_id"] == clone2_id and c1_after["status"] == "draining" and c2_after["current_viewers"] == 1

        # Draining Recovery Reconciliation: observed viewers drops to 1850 (< 1900, private) -> restored to 'active'!
        rec_st = reconcile_draining_notebook_result(conn, clone1_id, is_public=False, observed_viewers=1850)
        print(f"  [Draining Recovery at 1850 viewers] clone1 restored status={rec_st}")
        assert rec_st == "active"

        print("\n======================================================================")
        print("4. TEST (d) & (e): POST /api/getAgentUrl (200/202/403 + STICKY CLONE) & REAPER")
        print("======================================================================")
        # Create an active paid hadits user assigned to Clone #03 (sticky!)
        now_dt = datetime.datetime.now(datetime.timezone.utc)
        exp_iso = (now_dt + datetime.timedelta(days=30)).isoformat()
        now_iso = now_dt.isoformat()
        conn.execute("INSERT INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc) VALUES ('u_sticky_c3', 'sticky-c3@example.com', 'Sticky', 'subscriber', 0, 'tholib_1m', ?, ?, ?)", (exp_iso, now_iso, now_iso))
        conn.execute("INSERT INTO access_grants (id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc) VALUES ('g_sticky_c3', 'u_sticky_c3', 'hadits', 'payment', 'OT-STICKY-C3', ?, ?, 1, ?, ?)", (now_iso, exp_iso, now_iso, now_iso))
        conn.execute("INSERT INTO seat_assignments (id, user_id, email, entity, scope, notebook_id, status, revision, history_json, verified_at_utc, created_at_utc, updated_at_utc) VALUES ('sa_sticky_c3', 'u_sticky_c3', 'sticky-c3@example.com', '02_HADITS', 'hadits', ?, 'provisioning', 1, ?, NULL, ?, ?)", (clone3_id, json.dumps([clone3_id]), now_iso, now_iso))
        conn.execute("INSERT INTO provisioning_outbox (id, user_id, email, notebook_id, entity, desired, attempts, status, created_at_utc, updated_at_utc) VALUES ('ob_sticky_c3', 'u_sticky_c3', 'sticky-c3@example.com', ?, '02_HADITS', 1, 0, 'pending', ?, ?)", (clone3_id, now_iso, now_iso))
        conn.commit()

        def _test_get_db():
            tc = sqlite3.connect(tmp_db, timeout=15.0, check_same_thread=False)
            tc.row_factory = sqlite3.Row
            try:
                yield tc
            finally:
                tc.close()

        pm.app.dependency_overrides[pm.get_db] = _test_get_db
        try:
            client = TestClient(pm.app)

            # d1. While outbox job is pending -> HTTP 202 {"result": {"status": "provisioning", "reason": "access_provisioning"}}
            r202 = client.post("/api/getAgentUrl", json={"agentId": "hadits", "email": "sticky-c3@example.com"}, headers={"X-Forwarded-For": "198.51.100.210"})
            print(f"  [getAgentUrl pending] -> HTTP {r202.status_code}: {r202.json()['result']}")
            assert r202.status_code == 202
            assert r202.json()["result"]["status"] == "provisioning"
            assert r202.json()["result"]["reason"] == "access_provisioning"

            # Mark verified on Clone #03 -> HTTP 200 sticky Clone #03 URL!
            mark_seat_verified(conn, "u_sticky_c3", "sticky-c3@example.com", "02_HADITS", clone3_id, observed_viewers=42, outbox_id="ob_sticky_c3")
            r200 = client.post("/api/getAgentUrl", json={"agentId": "hadits", "email": "sticky-c3@example.com"}, headers={"X-Forwarded-For": "198.51.100.210"})
            print(f"  [getAgentUrl sticky Clone #03] -> HTTP {r200.status_code}: {r200.json()['result']}")
            assert r200.status_code == 200
            assert r200.json()["result"]["status"] == "ready"
            assert clone3_id in r200.json()["result"]["url"]
            assert r200.json()["result"]["is_clone"] is True and r200.json()["result"]["clone_index"] == 3

            # d2. Unauthorized module (fiqh_tahawwulat_muhaqqiq) -> HTTP 403 permission-denied + entitlement_required
            r403 = client.post("/api/getAgentUrl", json={"agentId": "fiqh_tahawwulat_muhaqqiq", "email": "sticky-c3@example.com"}, headers={"X-Forwarded-For": "198.51.100.210"})
            print(f"  [getAgentUrl no access] -> HTTP {r403.status_code}: {r403.json()['detail']['error']}")
            assert r403.status_code == 403
            assert r403.json()["detail"]["error"]["code"] == "permission-denied"
            assert r403.json()["detail"]["error"]["reason"] == "entitlement_required"

            # d3. Forged Bearer token MUST still be rejected 403 invalid_credential!
            r_forged = client.post("/api/getAgentUrl", json={"agentId": "hadits", "email": "sticky-c3@example.com"}, headers={"Authorization": "Bearer forged_invalid_token_1234567890", "X-Forwarded-For": "198.51.100.210"})
            print(f"  [getAgentUrl forged Bearer] -> HTTP {r_forged.status_code}: {r_forged.json()['detail']['error']['code']}")
            assert r_forged.status_code == 403 and r_forged.json()["detail"]["error"]["code"] == "invalid_credential"
        finally:
            pm.app.dependency_overrides.clear()

        # e. Granular Reaper across Clone #03: collect assigned clone & decrement occupied ONLY after verified removal
        assigned_for_hadits = rw._collect_assigned_notebooks_for_scope(conn.cursor(), "sticky-c3@example.com", "hadits")
        assert clone3_id in assigned_for_hadits
        mark_seat_revoked(conn, "sticky-c3@example.com", clone3_id, observed_viewers=41)
        c3_occ = conn.execute("SELECT current_viewers FROM notebook_catalog WHERE id = ?", (clone3_id,)).fetchone()[0]
        sa_st = conn.execute("SELECT status FROM seat_assignments WHERE id = 'sa_sticky_c3'").fetchone()[0]
        print(f"  [Reaper Clone #03 revoke] clone3_in_targets={clone3_id in assigned_for_hadits}, new_viewers={c3_occ}, seat_status={sa_st}")
        assert c3_occ == 41 and sa_st == "revoked"
        conn.close()
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)
        rl = sqlite3.connect("/dev/shm/openturath_ratelimit.db")
        rl.execute("DELETE FROM rate_hits WHERE bucket LIKE '%198.51.100.%' OR bucket LIKE '%@example.com'")
        rl.commit()
        rl.close()

    print("\n======================================================================")
    print("5. LIVE HTTPS CHECK: https://maktabah.openturath.id/api/getAgentUrl")
    print("======================================================================")
    with httpx.Client(timeout=15.0, headers={"User-Agent": "OpenTurath-Audit/2.0"}) as cli:
        # Desktop WebView compat for verified active user furkanturanfurkanturan@gmail.com
        r_live = cli.post("https://maktabah.openturath.id/api/getAgentUrl", json={"agentId": "fiqh_tahawwulat_muhaqqiq", "email": "furkanturanfurkanturan@gmail.com"})
        print(f"  [Live HTTPS Desktop WebView compat] HTTP {r_live.status_code}: {r_live.json()}")
        assert r_live.status_code == 200 and r_live.json()["result"]["status"] == "ready"

        # Non-entitled user -> HTTP 403 entitlement_required
        r_deny = cli.post("https://maktabah.openturath.id/api/getAgentUrl", json={"agentId": "fiqh_tahawwulat_muhaqqiq", "email": "nonexistent-user-audit@example.com"})
        print(f"  [Live HTTPS Non-entitled] HTTP {r_deny.status_code}: {r_deny.json()}")
        assert r_deny.status_code == 403 and r_deny.json()["detail"]["error"]["reason"] == "entitlement_required"

        # Forged Bearer -> HTTP 403 invalid_credential
        r_bad = cli.post("https://maktabah.openturath.id/api/getAgentUrl", json={"agentId": "hadits", "email": "furkanturanfurkanturan@gmail.com"}, headers={"Authorization": "Bearer forged_token_12345678901234567890"})
        print(f"  [Live HTTPS Forged Bearer] HTTP {r_bad.status_code}: {r_bad.json()}")
        assert r_bad.status_code == 403 and r_bad.json()["detail"]["error"]["code"] == "invalid_credential"

    print("\nALL ROLLOVER 20,000-USER TESTS PASSED 100%!")


if __name__ == "__main__":
    main()
