"""Comprehensive tests for K.H. Hasyim Asy'ari (KHHA83) & Referral V1 system."""
from __future__ import annotations

import datetime
import hashlib
import importlib
import sqlite3
import sys
from pathlib import Path

from fastapi.testclient import TestClient
import pytest

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))


@pytest.fixture()
def isolated_env(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    db_path = tmp_path / "test_openturath_ref.db"
    rl_path = tmp_path / "test_ratelimit_ref.db"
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

    from prod.ed25519_utils import generate_keypair_bytes

    priv_pem, pub_b64 = generate_keypair_bytes()
    priv_pem_path.write_bytes(priv_pem)
    pub_b64_path.write_text(pub_b64 + "\n", encoding="utf-8")
    manifest_path.write_text('{"latest_version": "2.0.0", "latest_version_code": 94}', encoding="utf-8")

    schema_sql = (BACKEND_DIR / "prod" / "schema.sql").read_text(encoding="utf-8")
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    conn.executescript(schema_sql)

    from prod.constants import OFFICIAL_24_MASTERS, invalidate_vip_cache
    from prod.fulfillment import ensure_runtime_schema

    ensure_runtime_schema(conn)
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

    import prod.constants as constants_mod
    import prod.security as security_mod
    import prod.fulfillment as fulfillment_mod
    import prod.reaper_worker as reaper_mod
    import prod.owner_bot_vps as bot_mod
    import prod.main as main_mod

    importlib.reload(constants_mod)
    importlib.reload(security_mod)
    importlib.reload(fulfillment_mod)
    importlib.reload(reaper_mod)
    importlib.reload(bot_mod)
    importlib.reload(main_mod)
    invalidate_vip_cache()
    security_mod._rl_initialized = False

    yield {
        "db_path": str(db_path),
        "client": TestClient(main_mod.app),
        "main": main_mod,
        "constants": constants_mod,
        "fulfillment": fulfillment_mod,
        "reaper": reaper_mod,
        "bot": bot_mod,
    }


def _create_session(db_path: str, uid: str, email: str, token: str | None = None, *, is_vip: bool = False) -> str:
    tok = token or f"tok_{uid}_{email.replace('@', '_')}_valid_20_chars"
    now_dt = datetime.datetime.now(datetime.timezone.utc)
    exp_iso = (now_dt + datetime.timedelta(days=30)).isoformat()
    conn = sqlite3.connect(db_path)
    conn.execute(
        "INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc) VALUES (?, ?, ?, ?, ?, 'trial', ?, ?)",
        (uid, email.lower(), email.split("@")[0].title(), "vip" if is_vip else "user", 1 if is_vip else 0, now_dt.isoformat(), now_dt.isoformat()),
    )
    if is_vip:
        conn.execute(
            "INSERT OR IGNORE INTO vip_registry (email, name, kind, granted_by, notes, created_at_utc) VALUES (?, ?, 'VIP_PERMANENT', 'test', 'VIP', ?)",
            (email.lower(), email.split("@")[0], now_dt.isoformat()),
        )
    conn.execute(
        "INSERT OR REPLACE INTO user_sessions (token_hash, user_id, email, expires_at_utc, created_at_utc) VALUES (?, ?, ?, ?, ?)",
        (hashlib.sha256(tok.encode()).hexdigest(), uid, email.lower(), exp_iso, now_dt.isoformat()),
    )
    conn.commit()
    conn.close()
    return tok


def test_khha83_isolated_unlimited_permanent_and_vip_compatible(isolated_env):
    db_path = isolated_env["db_path"]
    client: TestClient = isolated_env["client"]
    constants = isolated_env["constants"]

    # 1. hasyim_asyari MUST NEVER leak into all_ai, all_specialists, or FREE_PUBLIC_NOTEBOOKS
    assert "hasyim_asyari" not in constants.FREE_PUBLIC_NOTEBOOKS
    all_ai_ids = {nid for _, nid in constants.get_share_notebooks_for_scope("all_ai")}
    assert "449141e2-a66f-4251-a350-e4904ef0d63d" not in all_ai_ids

    # 2. Seed all_ai subscriber & VIP user who HAVE NOT redeemed KHHA83 -> MUST NOT see or access it
    sub_tok = _create_session(db_path, "uid_all_ai", "subscriber@gmail.com")
    vip_tok = _create_session(db_path, "uid_vip", "vip@gmail.com", is_vip=True)
    now_dt = datetime.datetime.now(datetime.timezone.utc)
    conn = sqlite3.connect(db_path)
    conn.execute(
        "INSERT INTO access_grants (id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc) VALUES ('g_all_ai', 'uid_all_ai', 'all_ai', 'payment', 'OT-ALL-1', ?, ?, 1, ?, ?)",
        (now_dt.isoformat(), (now_dt + datetime.timedelta(days=30)).isoformat(), now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    conn.close()

    for tok in (sub_tok, vip_tok):
        st = client.get("/api/user-status", headers={"Authorization": f"Bearer {tok}"}).json()
        assert st["unlocked_private_agents"] == []
        res_open = client.post(
            "/api/getAgentUrl",
            headers={"Authorization": f"Bearer {tok}"},
            json={"agentId": "hasyim_asyari"},
        )
        assert res_open.status_code == 403

    # 3. Checkout for hasyim_asyari is strictly blocked
    co_priv = client.post(
        "/api/v1/payment/checkout",
        headers={"Authorization": f"Bearer {sub_tok}"},
        json={"agent_id": "hasyim_asyari", "plan": "tholib_1m"},
    )
    assert co_priv.status_code == 403

    # 4. Multiple santri on SAME physical deviceId + VIP user CAN all redeem KHHA83 (unlimited & permanent)
    shared_device = "pesantren_lab_pc_01"
    s1_tok = _create_session(db_path, "uid_s1", "santri1@gmail.com")
    s2_tok = _create_session(db_path, "uid_s2", "santri2@gmail.com")

    for email, tok in (("santri1@gmail.com", s1_tok), ("santri2@gmail.com", s2_tok), ("vip@gmail.com", vip_tok), ("subscriber@gmail.com", sub_tok)):
        r = client.post(
            "/api/redeem-code",
            headers={"Authorization": f"Bearer {tok}"},
            json={"code": "KHHA83", "email": email, "deviceId": shared_device},
        )
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["success"] is True
        assert body["permanent"] is True
        assert body["expiryIso"] is None
        assert body["provisioningReady"] is True
        assert len(body["unlocked_private_agents"]) == 1
        assert body["unlocked_private_agents"][0]["id"] == "hasyim_asyari"

        # Verify zero outbox jobs created & NotebookLM URL resolves immediately
        url_resp = client.post(
            "/api/getAgentUrl",
            headers={"Authorization": f"Bearer {tok}"},
            json={"agentId": "hasyim_asyari"},
        )
        assert url_resp.status_code == 200
        assert "449141e2-a66f-4251-a350-e4904ef0d63d" in url_resp.json()["url"]

    # 5. Same account redeeming KHHA83 twice is blocked politely
    dup = client.post(
        "/api/redeem-code",
        headers={"Authorization": f"Bearer {s1_tok}"},
        json={"code": "KHHA83", "email": "santri1@gmail.com", "deviceId": shared_device},
    )
    assert dup.status_code == 409

    # 6. Verify 0 outbox rows were generated for hasyim_asyari
    conn = sqlite3.connect(db_path)
    ob_cnt = conn.execute("SELECT COUNT(*) FROM provisioning_outbox").fetchone()[0]
    assert ob_cnt == 0
    conn.close()


def test_referral_formula_and_redeem_vs_referral_guard(isolated_env):
    constants = isolated_env["constants"]
    db_path = isolated_env["db_path"]
    client: TestClient = isolated_env["client"]

    # 25% formula checks matching table across Satuan, 299rb, and all_ai 499rb
    assert constants.compute_referral_rewards(referee_plan="tholib_1m", referee_amount_idr=49000, referrer_scope="fiqh_syafii")["referrer_bonus_days"] == 7
    assert constants.compute_referral_rewards(referee_plan="tholib_1m", referee_amount_idr=49000, referrer_scope="all_specialists")["referrer_bonus_days"] == 1
    assert constants.compute_referral_rewards(referee_plan="tholib_6m", referee_amount_idr=249000, referrer_scope="all_specialists")["referrer_bonus_days"] == 6
    assert constants.compute_referral_rewards(referee_plan="bahits_1y", referee_amount_idr=499000, referrer_scope="all_specialists")["referrer_bonus_days"] == 12
    assert constants.compute_referral_rewards(referee_plan="bahits_1y", referee_amount_idr=499000, referrer_scope="all_ai")["referrer_bonus_days"] == 7
    assert constants.compute_referral_rewards(referee_plan="tholib_1m", referee_amount_idr=499000, referrer_scope="all_ai")["referrer_bonus_days"] == 7
    assert constants.compute_referral_rewards(referee_plan="tholib_1m", referee_amount_idr=49000, referrer_scope=None)["referrer_credit_idr"] == 12250

    tok = _create_session(db_path, "u_ahmad", "ahmad@gmail.com")
    # Unauthenticated referral endpoints rejected
    assert client.get("/api/v1/referral/me").status_code == 401
    assert client.post("/api/v1/referral/validate", json={"code": "OTR-XXXXXX"}).status_code == 401

    me = client.get("/api/v1/referral/me", headers={"Authorization": f"Bearer {tok}"}).json()
    assert me["code"].startswith("OTR-")

    # Reserved word blocked
    bad_rename = client.post("/api/v1/referral/rename", headers={"Authorization": f"Bearer {tok}"}, json={"code": "ADMIN"})
    assert bad_rename.status_code == 400

    # Valid 1x rename succeeds, second attempt fails
    ok_rename = client.post("/api/v1/referral/rename", headers={"Authorization": f"Bearer {tok}"}, json={"code": "AHMAD99"})
    assert ok_rename.status_code == 200
    assert ok_rename.json()["code"] == "OTR-AHMAD99"
    assert client.post("/api/v1/referral/rename", headers={"Authorization": f"Bearer {tok}"}, json={"code": "AHMAD88"}).status_code == 409

    # Entering referral code in voucher Redeem Code returns friendly is_referral_code guard
    b_tok = _create_session(db_path, "u_budi", "budi@gmail.com")
    wrong_box = client.post(
        "/api/redeem-code",
        headers={"Authorization": f"Bearer {b_tok}"},
        json={"code": "OTR-AHMAD99", "email": "budi@gmail.com"},
    )
    assert wrong_box.status_code == 400
    assert wrong_box.json()["reason"] == "is_referral_code"


def test_referral_idempotency_rolling_cap_hold_and_clawback(isolated_env):
    db_path = isolated_env["db_path"]
    fulfillment = isolated_env["fulfillment"]
    reaper = isolated_env["reaper"]
    client: TestClient = isolated_env["client"]

    # Referrer Ahmad has 2 active paid grants: short fiqh_syafii (5d) and long hadits (60d)
    ahmad_tok = _create_session(db_path, "uid_ahmad", "ahmad@gmail.com")
    me = client.get("/api/v1/referral/me", headers={"Authorization": f"Bearer {ahmad_tok}"}).json()
    ref_code = me["code"]

    now_dt = datetime.datetime.now(datetime.timezone.utc)
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    short_exp = (now_dt + datetime.timedelta(days=5)).isoformat()
    long_exp = (now_dt + datetime.timedelta(days=60)).isoformat()
    conn.execute(
        "INSERT INTO access_grants (id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc) VALUES ('g_short', 'uid_ahmad', 'fiqh_syafii', 'payment', 'OT-A1', ?, ?, 1, ?, ?)",
        (now_dt.isoformat(), short_exp, now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.execute(
        "INSERT INTO access_grants (id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc) VALUES ('g_long', 'uid_ahmad', 'hadits', 'payment', 'OT-A2', ?, ?, 1, ?, ?)",
        (now_dt.isoformat(), long_exp, now_dt.isoformat(), now_dt.isoformat()),
    )
    # Seed legacy buyer without orders row -> must be blocked from self-claiming referral
    conn.execute(
        "INSERT INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc) VALUES ('uid_legacy', 'legacy@gmail.com', 'Legacy', 'subscriber', 0, 'tholib_1m', ?, ?)",
        (now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.execute(
        "INSERT INTO access_grants (id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc) VALUES ('g_leg', 'uid_legacy', 'fiqh_syafii', 'legacy', 'FS-1', ?, ?, 1, ?, ?)",
        (now_dt.isoformat(), short_exp, now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    conn.close()

    leg_tok = _create_session(db_path, "uid_legacy", "legacy@gmail.com")
    assert client.post("/api/v1/referral/validate", headers={"Authorization": f"Bearer {leg_tok}"}, json={"code": ref_code}).status_code == 400

    # First buyer Zainab checks out with referral code & pays via atomic fulfillment
    _create_session(db_path, "uid_zainab", "Zainab@gmail.com")
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute(
        """
        INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, referral_code, created_at_utc, updated_at_utc)
        VALUES ('OT-ZAINAB-1', 'uid_zainab', 'Zainab', 'Zainab@gmail.com', 'fiqh_syafii', 'tholib_1m', 49000, 'pending', 'app', 'midtrans', ?, ?, ?)
        """,
        (ref_code, now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    res1 = fulfillment.fulfill_paid_order_atomic(
        db=conn, order_id="OT-ZAINAB-1", gross_amount_val=49000.0, transaction_id="tx-z1",
        payment_type="qris", signature_hash="", raw_payload={}, on_notify=lambda _: None,
    )
    assert res1["referral_bonus_days"] == 7

    # Replay call -> idempotent, zero extra bonus
    res_rep = fulfillment.fulfill_paid_order_atomic(
        db=conn, order_id="OT-ZAINAB-1", gross_amount_val=49000.0, transaction_id="tx-z1",
        payment_type="qris", signature_hash="", raw_payload={}, on_notify=lambda _: None,
    )
    assert res_rep["already_processed"] is True

    # Zainab grant has ~37 days total; referrer redemption is held 7 days (g_short unchanged yet!)
    z_exp = conn.execute("SELECT expires_at_utc FROM access_grants WHERE id = 'grant_OT-ZAINAB-1'").fetchone()["expires_at_utc"]
    assert (datetime.datetime.fromisoformat(z_exp) - now_dt).days in (36, 37)
    red_row = conn.execute("SELECT * FROM referral_redemptions WHERE order_id = 'OT-ZAINAB-1'").fetchone()
    assert red_row["status"] == "pending_settlement"
    assert red_row["referrer_grant_id"] == "g_short"
    assert conn.execute("SELECT expires_at_utc FROM access_grants WHERE id = 'g_short'").fetchone()["expires_at_utc"] == short_exp

    # Fast-forward release_at_utc past now and run reaper -> settles +7 days onto g_short
    conn.execute(
        "UPDATE referral_redemptions SET release_at_utc = ? WHERE order_id = 'OT-ZAINAB-1'",
        ((now_dt - datetime.timedelta(minutes=5)).isoformat(),),
    )
    conn.commit()
    reaper_res = reaper.settle_pending_referral_rewards(conn)
    assert reaper_res["credited"] == 1
    new_short_exp = conn.execute("SELECT expires_at_utc FROM access_grants WHERE id = 'g_short'").fetchone()["expires_at_utc"]
    assert (datetime.datetime.fromisoformat(new_short_exp) - datetime.datetime.fromisoformat(short_exp)).days == 7

    # Refund clawback subtracts the 7 days back from g_short
    conn.execute("UPDATE orders SET status = 'refunded' WHERE id = 'OT-ZAINAB-1'")
    conn.execute("UPDATE access_grants SET is_active = 0 WHERE id = 'grant_OT-ZAINAB-1'")
    fulfillment.enqueue_refund_revocations_atomic(
        db=conn, order_id="OT-ZAINAB-1", customer_email="zainab@gmail.com", user_id="uid_zainab", scope="fiqh_syafii", in_existing_tx=True,
    )
    conn.commit()
    clawed_exp = conn.execute("SELECT expires_at_utc FROM access_grants WHERE id = 'g_short'").fetchone()["expires_at_utc"]
    assert clawed_exp == short_exp
    assert conn.execute("SELECT status FROM referral_redemptions WHERE order_id = 'OT-ZAINAB-1'").fetchone()["status"] == "revoked"

    # Rolling 365-day cap (12): fill 12 redemptions for Ahmad -> 13th referee STILL gets +7 days while referrer is 'capped'
    for idx in range(12):
        oid = f"OT-CAP-{idx}"
        conn.execute(
            "INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc) VALUES (?, ?, ?, 'user', 0, 'trial', ?, ?)",
            (f"u_c_{idx}", f"cap{idx}@gmail.com", f"C{idx}", now_dt.isoformat(), now_dt.isoformat()),
        )
        conn.execute(
            "INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, referral_code, created_at_utc, updated_at_utc) VALUES (?, ?, ?, ?, 'fiqh_syafii', 'tholib_1m', 49000, 'paid', 'app', 'midtrans', ?, ?, ?)",
            (oid, f"u_c_{idx}", f"C{idx}", f"cap{idx}@gmail.com", ref_code, now_dt.isoformat(), now_dt.isoformat()),
        )
        conn.execute(
            """
            INSERT INTO referral_redemptions (
                id, code, referrer_email, referee_email, referee_user_id, order_id, gateway,
                referee_product_id, referee_plan, referee_amount_idr, referee_bonus_days,
                referrer_bonus_days, referrer_credit_idr, referrer_reward_mode,
                status, release_at_utc, created_at_utc
            ) VALUES (?, ?, 'ahmad@gmail.com', ?, ?, ?, 'midtrans', 'fiqh_syafii', 'tholib_1m', 49000, 7, 7, 0, 'direct_extend', 'credited', ?, ?)
            """,
            (f"red_c_{idx}", ref_code, f"cap{idx}@gmail.com", f"u_c_{idx}", oid, now_dt.isoformat(), now_dt.isoformat()),
        )
    conn.execute(
        "INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc) VALUES ('u_c_13', 'cap13@gmail.com', 'C13', 'user', 0, 'trial', ?, ?)",
        (now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.execute(
        "INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, referral_code, created_at_utc, updated_at_utc) VALUES ('OT-CAP-13', 'u_c_13', 'C13', 'cap13@gmail.com', 'fiqh_syafii', 'tholib_1m', 49000, 'pending', 'app', 'manual', ?, ?, ?)",
        (ref_code, now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    res13 = fulfillment.fulfill_paid_order_atomic(
        db=conn, order_id="OT-CAP-13", gross_amount_val=49000.0, transaction_id="tx-cap-13",
        payment_type="manual_transfer", signature_hash="", raw_payload={}, actor="manual_wa_transfer", on_notify=lambda _: None,
    )
    assert res13["referral_bonus_days"] == 7
    red13 = conn.execute("SELECT * FROM referral_redemptions WHERE order_id = 'OT-CAP-13'").fetchone()
    assert red13["referrer_reward_mode"] == "capped"
    assert red13["referrer_bonus_days"] == 0

    # Non-active referrer earns credit_idr (held 7d -> available), which converts cleanly on next checkout or expires after 12m
    _create_session(db_path, "uid_nonactive", "nonactive@gmail.com")
    me_na = client.get("/api/v1/referral/me", headers={"Authorization": f"Bearer {_create_session(db_path, 'uid_nonactive', 'nonactive@gmail.com')}"}).json()
    na_code = me_na["code"]
    _create_session(db_path, "uid_budi2", "budi2@gmail.com")
    conn.execute(
        "INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, referral_code, created_at_utc, updated_at_utc) VALUES ('OT-NA-1', 'uid_budi2', 'Budi2', 'budi2@gmail.com', 'fiqh_syafii', 'tholib_1m', 49000, 'pending', 'app', 'midtrans', ?, ?, ?)",
        (na_code, now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    fulfillment.fulfill_paid_order_atomic(
        db=conn, order_id="OT-NA-1", gross_amount_val=49000.0, transaction_id="tx-na-1",
        payment_type="qris", signature_hash="", raw_payload={}, on_notify=lambda _: None,
    )
    conn.execute(
        "UPDATE referral_redemptions SET release_at_utc = ? WHERE order_id = 'OT-NA-1'",
        ((now_dt - datetime.timedelta(minutes=5)).isoformat(),),
    )
    conn.commit()
    reaper.settle_pending_referral_rewards(conn)
    cred_row = conn.execute("SELECT * FROM referral_credits WHERE lower(owner_email) = 'nonactive@gmail.com'").fetchone()
    assert cred_row["status"] == "available"
    assert cred_row["remaining_idr"] == 12250

    # Consume available IDR credit when nonactive user buys 1m Satuan (~49k/30d -> +7 days from 12250 IDR!)
    conn.execute(
        "INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, use_referral_credit, created_at_utc, updated_at_utc) VALUES ('OT-USECRED-1', 'uid_nonactive', 'Nonactive', 'nonactive@gmail.com', 'fiqh_syafii', 'tholib_1m', 49000, 'pending', 'app', 'midtrans', 1, ?, ?)",
        (now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    res_cred = fulfillment.fulfill_paid_order_atomic(
        db=conn, order_id="OT-USECRED-1", gross_amount_val=49000.0, transaction_id="tx-uc-1",
        payment_type="qris", signature_hash="", raw_payload={}, on_notify=lambda _: None,
    )
    assert res_cred["credit_bonus_days"] == 7
    # Partial deduction preserves unused leftover credit (12250 - round(7 * 49000 / 30) = 817 IDR)
    after_cred = conn.execute("SELECT status, remaining_idr FROM referral_credits WHERE id = ?", (cred_row["id"],)).fetchone()
    assert after_cred["status"] == "available"
    assert after_cred["remaining_idr"] == 817
    conn.close()


def test_install_referral_3days_both_sides_turath7_stacking_and_bonus_summary(isolated_env):
    db_path = isolated_env["db_path"]
    client: TestClient = isolated_env["client"]
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    now_dt = datetime.datetime.now(datetime.timezone.utc)
    conn.execute(
        "INSERT OR IGNORE INTO redeem_codes (code, promo_family, duration_days, entitlement_scope, max_uses, current_uses, is_active) VALUES ('TURATH7', 'trial_7hari', 7, 'all_access', 5000, 0, 1)"
    )
    conn.commit()

    # Inviter A creates code
    tok_a = _create_session(db_path, "uid_inv_a", "inviter_a@gmail.com")
    me_a = client.get("/api/v1/referral/me", headers={"Authorization": f"Bearer {tok_a}"}).json()
    code_a = me_a["code"]

    # Case 1: New User B redeems TURATH7 (+7d), then claims A's code via /api/v1/referral/claim-install (+3d = 10d total)
    tok_b = _create_session(db_path, "uid_new_b", "new_b@gmail.com")
    r_turath = client.post(
        "/api/redeem-code",
        json={"code": "TURATH7", "device_id": "dev-b-1"},
        headers={"Authorization": f"Bearer {tok_b}"},
    )
    assert r_turath.status_code == 200, r_turath.text

    r_claim = client.post(
        "/api/v1/referral/claim-install",
        json={"code": code_a, "device_id": "dev-b-1"},
        headers={"Authorization": f"Bearer {tok_b}"},
    )
    assert r_claim.status_code == 200, r_claim.text
    claim_json = r_claim.json()
    assert claim_json["referee_bonus_days"] == 3
    assert claim_json["referrer_bonus_days"] == 3

    exp_b = datetime.datetime.fromisoformat(claim_json["expiryIso"].replace("Z", "+00:00"))
    days_remaining_b = (exp_b - now_dt).total_seconds() / 86400.0
    assert 9.8 <= days_remaining_b <= 10.2, f"Expected ~10 days (TURATH7 7d + install 3d), got {days_remaining_b}"

    # Verify /api/user-status exposes separated bonusSummary items for both B and A
    st_b = client.get("/api/user-status", headers={"Authorization": f"Bearer {tok_b}"}).json()
    b_types = {it["type"]: it for it in st_b["bonusSummary"]["items"]}
    assert b_types["voucher"]["code"] == "TURATH7"
    assert b_types["voucher"]["bonusDays"] == 7
    assert b_types["install_referral_received"]["bonusDays"] == 3
    assert b_types["install_referral_received"]["code"] == code_a

    st_a = client.get("/api/user-status", headers={"Authorization": f"Bearer {tok_a}"}).json()
    a_types = {it["type"]: it for it in st_a["bonusSummary"]["items"]}
    assert a_types["install_referral_earned"]["bonusDays"] == 3
    assert a_types["install_referral_earned"]["count"] == 1

    # Duplicate claim / same device / self-referral must be rejected
    assert client.post("/api/v1/referral/claim-install", json={"code": code_a, "device_id": "dev-b-other"}, headers={"Authorization": f"Bearer {tok_b}"}).status_code == 409
    tok_c = _create_session(db_path, "uid_new_c", "new_c@gmail.com")
    assert client.post("/api/v1/referral/claim-install", json={"code": code_a, "device_id": "dev-b-1"}, headers={"Authorization": f"Bearer {tok_c}"}).status_code == 409
    assert client.post("/api/v1/referral/claim-install", json={"code": code_a, "device_id": "dev-a-1"}, headers={"Authorization": f"Bearer {tok_a}"}).status_code == 400

    # Case 2 (Reverse order): New User D claims A's referral (+3d) FIRST, THEN redeems TURATH7 (+7d) -> still ~10 days!
    tok_d = _create_session(db_path, "uid_new_d", "new_d@gmail.com")
    r_d_ref = client.post(
        "/api/v1/referral/claim-install",
        json={"code": code_a, "device_id": "dev-d-1"},
        headers={"Authorization": f"Bearer {tok_d}"},
    )
    assert r_d_ref.status_code == 200, r_d_ref.text
    r_d_turath = client.post(
        "/api/redeem-code",
        json={"code": "TURATH7", "device_id": "dev-d-1"},
        headers={"Authorization": f"Bearer {tok_d}"},
    )
    assert r_d_turath.status_code == 200, r_d_turath.text
    exp_d = datetime.datetime.fromisoformat(r_d_turath.json()["expiryIso"].replace("Z", "+00:00"))
    days_remaining_d = (exp_d - now_dt).total_seconds() / 86400.0
    assert 9.8 <= days_remaining_d <= 10.2, f"Expected ~10 days (reverse order), got {days_remaining_d}"

    # Referrer A now has +6 days total (3d + 3d from 2 install friends)
    st_a2 = client.get("/api/user-status", headers={"Authorization": f"Bearer {tok_a}"}).json()
    a2_types = {it["type"]: it for it in st_a2["bonusSummary"]["items"]}
    assert a2_types["install_referral_earned"]["bonusDays"] == 6
    assert a2_types["install_referral_earned"]["count"] == 2
    conn.close()


def test_install_referral_hardening_expiry_vip_tahawwulat_isolation_and_upgrade(isolated_env, monkeypatch: pytest.MonkeyPatch):
    db_path = isolated_env["db_path"]
    fulfillment = isolated_env["fulfillment"]
    client: TestClient = isolated_env["client"]
    now_dt = datetime.datetime.now(datetime.timezone.utc)

    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    for code, scope, days in (("TURATH7", "all_access", 7), ("COBA7H", "all_access", 7)):
        conn.execute(
            "INSERT OR IGNORE INTO redeem_codes (code, promo_family, duration_days, entitlement_scope, max_uses, current_uses, is_active) VALUES (?, 'trial_7hari', ?, ?, 5000, 0, 1)",
            (code, days, scope),
        )
    conn.commit()

    # 1. Missing device_id rejected cleanly (400 device_required)
    tok_inv = _create_session(db_path, "uid_inv_hard", "inv_hard@gmail.com")
    code_inv = client.get("/api/v1/referral/me", headers={"Authorization": f"Bearer {tok_inv}"}).json()["code"]
    tok_new = _create_session(db_path, "uid_new_hard", "new_hard@gmail.com")
    missing_dev = client.post(
        "/api/v1/referral/claim-install",
        json={"code": code_inv},
        headers={"Authorization": f"Bearer {tok_new}"},
    )
    assert missing_dev.status_code == 400
    assert missing_dev.json()["detail"]["error"]["code"] == "device_required"

    # 2. When OT_STRICT_BEARER=1, unauthenticated compat email is blocked (401)
    monkeypatch.setenv("OT_STRICT_BEARER", "1")
    unauth_claim = client.post(
        "/api/v1/referral/claim-install",
        json={"code": code_inv, "email": "fake_spam@gmail.com", "device_id": "dev-fake-1"},
    )
    assert unauth_claim.status_code == 401
    monkeypatch.delenv("OT_STRICT_BEARER", raising=False)

    # 3. Redeeming TURATH7 directly returns bonusSummary & blocks stacking COBA7H even after OTR- install
    r_t7 = client.post(
        "/api/redeem-code",
        json={"code": "TURATH7", "device_id": "dev-hard-b1"},
        headers={"Authorization": f"Bearer {tok_new}"},
    )
    assert r_t7.status_code == 200
    assert r_t7.json()["bonusSummary"]["totalBonusDays"] == 7
    assert r_t7.json()["bonusSummary"]["items"][0]["code"] == "TURATH7"

    # Hyphenless OTR... normalization works and returns bonusSummary totaling 10d
    r_c_inst = client.post(
        "/api/v1/referral/claim-install",
        json={"code": code_inv.replace("-", ""), "device_id": "dev-hard-b1"},
        headers={"Authorization": f"Bearer {tok_new}"},
    )
    assert r_c_inst.status_code == 200, r_c_inst.text
    assert r_c_inst.json()["bonusSummary"]["totalBonusDays"] == 10

    # Day 9 simulation: user started 10d trial (TURATH7 + OTR-) 8 days ago -> TURATH7 ended yesterday,
    # grant_instref still has ~2d left. Both bonuses MUST stay visible in bonusSummary AND COBA7H MUST STILL be blocked!
    d0 = (now_dt - datetime.timedelta(days=8)).isoformat()
    conn.execute(
        "UPDATE access_grants SET starts_at_utc = ?, expires_at_utc = ? WHERE source_reference = 'TURATH7' AND user_id = 'uid_new_hard'",
        (d0, (now_dt - datetime.timedelta(days=1)).isoformat()),
    )
    conn.execute(
        "UPDATE access_grants SET starts_at_utc = ?, expires_at_utc = ? WHERE source_reference LIKE 'REF_INSTALL:%' AND user_id = 'uid_new_hard'",
        (d0, (now_dt + datetime.timedelta(days=2)).isoformat()),
    )
    conn.execute(
        "UPDATE install_referral_claims SET created_at_utc = ? WHERE lower(referee_email) = 'new_hard@gmail.com'",
        (d0,),
    )
    conn.commit()
    st_day9 = client.get("/api/user-status", headers={"Authorization": f"Bearer {tok_new}"}).json()
    assert st_day9["bonusSummary"]["totalBonusDays"] == 10
    day9_types = {it["type"] for it in st_day9["bonusSummary"]["items"]}
    assert {"voucher", "install_referral_received"}.issubset(day9_types)

    r_coba = client.post(
        "/api/redeem-code",
        json={"code": "COBA7H", "device_id": "dev-hard-b1"},
        headers={"Authorization": f"Bearer {tok_new}"},
    )
    assert r_coba.status_code == 409
    assert r_coba.json()["reason"] == "trial_active"

    # Restore current 10d remaining expiry cleanly before upgrade assertion
    conn.execute(
        "UPDATE access_grants SET starts_at_utc = ?, expires_at_utc = ? WHERE source_reference LIKE 'REF_INSTALL:%' AND user_id = 'uid_new_hard'",
        (now_dt.isoformat(), (now_dt + datetime.timedelta(days=10)).isoformat()),
    )
    conn.commit()

    # 4. Upgrade while ~10d trial still active -> Semua AI (all_specialists) 1m preserves remaining ~10d (~40d total)
    conn.execute(
        """
        INSERT INTO orders (id, user_id, customer_name, customer_email, product_id, plan, amount_idr, status, source, gateway, created_at_utc, updated_at_utc)
        VALUES ('OT-UPG-1', 'uid_new_hard', 'NewHard', 'new_hard@gmail.com', 'all_specialists', 'tholib_1m', 299000, 'pending', 'app', 'midtrans', ?, ?)
        """,
        (now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    fulfillment.fulfill_paid_order_atomic(
        db=conn, order_id="OT-UPG-1", gross_amount_val=299000.0, transaction_id="tx-upg-1",
        payment_type="qris", signature_hash="", raw_payload={}, on_notify=lambda _: None,
    )
    upg_exp = conn.execute("SELECT expires_at_utc FROM access_grants WHERE id = 'grant_OT-UPG-1'").fetchone()["expires_at_utc"]
    upg_days = (datetime.datetime.fromisoformat(upg_exp) - now_dt).total_seconds() / 86400.0
    assert 39.5 <= upg_days <= 40.5, f"Expected ~40d (10d trial + 30d Semua AI), got {upg_days}"

    # 5. Inviter with ONLY fiqh_tahawwulat paid grant NEVER gets fiqh_tahawwulat extended gratis;
    # instead receives all_specialists +3d separate trial grant!
    tok_tah = _create_session(db_path, "uid_tah_inv", "tah_inv@gmail.com")
    tah_exp = (now_dt + datetime.timedelta(days=30)).isoformat()
    conn.execute(
        "INSERT INTO access_grants (id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc) VALUES ('g_tah_only', 'uid_tah_inv', 'fiqh_tahawwulat', 'payment', 'OT-TAH-1', ?, ?, 1, ?, ?)",
        (now_dt.isoformat(), tah_exp, now_dt.isoformat(), now_dt.isoformat()),
    )
    conn.commit()
    code_tah = client.get("/api/v1/referral/me", headers={"Authorization": f"Bearer {tok_tah}"}).json()["code"]
    tok_f_tah = _create_session(db_path, "uid_f_tah", "f_tah@gmail.com")
    r_f_tah = client.post(
        "/api/v1/referral/claim-install",
        json={"code": code_tah, "device_id": "dev-f-tah-1"},
        headers={"Authorization": f"Bearer {tok_f_tah}"},
    )
    assert r_f_tah.status_code == 200
    assert conn.execute("SELECT expires_at_utc FROM access_grants WHERE id = 'g_tah_only'").fetchone()["expires_at_utc"] == tah_exp
    spec_grant = conn.execute("SELECT scope, expires_at_utc FROM access_grants WHERE user_id = 'uid_tah_inv' AND scope = 'all_specialists'").fetchone()
    assert spec_grant is not None

    # 6. Expired bonus NEVER stays shown as active bonus on /api/user-status
    conn.execute(
        "UPDATE access_grants SET expires_at_utc = ? WHERE user_id = 'uid_f_tah'",
        ((now_dt - datetime.timedelta(days=2)).isoformat(),),
    )
    conn.commit()
    st_expired = client.get("/api/user-status", headers={"Authorization": f"Bearer {tok_f_tah}"}).json()
    assert st_expired["bonusSummary"]["totalBonusDays"] == 0
    assert st_expired["bonusSummary"]["items"] == []

    # 7. VIP inviter -> referrer_bonus_days == 0, honest referee-only message, and VIP /api/user-status has empty bonusSummary
    tok_vip = _create_session(db_path, "uid_vip_inv", "vip_inv@gmail.com", is_vip=True)
    code_vip = client.get("/api/v1/referral/me", headers={"Authorization": f"Bearer {tok_vip}"}).json()["code"]
    tok_fv = _create_session(db_path, "uid_f_vip", "f_vip@gmail.com")
    r_fv = client.post(
        "/api/v1/referral/claim-install",
        json={"code": code_vip, "device_id": "dev-f-vip-1"},
        headers={"Authorization": f"Bearer {tok_fv}"},
    )
    assert r_fv.status_code == 200
    assert r_fv.json()["referrer_bonus_days"] == 0
    assert "sama-sama" not in r_fv.json()["message"].lower()
    st_vip = client.get("/api/user-status", headers={"Authorization": f"Bearer {tok_vip}"}).json()
    assert st_vip["bonusSummary"]["totalBonusDays"] == 0
    assert st_vip["bonusSummary"]["items"] == []
    conn.close()


