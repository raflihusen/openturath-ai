"""Unit tests for security: Gmail normalization, disposable blocker, anti-SSRF Drive, magic bytes, signed URLs."""
import time
from pathlib import Path

import pytest

from app.db import Database
from app.security import (
    check_trial_abuse_guards,
    create_signed_download_token,
    extract_gdrive_file_id,
    is_disposable_email,
    normalize_email,
    register_trial_otp,
    validate_file_magic_bytes,
    verify_signed_download_token,
)


def test_gmail_normalization_and_disposable_blocker():
    assert normalize_email("A.B.C+trial1@googlemail.com") == "abc@gmail.com"
    assert normalize_email("a.b.c+trial2@gmail.com") == "abc@gmail.com"
    assert normalize_email("user+alias@Pesantren.ac.id") == "user@pesantren.ac.id"

    assert is_disposable_email("tester@yopmail.com") is True
    assert is_disposable_email("spam@mailinator.com") is True
    assert is_disposable_email("peneliti@uin-suka.ac.id") is False


def test_trial_abuse_and_daily_circuit_breaker(tmp_path: Path):
    db = Database(tmp_path / "test.db")
    e1 = normalize_email("a.b+1@gmail.com")
    e2 = normalize_email("ab+2@gmail.com")
    assert e1 == e2

    ok, _ = check_trial_abuse_guards(db, e1, daily_limit=2)
    assert ok is True

    register_trial_otp(db, "OTM-1", e1, "1.2.3.4", "hash1")
    with db.connect() as conn:
        conn.execute("UPDATE trial_guards SET verified = 1 WHERE order_id = 'OTM-1'")

    # Same Gmail via dot/+alias blocked
    ok2, msg2 = check_trial_abuse_guards(db, e2, daily_limit=2)
    assert ok2 is False
    assert "sudah pernah" in msg2

    # Second distinct user allowed, third hits daily circuit breaker (limit=2)
    other1 = normalize_email("peneliti1@example.org")
    register_trial_otp(db, "OTM-2", other1, "1.2.3.5", "hash2")
    with db.connect() as conn:
        conn.execute("UPDATE trial_guards SET verified = 1 WHERE order_id = 'OTM-2'")

    other2 = normalize_email("peneliti2@example.org")
    ok3, msg3 = check_trial_abuse_guards(db, other2, daily_limit=2)
    assert ok3 is False
    assert "harian" in msg3


def test_anti_ssrf_gdrive_extraction():
    assert extract_gdrive_file_id("https://drive.google.com/file/d/1AbCdEfGhIjKlMnOpQr/view?usp=sharing") == "1AbCdEfGhIjKlMnOpQr"
    assert extract_gdrive_file_id("https://drive.google.com/open?id=1AbCdEfGhIjKlMnOpQr") == "1AbCdEfGhIjKlMnOpQr"
    assert extract_gdrive_file_id("1AbCdEfGhIjKlMnOpQrStUv") == "1AbCdEfGhIjKlMnOpQrStUv"

    # Must reject internal/arbitrary URLs (anti-SSRF)
    assert extract_gdrive_file_id("http://169.254.169.254/latest/meta-data/") is None
    assert extract_gdrive_file_id("http://127.0.0.1:8092/api/v1/health") is None
    assert extract_gdrive_file_id("https://evil.example.com/file/d/1AbCdEfGhIjKlMnOpQr") is None


def test_magic_bytes_validation(tmp_path: Path):
    good_pdf = tmp_path / "good.pdf"
    good_pdf.write_bytes(b"%PDF-1.7\n%test")
    assert validate_file_magic_bytes(good_pdf) == "application/pdf"

    fake_pdf = tmp_path / "fake.pdf"
    fake_pdf.write_bytes(b"<html><script>alert(1)</script></html>")
    with pytest.raises(ValueError):
        validate_file_magic_bytes(fake_pdf)


def test_signed_download_token():
    secret = "super-secret-signing-key"
    tok, _ = create_signed_download_token(secret, "OTM-20261202-001", "final_zip", ttl_seconds=300)
    assert verify_signed_download_token(secret, "OTM-20261202-001", "final_zip", tok) is True
    assert verify_signed_download_token(secret, "OTM-20261202-001", "receipt", tok) is False
    assert verify_signed_download_token("wrong", "OTM-20261202-001", "final_zip", tok) is False

    # Expired token
    expired_tok, _ = create_signed_download_token(secret, "OTM-20261202-001", "final_zip", ttl_seconds=-5)
    assert verify_signed_download_token(secret, "OTM-20261202-001", "final_zip", expired_tok) is False
