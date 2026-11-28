"""Security primitives: Gmail normalization, disposable email blocker, OTP, Turnstile, signed URLs, anti-SSRF Drive."""
from __future__ import annotations

import hashlib
import hmac
import re
import secrets
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import httpx

from app.db import Database, utc_now_iso

DISPOSABLE_EMAIL_DOMAINS: frozenset[str] = frozenset({
    "10minutemail.com",
    "10minutemail.net",
    "dispostable.com",
    "fakeinbox.com",
    "getnada.com",
    "guerrillamail.com",
    "guerrillamail.net",
    "guerrillamail.org",
    "maildrop.cc",
    "mailinator.com",
    "mailnesia.com",
    "mintemail.com",
    "mohmal.com",
    "sharklasers.com",
    "temp-mail.org",
    "tempail.com",
    "tempmail.com",
    "tempmailo.com",
    "throwawaymail.com",
    "trashmail.com",
    "yopmail.com",
    "yopmail.fr",
    "yopmail.net",
})

_DRIVE_ID_PATTERNS = (
    re.compile(r"https?://drive\.google\.com/file/d/([a-zA-Z0-9_-]{10,128})"),
    re.compile(r"https?://drive\.google\.com/(?:open|uc)\?[^#]*\bid=([a-zA-Z0-9_-]{10,128})"),
    re.compile(r"^([a-zA-Z0-9_-]{15,128})$"),
)

MAX_UPLOAD_BYTES = 500 * 1024 * 1024  # 500 MB


def sha256_hex(value: str) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


def normalize_email(raw_email: str) -> str:
    """Lowercase email; for Gmail/Googlemail remove dots and +alias to block multi-trial abuse."""
    email = (raw_email or "").strip().lower()
    if "@" not in email or email.count("@") != 1:
        raise ValueError("Format email tidak valid.")
    local, domain = email.split("@", 1)
    if not local or not domain or "." not in domain:
        raise ValueError("Format email tidak valid.")
    if domain in {"gmail.com", "googlemail.com"}:
        domain = "gmail.com"
        local = local.split("+", 1)[0].replace(".", "")
    else:
        local = local.split("+", 1)[0]
    if not local:
        raise ValueError("Format email tidak valid.")
    return f"{local}@{domain}"


def is_disposable_email(email: str) -> bool:
    try:
        domain = email.strip().lower().split("@", 1)[1]
    except IndexError:
        return True
    return domain in DISPOSABLE_EMAIL_DOMAINS


def generate_magic_token() -> tuple[str, str]:
    raw = secrets.token_urlsafe(32)
    return raw, sha256_hex(raw)


def verify_magic_token(raw_token: str, expected_hash: str) -> bool:
    if not raw_token or not expected_hash:
        return False
    return hmac.compare_digest(sha256_hex(raw_token.strip()), expected_hash)


def generate_otp_code() -> tuple[str, str]:
    code = f"{secrets.randbelow(1_000_000):06d}"
    return code, sha256_hex(code)


def verify_otp_hash(code: str, expected_hash: str) -> bool:
    if not code or not expected_hash:
        return False
    return hmac.compare_digest(sha256_hex(code.strip()), expected_hash)


def create_signed_download_token(
    secret: str,
    order_id: str,
    kind: str,
    ttl_seconds: int = 300,
) -> tuple[str, int]:
    """Create a 5-minute HMAC-signed download token."""
    exp = int(time.time()) + ttl_seconds
    payload = f"{order_id}:{kind}:{exp}"
    sig = hmac.new(secret.encode("utf-8"), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return f"{exp}.{sig}", exp


def verify_signed_download_token(secret: str, order_id: str, kind: str, token: str) -> bool:
    try:
        exp_str, sig = token.split(".", 1)
        exp = int(exp_str)
    except (ValueError, AttributeError):
        return False
    if exp < int(time.time()):
        return False
    payload = f"{order_id}:{kind}:{exp}"
    expected = hmac.new(secret.encode("utf-8"), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return hmac.compare_digest(sig, expected)


def check_trial_abuse_guards(
    db: Database,
    email_norm: str,
    daily_limit: int = 15,
) -> tuple[bool, str]:
    """Enforce 1 free trial per normalized email and daily free trial circuit breaker."""
    email_hash = sha256_hex(email_norm)
    today_prefix = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    with db.connect() as conn:
        prior = conn.execute(
            "SELECT COUNT(*) AS cnt FROM trial_guards WHERE email_norm_hash = ? AND verified = 1",
            (email_hash,),
        ).fetchone()
        if int(prior["cnt"] or 0) >= 1:
            return False, "Alamat email ini sudah pernah menggunakan uji coba gratis 3 halaman (1× per pengguna)."

        daily = conn.execute(
            "SELECT COUNT(*) AS cnt FROM trial_guards WHERE last_trial_at LIKE ? AND verified = 1",
            (today_prefix + "%",),
        ).fetchone()
        if int(daily["cnt"] or 0) >= daily_limit:
            return False, "Kuota uji coba gratis harian hari ini telah tercapai. Silakan coba lagi besok atau hubungi kami."
    return True, ""


def register_trial_otp(
    db: Database,
    order_id: str,
    email_norm: str,
    client_ip: str,
    otp_hash: str,
    ttl_minutes: int = 15,
) -> str:
    expires_at = (datetime.now(timezone.utc) + timedelta(minutes=ttl_minutes)).strftime("%Y-%m-%dT%H:%M:%SZ")
    with db.connect() as conn:
        conn.execute(
            """
            INSERT INTO trial_guards (order_id, email_norm_hash, ip_hash, otp_hash, otp_expires_at, verified, trial_count, last_trial_at)
            VALUES (?, ?, ?, ?, ?, 0, 1, ?)
            """,
            (order_id, sha256_hex(email_norm), sha256_hex(client_ip or "unknown"), otp_hash, expires_at, utc_now_iso()),
        )
    return expires_at


async def verify_turnstile_token(secret_key: str, token: str, remote_ip: str = "") -> bool:
    """Verify Cloudflare Turnstile token. Passes in dev only when secret_key is unset."""
    if not secret_key:
        return True
    if not token:
        return False
    async with httpx.AsyncClient(timeout=8.0) as client:
        resp = await client.post(
            "https://challenges.cloudflare.com/turnstile/v0/siteverify",
            data={"secret": secret_key, "response": token, "remoteip": remote_ip},
        )
        if resp.status_code != 200:
            return False
        data = resp.json()
        return bool(data.get("success"))


def extract_gdrive_file_id(raw_input: str) -> str | None:
    """Strict anti-SSRF extraction: ONLY accepts official Google Drive file IDs."""
    text = (raw_input or "").strip()
    if not text:
        return None
    for pat in _DRIVE_ID_PATTERNS:
        m = pat.search(text)
        if m:
            fid = m.group(1)
            if re.fullmatch(r"[a-zA-Z0-9_-]{10,128}", fid):
                return fid
    return None


def detect_magic_mime(header: bytes) -> str | None:
    if header.startswith(b"%PDF-"):
        return "application/pdf"
    if header.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if header.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if len(header) >= 12 and header[:4] == b"RIFF" and header[8:12] == b"WEBP":
        return "image/webp"
    return None


def validate_file_magic_bytes(path: Path) -> str:
    with path.open("rb") as f:
        header = f.read(16)
    mime = detect_magic_mime(header)
    if not mime:
        raise ValueError("Berkas tidak dikenali sebagai PDF, JPG, PNG, atau WebP yang sah (validasi magic bytes gagal).")
    return mime


async def download_gdrive_file_safe(
    raw_file_id: str,
    dest_path: Path,
    max_bytes: int = MAX_UPLOAD_BYTES,
) -> dict[str, Any]:
    """Download file strictly by Google Drive file_id with size cap and magic bytes validation."""
    file_id = extract_gdrive_file_id(raw_file_id)
    if not file_id:
        raise ValueError("ID berkas Google Drive tidak valid (anti-SSRF).")

    url = f"https://drive.google.com/uc?export=download&id={file_id}"
    dest_path.parent.mkdir(parents=True, exist_ok=True)
    written = 0

    async with httpx.AsyncClient(follow_redirects=True, timeout=60.0) as client:
        async with client.stream("GET", url) as resp:
            if resp.status_code != 200:
                raise ValueError(f"Gagal mengunduh dari Google Drive (HTTP {resp.status_code}). Pastikan izin berbagi publik.")
            cl = resp.headers.get("content-length")
            if cl and cl.isdigit() and int(cl) > max_bytes:
                raise ValueError("Ukuran berkas Google Drive melebihi batas 500 MB.")

            with dest_path.open("wb") as out:
                async for chunk in resp.aiter_bytes(chunk_size=1024 * 256):
                    written += len(chunk)
                    if written > max_bytes:
                        out.close()
                        dest_path.unlink(missing_ok=True)
                        raise ValueError("Ukuran berkas Google Drive melebihi batas 500 MB.")
                    out.write(chunk)

    try:
        mime = validate_file_magic_bytes(dest_path)
    except ValueError:
        dest_path.unlink(missing_ok=True)
        raise
    return {"file_id": file_id, "bytes": written, "mime": mime, "path": str(dest_path)}
