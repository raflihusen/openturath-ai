"""Keamanan autentikasi OTP, token sesi, validasi email, dan pembatasan laju untuk Ngaji Tahawwulat."""
from __future__ import annotations

import hashlib
import hmac
import json
import os
import secrets
import time
from datetime import datetime, timedelta, timezone
from typing import Any

from app.config import Settings
from app.db import Database, utc_now_iso
from app.otbook_crypto import b64u_decode, b64u_encode

DISPOSABLE_DOMAINS = {
    "mailinator.com",
    "guerrillamail.com",
    "tempmail.com",
    "10minutemail.com",
    "yopmail.com",
    "trashmail.com",
    "sharklasers.com",
}

DEFAULT_VIP_EMAILS = {
    "ramah@ptct.net",
    "raflimaulan@gmail.com",
    "mas.raflihusen@gmail.com",
    "udinvoldigoad05@gmail.com",
    "macbookairm1ku@gmail.com",
    "hus180402@gmail.com",
    "prilatief@gmail.com",
    "alkhateeb23@gmail.com",
    "omarasb1441@gmail.com",
    "mohammedhalahdal@gmail.com",
    "alshykhkmalbahrmz@gmail.com",
    "ali.bafdhl36@gmail.com",
    "alhamodi65@gmail.com",
    "abualgilani2024@gmail.com",
    "abo.omar5539@gmail.com",
    "ahobh4241@gmail.com",
    "omar739037802@gmail.com",
    "yasser110271@gmail.com",
}


DEFAULT_ADMIN_EMAILS = {
    "mas.raflihusen@gmail.com",
    "hus180402@gmail.com",
    "raflimaulan@gmail.com",
}


def load_admin_emails() -> set[str]:
    admins = set(DEFAULT_ADMIN_EMAILS)
    env_raw = os.getenv("MAKTABAH_ADMIN_EMAILS", "").strip()
    if env_raw:
        for item in env_raw.split(","):
            clean = item.strip().lower()
            if clean:
                admins.add(clean)
    return admins


def is_admin_email(email: str) -> bool:
    return email.strip().lower() in load_admin_emails()


def load_vip_emails() -> set[str]:
    vips = set(DEFAULT_VIP_EMAILS) | load_admin_emails()
    env_raw = os.getenv("MAKTABAH_VIP_EMAILS", "").strip()
    if env_raw:
        for item in env_raw.split(","):
            clean = item.strip().lower()
            if clean:
                vips.add(clean)
    return vips


def is_vip_email(email: str) -> bool:
    return email.strip().lower() in load_vip_emails()


def normalize_email(email: str) -> str:
    clean = email.strip().lower()
    if "@" not in clean:
        raise ValueError("Format email tidak valid.")
    local, domain = clean.split("@", 1)
    if not local or "." not in domain:
        raise ValueError("Format email tidak valid.")
    if domain in DISPOSABLE_DOMAINS:
        raise ValueError("Email sekali pakai tidak diperbolehkan.")
    return f"{local}@{domain}"


def mask_watermark_label(name: str, email: str) -> str:
    clean_email = email.strip().lower()
    local, domain = clean_email.split("@", 1) if "@" in clean_email else (clean_email, "")
    prefix = local[:3] if len(local) >= 3 else local
    suffix = local[-2:] if len(local) >= 5 else ""
    masked_email = f"{prefix}***{suffix}@{domain}" if domain else prefix
    clean_name = name.strip() or prefix
    return f"{clean_name} · {masked_email}"


def _hash_otp(email: str, code: str, secret: str) -> str:
    msg = f"otp:{email.lower()}:{code}".encode("utf-8")
    return hmac.new(secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()


def normalize_otp_code(raw: str) -> str:
    """Menormalisasi input OTP (spasi, tanda hubung, serta digit Arab-Timur ٠-٩ / Persia ۰-۹)."""
    out: list[str] = []
    for ch in str(raw):
        if "0" <= ch <= "9":
            out.append(ch)
        elif "\u0660" <= ch <= "\u0669":
            out.append(str(ord(ch) - 0x0660))
        elif "\u06F0" <= ch <= "\u06F9":
            out.append(str(ord(ch) - 0x06F0))
    return "".join(out)


def create_otp_challenge(db: Database, settings: Settings, email: str) -> str:
    clean = normalize_email(email)
    code = f"{secrets.randbelow(900000) + 100000}"
    now = datetime.now(timezone.utc)
    now_iso = now.strftime("%Y-%m-%dT%H:%M:%SZ")
    expires_at = (now + timedelta(minutes=15)).strftime("%Y-%m-%dT%H:%M:%SZ")
    code_hash = _hash_otp(clean, code, settings.signing_secret)
    with db.connect() as conn:
        conn.execute(
            "DELETE FROM otp_challenges WHERE email = ? AND expires_at < ?",
            (clean, now_iso),
        )
        conn.execute(
            """
            INSERT INTO otp_challenges (email, code_hash, attempts, expires_at, created_at)
            VALUES (?, ?, 0, ?, ?)
            """,
            (clean, code_hash, expires_at, now_iso),
        )
    return code


def verify_otp_challenge(db: Database, settings: Settings, email: str, code: str) -> bool:
    clean = normalize_email(email)
    clean_code = normalize_otp_code(code)
    if len(clean_code) != 6 or not clean_code.isdigit():
        return False
    now = datetime.now(timezone.utc)
    now_iso = now.strftime("%Y-%m-%dT%H:%M:%SZ")
    recent_cutoff = (now - timedelta(minutes=15)).strftime("%Y-%m-%dT%H:%M:%SZ")
    expected_hash = _hash_otp(clean, clean_code, settings.signing_secret)
    with db.connect() as conn:
        # Hitung kumulatif kegagalan OTP 15 menit terakhir agar resend tidak menambah kuota tebakan brute-force
        fail_row = conn.execute(
            """
            SELECT COALESCE(SUM(attempts), 0) AS total_attempts
            FROM otp_challenges
            WHERE email = ? AND created_at >= ?
            """,
            (clean, recent_cutoff),
        ).fetchone()
        if fail_row and int(fail_row["total_attempts"]) >= 8:
            return False

        # Terima hingga 2 kode OTP aktif terbaru dalam jendela pendek (anti balapan kirim ulang email)
        rows = conn.execute(
            """
            SELECT * FROM otp_challenges
            WHERE email = ? AND consumed_at IS NULL AND expires_at >= ? AND attempts < 5
            ORDER BY id DESC LIMIT 2
            """,
            (clean, now_iso),
        ).fetchall()
        if not rows:
            return False
        matched_row = next(
            (r for r in rows if hmac.compare_digest(r["code_hash"], expected_hash)),
            None,
        )
        if matched_row is None:
            conn.execute(
                "UPDATE otp_challenges SET attempts = attempts + 1 WHERE id = ?",
                (rows[0]["id"],),
            )
            return False
        conn.execute(
            "UPDATE otp_challenges SET consumed_at = ? WHERE email = ? AND consumed_at IS NULL",
            (now_iso, clean),
        )
    return True


_PASSWORD_ITERATIONS = 310_000


def hash_password(password: str) -> str:
    """Meng-hash kata sandi pengguna dengan PBKDF2-HMAC-SHA256 dan salt acak 16-byte."""
    raw_pw = password.encode("utf-8")
    if len(raw_pw) < 6:
        raise ValueError("Kata sandi minimal 6 karakter.")
    salt = secrets.token_bytes(16)
    dk = hashlib.pbkdf2_hmac("sha256", raw_pw, salt, _PASSWORD_ITERATIONS)
    return f"pbkdf2_sha256${_PASSWORD_ITERATIONS}${b64u_encode(salt)}${b64u_encode(dk)}"


def verify_password(password: str, stored: str) -> bool:
    """Memverifikasi kata sandi terhadap hash PBKDF2-HMAC-SHA256 tersimpan."""
    if not stored or "$" not in stored:
        return False
    parts = stored.split("$")
    if len(parts) != 4 or parts[0] != "pbkdf2_sha256":
        return False
    try:
        iterations = int(parts[1])
        salt = b64u_decode(parts[2])
        expected = b64u_decode(parts[3])
    except Exception:
        return False
    if iterations < 10_000 or not salt or not expected:
        return False
    actual = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iterations)
    return hmac.compare_digest(actual, expected)


def verify_dummy_password_work(password: str = "dummy-timing-pad") -> None:
    """Menyamakan biaya komputasi PBKDF2 ketika email tidak ditemukan agar tidak ada timing oracle."""
    hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), b"0123456789abcdef", _PASSWORD_ITERATIONS)


def issue_session_token(
    settings: Settings,
    email: str,
    ttl_days: int = 90,
    token_version: int = 1,
    initial_iat: int | None = None,
) -> str:
    now = int(time.time())
    payload = {
        "email": email.strip().lower(),
        "exp": now + ttl_days * 86400,
        "iat0": initial_iat or now,
        "tv": int(token_version),
        "jti": secrets.token_hex(8),
    }
    raw = json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
    b64 = b64u_encode(raw)
    sig = hmac.new(settings.signing_secret.encode("utf-8"), b64.encode("ascii"), hashlib.sha256).digest()
    return f"{b64}.{b64u_encode(sig)}"


def maybe_refresh_token(settings: Settings, payload: dict[str, Any], token_version: int = 1) -> str | None:
    """Memperpanjang token sesi secara diam-diam saat sisa masa berlaku < 30 hari (maks absolut 180 hari dari login awal)."""
    email = str(payload.get("email") or "").strip().lower()
    exp = int(payload.get("exp") or 0)
    now = int(time.time())
    iat0 = int(payload.get("iat0") or (exp - 90 * 86400))
    if not email or exp <= 0:
        return None
    if now - iat0 >= 150 * 86400:
        return None
    if exp - now < 30 * 86400:
        return issue_session_token(
            settings,
            email,
            ttl_days=90,
            token_version=token_version,
            initial_iat=iat0,
        )
    return None


def verify_session_token(settings: Settings, token: str) -> dict[str, Any] | None:
    if "." not in token:
        return None
    b64, sig_b64 = token.split(".", 1)
    expected_sig = hmac.new(settings.signing_secret.encode("utf-8"), b64.encode("ascii"), hashlib.sha256).digest()
    try:
        provided_sig = b64u_decode(sig_b64)
    except Exception:
        return None
    if not hmac.compare_digest(expected_sig, provided_sig):
        return None
    try:
        payload = json.loads(b64u_decode(b64).decode("utf-8"))
    except Exception:
        return None
    if int(payload.get("exp") or 0) < int(time.time()):
        return None
    return payload
