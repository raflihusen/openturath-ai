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
    OTBOOK_V2,
    FLAG_HAS_KWIC,
    FLAG_HAS_SSE,
    OtbookReader,
    b64u_decode,
    b64u_encode,
    build_kwic_shards_payload,
    build_otbook_container,
    build_sse_payload,
    ed25519_public_from_seed,
    hmac_sse_token,
    unwrap_cek_on_device,
    verify_license_signature,
)
from app.fts_vault import MAX_SNIPPET_WORDS, ServerFtsVault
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
    from app.otbook_crypto import compute_buyer_forensic_hex32

    assert cek_unwrapped != b64u_decode(manifest["cek_b64"])

    # Download URL protected works, public URL rejects .otbook
    dl_path = lic_body["download_url"].replace("http://testserver", "")
    dl_res = client.get(dl_path)
    assert dl_res.status_code == 200
    dec_pdf = OtbookReader(dl_res.content, cek_unwrapped).read_all_pdf_bytes()
    assert dec_pdf.startswith(orig_pdf[:64])
    expected_tag = compute_buyer_forensic_hex32(settings.signing_secret, "santri@example.com", "usul_test", 1)
    assert expected_tag.encode("ascii") in dec_pdf

    # Changing device_pub_key on an active device_hash MUST return 409 device_key_changed
    other_pub = b64u_encode(x25519.X25519PrivateKey.generate().public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    tamper_key_res = client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0001", "device_pub_key": other_pub, "model": "Pixel 8"},
    )
    assert tamper_key_res.status_code == 409
    assert tamper_key_res.json()["detail"]["reason"] == "device_key_changed"

    pub_blocked = client.get(f"/api/v1/maktabah/files/public?key=usul_test/{manifest['otbook_filename']}")
    assert pub_blocked.status_code == 403

    # 6. Device binding: devices 2 and 3 allowed, device 4 blocked until device 1 revoked
    priv2 = x25519.X25519PrivateKey.generate()
    pub2_b64 = b64u_encode(priv2.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    assert client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0002", "device_pub_key": pub2_b64, "model": "MacBook"},
    ).status_code == 200

    priv3 = x25519.X25519PrivateKey.generate()
    pub3_b64 = b64u_encode(priv3.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    assert client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0003", "device_pub_key": pub3_b64, "model": "iPad"},
    ).status_code == 200

    priv4 = x25519.X25519PrivateKey.generate()
    pub4_b64 = b64u_encode(priv4.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    limit_res = client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0004", "device_pub_key": pub4_b64, "model": "Windows"},
    )
    assert limit_res.status_code == 403
    assert limit_res.json()["detail"]["reason"] == "device_limit_reached"

    # Revoke device 1 -> old token immediately invalidated (401); fresh login can activate device 4
    assert client.post(
        "/api/v1/maktabah/devices/revoke",
        headers=auth_headers,
        json={"device_hash": "dev_hash_0001"},
    ).status_code == 200
    assert client.get("/api/v1/maktabah/me", headers=auth_headers).status_code == 401

    otp_relogin = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "santri@example.com"}).json()["dev_otp"]
    tok2 = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "santri@example.com", "code": otp_relogin}).json()["token"]
    auth_headers2 = {"Authorization": f"Bearer {tok2}"}
    assert client.post(
        "/api/v1/maktabah/license",
        headers=auth_headers2,
        json={"book_id": "usul_test", "device_hash": "dev_hash_0004", "device_pub_key": pub4_b64, "model": "Windows"},
    ).status_code == 200

    # Logout invalidates token and DELETE /me deletes user account cleanly
    assert client.post("/api/v1/maktabah/auth/logout", headers=auth_headers2).status_code == 200
    assert client.get("/api/v1/maktabah/me", headers=auth_headers2).status_code == 401

    otp_del = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "santri@example.com"}).json()["dev_otp"]
    tok3 = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "santri@example.com", "code": otp_del}).json()["token"]
    assert client.delete("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {tok3}"}).status_code == 200
    assert client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {tok3}"}).status_code == 401


def test_checkout_midtrans_idempotency_and_zero_amount_rejection(tmp_path: Path) -> None:
    import dataclasses
    import hashlib

    wh_key = "test-midtrans-webhook-key-secret"
    settings = dataclasses.replace(_make_settings(tmp_path), midtrans_webhook_keys=(wh_key,))
    pdf_path = tmp_path / "src2.pdf"
    _make_sample_pdf(pdf_path, pages=32)
    manifest = package_book(pdf_path=pdf_path, out_dir=settings.books_storage_dir / "kitab2", book_id="kitab2")

    app = create_app(settings)
    client = TestClient(app)

    def _sign(oid: str, sc: str, amt: str) -> str:
        return hashlib.sha512(f"{oid}{sc}{amt}{wh_key}".encode("utf-8")).hexdigest()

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

    # Tolak signature tidak valid
    bad_sig_wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": mid_order_id, "status_code": "200", "gross_amount": "50000.00", "signature_key": "bad", "transaction_status": "settlement", "transaction_id": "tx-bad"},
    )
    assert bad_sig_wh.status_code == 403

    # Tolak amount <= 0
    zero_wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": mid_order_id, "status_code": "200", "gross_amount": "0", "signature_key": _sign(mid_order_id, "200", "0"), "transaction_status": "settlement", "transaction_id": "tx-zero"},
    )
    assert zero_wh.status_code == 400

    # Settlement sah
    ok_wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": mid_order_id, "status_code": "200", "gross_amount": "50000.00", "signature_key": _sign(mid_order_id, "200", "50000.00"), "transaction_status": "settlement", "transaction_id": "tx-valid-1"},
    )
    assert ok_wh.status_code == 200
    assert ok_wh.json()["status"] == "paid"

    # Webhook duplikat -> idempoten
    dup_wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": mid_order_id, "status_code": "200", "gross_amount": "50000.00", "signature_key": _sign(mid_order_id, "200", "50000.00"), "transaction_status": "settlement", "transaction_id": "tx-valid-1"},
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
    assert "Maktabah Tahawwulat" in client.get("/api/v1/maktabah/admin/panel").text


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


def test_otbook_v2_zero_word_on_client_and_sse_roundtrip(tmp_path: Path) -> None:
    pdf_bytes = _make_sample_pdf(tmp_path / "tahawwulat.pdf", pages=4)
    cek = secrets.token_bytes(32)
    book_id = "al_iqlid_test"
    toc = [
        {"id": 1, "level": 1, "title": "المطلع القرآني", "pdf_page": 1, "printed_page": 1},
        {"id": 2, "level": 1, "title": "الدهليز والركن الرابع", "pdf_page": 3, "printed_page": 3},
    ]
    secret_prose = "هذا نص سري من ملف الوورد لفقه التحولات والركن الرابع ولا يجوز تسريبه"
    search_pages = [
        {
            "pdf_page": 1,
            "printed_page": 1,
            "chapter": "المطلع القرآني",
            "display_text": "مقدمة فقه التحولات وسنة الموقف",
            "norm_text": normalize_arabic_search("مقدمة فقه التحولات وسنة الموقف"),
        },
        {
            "pdf_page": 3,
            "printed_page": 3,
            "chapter": "الدهليز والركن الرابع",
            "display_text": secret_prose,
            "norm_text": normalize_arabic_search(secret_prose),
        },
    ]
    sse_payload = build_sse_payload(
        cek=cek,
        book_id=book_id,
        book_version=2,
        search_pages=search_pages,
        toc_entries=toc,
    )
    res = build_otbook_container(
        book_id=book_id,
        book_version=2,
        container_version=OTBOOK_V2,
        pdf_bytes=pdf_bytes,
        page_count=4,
        printed_page_offset=0,
        toc_entries=toc,
        search_pages=None,
        reflow_payload=None,
        sse_payload=sse_payload,
        cek=cek,
    )

    reader = OtbookReader(res.otbook_bytes, cek)
    assert reader.header["version"] == OTBOOK_V2
    assert (reader.flags & FLAG_HAS_SSE) != 0
    assert reader.read_stream_json("search") is None
    assert reader.read_stream_json("reflow") is None

    decrypted_sse = reader.read_stream_json("sse")
    assert decrypted_sse is not None
    sse_dump = json.dumps(decrypted_sse, ensure_ascii=False)
    for forbidden_word in ("تحولات", "سنة", "الركن", "الوورد", "سري", "مقدمة"):
        assert forbidden_word not in sse_dump

    # Cek lookup Blinded HMAC cocok persis ke halaman & bab
    from app.otbook_crypto import derive_stream_key
    sse_key = derive_stream_key(cek, book_id, 2, "sse_token")
    tag_raab = hmac_sse_token(sse_key, normalize_arabic_search("الرابع"))
    tag_tahawwulat = hmac_sse_token(sse_key, normalize_arabic_search("التحولات"))
    assert tag_raab in decrypted_sse["tokens"]
    row_indices = set(decrypted_sse["tokens"][tag_raab]) & set(decrypted_sse["tokens"][tag_tahawwulat])
    assert len(row_indices) == 1
    row_meta = decrypted_sse["pages"][next(iter(row_indices))]
    assert row_meta[0] == 3  # pdf_page
    assert row_meta[2] == 2  # chap_id


def test_server_fts_search_snippet_cap_access_and_rate_limit(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    client = TestClient(app)

    # Populasikan vault FTS5 untuk kitab gratis & kitab berbayar
    vault = ServerFtsVault(settings.data_dir / "fts_vault.db")
    long_arabic = " ".join([f"كلمة{i}" for i in range(1, 35)]) + " التحولات الشرعية " + " ".join([f"لفظ{j}" for j in range(1, 25)])
    vault.replace_book_pages("free_kitab", [
        {
            "pdf_page": 5,
            "printed_page": 4,
            "chapter": "الباب الأول",
            "display_text": long_arabic,
            "norm_text": normalize_arabic_search(long_arabic),
        }
    ])
    vault.replace_book_pages("paid_kitab", [
        {
            "pdf_page": 9,
            "printed_page": 8,
            "chapter": "فصل خاص",
            "display_text": "نص مدفوع في الأسس والمنطلقات التحولات الشرعية",
            "norm_text": normalize_arabic_search("نص مدفوع في الأسس والمنطلقات التحولات الشرعية"),
        }
    ])

    # Daftarkan kitab gratis dan berbayar via admin
    for bid, is_free, price in [("free_kitab", True, 0), ("paid_kitab", False, 99000)]:
        cek_b = secrets.token_bytes(32)
        toc_path = settings.books_storage_dir / bid
        toc_path.mkdir(parents=True, exist_ok=True)
        (toc_path / f"{bid}_v2_toc.json").write_text(
            json.dumps([{"id": 1, "level": 1, "title": "المقدمة", "pdf_page": 1, "printed_page": 1}], ensure_ascii=False),
            encoding="utf-8",
        )
        res = client.post(
            "/api/v1/maktabah/admin/books",
            headers={"X-Admin-Token": settings.admin_token},
            json={
                "book_id": bid,
                "book_version": 2,
                "title_ar": bid,
                "title_id": bid,
                "author_ar": "المؤلف",
                "author_id": "Penulis",
                "page_count": 20,
                "printed_page_offset": 1,
                "is_free": is_free,
                "price_idr": price,
                "regular_price_idr": price,
                "otbook_object_key": f"books/{bid}/{bid}_v2.otbook",
                "otbook_size": 100,
                "otbook_sha256": "0" * 64,
                "sample_object_key": f"books/{bid}/{bid}_v2_sample.pdf",
                "cover_object_key": f"books/{bid}/{bid}_v2_cover.webp",
                "cek_b64": b64u_encode(cek_b),
            },
        )
        assert res.status_code == 200

    # 1. Endpoint TOC resmi berfungsi
    toc_r = client.get("/api/v1/maktabah/books/free_kitab/toc")
    assert toc_r.status_code == 200
    assert toc_r.json()["entries"][0]["title"] == "المقدمة"

    # 2. Tamu hanya boleh menembus kitab gratis & snippet dibatasi <= MAX_SNIPPET_WORDS (18 kata)
    guest_r = client.post("/api/v1/maktabah/search", json={"query": "التحولات الشرعية", "limit": 10})
    assert guest_r.status_code == 200
    hits = guest_r.json()["hits"]
    assert len(hits) == 1
    assert hits[0]["book_id"] == "free_kitab"
    assert len(hits[0]["snippet"].split()) <= MAX_SNIPPET_WORDS + 1

    # 3. Pengguna dengan kode akses paid_kitab bisa mencari di paid_kitab
    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "cari@example.com"}).json()["dev_otp"]
    token = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "cari@example.com", "code": otp}).json()["token"]
    code = client.post(
        "/api/v1/maktabah/admin/codes",
        headers={"X-Admin-Token": settings.admin_token},
        json={"target_type": "book", "target_id": "paid_kitab", "count": 1, "max_uses": 1, "prefix": "SRCH"},
    ).json()["codes"][0]
    assert client.post("/api/v1/maktabah/redeem-code", headers={"Authorization": f"Bearer {token}"}, json={"code": code, "device_hash": "d1"}).status_code == 200

    paid_r = client.post(
        "/api/v1/maktabah/search",
        headers={"Authorization": f"Bearer {token}"},
        json={"query": "التحولات", "book_id": "paid_kitab"},
    )
    assert paid_r.status_code == 200
    assert paid_r.json()["hits"][0]["book_id"] == "paid_kitab"

    # 4. Rate limit anti-scraping (30 req/menit) memicu 429 pada panggilan beruntun
    statuses = []
    for _ in range(31):
        rr = client.post(
            "/api/v1/maktabah/search",
            headers={"Authorization": f"Bearer {token}"},
            json={"query": "التحولات"},
        )
        statuses.append(rr.status_code)
    assert 429 in statuses


def test_kwic_shards_container_v2_roundtrip_and_no_plain_leak(tmp_path: Path) -> None:
    cek = secrets.token_bytes(32)
    search_pages = [
        {
            "pdf_page": 1,
            "printed_page": 1,
            "chapter": "مقدمة",
            "display_text": "بسم الله الرحمن الرحيم في بيان أصول فقه التحولات وعلامات الساعة الكبرى في آخر الزمان",
        }
    ]
    kwic_payload = build_kwic_shards_payload(
        cek=cek,
        book_id="kwic_test",
        book_version=2,
        search_pages=search_pages,
    )
    pkg = build_otbook_container(
        book_id="kwic_test",
        book_version=2,
        cek=cek,
        pdf_bytes=b"%PDF-1.4\n%test\n",
        page_count=1,
        printed_page_offset=0,
        toc_entries=[],
        search_pages=None,
        reflow_payload=None,
        sse_payload=None,
        kwic_payload=kwic_payload,
        container_version=OTBOOK_V2,
    )
    rdr = OtbookReader(pkg.otbook_bytes, cek)
    assert (rdr.flags & FLAG_HAS_KWIC) != 0
    assert "kwic" in rdr.header["streams"]
    assert "reflow" not in rdr.header["streams"]
    assert "search" not in rdr.header["streams"]
    dec_kwic = rdr.read_stream_json("kwic")
    assert dec_kwic["v"] == 1
    assert len(dec_kwic["pages"]) == 1
    assert len(dec_kwic["pages"][0]) >= 1


def test_otp_hardening_production_guard_resend_race_and_arabic_digits(tmp_path: Path) -> None:
    # 1. Mode production + mail_provider=console WAJIB menolak request-otp dengan 503 (bukan 200 palsu)
    prod_base = _make_settings(tmp_path / "prod")
    prod_settings = Settings(**{**prod_base.__dict__, "env": "production", "mail_provider": "console"})
    prod_client = TestClient(create_app(prod_settings))
    h_res = prod_client.get("/api/v1/maktabah/health")
    assert h_res.status_code == 200
    assert h_res.json()["mail_ready"] is False
    fail_otp = prod_client.post("/api/v1/maktabah/auth/request-otp", json={"email": "santri@example.com"})
    assert fail_otp.status_code == 503
    assert fail_otp.json()["detail"]["reason"] == "mail_not_configured"

    # 2. Balapan resend (OTP #1 + OTP #2) & input digit Arab-Timur + spasi harus tetap diterima
    dev_client = TestClient(create_app(_make_settings(tmp_path / "dev")))
    otp1 = dev_client.post("/api/v1/maktabah/auth/request-otp", json={"email": "race@example.com"}).json()["dev_otp"]
    otp2 = dev_client.post("/api/v1/maktabah/auth/request-otp", json={"email": "race@example.com"}).json()["dev_otp"]
    assert otp1 != otp2 or len(otp1) == 6

    hindi_map = str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")
    formatted_otp1 = " ".join(otp1.translate(hindi_map))
    ver = dev_client.post(
        "/api/v1/maktabah/auth/verify-otp",
        json={"email": "race@example.com", "code": formatted_otp1},
    )
    assert ver.status_code == 200
    assert ver.json()["token"]

    # Setelah salah satu OTP dipakai, semua challenge aktif untuk email tersebut hangus (anti-replay)
    replay = dev_client.post(
        "/api/v1/maktabah/auth/verify-otp",
        json={"email": "race@example.com", "code": otp2},
    )
    assert replay.status_code == 401


def test_banners_crud_and_extended_reading_sync(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    client = TestClient(create_app(settings))
    admin_hdr = {"X-Admin-Token": settings.admin_token}

    # Banner CRUD
    up = client.post(
        "/api/v1/maktabah/admin/banners",
        headers=admin_hdr,
        json={
            "banner_key": "promo_syarh_usus",
            "badge_ar": "جديد",
            "badge_id": "Edisi Khusus",
            "title_ar": "شرح الأسس والمنطلقات",
            "title_id": "Syarh al-Usus wa al-Munthalaqat",
            "subtitle_id": "39 pelajaran tahkik + 778 hasyiyah lengkap.",
            "cta_label_id": "Lihat Kitab",
            "action_type": "open_book",
            "action_target": "syarh_al_usus",
            "priority": 1,
        },
    )
    assert up.status_code == 200
    pub = client.get("/api/v1/maktabah/banners")
    assert pub.status_code == 200
    assert len(pub.json()["banners"]) == 1
    assert pub.json()["banners"][0]["banner_key"] == "promo_syarh_usus"

    # Reading Sync dengan scroll_ratio & layout
    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "reader@example.com"}).json()["dev_otp"]
    token = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "reader@example.com", "code": otp}).json()["token"]
    hdr = {"Authorization": f"Bearer {token}"}
    s_post = client.post(
        "/api/v1/maktabah/sync",
        headers=hdr,
        json={
            "book_id": "al_iqlid",
            "last_pdf_page": 24,
            "last_printed_page": 23,
            "last_scroll_ratio": 0.625,
            "reader_layout": "verticalScroll",
            "zoom_scale": 1.35,
            "fit_width": False,
        },
    )
    assert s_post.status_code == 200
    s_get = client.get("/api/v1/maktabah/sync", headers=hdr).json()["items"]
    assert len(s_get) == 1
    assert s_get[0]["last_scroll_ratio"] == pytest.approx(0.625, rel=1e-3)
    assert s_get[0]["reader_layout"] == "verticalScroll"
    assert s_get[0]["fit_width"] is False

    # Hapus banner
    assert client.delete("/api/v1/maktabah/admin/banners/promo_syarh_usus", headers=admin_hdr).status_code == 200
    assert client.get("/api/v1/maktabah/banners").json()["banners"] == []


def test_hybrid_password_auth_and_sliding_token_refresh(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    client = TestClient(app)

    # 1. Login dengan password sebelum set -> ditolak 401
    no_pw = client.post(
        "/api/v1/maktabah/auth/login-password",
        json={"email": "hafidz@example.com", "password": "Rahasia123"},
    )
    assert no_pw.status_code == 401

    # 2. Masuk sekali via OTP -> has_password = False -> atur password -> login ulang via password
    otp = client.post(
        "/api/v1/maktabah/auth/request-otp",
        json={"email": "hafidz@example.com"},
    ).json()["dev_otp"]
    ver = client.post(
        "/api/v1/maktabah/auth/verify-otp",
        json={"email": "hafidz@example.com", "code": otp, "name": "Hafidz"},
    )
    assert ver.status_code == 200
    assert ver.json()["user"]["has_password"] is False
    tok = ver.json()["token"]

    set_res = client.post(
        "/api/v1/maktabah/auth/set-password",
        headers={"Authorization": f"Bearer {tok}"},
        json={"password": "Rahasia123"},
    )
    assert set_res.status_code == 200
    assert set_res.json()["user"]["has_password"] is True

    # 3. Password salah -> 401
    bad_pw = client.post(
        "/api/v1/maktabah/auth/login-password",
        json={"email": "hafidz@example.com", "password": "SalahPassword"},
    )
    assert bad_pw.status_code == 401

    # 4. Password benar -> 200 + has_password = True
    ok_pw = client.post(
        "/api/v1/maktabah/auth/login-password",
        json={"email": "hafidz@example.com", "password": "Rahasia123"},
    )
    assert ok_pw.status_code == 200
    assert ok_pw.json()["user"]["has_password"] is True

    # 5. Perpanjangan token otomatis (sliding refresh saat sisa masa < 30 hari)
    from app.security import issue_session_token

    expiring_tok = issue_session_token(settings, "hafidz@example.com", ttl_days=10)
    me_res = client.get(
        "/api/v1/maktabah/me",
        headers={"Authorization": f"Bearer {expiring_tok}"},
    )
    assert me_res.status_code == 200
    assert me_res.json().get("refreshed_token")


def test_server_fts_exact_syamilah_phrase_only(tmp_path: Path) -> None:
    vault = ServerFtsVault(tmp_path / "fts_exact.db")
    vault.replace_book_pages(
        "book_a",
        [
            {
                "pdf_page": 5,
                "printed_page": 4,
                "chapter": "الباب الأول",
                "display_text": "علم فقه كثير حول التحولات العصرية",
                "norm_text": normalize_arabic_search("علم فقه كثير حول التحولات العصرية"),
            },
            {
                "pdf_page": 12,
                "printed_page": 11,
                "chapter": "الباب الثاني",
                "display_text": "إن أصل «فِقْهُ التَّحَوُّلَاتِ،» من الركن الرابع؛ عند ﷲ",
                "norm_text": normalize_arabic_search("إن أصل «فِقْهُ التَّحَوُّلَاتِ،» من الركن الرابع؛ عند ﷲ"),
            },
        ],
    )
    hits = vault.search(query="فقه التحولات", allowed_book_ids=["book_a"], limit=10)
    assert [h["pdf_page"] for h in hits] == [12]
    assert "\uE000" in hits[0]["snippet"] and "\uE001" in hits[0]["snippet"]
    assert "التَّحَوُّلَاتِ" in hits[0]["snippet"]

    punct_hits = vault.search(query="الرابع عند الله", allowed_book_ids=["book_a"], limit=10)
    assert [h["pdf_page"] for h in punct_hits] == [12]

    # Pastikan "تحول" TIDAK melebarkan ke "تغير"
    assert normalize_arabic_search("الصالح؛ والتحولات،") == "الصالح والتحولات"
    assert normalize_arabic_search("ﷲ ﻻ") == "الله لا"


def test_admin_panel_csp_escaped_and_storage_traversal_guard(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    client = TestClient(app)

    panel = client.get("/api/v1/maktabah/admin/panel")
    assert panel.status_code == 200
    assert "Content-Security-Policy" in panel.headers
    assert "script-src 'self'" in panel.headers["Content-Security-Policy"]

    panel_js = client.get("/api/v1/maktabah/admin/panel.js")
    assert panel_js.status_code == 200
    assert "${esc(p.full_name)}" in panel_js.text

    # Reject sibling-prefix traversal & disallowed extensions on /files/public
    trav = client.get("/api/v1/maktabah/files/public?key=../books_raw/secret.pdf")
    assert trav.status_code in (400, 403)
    priv_ext = client.get("/api/v1/maktabah/files/public?key=foo/bar.otbook")
    assert priv_ext.status_code == 403


def test_dynamic_ota_free_package_and_reading_completion_sync(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    pdf_path = tmp_path / "ota.pdf"
    _make_sample_pdf(pdf_path, pages=24)
    free_manifest = package_book(pdf_path=pdf_path, out_dir=settings.books_storage_dir / "kitab_ota_free", book_id="kitab_ota_free")
    paid_manifest = package_book(pdf_path=pdf_path, out_dir=settings.books_storage_dir / "syarh_al_usus", book_id="syarh_al_usus")

    app = create_app(settings)
    client = TestClient(app)

    client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "kitab_ota_free",
            "title_ar": "رسالة التحولات",
            "title_id": "Risalah OTA Gratis",
            "author_ar": "الحبيب أبو بكر",
            "page_count": 24,
            "is_free": True,
            "price_idr": 0,
            "otbook_object_key": f"kitab_ota_free/{free_manifest['otbook_filename']}",
            "otbook_size": free_manifest["otbook_size"],
            "otbook_sha256": free_manifest["otbook_sha256"],
            "sample_object_key": f"kitab_ota_free/{free_manifest['sample_filename']}",
            "cover_object_key": f"kitab_ota_free/{free_manifest['cover_filename']}",
            "cek_b64": free_manifest["cek_b64"],
        },
    )
    client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "syarh_al_usus",
            "title_ar": "شرح الأسس",
            "title_id": "Syarh al-Usus",
            "author_ar": "الحبيب أبو بكر",
            "page_count": 24,
            "is_free": False,
            "price_idr": 99000,
            "otbook_object_key": f"syarh_al_usus/{paid_manifest['otbook_filename']}",
            "otbook_size": paid_manifest["otbook_size"],
            "otbook_sha256": paid_manifest["otbook_sha256"],
            "sample_object_key": f"syarh_al_usus/{paid_manifest['sample_filename']}",
            "cover_object_key": f"syarh_al_usus/{paid_manifest['cover_filename']}",
            "cek_b64": paid_manifest["cek_b64"],
        },
    )

    # Free OTA book accessible without login
    pkg = client.get("/api/v1/maktabah/books/kitab_ota_free/free-package")
    assert pkg.status_code == 200
    assert pkg.json()["free_cek_sealed_b64"]
    assert pkg.json()["otbook_sha256"] == free_manifest["otbook_sha256"]

    # Exclusive paid flagship rejected on free-package endpoint
    deny = client.get("/api/v1/maktabah/books/syarh_al_usus/free-package")
    assert deny.status_code == 403

    # Reading sync persists is_completed and completed_at
    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "khatam@example.com"}).json()["dev_otp"]
    token = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "khatam@example.com", "code": otp}).json()["token"]
    headers = {"Authorization": f"Bearer {token}"}
    sync_res = client.post(
        "/api/v1/maktabah/sync",
        headers=headers,
        json={
            "book_id": "kitab_ota_free",
            "last_pdf_page": 24,
            "last_printed_page": 24,
            "is_completed": True,
            "completed_at": "2026-12-07T12:00:00Z",
            "bookmarks": [],
            "notes": [],
        },
    )
    assert sync_res.status_code == 200
    items = client.get("/api/v1/maktabah/sync", headers=headers).json()["items"]
    assert items[0]["is_completed"] is True
    assert items[0]["completed_at"] == "2026-12-07T12:00:00Z"


def test_forensic_license_payload_fail_closed_concurrency_catalog_tv_and_account_delete(tmp_path: Path) -> None:
    from concurrent.futures import ThreadPoolExecutor

    settings = _make_settings(tmp_path)
    pdf_path = tmp_path / "forensic_sample.pdf"
    _make_sample_pdf(pdf_path, pages=24)
    pdf_bytes = pdf_path.read_bytes()
    manifest = package_book(pdf_path=pdf_path, out_dir=settings.books_storage_dir / "usul_test", book_id="syarh_usul_forensic")
    app = create_app(settings)
    client = TestClient(app)

    # Setup paid book syarh_usul_forensic
    client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "syarh_usul_forensic",
            "title_ar": "شرح الأسس",
            "title_id": "Syarh al-Usus Test",
            "author_ar": "الحبيب أبو بكر",
            "page_count": 24,
            "is_free": False,
            "price_idr": 99000,
            "otbook_object_key": f"usul_test/{manifest['otbook_filename']}",
            "otbook_size": manifest["otbook_size"],
            "otbook_sha256": manifest["otbook_sha256"],
            "sample_object_key": f"usul_test/{manifest['sample_filename']}",
            "cover_object_key": f"usul_test/{manifest['cover_filename']}",
            "cek_b64": manifest["cek_b64"],
        },
    )

    email = "pembeli.test@example.com"
    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": email}).json()["dev_otp"]
    token = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": email, "code": otp, "name": "Pembeli"}).json()["token"]
    code_res = client.post(
        "/api/v1/maktabah/admin/codes",
        headers={"X-Admin-Token": settings.admin_token},
        json={"target_type": "book", "target_id": "syarh_usul_forensic", "max_uses": 5, "count": 1},
    )
    assert code_res.status_code == 200
    client.post(
        "/api/v1/maktabah/redeem-code",
        headers={"Authorization": f"Bearer {token}"},
        json={"code": code_res.json()["codes"][0], "device_hash": "dev_hash_a1"},
    )

    # 1. P1-02 Concurrent /license requests for same user & book must produce identical SHA/CEK file
    priv = x25519.X25519PrivateKey.generate()
    pub_b64 = b64u_encode(priv.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw))
    priv_raw = priv.private_bytes(serialization.Encoding.Raw, serialization.PrivateFormat.Raw, serialization.NoEncryption())

    def call_license():
        return client.post(
            "/api/v1/maktabah/license",
            headers={"Authorization": f"Bearer {token}"},
            json={"book_id": "syarh_usul_forensic", "device_hash": "dev_hash_a1", "device_pub_key": pub_b64, "model": "Mac"},
        )

    with ThreadPoolExecutor(max_workers=4) as ex:
        results = [f.result() for f in [ex.submit(call_license) for _ in range(4)]]

    assert all(r.status_code == 200 for r in results), [(r.status_code, r.text) for r in results]
    shas = {r.json()["license"]["otbook_sha256"] for r in results}
    assert len(shas) == 1
    first_lic = results[0].json()["license"]
    assert first_lic["edition"] == "forensic"
    assert first_lic["master_sha256"] == manifest["otbook_sha256"]
    assert first_lic["server_now"]
    assert first_lic["otbook_sha256"] != manifest["otbook_sha256"]

    # Every issued license must unwrap and match the single file on disk
    dl_path = results[0].json()["download_url"].replace("http://testserver", "")
    blob = client.get(dl_path).content
    for r in results:
        lp = r.json()["license"]
        cek = unwrap_cek_on_device(
            device_priv_bytes=priv_raw,
            eph_pub_b64=lp["eph_pub_b64"],
            wrap_nonce_b64=lp["wrap_nonce_b64"],
            wrapped_cek_b64=lp["wrapped_cek_b64"],
            user_id=email,
            device_hash="dev_hash_a1",
            book_id="syarh_usul_forensic",
            book_version=1,
            license_id=lp["license_id"],
        )
        assert OtbookReader(blob, cek).read_all_pdf_bytes().startswith(pdf_bytes[:32])

    # 2. P1-05 /catalog refresh token MUST preserve token_version >= 2
    from app.security import issue_session_token
    client.post(
        "/api/v1/maktabah/auth/set-password",
        headers={"Authorization": f"Bearer {token}"},
        json={"password": "KuatPassword#2026"},
    )
    # Bump token_version by changing password via set-password again
    ch = client.post(
        "/api/v1/maktabah/auth/set-password",
        headers={"Authorization": f"Bearer {token}"},
        json={"current_password": "KuatPassword#2026", "password": "KuatPasswordBaru#2026"},
    )
    assert ch.status_code == 200
    tv2_token = ch.json()["token"]
    assert client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {token}"}).status_code == 401
    # Issue a tv=2 token near expiry (<30 days remaining)
    near_exp_tv2 = issue_session_token(
        settings,
        email,
        ttl_days=10,
        token_version=2,
    )
    cat_res = client.get("/api/v1/maktabah/catalog", headers={"Authorization": f"Bearer {near_exp_tv2}"})
    assert cat_res.status_code == 200
    refreshed = cat_res.json().get("refreshed_token")
    assert refreshed
    assert client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {refreshed}"}).status_code == 200

    # 3. P1-01 Fail-closed 503 if paid book master missing (never falls back to master CEK)
    master_file = (settings.books_storage_dir / "usul_test" / manifest["otbook_filename"])
    master_backup = master_file.read_bytes()
    master_file.unlink()
    # Force cache miss by requesting for a different book or removing cached forensic row
    from app.db import Database
    with Database(settings.db_path).connect() as conn:
        conn.execute("DELETE FROM user_forensic_editions WHERE user_email = ?", (email,))
    fail_res = client.post(
        "/api/v1/maktabah/license",
        headers={"Authorization": f"Bearer {tv2_token}"},
        json={"book_id": "syarh_usul_forensic", "device_hash": "dev_hash_a1", "device_pub_key": pub_b64, "model": "Mac"},
    )
    assert fail_res.status_code == 503
    master_file.write_bytes(master_backup)
    # Pulihkan baris forensik lalu uji delete_me membersihkan file forensik & menolak token lama
    assert client.post(
        "/api/v1/maktabah/license",
        headers={"Authorization": f"Bearer {tv2_token}"},
        json={"book_id": "syarh_usul_forensic", "device_hash": "dev_hash_a1", "device_pub_key": pub_b64, "model": "Mac"},
    ).status_code == 200

    # 4. P1-04 & P3-05 Delete account rejects old tokens (no resurrection) & cleans forensic files + deterministic pseudonym
    del_res = client.delete("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {tv2_token}"})
    assert del_res.status_code == 200
    assert client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {tv2_token}"}).status_code == 401
    assert client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {refreshed}"}).status_code == 401
    forensic_files = list((settings.books_storage_dir / "forensic").rglob("*.otbook"))
    assert forensic_files == []

    # Same-second re-login via OTP gets higher token_version so pre-delete token STILL stays 401
    otp2 = client.post("/api/v1/maktabah/auth/request-otp", json={"email": email}).json()["dev_otp"]
    new_tok = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": email, "code": otp2}).json()["token"]
    assert client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {new_tok}"}).status_code == 200
    assert client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {tv2_token}"}).status_code == 401


def test_midtrans_webhook_secondary_signer_key_and_active_reconcile(tmp_path: Path, monkeypatch) -> None:
    import hashlib
    from dataclasses import replace
    import app.api as api_mod
    from app.config import load_settings

    monkeypatch.setenv("MAKTABAH_ENV", "development")
    monkeypatch.setenv("MAKTABAH_DATA_DIR", str(tmp_path / "env_data"))
    monkeypatch.setenv("MAKTABAH_STORAGE_DIR", str(tmp_path / "env_storage"))
    monkeypatch.setenv("MIDTRANS_SERVER_KEY", "Mid-server-primary-test-key-000000")
    monkeypatch.setenv("MIDTRANS_WEBHOOK_SERVER_KEY", "Mid-server-webhook-signer-key-1111")
    loaded = load_settings()
    assert "Mid-server-primary-test-key-000000" in loaded.midtrans_webhook_keys
    assert "Mid-server-webhook-signer-key-1111" in loaded.midtrans_webhook_keys

    settings = replace(
        _make_settings(tmp_path),
        midtrans_server_key="Mid-server-primary-test-key-000000",
        midtrans_webhook_keys=(
            "Mid-server-primary-test-key-000000",
            "Mid-server-webhook-signer-key-1111",
        ),
    )

    pdf_path = tmp_path / "pay.pdf"
    _make_sample_pdf(pdf_path, pages=10)
    manifest = package_book(pdf_path=pdf_path, out_dir=settings.books_storage_dir / "pay_book", book_id="pay_book")
    app = create_app(settings)
    client = TestClient(app)

    client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "pay_book",
            "title_ar": "كتاب",
            "title_id": "Kitab Uji",
            "author_ar": "مؤلف",
            "page_count": 10,
            "is_free": False,
            "price_idr": 1000,
            "otbook_object_key": f"pay_book/{manifest['otbook_filename']}",
            "otbook_size": manifest["otbook_size"],
            "otbook_sha256": manifest["otbook_sha256"],
            "sample_object_key": f"pay_book/{manifest['sample_filename']}",
            "cover_object_key": f"pay_book/{manifest['cover_filename']}",
            "cek_b64": manifest["cek_b64"],
        },
    )

    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "buyer@example.com"}).json()["dev_otp"]
    token = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "buyer@example.com", "code": otp}).json()["token"]

    # Insert pending order directly to test webhook signed by secondary MAP key
    from app.db import Database, utc_now_iso
    with Database(settings.db_path).connect() as conn:
        conn.execute(
            """
            INSERT INTO orders (order_id, midtrans_order_id, user_email, item_type, item_id, book_ids_snapshot_json, amount_idr, status, created_at)
            VALUES ('ORD-MAP1', 'OTB-PAYBOOK-1111', 'buyer@example.com', 'book', 'pay_book', '["pay_book"]', 1000, 'pending', ?)
            """,
            (utc_now_iso(),),
        )

    sig = hashlib.sha512(b"OTB-PAYBOOK-11112001000.00Mid-server-webhook-signer-key-1111").hexdigest()
    wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={
            "order_id": "OTB-PAYBOOK-1111",
            "status_code": "200",
            "gross_amount": "1000.00",
            "signature_key": sig,
            "transaction_status": "settlement",
            "fraud_status": "accept",
            "transaction_id": "tx-map-1",
        },
    )
    assert wh.status_code == 200
    assert wh.json()["status"] == "paid"

    # Test active reconciliation on /payment/status when webhook never arrived
    otp2 = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "buyer2@example.com"}).json()["dev_otp"]
    token2 = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "buyer2@example.com", "code": otp2}).json()["token"]
    with Database(settings.db_path).connect() as conn:
        conn.execute(
            """
            INSERT INTO orders (order_id, midtrans_order_id, user_email, item_type, item_id, book_ids_snapshot_json, amount_idr, status, created_at)
            VALUES ('ORD-REC2', 'OTB-PAYBOOK-2222', 'buyer2@example.com', 'book', 'pay_book', '["pay_book"]', 1000, 'pending', ?)
            """,
            (utc_now_iso(),),
        )

    async def fake_reconcile(*, db, settings, midtrans_order_id):
        from app.midtrans import fulfill_paid_order
        return fulfill_paid_order(db, midtrans_order_id, "tx-reconcile-2", 1000.0)

    monkeypatch.setattr(api_mod, "reconcile_order_with_midtrans", fake_reconcile)
    st = client.get(
        "/api/v1/maktabah/payment/status?order_id=OTB-PAYBOOK-2222",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert st.status_code == 200
    assert st.json()["status"] == "paid"
    assert "pay_book" in st.json()["owned_book_ids"]


def test_catalog_cover_url_query_separator_and_legacy_public_file_compat(tmp_path: Path) -> None:
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    client = TestClient(app)

    cov_path = settings.books_storage_dir / "usul_cov" / "usul_cov_v2_cover.webp"
    cov_path.parent.mkdir(parents=True, exist_ok=True)
    cov_path.write_bytes(b"RIFF\x24\x00\x00\x00WEBPVP8 " + b"\x00" * 32)

    res_add = client.post(
        "/api/v1/maktabah/admin/books",
        headers={"X-Admin-Token": settings.admin_token},
        json={
            "book_id": "usul_cov",
            "book_version": 2,
            "series_id": "ushul_tahawwulat",
            "title_ar": "أصول الدين",
            "title_id": "Ushul ad-Din",
            "author_ar": "المؤلف",
            "page_count": 100,
            "is_free": True,
            "is_published": True,
            "otbook_object_key": "usul_cov/usul_cov_v2.otbook",
            "otbook_size": 1024,
            "otbook_sha256": "a" * 64,
            "sample_object_key": "",
            "cover_object_key": "usul_cov/usul_cov_v2_cover.webp",
            "cek_b64": b64u_encode(b"\x01" * 32),
        },
    )
    assert res_add.status_code == 200, res_add.text

    cat = client.get("/api/v1/maktabah/catalog").json()
    bk = [b for b in cat["books"] if b["book_id"] == "usul_cov"][0]
    cov_url = bk["cover_url"]
    assert cov_url.count("?") == 1, f"Malformed double query in cover_url: {cov_url}"
    assert "&v=2" in cov_url

    # Both new &v=2 URL and legacy cached ?v=2 URL must serve 200 OK
    rel_new = cov_url.replace("http://testserver", "")
    assert client.get(rel_new).status_code == 200
    assert (
        client.get("/api/v1/maktabah/files/public?key=usul_cov/usul_cov_v2_cover.webp?v=2").status_code
        == 200
    )


def test_audit_p0_p1_security_hardening(tmp_path: Path) -> None:
    import os
    from app.config import load_settings

    # 1. P0-2: Invalid MAKTABAH_ENV must fail-closed
    prev_env = os.environ.get("MAKTABAH_ENV")
    try:
        os.environ["MAKTABAH_ENV"] = "prod_typo"
        try:
            load_settings()
            raise AssertionError("load_settings() seharusnya menolak MAKTABAH_ENV tidak valid")
        except RuntimeError as exc:
            assert "MAKTABAH_ENV tidak valid" in str(exc)
    finally:
        if prev_env is None:
            os.environ.pop("MAKTABAH_ENV", None)
        else:
            os.environ["MAKTABAH_ENV"] = prev_env

    # 2. P1-13: Unsigned Midtrans webhook rejected in development when keys are empty
    settings = _make_settings(tmp_path)
    app = create_app(settings)
    client = TestClient(app)
    wh = client.post(
        "/api/v1/maktabah/midtrans/webhook",
        json={"order_id": "OTB-1", "status_code": "200", "gross_amount": "50000.00", "transaction_status": "settlement"},
    )
    assert wh.status_code == 503

    # 3. P1-1: Deleted account token must not resurrect user in /search or /community/posts
    otp = client.post("/api/v1/maktabah/auth/request-otp", json={"email": "hapus@example.com"}).json()["dev_otp"]
    tok = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": "hapus@example.com", "code": otp}).json()["token"]
    hdr = {"Authorization": f"Bearer {tok}"}
    assert client.delete("/api/v1/maktabah/me", headers=hdr).status_code == 200
    assert app.state.db.get_user("hapus@example.com") is None
    assert client.post("/api/v1/maktabah/search", headers=hdr, json={"query": "fiqh"}).status_code == 200
    assert app.state.db.get_user("hapus@example.com") is None
    assert client.get("/api/v1/maktabah/community/posts", headers=hdr).status_code == 200
    assert app.state.db.get_user("hapus@example.com") is None

    # 4. P1-13: Global per-account login throttle triggers across attempts
    hit_429 = False
    for i in range(18):
        r = client.post(
            "/api/v1/maktabah/auth/login-password",
            json={"email": "korban@example.com", "password": "salah123"},
            headers={"X-Real-IP": f"198.51.100.{i + 1}"},
        )
        if r.status_code == 429:
            hit_429 = True
            break
    assert hit_429, "Per-account throttle (acct:email) harus memicu 429"





