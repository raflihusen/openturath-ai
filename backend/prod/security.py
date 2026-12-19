"""Cryptographic Bearer token verification and multi-worker rate limiting."""
from __future__ import annotations

import datetime
import hashlib
import ipaddress
import logging
import os
import re
import sqlite3
import threading
import time
from typing import Any

import httpx
import jwt
from cryptography.x509 import load_pem_x509_certificate
from fastapi import HTTPException, Request

from prod.constants import FIREBASE_PROJECT_ID, parse_iso_utc

logger = logging.getLogger("openturath_security")

FIREBASE_CERTS_URL = (
    "https://www.googleapis.com/robot/v1/metadata/x509/"
    "securetoken@system.gserviceaccount.com"
)
GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs"

_DEFAULT_GOOGLE_AUDS = {
    # Desktop loopback OAuth client (Windows/macOS)
    "255541559800-vlqgf0ofi3oth9qiprge1623ku438q5p.apps.googleusercontent.com",
    # macOS / iOS GoogleSignIn client
    "255541559800-fen41rigfp5o3fsntiieaien3v915ptd.apps.googleusercontent.com",
    # Web / Firebase serverClientId
    "255541559800-jcip3mf8umtscgf5jm8khflm4u83rmcj.apps.googleusercontent.com",
    # Android OAuth clients (debug/play/direct)
    "255541559800-h2t98n5ulqktd0cul5o4tgl399akn00p.apps.googleusercontent.com",
    "255541559800-pkbslqda5hllg0qvllkbut98pblmpict.apps.googleusercontent.com",
    "255541559800-0fvjklft7t5i8peu8heelis6cbqp2vva.apps.googleusercontent.com",
    "255541559800-tf3ruq83o5tg7pvn376fk3j45gsjssd7.apps.googleusercontent.com",
}


def get_allowed_google_audiences() -> list[str]:
    env_auds = os.environ.get("OT_ALLOWED_GOOGLE_AUDS", "").strip()
    if env_auds:
        return [a.strip() for a in env_auds.split(",") if a.strip()]
    return sorted(_DEFAULT_GOOGLE_AUDS)


JWT_LEEWAY_SECONDS = int(os.environ.get("OT_JWT_LEEWAY_SECONDS", "60"))
COMPAT_SUNSET_DATE = os.environ.get("OT_COMPAT_SUNSET", "2027-01-15").strip()


def is_strict_bearer_enforced() -> bool:
    if os.environ.get("OT_STRICT_BEARER", "").strip().lower() in ("1", "true", "yes"):
        return True
    today_utc = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    return today_utc >= COMPAT_SUNSET_DATE

_certs_lock = threading.Lock()
_firebase_certs_cache: dict[str, Any] = {"certs": {}, "expires_at": 0.0, "last_force_ts": 0.0}
_google_jwks_cache: dict[str, Any] = {"keys": {}, "expires_at": 0.0, "last_force_ts": 0.0}
_JWKS_FORCE_COOLDOWN_SEC = 60.0


def _parse_max_age(cache_control: str | None, default_sec: int = 3600) -> int:
    if not cache_control:
        return default_sec
    m = re.search(r"max-age=(\d+)", cache_control)
    return max(60, int(m.group(1))) if m else default_sec


def _get_firebase_public_keys(force_refresh: bool = False) -> dict[str, Any]:
    now = time.time()
    with _certs_lock:
        if _firebase_certs_cache["certs"] and (
            (not force_refresh and now < _firebase_certs_cache["expires_at"])
            or (force_refresh and (now - _firebase_certs_cache["last_force_ts"]) < _JWKS_FORCE_COOLDOWN_SEC)
        ):
            return _firebase_certs_cache["certs"]
        if force_refresh:
            _firebase_certs_cache["last_force_ts"] = now
    resp = httpx.get(FIREBASE_CERTS_URL, timeout=10.0)
    resp.raise_for_status()
    raw = resp.json()
    parsed = {}
    for kid, pem in raw.items():
        cert = load_pem_x509_certificate(pem.encode("utf-8"))
        parsed[kid] = cert.public_key()
    ttl = _parse_max_age(resp.headers.get("cache-control"), 3600)
    with _certs_lock:
        _firebase_certs_cache["certs"] = parsed
        _firebase_certs_cache["expires_at"] = time.time() + ttl
    return parsed


def _get_google_jwks_keys(force_refresh: bool = False) -> dict[str, Any]:
    now = time.time()
    with _certs_lock:
        if _google_jwks_cache["keys"] and (
            (not force_refresh and now < _google_jwks_cache["expires_at"])
            or (force_refresh and (now - _google_jwks_cache["last_force_ts"]) < _JWKS_FORCE_COOLDOWN_SEC)
        ):
            return _google_jwks_cache["keys"]
        if force_refresh:
            _google_jwks_cache["last_force_ts"] = now
    resp = httpx.get(GOOGLE_JWKS_URL, timeout=10.0)
    resp.raise_for_status()
    raw = resp.json()
    parsed = {}
    for jwk_dict in raw.get("keys", []):
        kid = jwk_dict.get("kid")
        if kid:
            parsed[kid] = jwt.algorithms.RSAAlgorithm.from_jwk(jwk_dict)
    ttl = _parse_max_age(resp.headers.get("cache-control"), 3600)
    with _certs_lock:
        _google_jwks_cache["keys"] = parsed
        _google_jwks_cache["expires_at"] = time.time() + ttl
    return parsed


def verify_firebase_or_google_jwt(token: str) -> dict[str, Any]:
    """Cryptographically verifies a Firebase ID token or Google OAuth2 ID token."""
    try:
        header = jwt.get_unverified_header(token)
        unverified_claims = jwt.decode(token, options={"verify_signature": False})
    except Exception as exc:
        raise ValueError(f"Malformed JWT: {exc}") from exc

    alg = header.get("alg")
    kid = header.get("kid")
    if alg != "RS256" or not kid:
        raise ValueError("Unsupported JWT algorithm or missing kid")

    iss = str(unverified_claims.get("iss") or "")
    expected_fb_iss = f"https://securetoken.google.com/{FIREBASE_PROJECT_ID}"

    if iss == expected_fb_iss:
        keys = _get_firebase_public_keys(force_refresh=False)
        pub_key = keys.get(kid)
        if pub_key is None:
            keys = _get_firebase_public_keys(force_refresh=True)
            pub_key = keys.get(kid)
        if pub_key is None:
            raise ValueError("Unknown Firebase signing key")
        claims = jwt.decode(
            token,
            key=pub_key,
            algorithms=["RS256"],
            audience=FIREBASE_PROJECT_ID,
            issuer=expected_fb_iss,
            leeway=JWT_LEEWAY_SECONDS,
            options={"require": ["exp", "iat", "sub", "aud", "iss"]},
        )
        sub = str(claims.get("sub") or "").strip()
        if not sub or len(sub) > 128:
            raise ValueError("Invalid Firebase subject")
        email_verified = bool(claims.get("email_verified", False))
        sign_in_provider = str(
            ((claims.get("firebase") or {}).get("sign_in_provider") or "")
        ).strip().lower()
        if not email_verified and sign_in_provider != "google.com":
            raise ValueError("Firebase email not verified")
        return {
            "provider": "firebase",
            "uid": sub,
            "email": str(claims.get("email") or "").strip().lower(),
            "email_verified": email_verified or sign_in_provider == "google.com",
            "name": str(claims.get("name") or "").strip(),
            "claims": claims,
        }

    if iss in ("https://accounts.google.com", "accounts.google.com"):
        keys = _get_google_jwks_keys(force_refresh=False)
        pub_key = keys.get(kid)
        if pub_key is None:
            keys = _get_google_jwks_keys(force_refresh=True)
            pub_key = keys.get(kid)
        if pub_key is None:
            raise ValueError("Unknown Google signing key")
        claims = jwt.decode(
            token,
            key=pub_key,
            algorithms=["RS256"],
            audience=get_allowed_google_audiences(),
            issuer=["https://accounts.google.com", "accounts.google.com"],
            leeway=JWT_LEEWAY_SECONDS,
            options={"require": ["exp", "iat", "sub", "iss", "aud"]},
        )
        sub = str(claims.get("sub") or "").strip()
        if not sub:
            raise ValueError("Invalid Google subject")
        if not claims.get("email_verified"):
            raise ValueError("Google email not verified")
        return {
            "provider": "google",
            "uid": sub,
            "email": str(claims.get("email") or "").strip().lower(),
            "email_verified": True,
            "name": str(claims.get("name") or "").strip(),
            "claims": claims,
        }

    raise ValueError("Unrecognized JWT issuer")


def verify_bearer_token(
    authorization: str | None,
    db: sqlite3.Connection,
    *,
    unauthenticated_status: int = 401,
) -> dict[str, Any]:
    """Verifies Authorization: Bearer <Firebase ID Token | Google ID Token | VPS Session>.

    Rejects missing, malformed, forged, or expired tokens.
    """
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=unauthenticated_status,
            detail={
                "error": {
                    "status": "UNAUTHENTICATED" if unauthenticated_status == 401 else "PERMISSION_DENIED",
                    "code": "unauthenticated",
                    "reason": "unauthenticated",
                    "message": "Header Authorization: Bearer <Firebase ID Token> wajib disertakan.",
                }
            },
        )

    token = authorization[7:].strip()
    if len(token) < 20 or len(token) > 16384:
        raise HTTPException(
            status_code=unauthenticated_status,
            detail={
                "error": {
                    "status": "UNAUTHENTICATED" if unauthenticated_status == 401 else "PERMISSION_DENIED",
                    "code": "invalid_credential",
                    "reason": "invalid_credential",
                    "message": "Token autentikasi tidak valid.",
                }
            },
        )

    # 1. If JWT (contains two dots), cryptographically verify Firebase or Google ID Token
    if token.count(".") == 2:
        try:
            verified = verify_firebase_or_google_jwt(token)
            if not verified.get("email") and verified.get("uid"):
                row = db.cursor().execute(
                    "SELECT email FROM users WHERE id = ?", (verified["uid"],)
                ).fetchone()
                if row and row["email"]:
                    verified["email"] = str(row["email"]).strip().lower()
            if not verified.get("email"):
                raise ValueError("Verified token missing email")
            return verified
        except Exception as exc:
            logger.warning("Bearer JWT verification failed: %s", type(exc).__name__)
            raise HTTPException(
                status_code=unauthenticated_status,
                detail={
                    "error": {
                        "status": "UNAUTHENTICATED" if unauthenticated_status == 401 else "PERMISSION_DENIED",
                        "code": "invalid_credential",
                        "reason": "invalid_credential",
                        "message": "Firebase/Google ID Token tidak valid atau sudah kedaluwarsa.",
                    }
                },
            )

    # 2. Otherwise check persisted VPS session token in SQLite user_sessions
    token_hash = hashlib.sha256(token.encode("utf-8")).hexdigest()
    c = db.cursor()
    try:
        sess = c.execute(
            "SELECT user_id, email, expires_at_utc FROM user_sessions WHERE token_hash = ?",
            (token_hash,),
        ).fetchone()
    except sqlite3.OperationalError:
        sess = None

    if sess:
        exp_dt = parse_iso_utc(sess["expires_at_utc"])
        now_dt = datetime.datetime.now(datetime.timezone.utc)
        if exp_dt and exp_dt > now_dt:
            return {
                "provider": "vps_session",
                "uid": sess["user_id"],
                "email": str(sess["email"] or "").strip().lower(),
                "email_verified": True,
                "name": "",
                "claims": {},
                "token_hash": token_hash,
            }

    raise HTTPException(
        status_code=unauthenticated_status,
        detail={
            "error": {
                "status": "UNAUTHENTICATED" if unauthenticated_status == 401 else "PERMISSION_DENIED",
                "code": "invalid_credential",
                "reason": "invalid_credential",
                "message": "Sesi autentikasi tidak valid atau sudah kedaluwarsa.",
            }
        },
    )


# =============================================================================
# MULTI-WORKER SAFE SLIDING WINDOW RATE LIMITER (/dev/shm SQLite WAL)
# =============================================================================
RATELIMIT_DB_PATH = os.environ.get(
    "OT_RATELIMIT_DB_PATH",
    "/dev/shm/openturath_ratelimit.db"
    if os.path.isdir("/dev/shm")
    else "/tmp/openturath_ratelimit.db",
)
_rl_init_lock = threading.Lock()
_rl_initialized = False


def _ensure_rl_file_mode(path: str) -> None:
    parent = os.path.dirname(path)
    if parent and not os.path.exists(parent):
        os.makedirs(parent, mode=0o700, exist_ok=True)
    if not os.path.exists(path):
        fd = os.open(path, os.O_CREAT | os.O_RDWR, 0o600)
        os.close(fd)
    try:
        os.chmod(path, 0o600)
    except OSError:
        pass


def _get_rl_conn() -> sqlite3.Connection:
    global _rl_initialized
    _ensure_rl_file_mode(RATELIMIT_DB_PATH)
    conn = sqlite3.connect(RATELIMIT_DB_PATH, timeout=5.0, check_same_thread=False)
    if not _rl_initialized:
        with _rl_init_lock:
            if not _rl_initialized:
                try:
                    conn.execute("PRAGMA journal_mode = WAL")
                    conn.execute("PRAGMA synchronous = NORMAL")
                    conn.execute("""
                        CREATE TABLE IF NOT EXISTS rate_hits (
                            bucket TEXT NOT NULL,
                            ts REAL NOT NULL
                        )
                    """)
                    conn.execute("CREATE INDEX IF NOT EXISTS idx_rl_bucket_ts ON rate_hits(bucket, ts)")
                    conn.commit()
                    _rl_initialized = True
                except sqlite3.DatabaseError:
                    conn.close()
                    for suffix in ("", "-wal", "-shm"):
                        try:
                            os.remove(RATELIMIT_DB_PATH + suffix)
                        except OSError:
                            pass
                    _ensure_rl_file_mode(RATELIMIT_DB_PATH)
                    conn = sqlite3.connect(RATELIMIT_DB_PATH, timeout=5.0, check_same_thread=False)
                    conn.execute("PRAGMA journal_mode = WAL")
                    conn.execute("PRAGMA synchronous = NORMAL")
                    conn.execute("""
                        CREATE TABLE IF NOT EXISTS rate_hits (
                            bucket TEXT NOT NULL,
                            ts REAL NOT NULL
                        )
                    """)
                    conn.execute("CREATE INDEX IF NOT EXISTS idx_rl_bucket_ts ON rate_hits(bucket, ts)")
                    conn.commit()
                    _rl_initialized = True
    return conn


def _is_trusted_proxy_ip(ip_str: str) -> bool:
    if not ip_str:
        return False
    try:
        addr = ipaddress.ip_address(ip_str)
        return addr.is_loopback or addr.is_private
    except ValueError:
        return False


def get_client_ip(request: Request) -> str:
    peer_ip = request.client.host if (request.client and request.client.host) else ""
    if _is_trusted_proxy_ip(peer_ip):
        # Trust CF-Connecting-IP only when explicitly deployed behind Cloudflare-only ingress.
        if os.environ.get("OT_TRUST_CF_HEADERS", "").strip().lower() in ("1", "true", "yes"):
            cf_ip = request.headers.get("cf-connecting-ip")
            if cf_ip and cf_ip.strip():
                try:
                    ipaddress.ip_address(cf_ip.strip())
                    return cf_ip.strip()
                except ValueError:
                    pass
        xff = request.headers.get("x-forwarded-for")
        if xff and xff.strip():
            # Walk right-to-left skipping trusted proxy hops to resist leftmost spoofing.
            hops = [h.strip() for h in xff.split(",") if h.strip()]
            for cand in reversed(hops):
                try:
                    ipaddress.ip_address(cand)
                except ValueError:
                    continue
                if not _is_trusted_proxy_ip(cand):
                    return cand
    if peer_ip:
        return peer_ip
    return "unknown"


def check_bucket_rate_limit(bucket: str, max_requests: int, window_seconds: int = 60) -> tuple[int, int]:
    """Enforces sliding-window rate limit for an arbitrary bucket across all Uvicorn workers.

    Returns (limit, remaining) or raises HTTP 429 with Retry-After header.
    """
    now = time.time()
    cutoff = now - window_seconds

    conn = _get_rl_conn()
    try:
        conn.execute("BEGIN IMMEDIATE")
        conn.execute("DELETE FROM rate_hits WHERE bucket = ? AND ts <= ?", (bucket, cutoff))
        row = conn.execute(
            "SELECT COUNT(*), MIN(ts) FROM rate_hits WHERE bucket = ?", (bucket,)
        ).fetchone()
        count = int(row[0] or 0)
        oldest = float(row[1] or now)

        if count >= max_requests:
            retry_after = max(1, int(window_seconds - (now - oldest)) + 1)
            conn.commit()
            raise HTTPException(
                status_code=429,
                detail={
                    "error": {
                        "code": "rate_limit_exceeded",
                        "message": "Terlalu banyak permintaan. Silakan coba lagi beberapa saat.",
                        "retry_after_seconds": retry_after,
                    }
                },
                headers={
                    "Retry-After": str(retry_after),
                    "X-RateLimit-Limit": str(max_requests),
                    "X-RateLimit-Remaining": "0",
                },
            )

        conn.execute("INSERT INTO rate_hits (bucket, ts) VALUES (?, ?)", (bucket, now))
        # Periodic lightweight cleanup of old rows across all buckets
        if int(now) % 30 == 0:
            conn.execute("DELETE FROM rate_hits WHERE ts <= ?", (now - 300,))
        conn.commit()
        return max_requests, max(0, max_requests - count - 1)
    except HTTPException:
        raise
    except sqlite3.DatabaseError:
        try:
            conn.rollback()
        except Exception:
            pass
        return max_requests, 0
    finally:
        conn.close()


def check_rate_limit(request: Request, scope: str, max_requests: int, window_seconds: int = 60) -> tuple[int, int]:
    """Enforces per-IP sliding-window rate limit across all Uvicorn workers."""
    client_ip = get_client_ip(request)
    return check_bucket_rate_limit(f"{scope}:{client_ip}", max_requests, window_seconds)


def check_email_rate_limit(scope: str, email: str, max_requests: int, window_seconds: int = 60) -> tuple[int, int]:
    """Enforces per-email sliding-window rate limit across all Uvicorn workers."""
    email_clean = (email or "").strip().lower()
    if not email_clean:
        return max_requests, max_requests
    return check_bucket_rate_limit(f"{scope}:email:{email_clean}", max_requests, window_seconds)


def check_uid_rate_limit(scope: str, uid: str, max_requests: int = 60, window_seconds: int = 60) -> tuple[int, int]:
    """Enforces per-verified-UID sliding-window rate limit (friendly to pesantren NATs)."""
    uid_clean = (uid or "").strip()
    if not uid_clean:
        return max_requests, max_requests
    return check_bucket_rate_limit(f"{scope}:uid:{uid_clean}", max_requests, window_seconds)
