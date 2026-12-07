"""Comprehensive forensic regression tests for OpenTurath VPS backend (backend/prod)."""
from __future__ import annotations

import datetime
import json
import os
import sqlite3
import sys
import tempfile
from pathlib import Path
from unittest import mock

import pytest
from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))


@pytest.fixture()
def isolated_env(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    db_path = tmp_path / "test_openturath.db"
    rl_path = tmp_path / "test_ratelimit.db"
    manifest_path = tmp_path / "update_manifest.json"
    priv_pem_path = tmp_path / "ed25519_private.pem"
    pub_b64_path = tmp_path / "ed25519_public.b64"

    monkeypatch.setenv("OT_DB_PATH", str(db_path))
    monkeypatch.setenv("OT_RATELIMIT_DB_PATH", str(rl_path))
    monkeypatch.setenv("OT_UPDATE_MANIFEST_PATH", str(manifest_path))
    monkeypatch.setenv("OT_ED25519_PRIVATE_KEY_PATH", str(priv_pem_path))
    monkeypatch.setenv("OT_ED25519_PUBLIC_KEY_PATH", str(pub_b64_path))
    monkeypatch.setenv("OT_DYNAMIC_CONFIG_DIR", str(BACKEND_DIR / "prod" / "dynamic_config"))
    monkeypatch.delenv("OT_STRICT_BEARER", raising=False)

    # Generate Ed25519 keypair in tmp_path before loading modules
    from prod.ed25519_utils import generate_keypair_bytes

    priv_pem, pub_b64 = generate_keypair_bytes()
    priv_pem_path.write_bytes(priv_pem)
    pub_b64_path.write_text(pub_b64 + "\n", encoding="utf-8")

    manifest_path.write_text(
        json.dumps(
            {
                "latest_version": "2.0.0",
                "latest_version_code": 94,
                "min_supported_version_code": 90,
                "apk_url": "https://openturath.id/OpenTurath_AI_Android.apk",
                "sha256": "a" * 64,
                "release_notes": "Test",
                "platforms": {},
            }
        ),
        encoding="utf-8",
    )

    schema_sql = (BACKEND_DIR / "prod" / "schema.sql").read_text(encoding="utf-8")
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    conn.executescript(schema_sql)

    # Seed 24 Master Notebooks cleanly so seat_allocator / scope queries work
    from prod.constants import OFFICIAL_24_MASTERS, invalidate_vip_cache
    from prod.fulfillment import ensure_runtime_schema

    ensure_runtime_schema(conn)
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    for ent, meta in OFFICIAL_24_MASTERS.items():
        conn.execute(
            """
            INSERT OR IGNORE INTO notebook_catalog (
                id, title, entity, scope, is_master, max_capacity, current_viewers, is_active, clone_index, status, is_public
            ) VALUES (?, ?, ?, ?, 1, 2000, 0, 1, 0, 'active', 0)
            """,
            (meta["id"], meta["title"], ent, meta["scope"]),
        )
    conn.commit()
    conn.close()

    # Reload constants/security/main module globals to pick up env paths
    import importlib
    import prod.constants as constants_mod
    import prod.security as security_mod
    import prod.fulfillment as fulfillment_mod
    import prod.main as main_mod

    importlib.reload(constants_mod)
    importlib.reload(security_mod)
    importlib.reload(fulfillment_mod)
    importlib.reload(main_mod)
    invalidate_vip_cache()
    security_mod._rl_initialized = False

    yield {
        "db_path": str(db_path),
        "pub_b64": pub_b64,
        "client": TestClient(main_mod.app),
        "main": main_mod,
        "constants": constants_mod,
        "security": security_mod,
        "fulfillment": fulfillment_mod,
    }


def _seed_paid_victim(db_path: str, uid: str = "victim_uid_123", email: str = "victim@gmail.com", scope: str = "fiqh_syafii"):
    now_dt = datetime.datetime.now(datetime.timezone.utc)
    exp_iso = (now_dt + datetime.timedelta(days=30)).isoformat()
    now_iso = now_dt.isoformat()
    conn = sqlite3.connect(db_path)
    conn.execute(
        "INSERT INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc) VALUES (?, ?, 'Victim', 'subscriber', 0, 'tholib_1m', ?, ?, ?)",
        (uid, email, exp_iso, now_iso, now_iso),
    )
    conn.execute(
        "INSERT INTO access_grants (id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc) VALUES (?, ?, ?, 'payment', 'OT-VICTIM-1', ?, ?, 1, ?, ?)",
        ("grant_OT-VICTIM-1", uid, scope, now_iso, exp_iso, now_iso, now_iso),
    )
    conn.commit()
    conn.close()


def _create_vps_session(db_path: str, uid: str, email: str, token: str = "valid_session_token_over_20_chars_123"):
    import hashlib
    now_dt = datetime.datetime.now(datetime.timezone.utc)
    exp_iso = (now_dt + datetime.timedelta(days=30)).isoformat()
    conn = sqlite3.connect(db_path)
    conn.execute(
        "INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc) VALUES (?, ?, 'Test', 'user', 0, 'none', ?, ?)",
        (uid, email, now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.execute(
        "INSERT OR REPLACE INTO user_sessions (token_hash, user_id, email, expires_at_utc, created_at_utc) VALUES (?, ?, ?, ?, ?)",
        (hashlib.sha256(token.encode()).hexdigest(), uid, email, exp_iso, now_dt.isoformat()),
    )
    conn.commit()
    conn.close()
    return token


def test_sec01_no_uid_inheritance_from_pending_orders_or_compat(isolated_env):
    db_path = isolated_env["db_path"]
    client: TestClient = isolated_env["client"]
    fulfillment = isolated_env["fulfillment"]

    _seed_paid_victim(db_path, uid="victim_uid_999", email="victim@gmail.com", scope="fiqh_syafii")

    # Simulate legacy tampered pending order pointing attacker email -> victim_uid_999
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    conn = sqlite3.connect(db_path)
    conn.execute(
        """
        INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, created_at_utc, updated_at_utc)
        VALUES ('OT-POISON', 'victim_uid_999', 'Attacker', 'attacker@gmail.com', 'fiqh_syafii', 'tholib_1m', 49000, 'pending', 'app', 'midtrans', ?, ?)
        """,
        (now_iso, now_iso),
    )
    conn.commit()

    # 1. get_user_identifiers MUST NOT return victim_uid_999 from pending order
    conn.row_factory = sqlite3.Row
    ids = fulfillment.get_user_identifiers("attacker@gmail.com", conn)
    assert "victim_uid_999" not in ids
    conn.close()

    # 2. Compat getAgentUrl passing victim uid in body MUST return 403 entitlement_required
    resp = client.post(
        "/api/getAgentUrl",
        json={"data": {"agentId": "fiqh_syafii", "email": "attacker@gmail.com", "uid": "victim_uid_999"}},
    )
    assert resp.status_code == 403
    assert resp.json()["detail"]["error"]["reason"] == "entitlement_required"

    # 3. Compat getAgentUrl passing a VIP uid MUST NOT grant VIP
    conn = sqlite3.connect(db_path)
    conn.execute(
        "INSERT INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc) VALUES ('vip_uid_master', 'hus180402@gmail.com', 'Owner', 'vip', 1, 'vip_permanent', ?, ?)",
        (now_iso, now_iso),
    )
    conn.commit()
    conn.close()
    resp_vip = client.post(
        "/api/getAgentUrl",
        json={"data": {"agentId": "fiqh_tahawwulat_muhaqqiq", "email": "attacker@gmail.com", "uid": "vip_uid_master"}},
    )
    assert resp_vip.status_code == 403


def test_sec02_and_sec12_profile_membership_strict_bearer_and_logout(isolated_env, monkeypatch: pytest.MonkeyPatch):
    db_path = isolated_env["db_path"]
    client: TestClient = isolated_env["client"]

    # Profile and membership-summary are ALWAYS closed without Bearer token
    assert client.get("/api/v1/user/profile?email=anyone@gmail.com").status_code == 401
    assert client.post("/api/v1/public/membership-summary", json={"email": "anyone@gmail.com"}).status_code == 401
    assert client.post("/api/v1/agent/url", json={"agent_id": "fiqh_syafii"}).status_code == 401

    token = _create_vps_session(db_path, "u_real_1", "realuser@gmail.com")
    # Valid token can fetch own profile
    prof = client.get("/api/v1/user/profile", headers={"Authorization": f"Bearer {token}"})
    assert prof.status_code == 200
    assert prof.json()["email"] == "realuser@gmail.com"

    # Logout revokes session immediately (SEC-12)
    out = client.post("/api/v1/auth/logout", headers={"Authorization": f"Bearer {token}"})
    assert out.status_code == 200
    assert client.get("/api/v1/user/profile", headers={"Authorization": f"Bearer {token}"}).status_code == 401

    # Strict bearer enforcement past sunset returns 426 on compat getAgentUrl and 401 on user-status
    monkeypatch.setenv("OT_STRICT_BEARER", "1")
    r_compat = client.post("/api/getAgentUrl", json={"data": {"agentId": "fiqh_syafii", "email": "realuser@gmail.com"}})
    assert r_compat.status_code == 426
    assert r_compat.json()["detail"]["error"]["code"] == "app_update_required"
    assert client.get("/api/user-status?email=realuser@gmail.com").status_code == 401


def test_sec03_google_jwt_aud_and_email_verified_enforced(isolated_env, monkeypatch: pytest.MonkeyPatch):
    security = isolated_env["security"]
    monkeypatch.setattr(security.jwt, "get_unverified_header", lambda _: {"alg": "RS256", "kid": "k1"})
    monkeypatch.setattr(security, "_get_google_jwks_keys", lambda force_refresh=False: {"k1": "dummy_pub"})

    # 1. Verify jwt.decode is called WITHOUT verify_aud=False (i.e. audience list passed explicitly)
    captured_kwargs = {}

    def fake_decode(token, **kwargs):
        captured_kwargs.update(kwargs)
        if kwargs.get("options", {}).get("verify_signature") is False:
            return {"iss": "https://accounts.google.com"}
        return {"sub": "sub1", "email": "u@gmail.com", "email_verified": False, "name": "U"}

    monkeypatch.setattr(security.jwt, "decode", fake_decode)
    with pytest.raises(ValueError, match="email not verified"):
        security.verify_firebase_or_google_jwt("a.b.c")

    assert captured_kwargs.get("options", {}).get("verify_aud") is not False
    assert isinstance(captured_kwargs.get("audience"), list) and len(captured_kwargs["audience"]) >= 3
    assert captured_kwargs.get("leeway") == 60


def test_sec04_sec05_debt02_voucher_atomic_zero_day_and_no_all_substring(isolated_env):
    db_path = isolated_env["db_path"]
    client: TestClient = isolated_env["client"]
    now_dt = datetime.datetime.now(datetime.timezone.utc)
    future_iso = (now_dt + datetime.timedelta(days=30)).isoformat()

    conn = sqlite3.connect(db_path)
    # 0-day trial voucher (must yield 10 minutes, NOT 7 days!)
    conn.execute(
        "INSERT INTO redeem_codes (code, promo_family, duration_days, duration_minutes, entitlement_scope, max_uses, current_uses, is_active, expires_at_utc) VALUES ('COBA10M', 'trial_10m', 0, 10, 'all_access', 1, 0, 1, ?)",
        (future_iso,),
    )
    # Voucher containing 'ALL' without entitlement_scope MUST NOT become all_access (DEBT-02)
    conn.execute(
        "INSERT INTO redeem_codes (code, promo_family, duration_days, duration_minutes, entitlement_scope, max_uses, current_uses, is_active, expires_at_utc) VALUES ('WALLET', 'promo', 7, 0, NULL, 5, 0, 1, ?)",
        (future_iso,),
    )
    conn.commit()
    conn.close()

    tok1 = _create_vps_session(db_path, "u1", "user1@gmail.com", "tok1_" + "x" * 25)
    tok2 = _create_vps_session(db_path, "u2", "user2@gmail.com", "tok2_" + "y" * 25)

    # Redeem 0-day trial via /api/v1/voucher/redeem (SEC-05 path)
    r1 = client.post(
        "/api/v1/voucher/redeem",
        headers={"Authorization": f"Bearer {tok1}"},
        json={"code": "COBA10M", "device_id": "dev-1"},
    )
    assert r1.status_code == 200
    body1 = r1.json()
    assert body1["durationDays"] == 0
    assert body1["durationMinutes"] == 10
    assert "10 Menit" in body1["serviceTitle"]

    # Second user exceeds max_uses=1 -> quota rejected atomically (SEC-04)
    r2 = client.post(
        "/api/v1/voucher/redeem",
        headers={"Authorization": f"Bearer {tok2}"},
        json={"code": "COBA10M", "device_id": "dev-2"},
    )
    assert r2.status_code == 400
    assert r2.json()["detail"]["error"]["code"] == "quota"

    # Substring 'ALL' in WALLET without entitlement_scope is rejected 500 misconfigured, NEVER grants all_access
    r3 = client.post(
        "/api/v1/voucher/redeem",
        headers={"Authorization": f"Bearer {tok2}"},
        json={"code": "WALLET"},
    )
    assert r3.status_code == 500


def test_refund_enqueues_revocation_and_fulfillment_idempotent(isolated_env):
    db_path = isolated_env["db_path"]
    fulfillment = isolated_env["fulfillment"]
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()

    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    conn.execute(
        "INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, created_at_utc, updated_at_utc) VALUES ('OT-PAY-1', 'u_pay_1', 'Santri', 'santri@gmail.com', 'fiqh_syafii', 'tholib_1m', 99000, 'pending', 'app', 'midtrans', ?, ?)",
        (now_iso, now_iso),
    )
    conn.commit()

    # 1. Underpaid rejected
    with pytest.raises(ValueError, match="amount_mismatch"):
        fulfillment.fulfill_paid_order_atomic(conn, "OT-PAY-1", 1000, "tx-bad", "qris", "sig", {})

    # 2. Exact payment succeeds
    res1 = fulfillment.fulfill_paid_order_atomic(conn, "OT-PAY-1", 99000, "tx-good-1", "qris", "sig", {}, on_notify=lambda _: None)
    assert res1["status"] == "SUCCESS"
    assert res1["already_processed"] is False

    # 3. Duplicate delivery is idempotent
    res2 = fulfillment.fulfill_paid_order_atomic(conn, "OT-PAY-1", 99000, "tx-good-1", "qris", "sig", {}, on_notify=lambda _: None)
    assert res2["status"] == "ALREADY_PROCESSED"
    assert res2["already_processed"] is True

    # 4. Refund deactivates grant and enqueues desired=0 outbox revocation
    conn.execute("UPDATE access_grants SET is_active = 0 WHERE id = 'grant_OT-PAY-1'")
    queued = fulfillment.enqueue_refund_revocations_atomic(
        conn, "OT-PAY-1", "santri@gmail.com", "u_pay_1", "fiqh_syafii", in_existing_tx=True
    )
    conn.commit()
    assert queued >= 1
    rev_rows = conn.execute("SELECT desired, last_error FROM provisioning_outbox WHERE id LIKE 'refund_OT-PAY-1_%'").fetchall()
    assert rev_rows and all(r["desired"] == 0 and r["last_error"] == "order_refunded" for r in rev_rows)
    conn.close()


def test_outbox_worker_atomic_claim_priority_and_lease_recovery(isolated_env):
    db_path = isolated_env["db_path"]
    from prod import outbox_worker

    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    now_dt = datetime.datetime.now(datetime.timezone.utc)
    stale_iso = (now_dt - datetime.timedelta(minutes=15)).isoformat()
    now_iso = now_dt.isoformat()
    conn.execute(
        "INSERT INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc) VALUES ('u_ob', 'ob@gmail.com', 'OB', 'subscriber', 0, 'tholib_1m', ?, ?)",
        (now_iso, now_iso),
    )
    # Seed desired=0 older revoke, desired=1 buyer share, and a stuck 15-min processing lease
    conn.execute(
        "INSERT INTO provisioning_outbox (id, user_id, email, notebook_id, entity, desired, attempts, status, created_at_utc, updated_at_utc) VALUES ('job_rev', 'u_ob', 'ob@gmail.com', '565630db-d4cb-4070-af38-e8cb81d688ea', '01_FIKIH_SYAFII', 0, 0, 'pending', ?, ?)",
        (stale_iso, stale_iso),
    )
    conn.execute(
        "INSERT INTO provisioning_outbox (id, user_id, email, notebook_id, entity, desired, attempts, status, created_at_utc, updated_at_utc) VALUES ('job_buy', 'u_ob', 'ob@gmail.com', '20b333d1-43eb-4ddb-a776-90473931929b', '02_HADITS', 1, 0, 'pending', ?, ?)",
        (now_iso, now_iso),
    )
    conn.execute(
        "INSERT INTO provisioning_outbox (id, user_id, email, notebook_id, entity, desired, attempts, status, claimed_by, claimed_at_utc, created_at_utc, updated_at_utc) VALUES ('job_stuck', 'u_ob', 'ob@gmail.com', 'deb27ada-e19b-4a1b-b87e-820f3049d401', '03_USHUL_FIKIH', 1, 1, 'processing', 'dead_worker', ?, ?, ?)",
        (stale_iso, stale_iso, stale_iso),
    )
    conn.commit()

    # Recover stale lease
    recovered = outbox_worker.recover_expired_leases(conn, lease_minutes=10)
    assert recovered == 1

    # Priority claim: desired=1 MUST be claimed before desired=0
    first = outbox_worker.claim_next_outbox_job(conn, "worker-A")
    assert first is not None and first["desired"] == 1
    second = outbox_worker.claim_next_outbox_job(conn, "worker-B")
    assert second is not None and second["id"] != first["id"] and second["desired"] == 1
    third = outbox_worker.claim_next_outbox_job(conn, "worker-A")
    assert third is not None and third["id"] == "job_rev"
    assert outbox_worker.claim_next_outbox_job(conn, "worker-B") is None
    conn.close()


def test_ed25519_signed_manifest_bundle_ux01_ui02_and_vip_hus180402(isolated_env):
    client: TestClient = isolated_env["client"]
    pub_b64 = isolated_env["pub_b64"]
    constants = isolated_env["constants"]
    from prod.ed25519_utils import verify_payload_envelope

    # 1. Signed update manifest verifies cleanly and rejects tampering (SEC-07)
    man = client.get("/api/v1/config/update").json()
    assert verify_payload_envelope(man, pub_b64) is True
    tampered = dict(man)
    tampered["apk_url"] = "https://evil.example/app.apk"
    assert verify_payload_envelope(tampered, pub_b64) is False

    # 2. Signed dynamic config bundle + ETag 304
    b_resp = client.get("/api/v1/config/bundle")
    assert b_resp.status_code == 200
    bundle = b_resp.json()
    assert verify_payload_envelope(bundle, pub_b64) is True
    assert "app-chat-header" in bundle["skinCss"]
    etag = b_resp.headers["etag"]
    assert client.get("/api/v1/config/bundle", headers={"If-None-Match": etag}).status_code == 304

    # 3. UX-01 distinct titles & REL-11 hus180402 VIP sync & UI-02 monochrome payment-success
    assert constants.get_service_title("all_specialists") != constants.get_service_title("all_ai")
    assert "Tanpa Fikih Tahawwulat" in constants.get_service_title("all_specialists")
    assert "hus180402@gmail.com" in constants.STATIC_VIP_WHITELIST

    ps = client.get("/payment-success?order_id=OT-123")
    assert ps.status_code == 200
    assert "#10b981" not in ps.text and "#0f172a" not in ps.text
    assert "openturath://payment-success?order_id=OT-123" in ps.text
