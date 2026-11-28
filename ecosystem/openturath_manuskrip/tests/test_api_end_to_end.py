"""End-to-end integration test covering the entire PLAN v2.0 lifecycle through API + Worker + @claudehus_bot + Midtrans."""
import hashlib
from dataclasses import replace
from pathlib import Path

import pymupdf
from fastapi.testclient import TestClient

from app.api import create_app
from app.config import load_settings
from worker.runner import ManuskripWorker


def _make_sample_pdf(path: Path, pages: int = 6) -> bytes:
    doc = pymupdf.open()
    for i in range(pages):
        p = doc.new_page(width=595, height=842)
        p.insert_text((72, 100), f"Arabic Manuscript Page {i + 1}")
    raw = doc.tobytes()
    doc.close()
    path.write_bytes(raw)
    return raw


def test_full_end_to_end_order_lifecycle(tmp_path: Path):
    base = load_settings()
    settings = replace(
        base,
        env="test",
        data_dir=tmp_path / "data",
        storage_dir=tmp_path / "storage",
        signing_secret="e2e-secret-key",
        midtrans_server_key="",  # dev Snap mock; webhook tested with explicit signature in unit test
        telegram_bot_username="claudehus_bot",
        telegram_owner_chat_id="99999",
        owner_whatsapp="6281234567890",
    )
    app = create_app(settings)
    client = TestClient(app)
    worker = ManuskripWorker(settings)

    # 1. Health & Public Config
    h = client.get("/api/v1/health")
    assert h.status_code == 200
    assert h.json()["telegram_bot"] == "@claudehus_bot"
    assert h.headers["referrer-policy"] == "no-referrer"

    pc = client.get("/api/v1/public-config")
    assert pc.status_code == 200
    assert pc.json()["whatsappNumber"] == "6281234567890"

    # 2. Trial upload (3-page PDF) + OTP
    trial_pdf = _make_sample_pdf(tmp_path / "trial.pdf", pages=2)
    r_start = client.post(
        "/api/v1/trials/start",
        data={
            "customer_name": "Ustadz Ahmad",
            "customer_email": "ahmad.turath@gmail.com",
            "script_type": "handwritten",
            "include_complete": "true",
            "estimated_pages": "6",
        },
        files=[("files", ("trial.pdf", trial_pdf, "application/pdf"))],
    )
    assert r_start.status_code == 200, r_start.text
    order_id = r_start.json()["order_id"]
    otp_code = r_start.json()["dev_otp_code"]

    # 3. Verify OTP -> Magic Link token
    r_otp = client.post("/api/v1/trials/verify-otp", json={"order_id": order_id, "otp_code": otp_code})
    assert r_otp.status_code == 200
    magic_token = r_otp.json()["magic_token"]
    auth_headers = {"X-Order-Token": magic_token}

    # 4. Worker runs trial -> TRIAL_AWAITING_ACC + Audit Card sent to @claudehus_bot
    assert worker.run_once() == 1
    st1 = client.get(f"/api/v1/orders/{order_id}", headers=auth_headers).json()
    assert st1["status"] == "TRIAL_AWAITING_ACC"

    # 5. Owner 1-Click ACC via Telegram webhook (@claudehus_bot) -> TRIAL_DELIVERED
    r_acc_trial = client.post(
        "/api/v1/webhooks/telegram",
        json={
            "callback_query": {
                "data": f"acc:{order_id}:trial",
                "message": {"message_id": 101, "chat": {"id": 99999}},
            }
        },
    )
    assert r_acc_trial.status_code == 200
    assert r_acc_trial.json()["new_status"] == "TRIAL_DELIVERED"

    # 6. Customer downloads trial via 5-minute signed URL
    r_dl_trial = client.post(f"/api/v1/orders/{order_id}/download-link?kind=trial", headers=auth_headers)
    assert r_dl_trial.status_code == 200
    assert client.get(r_dl_trial.json()["url"]).status_code == 200

    # 7. Customer uploads Full Kitab (6-page PDF split into 2 chunks)
    full_pdf = _make_sample_pdf(tmp_path / "full.pdf", pages=6)
    mid = len(full_pdf) // 2
    for idx, part in enumerate([full_pdf[:mid], full_pdf[mid:]]):
        rc = client.post(
            f"/api/v1/orders/{order_id}/upload-chunk",
            headers=auth_headers,
            data={"upload_id": "up1", "chunk_index": str(idx), "total_chunks": "2", "filename": "full.pdf"},
            files={"chunk": (f"part{idx}", part, "application/octet-stream")},
        )
        assert rc.status_code == 200
    r_comp = client.post(
        f"/api/v1/orders/{order_id}/upload-complete",
        headers=auth_headers,
        json={"upload_id": "up1", "filename": "full.pdf", "total_chunks": 2},
    )
    assert r_comp.status_code == 200
    assert r_comp.json()["status"] == "FULL_SAMPLING"

    # 8. Worker runs 5-page random sampling -> FULL_AWAITING_DP
    assert worker.run_once() == 1
    st2 = client.get(f"/api/v1/orders/{order_id}", headers=auth_headers).json()
    assert st2["status"] == "FULL_AWAITING_DP"
    assert st2["estimated_pages"] == 6

    # 9. Customer creates DP 50% Midtrans Snap session & webhook settles DP -> FULL_QUEUED
    r_dp = client.post(f"/api/v1/orders/{order_id}/payment-session", headers=auth_headers, json={"phase": "dp_50"})
    assert r_dp.status_code == 200
    dp_mid_oid = r_dp.json()["midtrans_order_id"]
    dp_amount = r_dp.json()["amount_idr"]

    r_wh_dp = client.post(
        "/api/v1/webhooks/midtrans",
        json={
            "order_id": dp_mid_oid,
            "status_code": "200",
            "gross_amount": f"{dp_amount}.00",
            "signature_key": "dev",
            "transaction_id": "tx-dp-001",
            "transaction_status": "settlement",
            "payment_type": "qris",
        },
    )
    assert r_wh_dp.status_code == 200
    assert r_wh_dp.json()["new_order_status"] == "FULL_QUEUED"

    # 10. Worker processes full book -> FULL_AWAITING_ACC
    assert worker.run_once() == 1
    st3 = client.get(f"/api/v1/orders/{order_id}", headers=auth_headers).json()
    assert st3["status"] == "FULL_AWAITING_ACC"
    assert st3["actual_word_count"] > 0

    # 11. Owner 1-Click ACC -> AWAITING_BALANCE (or DELIVERED if DP covered full)
    r_acc_full = client.post(
        "/api/v1/webhooks/telegram",
        json={
            "callback_query": {
                "data": f"acc:{order_id}:full",
                "message": {"message_id": 102, "chat": {"id": 99999}},
            }
        },
    )
    assert r_acc_full.status_code == 200
    next_st = r_acc_full.json()["new_status"]
    if next_st == "AWAITING_BALANCE":
        r_bal = client.post(f"/api/v1/orders/{order_id}/payment-session", headers=auth_headers, json={"phase": "balance_50"})
        assert r_bal.status_code == 200
        r_wh_bal = client.post(
            "/api/v1/webhooks/midtrans",
            json={
                "order_id": r_bal.json()["midtrans_order_id"],
                "status_code": "200",
                "gross_amount": f"{r_bal.json()['amount_idr']}.00",
                "signature_key": "dev",
                "transaction_id": "tx-bal-001",
                "transaction_status": "settlement",
                "payment_type": "qris",
            },
        )
        assert r_wh_bal.status_code == 200
        assert r_wh_bal.json()["new_order_status"] == "DELIVERED"

    # 12. Download final ZIP & official receipt PDF via signed URLs
    for kind in ("final_zip", "receipt"):
        rdl = client.post(f"/api/v1/orders/{order_id}/download-link?kind={kind}", headers=auth_headers)
        assert rdl.status_code == 200
        assert client.get(rdl.json()["url"]).status_code == 200

    # 13. Customer reports typo revision on page 2 -> worker re-runs ONLY page 2 -> 1-Click ACC -> DELIVERED
    r_rev = client.post(
        f"/api/v1/orders/{order_id}/revisions",
        headers=auth_headers,
        json={"page_numbers": [2], "customer_note": "Cek ulang baris 3 halaman 2"},
    )
    assert r_rev.status_code == 200
    assert r_rev.json()["status"] == "REVISION_PROCESSING"
    assert worker.run_once() == 1
    assert client.get(f"/api/v1/orders/{order_id}", headers=auth_headers).json()["status"] == "FULL_AWAITING_ACC"

    r_acc_rev = client.post(
        "/api/v1/webhooks/telegram",
        json={
            "callback_query": {
                "data": f"acc:{order_id}:revision",
                "message": {"message_id": 103, "chat": {"id": 99999}},
            }
        },
    )
    assert r_acc_rev.status_code == 200
    assert r_acc_rev.json()["new_status"] == "DELIVERED"

    # 14. Customer triggers immediate self-purge -> scans/ZIP deleted, receipt PDF preserved!
    r_purge = client.post(f"/api/v1/orders/{order_id}/purge-now", headers=auth_headers)
    assert r_purge.status_code == 200
    assert r_purge.json()["status"] == "PURGED_30D"

    # Receipt still downloadable; final_zip rejected
    rdl_rec = client.post(f"/api/v1/orders/{order_id}/download-link?kind=receipt", headers=auth_headers)
    assert rdl_rec.status_code == 200
    assert client.get(rdl_rec.json()["url"]).status_code == 200
    assert client.post(f"/api/v1/orders/{order_id}/download-link?kind=final_zip", headers=auth_headers).status_code == 403
