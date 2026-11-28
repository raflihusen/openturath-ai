"""Unit tests for Midtrans SHA-512 verification, idempotency, amount <= 0 rejection, and state machine."""
import hashlib
from dataclasses import replace
from pathlib import Path

import pytest

from app.config import load_settings
from app.db import Database, utc_now_iso
from app.midtrans import create_or_get_snap_session, process_midtrans_webhook, verify_midtrans_signature


def _sign(order_id: str, status_code: str, gross_amount: str, key: str) -> str:
    return hashlib.sha512(f"{order_id}{status_code}{gross_amount}{key}".encode()).hexdigest()


def _seed_order(db: Database, order_id: str, status: str) -> dict:
    now = utc_now_iso()
    with db.connect() as conn:
        conn.execute(
            """
            INSERT INTO orders (id, magic_token_hash, customer_name, customer_email, customer_email_norm,
                script_type, include_complete, estimated_pages, estimated_amount_idr, cap_amount_idr,
                status, created_at, updated_at)
            VALUES (?, 'h', 'Ustadz Test', 'u@example.com', 'u@example.com', 'handwritten', 0, 100, 750000, 825000, ?, ?, ?)
            """,
            (order_id, status, now, now),
        )
    return db.get_order(order_id)


def test_state_machine_enforces_valid_transitions(tmp_path: Path):
    db = Database(tmp_path / "sm.db")
    _seed_order(db, "OTM-20261202-001", "TRIAL_OTP_PENDING")

    with pytest.raises(ValueError):
        db.transition_order("OTM-20261202-001", "DELIVERED")

    updated = db.transition_order("OTM-20261202-001", "TRIAL_QUEUED")
    assert updated["status"] == "TRIAL_QUEUED"


@pytest.mark.asyncio
async def test_midtrans_signature_idempotency_and_zero_amount_rejection(tmp_path: Path):
    base = load_settings()
    settings = replace(
        base,
        env="test",
        data_dir=tmp_path / "data",
        storage_dir=tmp_path / "storage",
        midtrans_server_key="SB-Mid-server-TESTKEY",
    )
    db = Database(settings.db_path)
    order = _seed_order(db, "OTM-20261202-001", "FULL_AWAITING_DP")

    # Insert pending payment session manually (without hitting live Midtrans network)
    settings_no_net = replace(settings, midtrans_server_key="")
    sess = await create_or_get_snap_session(db, settings_no_net, order, "dp_50", 375_000)
    mid_oid = sess["midtrans_order_id"]
    assert mid_oid.startswith("OTM-")

    # 1. Invalid signature rejected when server key is active
    bad_payload = {
        "order_id": mid_oid,
        "status_code": "200",
        "gross_amount": "375000.00",
        "signature_key": "forged",
        "transaction_id": "tx-001",
        "transaction_status": "settlement",
    }
    with pytest.raises(PermissionError):
        process_midtrans_webhook(db, settings, bad_payload)

    # 2. amount <= 0 rejected even with valid signature
    zero_payload = {
        "order_id": mid_oid,
        "status_code": "200",
        "gross_amount": "0.00",
        "signature_key": _sign(mid_oid, "200", "0.00", settings.midtrans_server_key),
        "transaction_id": "tx-zero",
        "transaction_status": "settlement",
    }
    with pytest.raises(ValueError):
        process_midtrans_webhook(db, settings, zero_payload)

    # 3. Valid settlement transitions FULL_AWAITING_DP -> FULL_QUEUED
    good_payload = {
        "order_id": mid_oid,
        "status_code": "200",
        "gross_amount": "375000.00",
        "signature_key": _sign(mid_oid, "200", "375000.00", settings.midtrans_server_key),
        "transaction_id": "tx-001",
        "transaction_status": "settlement",
        "payment_type": "qris",
    }
    res1 = process_midtrans_webhook(db, settings, good_payload)
    assert res1["status"] == "dp_settled"
    assert db.get_order("OTM-20261202-001")["status"] == "FULL_QUEUED"
    assert db.get_paid_dp_amount("OTM-20261202-001") == 375_000

    # 4. Duplicate webhook with same transaction_id is strictly idempotent
    res2 = process_midtrans_webhook(db, settings, good_payload)
    assert res2["status"] == "duplicate_ignored"
    assert db.get_paid_dp_amount("OTM-20261202-001") == 375_000
    assert verify_midtrans_signature(mid_oid, "200", "375000.00", settings.midtrans_server_key, good_payload["signature_key"])
