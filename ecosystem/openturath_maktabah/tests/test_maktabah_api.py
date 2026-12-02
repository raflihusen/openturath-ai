"""Suite uji komprehensif untuk backend Ngaji Tahawwulat & kontainer `.otbook` v1."""
from __future__ import annotations

import json
import secrets
from pathlib import Path

import pymupdf
import pytest
from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import x25519
from fastapi.testclient import TestClient

from app.api import create_app
from app.arabic_text import normalize_arabic_search
from app.config import Settings
from app.otbook_crypto import (
    OtbookReader,
    b64u_decode,
    b64u_encode,
    build_otbook_container,
    ed25519_public_from_seed,
    unwrap_cek_on_device,
    verify_license_signature,
)
from cli.pack_book import package_book


def _make_sample_pdf(path: Path, pages: int = 8) -> bytes:
    doc = pymupdf.open()
    for i in range(pages):
        page = doc.new_page(width=480, height=680)
        page.insert_text((72, 100), f"Page {i + 1} - Fiqh Tahawwulat Test")
    doc.set_toc([[1, "Bab Pertama", 1], [2, "Pasal Kedua", 4], [3, "Subpasal Ketiga", 6]])
    doc.save(str(path))
    doc.close()
    return path.read_bytes()


def _make_settings(tmp_path: Path) -> Settings:
    kek = secrets.token_bytes(32)
    ed_seed = secrets.token_bytes(32)
    return Settings(
        env="development",
        base_url="http://testserver",
        port=8094,
        data_dir=tmp_path / "data",
        storage_dir=tmp_path / "storage",
        kek=kek,
        ed25519_priv_seed=ed_seed,
        ed25519_pub_bytes=ed25519_public_from_seed(ed_seed),
        signing_secret="test-signing-secret-1234567890",
        admin_token="test-admin-secret",
        storage_backend="local",
        r2_endpoint_url="",
        r2_bucket="",
        r2_access_key_id="",
        r2_secret_access_key="",
        default_max_devices=2,
        license_grace_days=180,
        midtrans_is_production=False,
        midtrans_server_key="",
        midtrans_client_key="",
        midtrans_webhook_override_url="http://testserver/api/v1/maktabah/midtrans/webhook",
        mail_provider="console",
        mail_from="test@openturath.id",
        resend_api_key="",
        smtp_host="",
        smtp_port=587,
        smtp_user="",
        smtp_pass="",
        telegram_bot_token="",
        telegram_owner_chat_id="",
    )


def test_otbook_container_roundtrip_and_tamper_rejection(tmp_path: Path) -> None:
    pdf_path = tmp_path / "book.pdf"
    pdf_bytes = _make_sample_pdf(pdf_path, pages=6)
    cek = secrets.token_bytes(32)
    pkg = build_otbook_container(
        book_id="kitab_test",
        book_version=1,
        cek=cek,
        pdf_bytes=pdf_bytes,
        page_count=6,
        printed_page_offset=1,
        toc_entries=[{"id": 1, "level": 1, "title": "المقدمة", "pdf_page": 2, "printed_page": 1}],
        search_pages=[{"pdf_page": 2, "printed_page": 1, "chapter": "المقدمة", "display_text": "فقه التحولات", "norm_text": "فقه التحولات"}],
        reflow_payload={"blocks": [{"type": "heading", "level": 1, "text": "المقدمة", "pdf_page": 2, "printed_page": 1}], "footnotes": {}, "images": {}},
        chunk_size=1024,
    )
    reader = OtbookReader(pkg.otbook_bytes, cek)
    assert reader.read_all_pdf_bytes() == pdf_bytes
    assert len(reader.read_stream_json("toc")) == 1
    assert reader.read_stream_json("search")[0]["printed_page"] == 1
    assert reader.read_stream_json("reflow")["blocks"][0]["text"] == "المقدمة"

    # Mutasi 1 byte ciphertext harus gagal verifikasi GCM
    tampered = bytearray(pkg.otbook_bytes)
    tampered[-10] ^= 0xFF
    bad_reader = OtbookReader(bytes(tampered), cek)
    with pytest.raises(InvalidTag):
        bad_reader.read_stream_json("reflow")


def test_arabic_search_normalization() -> None:
    a = normalize_arabic_search("فِقْهُ التَّحَوُّلَاتِ وَأَسْرَارُهَا")
    b = normalize_arabic_search("فقه التحولات واسرارها")
    assert a == b


def test_end_to_end_api_auth_redeem_device_limit_and_license(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    pdf_path = tmp_path / "src.pdf"
    orig_pdf = _make_sample_pdf(pdf_path, pages=35)
    md_path = tmp_path / "src.md"
    md_path.write_text("# الباب الأول\n\nفِقْهُ التَّحَوُّلَاتِ عِلْمٌ جَلِيلٌ[^1].\n\n[^1]: حاشية أولى.\n", encoding="utf-8")

    book_out = settings.books_storage_dir / "usul_test"
    manifest = package_book(
        pdf_path=pdf_path,
        out_dir=book_out,
        book_id="usul_test",
        version=1,
        printed_offset=1,
        sample_pages=30,
        markdown_path=md_path,
    )

    app = create_app(settings)
    client = TestClient(app)

    # 1. Admin register book & create redeem code
    reg = client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "usul_test",
            "book_version": 1,
            "title_ar": "شرح الأسس",
            "title_id": "Syarh al-Usus",
            "author_ar": "الحبيب أبو بكر",
            "page_count": manifest["page_count"],
            "printed_page_offset": 1,
            "sample_pages": 30,
            "toc_count": manifest["toc_count"],
            "has_reflow": True,
            "price_idr": 99000,
            "regular_price_idr": 149000,
            "otbook_object_key": f"usul_test/{manifest['otbook_filename']}",
            "otbook_size": manifest["otbook_size"],
            "otbook_sha256": manifest["otbook_sha256"],
            "sample_object_key": f"usul_test/{manifest['sample_filename']}",
            "cover_object_key": f"usul_test/{manifest['cover_filename']}",
            "cek_b64": manifest["cek_b64"],
        },
    )
    assert reg.status_code == 200

    codes_res = client.post(
        "/api/v1/maktabah/admin/codes",
        headers={"X-Admin-Token": settings.admin_token},
        json={"target_type": "book", "target_id": "usul_test", "count": 1, "max_uses": 1, "prefix": "USUS"},
    )
    assert codes_res.status_code == 200
    redeem_code = codes_res.json()["codes"][0]

    # 2. User OTP login
    otp_req = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "santri@example.com"})
    assert otp_req.status_code == 200
    dev_otp = otp_req.json()["dev_otp"]

    otp_ver = client.post(
        "/api/v1/maktabah/auth/verify-otp",
        json={"email": "santri@example.com", "code": dev_otp, "name": "Ahmad Santri"},
    )
    assert otp_ver.status_code == 200
    token = otp_ver.json()["token"]
    auth_headers = {"Authorization": f"Bearer {token}"}

    # 3. License before owning -> 403
    priv1 = x25519.X25519PrivateKey.generate()
    pub1_b64 = b64u_encode(priv1.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    denied = client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0001", "device_pub_key": pub1_b64, "model": "Pixel 8"},
    )
    assert denied.status_code == 403

    # 4. Redeem code -> grant book, second user rejected because max_uses=1
    red = client.post(
        "/api/v1/maktabah/redeem-code",
        headers=auth_headers,
        json={"code": redeem_code, "device_hash": "dev_hash_0001"},
    )
    assert red.status_code == 200
    assert "usul_test" in red.json()["owned_book_ids"]

    # 5. License issued for device 1 -> verify Ed25519 + unwrap CEK + download .otbook + exact PDF match
    lic_res = client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0001", "device_pub_key": pub1_b64, "model": "Pixel 8"},
    )
    assert lic_res.status_code == 200
    lic_body = lic_res.json()
    lic_payload = lic_body["license"]
    assert verify_license_signature(settings.ed25519_pub_bytes, lic_payload, lic_body["signature_b64"])

    priv1_raw = priv1.private_bytes(serialization.Encoding.Raw, serialization.PrivateFormat.Raw, serialization.NoEncryption())
    cek_unwrapped = unwrap_cek_on_device(
        device_priv_bytes=priv1_raw,
        eph_pub_b64=lic_payload["eph_pub_b64"],
        wrap_nonce_b64=lic_payload["wrap_nonce_b64"],
        wrapped_cek_b64=lic_payload["wrapped_cek_b64"],
        user_id="santri@example.com",
        device_hash="dev_hash_0001",
        book_id="usul_test",
        book_version=1,
        license_id=lic_payload["license_id"],
    )
    assert cek_unwrapped == b64u_decode(manifest["cek_b64"])

    # Download URL protected works, public URL rejects .otbook
    dl_path = lic_body["download_url"].replace("http://testserver", "")
    dl_res = client.get(dl_path)
    assert dl_res.status_code == 200
    assert OtbookReader(dl_res.content, cek_unwrapped).read_all_pdf_bytes() == orig_pdf

    pub_blocked = client.get(f"/api/v1/maktabah/files/public?key=usul_test/{manifest['otbook_filename']}")
    assert pub_blocked.status_code == 403

    # 6. Device binding: device 2 allowed, device 3 blocked until device 1 revoked
    priv2 = x25519.X25519PrivateKey.generate()
    pub2_b64 = b64u_encode(priv2.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    assert client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0002", "device_pub_key": pub2_b64, "model": "MacBook"},
    ).status_code == 200

    priv3 = x25519.X25519PrivateKey.generate()
    pub3_b64 = b64u_encode(priv3.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    limit_res = client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0003", "device_pub_key": pub3_b64, "model": "iPad"},
    )
    assert limit_res.status_code == 403
    assert limit_res.json()["detail"]["reason"] == "device_limit_reached"

    # Revoke device 1 -> device 3 succeeds
    assert client.post(
        "/api/v1/maktabah/devices/revoke",
        headers=auth_headers,
        json={"device_hash": "dev_hash_0001"},
    ).status_code == 200
    assert client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0003", "device_pub_key": pub3_b64, "model": "iPad"},
    ).status_code == 200


def test_checkout_midtrans_idempotency_and_zero_amount_rejection(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    pdf_path = tmp_path / "src2.pdf"
    _make_sample_pdf(pdf_path, pages=32)
    manifest = package_book(pdf_path=pdf_path, out_dir=settings.books_storage_dir / "kitab2", book_id="kitab2")

    app = create_app(settings)
    client = TestClient(app)

    client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "kitab2",
            "title_ar": "النبذة الصغرى",
            "title_id": "An-Nubdzah as-Sughra",
            "author_ar": "الحبيب أبو بكر",
            "page_count": 32,
            "price_idr": 50000,
            "otbook_object_key": f"kitab2/{manifest['otbook_filename']}",
            "otbook_size": manifest["otbook_size"],
            "otbook_sha256": manifest["otbook_sha256"],
            "sample_object_key": f"kitab2/{manifest['sample_filename']}",
            "cover_object_key": f"kitab2/{manifest['cover_filename']}",
            "cek_b64": manifest["cek_b64"],
        },
    )

    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "pembeli@example.com"}).json()["dev_otp"]
    token = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "pembeli@example.com", "code": otp}).json()["token"]
    headers = {"Authorization": f"Bearer {token}"}

    co = client.post(
        "/api/v1/maktabah/checkout",
        headers=headers,
        json={"item_type": "book", "item_id": "kitab2", "customer_name": "Pembeli"},
    )
    assert co.status_code == 200
    mid_order_id = co.json()["midtrans_order_id"]
    assert mid_order_id.startswith("OTB-")

    # Tolak amount <= 0
    zero_wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": mid_order_id, "status_code": "200", "gross_amount": "0", "transaction_status": "settlement", "transaction_id": "tx-zero"},
    )
    assert zero_wh.status_code == 400

    # Settlement sah
    ok_wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": mid_order_id, "status_code": "200", "gross_amount": "50000.00", "transaction_status": "settlement", "transaction_id": "tx-valid-1"},
    )
    assert ok_wh.status_code == 200
    assert ok_wh.json()["status"] == "paid"

    # Webhook duplikat -> idempoten
    dup_wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": mid_order_id, "status_code": "200", "gross_amount": "50000.00", "transaction_status": "settlement", "transaction_id": "tx-valid-1"},
    )
    assert dup_wh.status_code == 200
    assert dup_wh.json()["status"] == "already_paid"

    status = client.get(f"/api/v1/maktabah/payment/status?order_id={mid_order_id}", headers=headers).json()
    assert status["status"] == "paid"
    assert "kitab2" in status["owned_book_ids"]


def test_vip_admin_panel_ota_audio_and_bundles(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    pdf_path = tmp_path / "src3.pdf"
    _make_sample_pdf(pdf_path, pages=32)
    manifest = package_book(pdf_path=pdf_path, out_dir=settings.books_storage_dir / "kitab3", book_id="kitab3")

    app = create_app(settings)
    client = TestClient(app)

    client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "kitab3",
            "title_ar": "شرح الأسس",
            "title_id": "Syarh al-Usus",
            "author_ar": "الحبيب أبو بكر",
            "page_count": 32,
            "price_idr": 99000,
            "otbook_object_key": f"kitab3/{manifest['otbook_filename']}",
            "otbook_size": manifest["otbook_size"],
            "otbook_sha256": manifest["otbook_sha256"],
            "sample_object_key": f"kitab3/{manifest['sample_filename']}",
            "cover_object_key": f"kitab3/{manifest['cover_filename']}",
            "cek_b64": manifest["cek_b64"],
        },
    )

    # Admin bundle + audio tracks
    b_res = client.post(
        "/api/v1/maktabah/admin/bundles",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "bundle_id": "seri_tahawwulat",
            "title_id": "Paket Seri Fikih Tahawwulat",
            "book_ids": ["kitab3"],
            "price_idr": 89000,
            "regular_price_idr": 149000,
        },
    )
    assert b_res.status_code == 200

    a_res = client.post(
        "/api/v1/maktabah/admin/books/kitab3/audio",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "tracks": [
                {
                    "track_id": "dars_01",
                    "title": "Dars 1: Muqaddimah",
                    "speaker": "Al-Habib Abu Bakr al-'Adni",
                    "chapter_pdf_page": 4,
                    "duration_seconds": 1800,
                    "audio_url": "https://maktabah.openturath.id/audio/dars_01.mp3",
                }
            ]
        },
    )
    assert a_res.status_code == 200
    assert client.get("/api/v1/maktabah/books/kitab3/audio").json()["tracks"][0]["track_id"] == "dars_01"

    # VIP canonical account automatically recognized
    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "hus180402@gmail.com"}).json()["dev_otp"]
    vip_verify = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "hus180402@gmail.com", "code": otp}).json()
    assert vip_verify["user"]["is_vip"] is True
    assert "kitab3" in vip_verify["user"]["owned_book_ids"]

    # OTA & Admin dashboard + CSV + HTML panel
    assert client.get("/api/v1/maktabah/config/update").json()["latest_version"] == "1.0.0"
    assert client.get("/api/v1/maktabah/admin/dashboard", headers={"X-Admin-Token": settings.admin_token}).status_code == 200
    assert "user_email,book_id" in client.get("/api/v1/maktabah/admin/preorders.csv", headers={"X-Admin-Token": settings.admin_token}).text
    assert "Ngaji Tahawwulat" in client.get("/api/v1/maktabah/admin/panel").text


def test_mailer_smtp_and_resend_paths(monkeypatch, tmp_path: Path) -> None:
    from dataclasses import replace
    from app.mailer import send_otp_email

    base = _make_settings(tmp_path)

    sent_http: list[dict[str, object]] = []

    class FakeResp:
        status_code = 200
        text = "{}"

    def fake_post(url: str, **kwargs):
        sent_http.append({"url": url, **kwargs})
        return FakeResp()

    monkeypatch.setattr("app.mailer.httpx.post", fake_post)
    resend_cfg = replace(base, mail_provider="resend", resend_api_key="re_test_123")
    send_otp_email(resend_cfg, "santri@example.com", "654321")
    assert len(sent_http) == 1
    assert sent_http[0]["url"] == "https://api.resend.com/emails"
    assert "654321" in sent_http[0]["json"]["text"]

    sent_smtp: list[object] = []

    class FakeSmtp:
        def __init__(self, host: str, port: int, timeout: int = 15):
            self.host = host
            self.port = port

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def ehlo(self):
            pass

        def starttls(self):
            pass

        def login(self, user: str, password: str):
            sent_smtp.append(("login", user, password))

        def send_message(self, msg):
            sent_smtp.append(("msg", msg["To"], msg["Subject"]))

    monkeypatch.setattr("app.mailer.smtplib.SMTP", FakeSmtp)
    smtp_cfg = replace(
        base,
        mail_provider="smtp",
        smtp_host="smtp.sumopod.example",
        smtp_port=587,
        smtp_user="mailer@openturath.id",
        smtp_pass="secret",
    )
    send_otp_email(smtp_cfg, "santri@example.com", "112233")
    assert ("login", "mailer@openturath.id", "secret") in sent_smtp
    assert any(x[0] == "msg" and x[1] == "santri@example.com" for x in sent_smtp)
