"""FastAPI Backend Microservice untuk Ngaji Tahawwulat (/api/v1/maktabah/*)."""
from __future__ import annotations

import hashlib
import hmac
import json
import logging
import os
import re
import secrets
import sys
import time
from collections import defaultdict, deque
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, Form, Header, HTTPException, Query, Request, Response
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, PlainTextResponse
from pydantic import BaseModel, Field

from app.community_courses import build_community_courses_router
from app.config import Settings, load_settings
from app.db import Database, utc_now_iso
from app.mailer import MailNotConfiguredError, send_otp_email
from app.midtrans import create_checkout_session, fulfill_paid_order, verify_midtrans_signature
from app.pro_plans import (
    PLAY_PRODUCT_MAP,
    PRO_PLANS,
    RTDN_TYPE_STATUS,
    build_account_delete_html,
    compute_pro_license_valid_until,
    decode_rtdn_pubsub_envelope,
    default_google_play_verifier,
    default_verify_rtdn_oidc,
    serialize_pro_plans,
)
from app.otbook_crypto import (
    b64u_decode,
    compute_buyer_forensic_hex32,
    decrypt_kek_secret,
    encrypt_kek_secret,
    repackage_forensic_otbook,
    sign_license_payload,
    wrap_cek_for_device,
)
from app.security import (
    create_otp_challenge,
    hash_password,
    is_admin_email,
    is_vip_email,
    issue_session_token,
    mask_watermark_label,
    maybe_refresh_token,
    normalize_email,
    verify_dummy_password_work,
    verify_otp_challenge,
    verify_password,
    verify_session_token,
)
from app.storage import BookStorage
from app.fts_vault import ServerFtsVault


class RequestOtpIn(BaseModel):
    email: str


class VerifyOtpIn(BaseModel):
    email: str
    code: str
    name: str = ""


class PasswordLoginIn(BaseModel):
    email: str
    password: str = Field(..., min_length=1, max_length=128)


class SetPasswordIn(BaseModel):
    password: str = Field(..., min_length=6, max_length=128)
    current_password: str = Field(default="", max_length=128)


class LogoutIn(BaseModel):
    all_devices: bool = True


class RedeemCodeIn(BaseModel):
    code: str
    device_hash: str = ""


class LicenseRequestIn(BaseModel):
    book_id: str
    device_hash: str = Field(..., min_length=8)
    device_pub_key: str = Field(..., min_length=16)
    brand: str = ""
    model: str = ""
    platform: str = ""


class RevokeDeviceIn(BaseModel):
    device_hash: str = Field(..., min_length=8)


class CheckoutIn(BaseModel):
    item_type: str = Field(..., pattern="^(book|bundle|subscription)$")
    item_id: str = Field(..., min_length=1)
    customer_name: str = ""
    customer_phone: str = ""


class GooglePlayVerifyIn(BaseModel):
    product_id: str = Field(..., min_length=1, max_length=128)
    purchase_token: str = Field(..., min_length=8, max_length=512)
    order_id: str = Field(default="", max_length=128)


class PreorderIn(BaseModel):
    book_id: str = Field(..., min_length=1, max_length=64)
    full_name: str = Field(default="", max_length=80)
    whatsapp: str = Field(default="", max_length=32)
    city: str = Field(default="", max_length=80)
    quantity: int = Field(default=1, ge=1, le=500)


class SyncStateIn(BaseModel):
    book_id: str = Field(..., min_length=1, max_length=64)
    last_pdf_page: int = Field(default=1, ge=1)
    last_printed_page: int = Field(default=1, ge=1)
    last_scroll_ratio: float = Field(default=0.0, ge=0.0, le=1.0)
    reader_layout: str = Field(default="rtlSinglePage", max_length=40)
    zoom_scale: float = Field(default=1.0, ge=0.5, le=5.0)
    fit_width: bool = True
    is_completed: bool = False
    completed_at: str = Field(default="", max_length=64)
    bookmarks: list[dict[str, Any]] = Field(default_factory=list, max_length=500)
    notes: list[dict[str, Any]] = Field(default_factory=list, max_length=500)


class AdminBannerIn(BaseModel):
    banner_key: str = Field(..., min_length=2, max_length=64)
    badge_ar: str = ""
    badge_id: str = ""
    title_ar: str = ""
    title_id: str = Field(..., min_length=2, max_length=160)
    subtitle_id: str = ""
    cta_label_id: str = ""
    action_type: str = Field(default="open_catalog", pattern="^(open_book|open_catalog|open_search|open_bundle|open_exclusive|open_url)$")
    action_target: str = ""
    image_url: str = ""
    visual_preset: str = "book_spotlight"
    accent_book_ids: list[str] = Field(default_factory=list)
    priority: int = 10
    is_active: bool = True
    starts_at: str | None = None
    ends_at: str | None = None


class SearchVaultIn(BaseModel):
    query: str = Field(..., min_length=2, max_length=120)
    book_id: str | None = None
    limit: int = Field(default=25, ge=1, le=40)


class AdminRegisterBookIn(BaseModel):
    book_id: str
    book_version: int = 1
    series_id: str = "fikih_tahawwulat"
    series_title_id: str = "Seri Fikih Tahawwulat"
    series_title_ar: str = "سلسلة فقه التحولات"
    title_ar: str
    title_id: str
    title_en: str = ""
    author_ar: str
    author_id: str = ""
    editor_ar: str = ""
    publisher_ar: str = ""
    language: str = "ar"
    synopsis_ar: str = ""
    synopsis_id: str = ""
    page_count: int
    printed_page_offset: int = 0
    sample_pages: int = 30
    dimensions_cm: str = "17 × 24 cm"
    lessons_count: int = 0
    footnotes_count: int = 0
    toc_count: int = 0
    has_reflow: bool = False
    has_tahqiq: bool = False
    tahqiq_version: str = ""
    has_translation: bool = False
    pro_included: bool = True
    is_free: bool = False
    price_idr: int = 0
    regular_price_idr: int = 0
    price_usd: float = 0.0
    otbook_object_key: str
    otbook_size: int
    otbook_sha256: str
    sample_object_key: str
    cover_object_key: str
    cek_b64: str
    sort_order: int = 100


class AdminCreateCodesIn(BaseModel):
    target_type: str = Field(..., pattern="^(book|bundle|all_books|pro)$")
    target_id: str
    duration_days: int = Field(default=30, ge=0, le=3650)
    count: int = Field(default=1, ge=1, le=500)
    max_uses: int = Field(default=1, ge=1, le=1000)
    prefix: str = "USUS"
    note: str = ""


class AdminBundleIn(BaseModel):
    bundle_id: str
    title_id: str
    title_ar: str = ""
    title_en: str = ""
    description_id: str = ""
    book_ids: list[str]
    price_idr: int
    regular_price_idr: int = 0
    is_active: bool = True
    sort_order: int = 10


class AudioTrackIn(BaseModel):
    track_id: str
    title: str
    speaker: str = ""
    chapter_pdf_page: int = 1
    duration_seconds: int = 0
    audio_url: str


class AdminBookAudioIn(BaseModel):
    tracks: list[AudioTrackIn]


def create_app(settings: Settings | None = None) -> FastAPI:
    cfg = settings or load_settings()
    db = Database(cfg.db_path)
    storage = BookStorage(cfg)
    logger = logging.getLogger("openturath_maktabah.api")
    fts_vault = ServerFtsVault(cfg.data_dir / "fts_vault.db")
    search_rate_buckets: dict[str, deque[float]] = defaultdict(deque)
    login_rate_buckets: dict[str, deque[float]] = defaultdict(deque)
    otp_rate_buckets: dict[str, deque[float]] = defaultdict(deque)
    redeem_rate_buckets: dict[str, deque[float]] = defaultdict(deque)

    def _client_ip(request: Request) -> str:
        peer = (request.client.host if request.client else "") or "unknown"
        if peer in {"127.0.0.1", "::1"}:
            xff = request.headers.get("x-forwarded-for", "").strip()
            if xff:
                return xff.split(",")[0].strip()[:64] or peer
            xri = request.headers.get("x-real-ip", "").strip()
            if xri:
                return xri[:64]
        return peer

    def _check_rate_limit(
        buckets: dict[str, deque[float]],
        key: str,
        max_hits: int,
        window_seconds: float,
        message: str,
    ) -> None:
        now_ts = time.monotonic()
        if len(buckets) > 4096:
            stale = [k for k, dq in buckets.items() if not dq or now_ts - dq[-1] > window_seconds]
            for k in stale[:2048]:
                buckets.pop(k, None)
        bucket = buckets[key]
        while bucket and now_ts - bucket[0] > window_seconds:
            bucket.popleft()
        if len(bucket) >= max_hits:
            raise HTTPException(
                status_code=429,
                detail={"reason": "rate_limited", "message": message},
            )
        bucket.append(now_ts)

    def _serialize_user(
        user: dict[str, Any],
        owned: list[str],
        pro: dict[str, Any] | None = None,
        permanent_owned: list[str] | None = None,
    ) -> dict[str, Any]:
        pro_info = pro if pro is not None else db.get_pro_status(str(user["email"]))
        perm_ids = permanent_owned if permanent_owned is not None else db.list_owned_book_ids(
            str(user["email"]), permanent_only=True
        )
        return {
            "email": user["email"],
            "name": user["name"],
            "role": user["role"],
            "is_vip": bool(user["is_vip"]),
            "is_admin": user["role"] == "admin" or is_admin_email(user["email"]),
            "max_devices": int(user["max_devices"]),
            "has_password": bool(str(user.get("password_hash") or "").strip()),
            "owned_book_ids": owned,
            "permanent_owned_book_ids": perm_ids,
            "is_pro": bool(pro_info["is_pro"]),
            "pro_plan_id": str(pro_info["pro_plan_id"]),
            "pro_source": str(pro_info["pro_source"]),
            "pro_status": str(pro_info["pro_status"]),
            "pro_expires_at": pro_info["pro_expires_at"],
            "auto_renew": bool(pro_info["auto_renew"]),
            "pro_months_accumulated": int(pro_info["pro_months_accumulated"]),
            "has_legacy_24m": bool(pro_info["has_legacy_24m"]),
            "eligible_for_intro": bool(pro_info["eligible_for_intro"]),
        }

    def _extract_refreshed_token(authorization: str | None, token_version: int = 1) -> str | None:
        if not authorization or not authorization.lower().startswith("bearer "):
            return None
        payload = verify_session_token(cfg, authorization.split(" ", 1)[1].strip())
        if not payload:
            return None
        return maybe_refresh_token(cfg, payload, token_version=token_version)

    app = FastAPI(
        title="Maktabah Fikih Tahawwulat API",
        version="1.1.0",
        docs_url="/api/v1/maktabah/docs" if cfg.env != "production" else None,
        redoc_url=None,
    )
    app.state.settings = cfg
    app.state.db = db
    app.state.storage = storage
    app.state.play_verifier = None
    app.state.rtdn_verifier = None

    def get_current_user(authorization: str | None = Header(default=None)) -> dict[str, Any]:
        if not authorization or not authorization.lower().startswith("bearer "):
            raise HTTPException(status_code=401, detail={"reason": "unauthenticated", "message": "Silakan masuk terlebih dahulu."})
        token = authorization.split(" ", 1)[1].strip()
        payload = verify_session_token(cfg, token)
        if not payload or not payload.get("email"):
            raise HTTPException(status_code=401, detail={"reason": "session_expired", "message": "Sesi akun telah kedaluwarsa."})
        email = str(payload["email"])
        if not db.get_user(email):
            raise HTTPException(status_code=401, detail={"reason": "session_expired", "message": "Akun tidak ditemukan atau telah dihapus."})
        user = db.ensure_user(email, is_vip=is_vip_email(email), is_admin=is_admin_email(email))
        token_tv = int(payload.get("tv") or 1)
        db_tv = int(user.get("token_version") or 1)
        if token_tv != db_tv:
            raise HTTPException(status_code=401, detail={"reason": "session_expired", "message": "Sesi akun telah diakhiri. Silakan masuk kembali."})
        return user

    def require_admin(x_admin_token: str | None = Header(default=None)) -> None:
        if not x_admin_token or not hmac.compare_digest(x_admin_token, cfg.admin_token):
            raise HTTPException(status_code=403, detail="Admin token tidak valid.")

    @app.get("/api/v1/maktabah/health")
    def health() -> dict[str, Any]:
        mail_ready = cfg.mail_provider.strip().lower() != "console" or cfg.env != "production"
        return {
            "ok": True,
            "service": "openturath-maktabah",
            "mail_ready": mail_ready,
            "ed25519_pub_b64": cfg.ed25519_pub_b64,
        }

    @app.post("/api/v1/maktabah/auth/request-otp")
    def request_otp(body: RequestOtpIn, request: Request) -> dict[str, Any]:
        try:
            clean = normalize_email(body.email)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail={"reason": "invalid_email", "message": str(exc)}) from exc

        ip = _client_ip(request)
        if cfg.env == "production":
            _check_rate_limit(
                otp_rate_buckets,
                f"email:{clean}",
                max_hits=5,
                window_seconds=3600.0,
                message="Terlalu banyak permintaan kode OTP untuk email ini. Tunggu sebentar sebelum meminta ulang.",
            )
            _check_rate_limit(
                otp_rate_buckets,
                f"ip:{ip}",
                max_hits=12,
                window_seconds=600.0,
                message="Terlalu banyak permintaan kode OTP dari jaringan Anda.",
            )

        code = create_otp_challenge(db, cfg, clean)
        try:
            send_otp_email(cfg, clean, code)
        except MailNotConfiguredError as exc:
            with db.connect() as conn:
                conn.execute(
                    "DELETE FROM otp_challenges WHERE email = ? AND consumed_at IS NULL",
                    (clean,),
                )
            raise HTTPException(
                status_code=503,
                detail={
                    "reason": "mail_not_configured",
                    "message": str(exc),
                },
            ) from exc
        except Exception as exc:
            logger.exception("Gagal mengirim email OTP ke %s: %s", clean, exc)
            with db.connect() as conn:
                conn.execute(
                    "DELETE FROM otp_challenges WHERE id = (SELECT MAX(id) FROM otp_challenges WHERE email = ? AND consumed_at IS NULL)",
                    (clean,),
                )
            raise HTTPException(
                status_code=502,
                detail={
                    "reason": "mail_delivery_failed",
                    "message": "Gagal mengirim email OTP. Silakan coba sesaat lagi.",
                },
            ) from exc
        resp: dict[str, Any] = {"success": True, "email": clean, "expires_in_seconds": 900}
        # Hanya kembalikan dev_otp di environment non-produksi agar uji lokal & pytest langsung berjalan
        if cfg.env != "production":
            resp["dev_otp"] = code
        return resp

    @app.post("/api/v1/maktabah/auth/verify-otp")
    def verify_otp(body: VerifyOtpIn) -> dict[str, Any]:
        try:
            clean = normalize_email(body.email)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail={"reason": "invalid_email", "message": str(exc)}) from exc
        if not verify_otp_challenge(db, cfg, clean, body.code):
            raise HTTPException(status_code=401, detail={"reason": "invalid_otp", "message": "Kode OTP salah atau telah kedaluwarsa."})
        user = db.ensure_user(clean, name=body.name, is_vip=is_vip_email(clean), is_admin=is_admin_email(clean))
        token = issue_session_token(cfg, clean, token_version=int(user.get("token_version") or 1))
        owned = db.list_owned_book_ids(clean)
        return {
            "success": True,
            "token": token,
            "ed25519_pub_b64": cfg.ed25519_pub_b64,
            "user": _serialize_user(user, owned),
        }

    @app.post("/api/v1/maktabah/auth/login-password")
    def login_password(body: PasswordLoginIn, request: Request) -> dict[str, Any]:
        try:
            clean = normalize_email(body.email)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail={"reason": "invalid_email", "message": str(exc)}) from exc

        client_ip = _client_ip(request)
        _check_rate_limit(
            login_rate_buckets,
            f"ip:{client_ip}",
            max_hits=20,
            window_seconds=300.0,
            message="Terlalu banyak percobaan masuk dari perangkat ini. Coba lagi nanti atau gunakan Kode OTP.",
        )
        _check_rate_limit(
            login_rate_buckets,
            f"{client_ip}:{clean}",
            max_hits=10,
            window_seconds=300.0,
            message="Terlalu banyak percobaan masuk. Coba lagi dalam beberapa menit atau gunakan Kode OTP.",
        )

        existing = db.get_user(clean)
        stored_hash = str(existing.get("password_hash") or "").strip() if existing else ""
        if not existing or not stored_hash:
            verify_dummy_password_work(body.password)
            raise HTTPException(
                status_code=401,
                detail={
                    "reason": "invalid_credentials",
                    "message": "Email atau kata sandi salah. Jika belum mengatur sandi, masuk dengan Kode Email OTP.",
                },
            )
        if not verify_password(body.password, stored_hash):
            raise HTTPException(
                status_code=401,
                detail={
                    "reason": "invalid_credentials",
                    "message": "Email atau kata sandi salah. Jika belum mengatur sandi, masuk dengan Kode Email OTP.",
                },
            )

        user = db.ensure_user(clean, is_vip=is_vip_email(clean), is_admin=is_admin_email(clean))
        token = issue_session_token(cfg, clean, token_version=int(user.get("token_version") or 1))
        owned = db.list_owned_book_ids(clean)
        return {
            "success": True,
            "token": token,
            "ed25519_pub_b64": cfg.ed25519_pub_b64,
            "user": _serialize_user(user, owned),
        }

    @app.post("/api/v1/maktabah/auth/set-password")
    def set_password(
        body: SetPasswordIn,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        existing_hash = str(user.get("password_hash") or "").strip()
        if existing_hash:
            if not body.current_password or not verify_password(body.current_password, existing_hash):
                raise HTTPException(
                    status_code=401,
                    detail={
                        "reason": "current_password_required",
                        "message": "Masukkan kata sandi lama yang benar untuk mengubah kata sandi.",
                    },
                )
        try:
            pw_hash = hash_password(body.password)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail={"reason": "weak_password", "message": str(exc)}) from exc
        new_tv = db.set_user_password(user["email"], pw_hash, bump_token_version=bool(existing_hash))
        updated = db.get_user(user["email"]) or user
        owned = db.list_owned_book_ids(user["email"])
        fresh_token = issue_session_token(cfg, user["email"], token_version=new_tv)
        return {
            "success": True,
            "has_password": True,
            "token": fresh_token,
            "user": _serialize_user(updated, owned),
        }

    @app.post("/api/v1/maktabah/auth/logout")
    def logout_session(
        body: LogoutIn | None = None,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        if body is None or body.all_devices:
            db.bump_token_version(user["email"])
        return {"success": True}

    @app.get("/api/v1/maktabah/me")
    def me(
        user: dict[str, Any] = Depends(get_current_user),
        authorization: str | None = Header(default=None),
    ) -> dict[str, Any]:
        owned = db.list_owned_book_ids(user["email"])
        resp: dict[str, Any] = {
            "success": True,
            "ed25519_pub_b64": cfg.ed25519_pub_b64,
            "user": _serialize_user(user, owned),
        }
        refreshed = _extract_refreshed_token(authorization, token_version=int(user.get("token_version") or 1))
        if refreshed:
            resp["refreshed_token"] = refreshed
        return resp

    @app.delete("/api/v1/maktabah/me")
    def delete_me(user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        db.delete_user_account(user["email"])
        return {"success": True, "deleted": True}

    @app.get("/api/v1/maktabah/catalog")
    def catalog(authorization: str | None = Header(default=None)) -> dict[str, Any]:
        owned_ids: set[str] = set()
        perm_ids: set[str] = set()
        pro_info: dict[str, Any] = {"is_pro": False, "eligible_for_intro": True}
        if authorization and authorization.lower().startswith("bearer "):
            payload = verify_session_token(cfg, authorization.split(" ", 1)[1].strip())
            if payload and payload.get("email"):
                mail = str(payload["email"])
                owned_ids = set(db.list_owned_book_ids(mail))
                perm_ids = set(db.list_owned_book_ids(mail, permanent_only=True))
                pro_info = db.get_pro_status(mail)

        with db.connect() as conn:
            book_rows = conn.execute(
                "SELECT * FROM books WHERE is_published = 1 ORDER BY sort_order ASC, created_at ASC"
            ).fetchall()
            bundle_rows = conn.execute(
                "SELECT * FROM bundles WHERE is_active = 1 ORDER BY sort_order ASC"
            ).fetchall()

        books = []
        book_prices: dict[str, int] = {}
        for r in book_rows:
            bid = str(r["book_id"])
            book_prices[bid] = int(r["price_idr"])
            is_free_book = bool(r["is_free"])
            is_perm = bid in perm_ids or is_free_book
            pro_inc = bool(r["pro_included"]) if "pro_included" in r.keys() else True
            is_owned = bid in owned_ids or is_free_book or (bool(pro_info.get("is_pro")) and pro_inc)
            books.append(
                {
                    "book_id": bid,
                    "book_version": int(r["book_version"]),
                    "series_id": r["series_id"],
                    "series_title_id": r["series_title_id"],
                    "series_title_ar": r["series_title_ar"],
                    "title_ar": r["title_ar"],
                    "title_id": r["title_id"],
                    "title_en": r["title_en"],
                    "author_ar": r["author_ar"],
                    "author_id": r["author_id"],
                    "editor_ar": r["editor_ar"],
                    "publisher_ar": r["publisher_ar"],
                    "language": r["language"],
                    "synopsis_ar": r["synopsis_ar"],
                    "synopsis_id": r["synopsis_id"],
                    "page_count": int(r["page_count"]),
                    "printed_page_offset": int(r["printed_page_offset"]),
                    "sample_pages": int(r["sample_pages"]),
                    "dimensions_cm": r["dimensions_cm"],
                    "lessons_count": int(r["lessons_count"]),
                    "footnotes_count": int(r["footnotes_count"]),
                    "toc_count": int(r["toc_count"]),
                    "has_reflow": bool(r["has_reflow"]),
                    "has_tahqiq": bool(r["has_tahqiq"]) if "has_tahqiq" in r.keys() else False,
                    "tahqiq_version": str(r["tahqiq_version"] or "") if "tahqiq_version" in r.keys() else "",
                    "has_translation": bool(r["has_translation"]) if "has_translation" in r.keys() else False,
                    "pro_included": pro_inc,
                    "is_free": is_free_book,
                    "is_owned": is_owned,
                    "is_permanently_owned": is_perm,
                    "price_idr": int(r["price_idr"]),
                    "regular_price_idr": int(r["regular_price_idr"]),
                    "price_usd": float(r["price_usd"]),
                    "otbook_size": int(r["otbook_size"]),
                    "otbook_sha256": r["otbook_sha256"],
                    "sample_url": storage.build_public_url(r["sample_object_key"]) if r["sample_object_key"] else "",
                    "cover_url": (
                        f"{storage.build_public_url(r['cover_object_key'])}?v={int(r['book_version'])}"
                        if r["cover_object_key"]
                        else ""
                    ),
                    "audio_tracks": json.loads(r["audio_tracks_json"] or "[]") if "audio_tracks_json" in r.keys() else [],
                }
            )

        bundles = []
        for b in bundle_rows:
            b_ids = [str(x) for x in json.loads(b["book_ids_json"])]
            # Complete-Your-Bundle: kurangi harga proporsional untuk kitab yang sudah dimiliki
            remaining_ids = [x for x in b_ids if x not in owned_ids]
            base_price = int(b["price_idr"])
            if not remaining_ids:
                effective_price = 0
            elif len(remaining_ids) < len(b_ids) and sum(book_prices.get(x, 0) for x in b_ids) > 0:
                total_indiv = sum(book_prices.get(x, 0) for x in b_ids)
                rem_indiv = sum(book_prices.get(x, 0) for x in remaining_ids)
                effective_price = max(10000, int(round(base_price * (rem_indiv / total_indiv))))
            else:
                effective_price = base_price
            bundles.append(
                {
                    "bundle_id": b["bundle_id"],
                    "title_id": b["title_id"],
                    "title_ar": b["title_ar"],
                    "title_en": b["title_en"],
                    "description_id": b["description_id"],
                    "book_ids": b_ids,
                    "remaining_book_ids": remaining_ids,
                    "price_idr": effective_price,
                    "base_price_idr": base_price,
                    "regular_price_idr": int(b["regular_price_idr"]),
                    "is_fully_owned": len(remaining_ids) == 0,
                }
            )

        resp: dict[str, Any] = {
            "success": True,
            "ed25519_pub_b64": cfg.ed25519_pub_b64,
            "books": books,
            "bundles": bundles,
            "pro_plans": serialize_pro_plans(eligible_for_intro=bool(pro_info.get("eligible_for_intro", True))),
        }
        refreshed = _extract_refreshed_token(authorization)
        if refreshed:
            resp["refreshed_token"] = refreshed
        return resp

    @app.get("/api/v1/maktabah/plans")
    def get_pro_plans(authorization: str | None = Header(default=None)) -> dict[str, Any]:
        pro_status: dict[str, Any] = {
            "is_pro": False,
            "pro_plan_id": "",
            "pro_source": "",
            "pro_status": "none",
            "pro_expires_at": None,
            "auto_renew": False,
            "pro_months_accumulated": 0,
            "has_legacy_24m": False,
            "eligible_for_intro": True,
        }
        if authorization and authorization.lower().startswith("bearer "):
            payload = verify_session_token(cfg, authorization.split(" ", 1)[1].strip())
            if payload and payload.get("email"):
                pro_status = db.get_pro_status(str(payload["email"]))
        return {
            "success": True,
            "plans": serialize_pro_plans(eligible_for_intro=bool(pro_status["eligible_for_intro"])),
            "subscription": pro_status,
        }

    @app.post("/api/v1/maktabah/redeem-code")
    def redeem_code(
        body: RedeemCodeIn,
        request: Request,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        _check_rate_limit(
            redeem_rate_buckets,
            f"redeem:{_client_ip(request)}:{user['email']}",
            max_hits=10,
            window_seconds=600.0,
            message="Terlalu banyak percobaan klaim kode akses. Coba lagi dalam beberapa menit.",
        )
        norm_code = body.code.strip().upper().replace(" ", "")
        if not norm_code:
            raise HTTPException(status_code=400, detail={"reason": "invalid_code", "message": "Masukkan kode akses yang valid."})

        now = utc_now_iso()
        with db.connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                rc = conn.execute("SELECT * FROM redeem_codes WHERE code = ?", (norm_code,)).fetchone()
                if (
                    not rc
                    or int(rc["is_active"]) != 1
                    or (rc["expires_at"] and rc["expires_at"] < now)
                    or int(rc["used_count"]) >= int(rc["max_uses"])
                ):
                    conn.execute("ROLLBACK;")
                    raise HTTPException(
                        status_code=400,
                        detail={"reason": "invalid_code", "message": "Kode akses tidak valid, tidak aktif, atau kuota telah habis."},
                    )

                already = conn.execute(
                    "SELECT id FROM redeem_redemptions WHERE code = ? AND user_email = ?",
                    (norm_code, user["email"]),
                ).fetchone()
                if already:
                    conn.execute("ROLLBACK;")
                    raise HTTPException(
                        status_code=409,
                        detail={"reason": "already_redeemed", "message": "Kode akses ini sudah pernah Anda klaim."},
                    )

                target_type = str(rc["target_type"])
                target_id = str(rc["target_id"])
                dur_days = int(rc["duration_days"]) if "duration_days" in rc.keys() else 0
                if target_type == "pro":
                    eff_days = max(1, dur_days or 30)
                    months_credit = max(1, eff_days // 30)
                    src = "wakaf" if "wakaf" in str(rc["note"] or "").lower() or "wakaf" in target_id.lower() else "redeem_code"
                    Database.grant_subscription_in_conn(
                        conn=conn,
                        email=user["email"],
                        plan_id=target_id or "pro_wakaf",
                        source=src,
                        duration_days=eff_days,
                        months_credited=months_credit,
                        external_token=f"code:{norm_code}:{user['email']}",
                        auto_renew=False,
                    )
                    granted = [target_id or "pro"]
                elif target_type == "bundle":
                    granted = Database.grant_bundle_in_conn(conn, user["email"], target_id, "redeem_code", norm_code)
                elif target_type == "all_books":
                    Database.grant_book_in_conn(conn, user["email"], "all_books", "redeem_code", norm_code)
                    granted = ["all_books"]
                else:
                    Database.grant_book_in_conn(conn, user["email"], target_id, "redeem_code", norm_code)
                    granted = [target_id]

                conn.execute(
                    "UPDATE redeem_codes SET used_count = used_count + 1 WHERE code = ?",
                    (norm_code,),
                )
                conn.execute(
                    "INSERT INTO redeem_redemptions (code, user_email, device_hash, redeemed_at) VALUES (?, ?, ?, ?)",
                    (norm_code, user["email"], body.device_hash.strip(), now),
                )
                conn.execute("COMMIT;")
            except HTTPException:
                raise
            except KeyError as exc:
                conn.execute("ROLLBACK;")
                raise HTTPException(status_code=400, detail={"reason": "invalid_target", "message": str(exc)}) from exc
            except Exception:
                conn.execute("ROLLBACK;")
                raise

        return {
            "success": True,
            "granted_books": granted,
            "owned_book_ids": db.list_owned_book_ids(user["email"]),
            "pro": db.get_pro_status(user["email"]),
        }

    @app.post("/api/v1/maktabah/license")
    def issue_license(body: LicenseRequestIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        email = str(user["email"])
        with db.connect() as conn:
            book = conn.execute("SELECT * FROM books WHERE book_id = ? AND is_published = 1", (body.book_id,)).fetchone()
        if not book:
            raise HTTPException(status_code=404, detail={"reason": "book_not_found", "message": "Kitab tidak ditemukan."})

        can_access, access_kind, pro_exp = db.user_can_access_book(email, body.book_id)
        if not can_access:
            raise HTTPException(status_code=403, detail={"reason": "not_owned", "message": "Anda belum memiliki akses untuk kitab ini."})

        now_dt = datetime.now(timezone.utc)
        now = now_dt.strftime("%Y-%m-%dT%H:%M:%SZ")
        max_devices = 10 if bool(user["is_vip"]) else max(1, int(user["max_devices"] or cfg.default_max_devices))

        with db.connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                existing = conn.execute(
                    "SELECT * FROM devices WHERE user_email = ? AND device_hash = ?",
                    (email, body.device_hash),
                ).fetchone()
                if existing and existing["status"] == "active":
                    if str(existing["device_pub_key"]) != body.device_pub_key:
                        conn.execute("ROLLBACK;")
                        raise HTTPException(
                            status_code=409,
                            detail={
                                "reason": "device_key_changed",
                                "message": "Kunci keamanan perangkat tidak cocok dengan registrasi awal. Lepas perangkat di Pengaturan lalu aktifkan ulang.",
                            },
                        )
                    conn.execute(
                        """
                        UPDATE devices
                        SET brand = ?, model = ?, platform = ?, last_seen_at = ?
                        WHERE id = ?
                        """,
                        (body.brand, body.model, body.platform, now, existing["id"]),
                    )
                else:
                    active_count_row = conn.execute(
                        "SELECT COUNT(*) AS cnt FROM devices WHERE user_email = ? AND status = 'active'",
                        (email,),
                    ).fetchone()
                    active_count = int(active_count_row["cnt"]) if active_count_row else 0
                    if active_count >= max_devices:
                        conn.execute("ROLLBACK;")
                        raise HTTPException(
                            status_code=403,
                            detail={
                                "reason": "device_limit_reached",
                                "max_devices": max_devices,
                                "active_devices": active_count,
                                "message": f"Batas {max_devices} perangkat aktif tercapai. Lepas perangkat lama di Profil.",
                            },
                        )
                    conn.execute(
                        """
                        INSERT INTO devices (
                            user_email, device_hash, device_pub_key, brand, model, platform,
                            status, first_seen_at, last_seen_at
                        ) VALUES (?, ?, ?, ?, ?, ?, 'active', ?, ?)
                        ON CONFLICT(user_email, device_hash) DO UPDATE SET
                            device_pub_key = excluded.device_pub_key,
                            brand = excluded.brand,
                            model = excluded.model,
                            platform = excluded.platform,
                            status = 'active',
                            revoked_at = NULL,
                            last_seen_at = excluded.last_seen_at
                        """,
                        (email, body.device_hash, body.device_pub_key, body.brand, body.model, body.platform, now, now),
                    )
                pub_fpr = hashlib.sha256(body.device_pub_key.encode("utf-8")).hexdigest()[:16]
                conn.execute(
                    """
                    INSERT INTO license_audit_log (user_email, book_id, device_hash, pub_key_fpr, action, created_at)
                    VALUES (?, ?, ?, ?, 'issued', ?)
                    """,
                    (email, str(book["book_id"]), body.device_hash, pub_fpr, now),
                )
                cutoff_30d = (now_dt - timedelta(days=30)).strftime("%Y-%m-%dT%H:%M:%SZ")
                distinct_keys = conn.execute(
                    "SELECT COUNT(DISTINCT pub_key_fpr) AS cnt FROM license_audit_log WHERE user_email = ? AND created_at >= ?",
                    (email, cutoff_30d),
                ).fetchone()
                if distinct_keys and int(distinct_keys["cnt"]) > 3:
                    logger.warning(
                        "Anomali rotasi kunci perangkat >3 dalam 30 hari: user=%s count=%s",
                        email,
                        int(distinct_keys["cnt"]),
                    )
                conn.execute("COMMIT;")
            except HTTPException:
                raise
            except Exception:
                conn.execute("ROLLBACK;")
                raise

        book_id_str = str(book["book_id"])
        book_ver = int(book["book_version"])
        master_cek = decrypt_kek_secret(cfg.kek, str(book["wrapped_cek_b64"]), book_id_str, book_ver)
        cek = master_cek
        served_object_key = str(book["otbook_object_key"])
        served_sha256 = str(book["otbook_sha256"])
        served_size = int(book["otbook_size"])

        # Untuk kitab berbayar (!is_free), bangun salinan `.otbook` ber-CEK unik + sidik jari forensik PDF per pembeli
        if not bool(book["is_free"]) and cfg.storage_backend == "local":
            with db.connect() as conn:
                cached_forensic = conn.execute(
                    """
                    SELECT * FROM user_forensic_editions
                    WHERE user_email = ? AND book_id = ? AND book_version = ?
                    """,
                    (email, book_id_str, book_ver),
                ).fetchone()
            forensic_ready = False
            if cached_forensic:
                try:
                    f_path = storage.resolve_local_path(str(cached_forensic["otbook_object_key"]))
                    if f_path.exists() and f_path.is_file():
                        cek = decrypt_kek_secret(
                            cfg.kek,
                            str(cached_forensic["wrapped_cek_b64"]),
                            book_id_str,
                            book_ver,
                        )
                        served_object_key = str(cached_forensic["otbook_object_key"])
                        served_sha256 = str(cached_forensic["otbook_sha256"])
                        served_size = int(cached_forensic["otbook_size"])
                        forensic_ready = True
                except Exception as exc:
                    logger.warning("Cache forensik gagal dimuat (%s): %s", book_id_str, exc)

            if not forensic_ready:
                try:
                    master_path = storage.resolve_local_path(served_object_key)
                    if master_path.exists() and master_path.is_file():
                        buyer_cek = secrets.token_bytes(32)
                        forensic_tag = compute_buyer_forensic_hex32(cfg.signing_secret, email, book_id_str, book_ver)
                        fts_pages: list[dict[str, Any]] = []
                        try:
                            with fts_vault._connect() as fconn:
                                frows = fconn.execute(
                                    """
                                    SELECT pdf_page, printed_page, chapter, display_text, norm_text
                                    FROM pages_fts WHERE book_id = ? ORDER BY pdf_page ASC
                                    """,
                                    (book_id_str,),
                                ).fetchall()
                                fts_pages = [dict(fr) for fr in frows]
                        except Exception:
                            fts_pages = []

                        pkg = repackage_forensic_otbook(
                            master_otbook_bytes=master_path.read_bytes(),
                            master_cek=master_cek,
                            buyer_cek=buyer_cek,
                            forensic_hex32=forensic_tag,
                            fts_pages=fts_pages or None,
                        )
                        forensic_key = f"forensic/{book_id_str}/{forensic_tag}_v{book_ver}.otbook"
                        forensic_path = storage.resolve_local_path(forensic_key)
                        forensic_path.parent.mkdir(parents=True, exist_ok=True)
                        tmp_f = forensic_path.with_suffix(".otbook.tmp")
                        tmp_f.write_bytes(pkg.otbook_bytes)
                        tmp_f.replace(forensic_path)

                        wrapped_buyer_cek = encrypt_kek_secret(cfg.kek, buyer_cek, book_id_str, book_ver)
                        with db.connect() as conn:
                            conn.execute(
                                """
                                INSERT INTO user_forensic_editions (
                                    user_email, book_id, book_version, forensic_tag,
                                    otbook_object_key, otbook_sha256, otbook_size, wrapped_cek_b64, created_at
                                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                                ON CONFLICT(user_email, book_id, book_version) DO UPDATE SET
                                    forensic_tag = excluded.forensic_tag,
                                    otbook_object_key = excluded.otbook_object_key,
                                    otbook_sha256 = excluded.otbook_sha256,
                                    otbook_size = excluded.otbook_size,
                                    wrapped_cek_b64 = excluded.wrapped_cek_b64,
                                    created_at = excluded.created_at
                                """,
                                (
                                    email,
                                    book_id_str,
                                    book_ver,
                                    forensic_tag,
                                    forensic_key,
                                    pkg.sha256_hex,
                                    pkg.file_size,
                                    wrapped_buyer_cek,
                                    now,
                                ),
                            )
                        cek = buyer_cek
                        served_object_key = forensic_key
                        served_sha256 = pkg.sha256_hex
                        served_size = pkg.file_size
                except Exception as exc:
                    logger.warning("Pembuatan salinan forensik gagal (%s/%s): %s", email, book_id_str, exc)

        license_id = f"LIC-{secrets.token_hex(8).upper()}"
        eph_pub_b64, wrap_nonce_b64, wrapped_cek_b64 = wrap_cek_for_device(
            cek=cek,
            device_pub_key_b64=body.device_pub_key,
            user_id=email,
            device_hash=body.device_hash,
            book_id=book_id_str,
            book_version=book_ver,
            license_id=license_id,
        )
        valid_until = (
            compute_pro_license_valid_until(now_dt, pro_exp)
            if access_kind == "pro"
            else (now_dt + timedelta(days=cfg.license_grace_days)).strftime("%Y-%m-%dT%H:%M:%SZ")
        )
        payload = {
            "license_id": license_id,
            "user_email": email,
            "book_id": book_id_str,
            "book_version": book_ver,
            "access_kind": access_kind,
            "device_hash": body.device_hash,
            "eph_pub_b64": eph_pub_b64,
            "wrap_nonce_b64": wrap_nonce_b64,
            "wrapped_cek_b64": wrapped_cek_b64,
            "watermark_label": mask_watermark_label(str(user["name"]), email),
            "otbook_sha256": served_sha256,
            "otbook_size": served_size,
            "issued_at": now,
            "valid_until": valid_until,
        }
        signature_b64 = sign_license_payload(cfg.ed25519_priv_seed, payload)
        download_url = storage.build_download_url(served_object_key, email)

        return {
            "success": True,
            "license": payload,
            "signature_b64": signature_b64,
            "download_url": download_url,
        }

    @app.get("/api/v1/maktabah/devices")
    def list_devices(user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        with db.connect() as conn:
            rows = conn.execute(
                """
                SELECT device_hash, brand, model, platform, status, first_seen_at, last_seen_at
                FROM devices WHERE user_email = ? AND status = 'active'
                ORDER BY last_seen_at DESC
                """,
                (user["email"],),
            ).fetchall()
        return {
            "success": True,
            "max_devices": 10 if bool(user["is_vip"]) else int(user["max_devices"] or cfg.default_max_devices),
            "devices": [dict(r) for r in rows],
        }

    @app.post("/api/v1/maktabah/devices/revoke")
    def revoke_device(body: RevokeDeviceIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        now = utc_now_iso()
        with db.connect() as conn:
            cur = conn.execute(
                """
                UPDATE devices SET status = 'revoked', revoked_at = ?
                WHERE user_email = ? AND device_hash = ? AND status = 'active'
                """,
                (now, user["email"], body.device_hash),
            )
            if cur.rowcount == 0:
                raise HTTPException(status_code=404, detail={"reason": "device_not_found", "message": "Perangkat tidak ditemukan."})
        db.bump_token_version(user["email"])
        return {"success": True}

    @app.post("/api/v1/maktabah/checkout")
    async def checkout(body: CheckoutIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        email = str(user["email"])
        snapshot_ids: list[str] = [body.item_id]
        with db.connect() as conn:
            if body.item_type == "subscription":
                plan = PRO_PLANS.get(body.item_id)
                if not plan:
                    raise HTTPException(status_code=404, detail={"reason": "plan_not_found", "message": "Paket langganan Pro tidak ditemukan."})
                pro_stat = Database.get_pro_status_in_conn(conn, email)
                if plan.is_intro and not pro_stat["eligible_for_intro"]:
                    raise HTTPException(
                        status_code=409,
                        detail={"reason": "intro_already_used", "message": "Harga intro bulan pertama hanya berlaku satu kali untuk akun baru."},
                    )
                amount_idr = plan.price_idr
                item_title = plan.title_id
                snapshot_ids = [plan.plan_id]
            elif body.item_type == "book":
                item = conn.execute("SELECT * FROM books WHERE book_id = ? AND is_published = 1", (body.item_id,)).fetchone()
                if not item:
                    raise HTTPException(status_code=404, detail="Kitab tidak ditemukan.")
                if db.user_owns_book(email, body.item_id) and (
                    body.item_id in db.list_owned_book_ids(email, permanent_only=True)
                ):
                    raise HTTPException(status_code=409, detail={"reason": "already_owned", "message": "Anda sudah memiliki kitab ini secara permanen."})
                amount_idr = int(item["price_idr"])
                item_title = str(item["title_id"])
            else:
                bundle = conn.execute("SELECT * FROM bundles WHERE bundle_id = ? AND is_active = 1", (body.item_id,)).fetchone()
                if not bundle:
                    raise HTTPException(status_code=404, detail="Bundel tidak ditemukan.")
                b_ids = [str(x) for x in json.loads(bundle["book_ids_json"])]
                snapshot_ids = b_ids
                owned = set(db.list_owned_book_ids(email))
                remaining = [x for x in b_ids if x not in owned]
                if not remaining:
                    raise HTTPException(status_code=409, detail={"reason": "already_owned", "message": "Seluruh kitab dalam paket sudah Anda miliki."})
                amount_idr = int(bundle["price_idr"])
                if len(remaining) < len(b_ids):
                    rows = conn.execute("SELECT book_id, price_idr FROM books WHERE book_id IN ({})".format(",".join("?" * len(b_ids))), b_ids).fetchall()
                    pmap = {str(r["book_id"]): int(r["price_idr"]) for r in rows}
                    total_i = sum(pmap.get(x, 0) for x in b_ids)
                    rem_i = sum(pmap.get(x, 0) for x in remaining)
                    if total_i > 0:
                        amount_idr = max(10000, int(round(amount_idr * (rem_i / total_i))))
                item_title = str(bundle["title_id"])

        session = await create_checkout_session(
            db=db,
            settings=cfg,
            user_email=email,
            user_name=body.customer_name or str(user["name"]),
            user_phone=body.customer_phone,
            item_type=body.item_type,
            item_id=body.item_id,
            item_title=item_title,
            amount_idr=amount_idr,
            book_ids_snapshot=snapshot_ids,
        )
        return {"success": True, **session}

    @app.get("/api/v1/maktabah/payment/status")
    def payment_status(order_id: str = Query(...), user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        with db.connect() as conn:
            row = conn.execute(
                "SELECT order_id, midtrans_order_id, item_type, item_id, amount_idr, status, paid_at FROM orders WHERE (order_id = ? OR midtrans_order_id = ?) AND user_email = ?",
                (order_id, order_id, user["email"]),
            ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")
        return {
            "success": True,
            **dict(row),
            "owned_book_ids": db.list_owned_book_ids(user["email"]),
            "pro": db.get_pro_status(user["email"]),
        }

    @app.post("/api/v1/maktabah/billing/google-play/verify")
    async def verify_google_play_billing(
        body: GooglePlayVerifyIn,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        mapped = PLAY_PRODUCT_MAP.get(body.product_id)
        if not mapped:
            raise HTTPException(
                status_code=400,
                detail={"reason": "unknown_play_product", "message": "ID produk Google Play tidak dikenali."},
            )
        target_kind, target_id = mapped
        is_sub = target_kind == "subscription"

        verifier = app.state.play_verifier
        try:
            if verifier is not None:
                res = await verifier(cfg.google_play_package_name, body.product_id, body.purchase_token, is_sub)
            else:
                res = await default_google_play_verifier(
                    service_account_json=cfg.google_play_service_account_json,
                    package_name=cfg.google_play_package_name,
                    product_id=body.product_id,
                    purchase_token=body.purchase_token,
                    is_subscription=is_sub,
                )
        except RuntimeError as exc:
            raise HTTPException(status_code=503, detail={"reason": "billing_not_configured", "message": str(exc)}) from exc
        except ValueError as exc:
            raise HTTPException(status_code=402, detail={"reason": "play_verification_failed", "message": str(exc)}) from exc

        if not bool(res.get("valid")):
            raise HTTPException(
                status_code=402,
                detail={"reason": "purchase_not_active", "message": "Transaksi Google Play belum aktif atau telah dibatalkan."},
            )

        email = str(user["email"])
        with db.connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                bound = conn.execute(
                    "SELECT user_email FROM subscriptions WHERE external_token = ? LIMIT 1",
                    (body.purchase_token,),
                ).fetchone()
                if not bound:
                    bound = conn.execute(
                        "SELECT user_email FROM entitlements WHERE source = 'google_play' AND source_ref = ? LIMIT 1",
                        (body.purchase_token,),
                    ).fetchone()
                if bound and str(bound["user_email"]).lower() != email.lower():
                    conn.execute("ROLLBACK;")
                    raise HTTPException(
                        status_code=409,
                        detail={"reason": "token_bound_to_other_account", "message": "Pembelian Google Play ini telah tertaut ke akun lain."},
                    )

                event_key = f"gplay:verify:{body.purchase_token}:{res.get('state', 'ok')}:{res.get('expires_at', '')}"
                is_new = Database.record_billing_event_if_new(
                    conn, event_key, "google_play", "verify", email, body.purchase_token, res
                )
                if is_sub:
                    plan = PRO_PLANS[target_id]
                    Database.grant_subscription_in_conn(
                        conn=conn,
                        email=email,
                        plan_id=plan.plan_id,
                        source="google_play",
                        duration_days=plan.duration_days,
                        months_credited=plan.months_credited if is_new else 0,
                        external_token=body.purchase_token,
                        auto_renew=bool(res.get("auto_renew", True)),
                        expires_at_override=str(res.get("expires_at") or "") or None,
                    )
                else:
                    Database.grant_book_in_conn(conn, email, target_id, "google_play", body.purchase_token)
                conn.execute("COMMIT;")
            except HTTPException:
                raise
            except Exception:
                conn.execute("ROLLBACK;")
                raise

        return {
            "success": True,
            "owned_book_ids": db.list_owned_book_ids(email),
            "pro": db.get_pro_status(email),
        }

    @app.post("/api/v1/maktabah/billing/google-play/rtdn")
    async def google_play_rtdn_webhook(
        request: Request,
        authorization: str | None = Header(default=None),
    ) -> JSONResponse:
        if not authorization or not authorization.lower().startswith("bearer "):
            raise HTTPException(status_code=401, detail={"reason": "missing_oidc_bearer", "message": "Token OIDC Pub/Sub wajib disertakan."})
        bearer = authorization.split(" ", 1)[1].strip()
        verifier = app.state.rtdn_verifier
        try:
            if verifier is not None:
                await verifier(bearer, cfg.google_play_rtdn_audience)
            else:
                await default_verify_rtdn_oidc(bearer, cfg.google_play_rtdn_audience)
        except RuntimeError as exc:
            raise HTTPException(status_code=503, detail=str(exc)) from exc
        except ValueError as exc:
            raise HTTPException(status_code=401, detail=str(exc)) from exc

        raw_body = await request.json()
        try:
            msg_id, decoded = decode_rtdn_pubsub_envelope(raw_body)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc

        sub_notif = decoded.get("subscriptionNotification") or {}
        if not sub_notif:
            return JSONResponse({"ok": True, "ignored": "non_subscription_notification"})

        notif_type = int(sub_notif.get("notificationType", 0))
        purchase_token = str(sub_notif.get("purchaseToken") or "").strip()
        sub_id = str(sub_notif.get("subscriptionId") or "").strip()
        mapped = RTDN_TYPE_STATUS.get(notif_type)
        if not mapped or not purchase_token:
            return JSONResponse({"ok": True, "ignored": f"type_{notif_type}"})

        new_status, new_auto_renew = mapped
        refreshed_expiry: str | None = None
        if new_status == "active" and app.state.play_verifier is not None:
            try:
                v_res = await app.state.play_verifier(cfg.google_play_package_name, sub_id, purchase_token, True)
                if v_res.get("expires_at"):
                    refreshed_expiry = str(v_res["expires_at"])
            except Exception as exc:
                logger.warning("RTDN refresh expiry gagal (%s): %s", sub_id, exc)

        event_key = f"gplay:rtdn:{msg_id or purchase_token}:{notif_type}"
        with db.connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                is_new = Database.record_billing_event_if_new(
                    conn, event_key, "google_play", f"rtdn_{notif_type}", "", purchase_token, decoded
                )
                if not is_new:
                    conn.execute("COMMIT;")
                    return JSONResponse({"ok": True, "duplicate": True})

                inc_months = 0
                if notif_type == 2:  # SUBSCRIPTION_RENEWED
                    plan_tuple = PLAY_PRODUCT_MAP.get(sub_id)
                    plan_spec = PRO_PLANS.get(plan_tuple[1]) if plan_tuple else None
                    inc_months = plan_spec.months_credited if plan_spec else 1
                affected_email = Database.update_subscription_by_token(
                    conn=conn,
                    external_token=purchase_token,
                    status=new_status,
                    expires_at=refreshed_expiry,
                    auto_renew=new_auto_renew,
                    increment_months=inc_months,
                )
                conn.execute("COMMIT;")
            except Exception:
                conn.execute("ROLLBACK;")
                raise

        return JSONResponse({"ok": True, "status": new_status, "user_email": affected_email or ""})

    @app.post("/api/v1/maktabah/midtrans/webhook")
    async def midtrans_webhook(request: Request) -> JSONResponse:
        body = await request.json()
        order_id = str(body.get("order_id") or "")
        status_code = str(body.get("status_code") or "")
        gross_amount = str(body.get("gross_amount") or "0")
        sig = str(body.get("signature_key") or "")
        tx_status = str(body.get("transaction_status") or "").lower()
        fraud_status = str(body.get("fraud_status") or "accept").lower()
        tx_id = str(body.get("transaction_id") or "")

        if not cfg.midtrans_server_key:
            if cfg.env == "production":
                raise HTTPException(status_code=503, detail="MIDTRANS_SERVER_KEY belum dikonfigurasi.")
        else:
            if not verify_midtrans_signature(order_id, status_code, gross_amount, cfg.midtrans_server_key, sig):
                raise HTTPException(status_code=403, detail="Invalid Midtrans signature.")

        if tx_status in {"settlement", "capture"} and fraud_status in {"accept", ""}:
            try:
                res = fulfill_paid_order(db, order_id, tx_id, float(gross_amount))
                return JSONResponse({"ok": True, **res})
            except ValueError as exc:
                raise HTTPException(status_code=400, detail=str(exc)) from exc
            except KeyError as exc:
                raise HTTPException(status_code=404, detail=str(exc)) from exc

        if tx_status in {"expire", "cancel", "deny"}:
            with db.connect() as conn:
                conn.execute(
                    "UPDATE orders SET status = ? WHERE midtrans_order_id = ? AND status = 'pending'",
                    ("expired" if tx_status == "expire" else "failed", order_id),
                )
        return JSONResponse({"ok": True, "status": tx_status or "ignored"})

    @app.post("/api/v1/maktabah/sync")
    def sync_reading_state(body: SyncStateIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        now = utc_now_iso()
        if not re.fullmatch(r"[a-z0-9_]{2,64}", body.book_id):
            raise HTTPException(status_code=400, detail={"reason": "invalid_book_id", "message": "Format book_id tidak valid."})
        with db.connect() as conn:
            total_books = int(conn.execute("SELECT COUNT(*) FROM books").fetchone()[0])
            if total_books > 0:
                exists = conn.execute(
                    "SELECT 1 FROM books WHERE book_id = ? AND is_published = 1",
                    (body.book_id,),
                ).fetchone()
                if not exists:
                    raise HTTPException(status_code=404, detail={"reason": "book_not_found", "message": "Kitab tidak valid untuk sinkronisasi."})
            synced_cnt = int(
                conn.execute("SELECT COUNT(*) FROM reading_sync WHERE user_email = ?", (user["email"],)).fetchone()[0]
            )
            if synced_cnt >= 200:
                raise HTTPException(status_code=400, detail={"reason": "sync_limit_reached", "message": "Batas jumlah kitab sinkronisasi tercapai."})
            conn.execute(
                """
                INSERT INTO reading_sync (
                    user_email, book_id, last_pdf_page, last_printed_page,
                    last_scroll_ratio, reader_layout, zoom_scale, fit_width,
                    is_completed, completed_at,
                    bookmarks_json, notes_json, updated_at
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(user_email, book_id) DO UPDATE SET
                    last_pdf_page = excluded.last_pdf_page,
                    last_printed_page = excluded.last_printed_page,
                    last_scroll_ratio = excluded.last_scroll_ratio,
                    reader_layout = excluded.reader_layout,
                    zoom_scale = excluded.zoom_scale,
                    fit_width = excluded.fit_width,
                    is_completed = excluded.is_completed,
                    completed_at = excluded.completed_at,
                    bookmarks_json = excluded.bookmarks_json,
                    notes_json = excluded.notes_json,
                    updated_at = excluded.updated_at
                """,
                (
                    user["email"],
                    body.book_id,
                    body.last_pdf_page,
                    body.last_printed_page,
                    body.last_scroll_ratio,
                    body.reader_layout,
                    body.zoom_scale,
                    1 if body.fit_width else 0,
                    1 if body.is_completed else 0,
                    body.completed_at,
                    json.dumps(body.bookmarks, ensure_ascii=False),
                    json.dumps(body.notes, ensure_ascii=False),
                    now,
                ),
            )
        return {"success": True, "updated_at": now}

    @app.get("/api/v1/maktabah/sync")
    def get_reading_state(user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        with db.connect() as conn:
            rows = conn.execute("SELECT * FROM reading_sync WHERE user_email = ?", (user["email"],)).fetchall()
        return {
            "success": True,
            "items": [
                {
                    "book_id": r["book_id"],
                    "last_pdf_page": int(r["last_pdf_page"]),
                    "last_printed_page": int(r["last_printed_page"]),
                    "last_scroll_ratio": float(r["last_scroll_ratio"]) if "last_scroll_ratio" in r.keys() else 0.0,
                    "reader_layout": str(r["reader_layout"]) if "reader_layout" in r.keys() else "rtlSinglePage",
                    "zoom_scale": float(r["zoom_scale"]) if "zoom_scale" in r.keys() else 1.0,
                    "fit_width": bool(r["fit_width"]) if "fit_width" in r.keys() else True,
                    "is_completed": bool(r["is_completed"]) if "is_completed" in r.keys() else False,
                    "completed_at": str(r["completed_at"]) if "completed_at" in r.keys() else "",
                    "bookmarks": json.loads(r["bookmarks_json"]),
                    "notes": json.loads(r["notes_json"]),
                    "updated_at": r["updated_at"],
                }
                for r in rows
            ],
        }

    @app.get("/api/v1/maktabah/banners")
    def list_public_banners() -> dict[str, Any]:
        now_iso = utc_now_iso()
        with db.connect() as conn:
            rows = conn.execute(
                """
                SELECT banner_key, badge_ar, badge_id, title_ar, title_id, subtitle_id,
                       cta_label_id, action_type, action_target, image_url, visual_preset,
                       accent_book_ids_json, priority, starts_at, ends_at
                FROM banners
                WHERE is_active = 1
                  AND (starts_at IS NULL OR starts_at = '' OR starts_at <= ?)
                  AND (ends_at IS NULL OR ends_at = '' OR ends_at >= ?)
                ORDER BY priority ASC, id DESC
                """,
                (now_iso, now_iso),
            ).fetchall()
        out = []
        for r in rows:
            d = dict(r)
            raw_ids = d.pop("accent_book_ids_json", "[]") or "[]"
            try:
                d["accent_book_ids"] = json.loads(raw_ids)
            except Exception:
                d["accent_book_ids"] = []
            out.append(d)
        return {"success": True, "banners": out}

    @app.post("/api/v1/maktabah/admin/banners", dependencies=[Depends(require_admin)])
    def admin_upsert_banner(body: AdminBannerIn) -> dict[str, Any]:
        now_iso = utc_now_iso()
        accent_json = json.dumps(body.accent_book_ids, ensure_ascii=False)
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO banners (
                    banner_key, badge_ar, badge_id, title_ar, title_id, subtitle_id,
                    cta_label_id, action_type, action_target, image_url, visual_preset,
                    accent_book_ids_json, priority, is_active, starts_at, ends_at, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(banner_key) DO UPDATE SET
                    badge_ar = excluded.badge_ar,
                    badge_id = excluded.badge_id,
                    title_ar = excluded.title_ar,
                    title_id = excluded.title_id,
                    subtitle_id = excluded.subtitle_id,
                    cta_label_id = excluded.cta_label_id,
                    action_type = excluded.action_type,
                    action_target = excluded.action_target,
                    image_url = excluded.image_url,
                    visual_preset = excluded.visual_preset,
                    accent_book_ids_json = excluded.accent_book_ids_json,
                    priority = excluded.priority,
                    is_active = excluded.is_active,
                    starts_at = excluded.starts_at,
                    ends_at = excluded.ends_at
                """,
                (
                    body.banner_key.strip(),
                    body.badge_ar.strip(),
                    body.badge_id.strip(),
                    body.title_ar.strip(),
                    body.title_id.strip(),
                    body.subtitle_id.strip(),
                    body.cta_label_id.strip(),
                    body.action_type,
                    body.action_target.strip(),
                    body.image_url.strip(),
                    body.visual_preset.strip() or "book_spotlight",
                    accent_json,
                    body.priority,
                    1 if body.is_active else 0,
                    body.starts_at,
                    body.ends_at,
                    now_iso,
                ),
            )
        return {"success": True, "banner_key": body.banner_key.strip()}

    @app.delete("/api/v1/maktabah/admin/banners/{banner_key}", dependencies=[Depends(require_admin)])
    def admin_delete_banner(banner_key: str) -> dict[str, Any]:
        with db.connect() as conn:
            cur = conn.execute("DELETE FROM banners WHERE banner_key = ?", (banner_key.strip(),))
            if cur.rowcount == 0:
                raise HTTPException(status_code=404, detail="Spanduk tidak ditemukan.")
        return {"success": True, "banner_key": banner_key.strip()}

    @app.post("/api/v1/maktabah/preorder")
    def register_preorder(body: PreorderIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        now = utc_now_iso()
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO preorder_leads (user_email, book_id, full_name, whatsapp, city, quantity, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (user["email"], body.book_id, body.full_name.strip(), body.whatsapp.strip(), body.city.strip(), body.quantity, now),
            )
        return {"success": True, "message": "Pendaftaran minat cetak fisik berhasil dicatat."}

    @app.get("/api/v1/maktabah/files/public")
    def serve_public_file(key: str = Query(...)) -> FileResponse:
        clean_key = key.strip()
        lower = clean_key.lower()
        allowed_public = (
            lower.endswith("_sample.pdf")
            or lower.endswith(".webp")
            or lower.endswith(".png")
            or lower.endswith(".jpg")
            or lower.endswith(".jpeg")
        )
        if not allowed_public or lower.endswith(".otbook") or lower.endswith(".secret.json"):
            raise HTTPException(status_code=403, detail="Hanya aset publik (sampul & sampel PDF) yang dapat diakses melalui jalur ini.")
        try:
            path = storage.resolve_local_path(clean_key)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        if not path.exists() or not path.is_file():
            raise HTTPException(status_code=404, detail="Berkas tidak ditemukan.")
        return FileResponse(path)

    @app.get("/api/v1/maktabah/files/protected")
    def serve_protected_file(
        key: str = Query(...),
        email: str = Query(...),
        exp: int = Query(...),
        sig: str = Query(...),
    ) -> FileResponse:
        if not storage.verify_local_download_token(key, email, exp, sig):
            raise HTTPException(status_code=403, detail="Token unduhan kedaluwarsa atau tidak valid.")
        try:
            path = storage.resolve_local_path(key)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        if not path.exists():
            raise HTTPException(status_code=404, detail="Berkas .otbook tidak ditemukan.")
        return FileResponse(path, media_type="application/octet-stream", filename=Path(key).name)

    @app.post("/api/v1/maktabah/admin/books", dependencies=[Depends(require_admin)])
    def admin_register_book(body: AdminRegisterBookIn) -> dict[str, Any]:
        from app.otbook_crypto import b64u_decode
        cek = b64u_decode(body.cek_b64)
        wrapped_cek = encrypt_kek_secret(cfg.kek, cek, body.book_id, body.book_version)
        now = utc_now_iso()
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO books (
                    book_id, book_version, series_id, series_title_id, series_title_ar,
                    title_ar, title_id, title_en, author_ar, author_id, editor_ar, publisher_ar,
                    language, synopsis_ar, synopsis_id, page_count, printed_page_offset, sample_pages,
                    dimensions_cm, lessons_count, footnotes_count, toc_count, has_reflow,
                    has_tahqiq, tahqiq_version, has_translation, pro_included,
                    is_free, is_published, price_idr, regular_price_idr, price_usd,
                    otbook_object_key, otbook_size, otbook_sha256, sample_object_key, cover_object_key,
                    wrapped_cek_b64, sort_order, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(book_id) DO UPDATE SET
                    book_version = excluded.book_version,
                    series_id = excluded.series_id,
                    series_title_id = excluded.series_title_id,
                    series_title_ar = excluded.series_title_ar,
                    title_ar = excluded.title_ar,
                    title_id = excluded.title_id,
                    title_en = excluded.title_en,
                    author_ar = excluded.author_ar,
                    author_id = excluded.author_id,
                    editor_ar = excluded.editor_ar,
                    publisher_ar = excluded.publisher_ar,
                    synopsis_ar = excluded.synopsis_ar,
                    synopsis_id = excluded.synopsis_id,
                    page_count = excluded.page_count,
                    printed_page_offset = excluded.printed_page_offset,
                    sample_pages = excluded.sample_pages,
                    toc_count = excluded.toc_count,
                    has_reflow = excluded.has_reflow,
                    has_tahqiq = excluded.has_tahqiq,
                    tahqiq_version = excluded.tahqiq_version,
                    has_translation = excluded.has_translation,
                    pro_included = excluded.pro_included,
                    is_free = excluded.is_free,
                    price_idr = excluded.price_idr,
                    regular_price_idr = excluded.regular_price_idr,
                    price_usd = excluded.price_usd,
                    otbook_object_key = excluded.otbook_object_key,
                    otbook_size = excluded.otbook_size,
                    otbook_sha256 = excluded.otbook_sha256,
                    sample_object_key = excluded.sample_object_key,
                    cover_object_key = excluded.cover_object_key,
                    wrapped_cek_b64 = excluded.wrapped_cek_b64,
                    sort_order = excluded.sort_order,
                    updated_at = excluded.updated_at
                """,
                (
                    body.book_id, body.book_version, body.series_id, body.series_title_id, body.series_title_ar,
                    body.title_ar, body.title_id, body.title_en, body.author_ar, body.author_id, body.editor_ar, body.publisher_ar,
                    body.language, body.synopsis_ar, body.synopsis_id, body.page_count, body.printed_page_offset, body.sample_pages,
                    body.dimensions_cm, body.lessons_count, body.footnotes_count, body.toc_count, 1 if body.has_reflow else 0,
                    1 if body.has_tahqiq else 0, body.tahqiq_version, 1 if body.has_translation else 0, 1 if body.pro_included else 0,
                    1 if body.is_free else 0, body.price_idr, body.regular_price_idr, body.price_usd,
                    body.otbook_object_key, body.otbook_size, body.otbook_sha256, body.sample_object_key, body.cover_object_key,
                    wrapped_cek, body.sort_order, now, now,
                ),
            )
        return {"success": True, "book_id": body.book_id}

    @app.post("/api/v1/maktabah/admin/codes", dependencies=[Depends(require_admin)])
    def admin_create_codes(body: AdminCreateCodesIn) -> dict[str, Any]:
        now = utc_now_iso()
        alphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
        created: list[str] = []
        prefix = "".join(c for c in body.prefix.upper() if c.isalnum())[:6] or "NTW"
        with db.connect() as conn:
            for _ in range(body.count):
                part1 = "".join(secrets.choice(alphabet) for _ in range(4))
                part2 = "".join(secrets.choice(alphabet) for _ in range(4))
                code = f"{prefix}-{part1}-{part2}"
                conn.execute(
                    """
                    INSERT INTO redeem_codes (code, target_type, target_id, duration_days, max_uses, used_count, note, is_active, created_at)
                    VALUES (?, ?, ?, ?, ?, 0, ?, 1, ?)
                    """,
                    (code, body.target_type, body.target_id, body.duration_days, body.max_uses, body.note, now),
                )
                created.append(code)
        return {"success": True, "codes": created}

    @app.get("/api/v1/maktabah/config/update")
    def ota_update_manifest() -> dict[str, Any]:
        manifest_path = cfg.data_dir / "ota_manifest.json"
        if manifest_path.exists():
            return json.loads(manifest_path.read_text(encoding="utf-8"))
        return {
            "latest_version": "1.0.0",
            "latest_build": 1,
            "min_supported_build": 1,
            "force_update": False,
            "notes": "",
            "platforms": {},
        }

    @app.get("/api/v1/maktabah/books/{book_id}/toc")
    def get_book_toc(book_id: str) -> dict[str, Any]:
        with db.connect() as conn:
            row = conn.execute(
                "SELECT book_id, book_version FROM books WHERE book_id = ? AND is_published = 1",
                (book_id,),
            ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Kitab tidak ditemukan.")
        ver = int(row["book_version"])
        toc_path = cfg.books_storage_dir / book_id / f"{book_id}_v{ver}_toc.json"
        if not toc_path.exists():
            toc_path = cfg.books_storage_dir / book_id / f"{book_id}_v1_toc.json"
        entries = json.loads(toc_path.read_text(encoding="utf-8")) if toc_path.exists() else []
        return {"success": True, "book_id": book_id, "book_version": ver, "entries": entries}

    @app.get("/api/v1/maktabah/books/{book_id}/free-package")
    def get_free_book_package(book_id: str) -> dict[str, Any]:
        with db.connect() as conn:
            book = conn.execute(
                "SELECT * FROM books WHERE book_id = ? AND is_published = 1",
                (book_id,),
            ).fetchone()
        if not book:
            raise HTTPException(
                status_code=404,
                detail={"reason": "book_not_found", "message": "Kitab tidak ditemukan."},
            )
        if not bool(book["is_free"]) or str(book["book_id"]) == "syarh_al_usus":
            raise HTTPException(
                status_code=403,
                detail={
                    "reason": "paid_book_requires_license",
                    "message": "Kitab eksklusif berbayar wajib melalui lisensi perangkat resmi.",
                },
            )
        book_ver = int(book["book_version"])
        master_cek = decrypt_kek_secret(cfg.kek, str(book["wrapped_cek_b64"]), book_id, book_ver)
        mask = hashlib.sha256(
            f"OT-NTW-FREE-V2:{book_id}:v{book_ver}:dawair-tahawwulat".encode("utf-8")
        ).digest()
        sealed = bytes(b ^ mask[i % len(mask)] for i, b in enumerate(master_cek))
        import base64
        sealed_b64 = base64.b64encode(sealed).decode("ascii")
        download_url = storage.build_download_url(str(book["otbook_object_key"]), "guest@openturath.id")
        return {
            "success": True,
            "book_id": book_id,
            "book_version": book_ver,
            "otbook_size": int(book["otbook_size"]),
            "otbook_sha256": str(book["otbook_sha256"]),
            "download_url": download_url,
            "free_cek_sealed_b64": sealed_b64,
        }

    @app.post("/api/v1/maktabah/search")
    def search_books_vault(
        body: SearchVaultIn,
        request: Request,
        authorization: str | None = Header(default=None),
    ) -> dict[str, Any]:
        caller_key = f"ip:{_client_ip(request)}"
        allowed_ids: list[str]
        if authorization and authorization.lower().startswith("bearer "):
            payload = verify_session_token(cfg, authorization.split(" ", 1)[1].strip())
            if payload and payload.get("email"):
                email = str(payload["email"])
                user = db.ensure_user(email, is_vip=is_vip_email(email), is_admin=is_admin_email(email))
                if int(payload.get("tv") or 1) == int(user.get("token_version") or 1):
                    caller_key = f"user:{email}"
                    allowed_ids = db.list_owned_book_ids(email)
                else:
                    with db.connect() as conn:
                        rows = conn.execute("SELECT book_id FROM books WHERE is_free = 1 AND is_published = 1").fetchall()
                    allowed_ids = [str(r["book_id"]) for r in rows]
            else:
                with db.connect() as conn:
                    rows = conn.execute("SELECT book_id FROM books WHERE is_free = 1 AND is_published = 1").fetchall()
                allowed_ids = [str(r["book_id"]) for r in rows]
        else:
            with db.connect() as conn:
                rows = conn.execute("SELECT book_id FROM books WHERE is_free = 1 AND is_published = 1").fetchall()
            allowed_ids = [str(r["book_id"]) for r in rows]

        _check_rate_limit(
            search_rate_buckets,
            caller_key,
            max_hits=30,
            window_seconds=60.0,
            message="Terlalu banyak permintaan pencarian. Coba lagi beberapa detik.",
        )

        hits = fts_vault.search(
            query=body.query,
            allowed_book_ids=allowed_ids,
            book_id=body.book_id,
            limit=body.limit,
        )
        return {"success": True, "hits": hits, "max_snippet_words": 18}

    @app.get("/api/v1/maktabah/books/{book_id}/audio")
    def get_book_audio(book_id: str) -> dict[str, Any]:
        with db.connect() as conn:
            row = conn.execute(
                "SELECT book_id, audio_tracks_json FROM books WHERE book_id = ? AND is_published = 1",
                (book_id,),
            ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Kitab tidak ditemukan.")
        return {
            "success": True,
            "book_id": book_id,
            "tracks": json.loads(row["audio_tracks_json"] or "[]"),
        }

    @app.post("/api/v1/maktabah/admin/books/{book_id}/audio", dependencies=[Depends(require_admin)])
    def admin_set_book_audio(book_id: str, body: AdminBookAudioIn) -> dict[str, Any]:
        tracks_json = json.dumps([t.model_dump() for t in body.tracks], ensure_ascii=False)
        with db.connect() as conn:
            cur = conn.execute(
                "UPDATE books SET audio_tracks_json = ?, updated_at = ? WHERE book_id = ?",
                (tracks_json, utc_now_iso(), book_id),
            )
            if cur.rowcount == 0:
                raise HTTPException(status_code=404, detail="Kitab tidak ditemukan.")
        return {"success": True, "book_id": book_id, "tracks_count": len(body.tracks)}

    @app.post("/api/v1/maktabah/admin/bundles", dependencies=[Depends(require_admin)])
    def admin_upsert_bundle(body: AdminBundleIn) -> dict[str, Any]:
        now = utc_now_iso()
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO bundles (
                    bundle_id, title_id, title_ar, title_en, description_id,
                    book_ids_json, price_idr, regular_price_idr, is_active, sort_order, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(bundle_id) DO UPDATE SET
                    title_id = excluded.title_id,
                    title_ar = excluded.title_ar,
                    title_en = excluded.title_en,
                    description_id = excluded.description_id,
                    book_ids_json = excluded.book_ids_json,
                    price_idr = excluded.price_idr,
                    regular_price_idr = excluded.regular_price_idr,
                    is_active = excluded.is_active,
                    sort_order = excluded.sort_order
                """,
                (
                    body.bundle_id,
                    body.title_id,
                    body.title_ar,
                    body.title_en,
                    body.description_id,
                    json.dumps(body.book_ids),
                    body.price_idr,
                    body.regular_price_idr,
                    1 if body.is_active else 0,
                    body.sort_order,
                    now,
                ),
            )
        return {"success": True, "bundle_id": body.bundle_id}

    @app.get("/api/v1/maktabah/admin/dashboard", dependencies=[Depends(require_admin)])
    def admin_dashboard() -> dict[str, Any]:
        with db.connect() as conn:
            sales = conn.execute(
                """
                SELECT item_type, item_id, COUNT(*) AS orders_count, COALESCE(SUM(amount_idr), 0) AS revenue_idr
                FROM orders WHERE status = 'paid'
                GROUP BY item_type, item_id
                ORDER BY revenue_idr DESC
                """
            ).fetchall()
            codes = conn.execute(
                "SELECT code, target_type, target_id, max_uses, used_count, note, is_active, created_at FROM redeem_codes ORDER BY created_at DESC LIMIT 100"
            ).fetchall()
            preorders = conn.execute(
                "SELECT id, user_email, book_id, full_name, whatsapp, city, quantity, created_at FROM preorder_leads ORDER BY id DESC LIMIT 200"
            ).fetchall()
            books = conn.execute(
                "SELECT book_id, title_id, title_ar, page_count, price_idr FROM books ORDER BY sort_order ASC"
            ).fetchall()
        return {
            "success": True,
            "sales": [dict(r) for r in sales],
            "codes": [dict(r) for r in codes],
            "preorders": [dict(r) for r in preorders],
            "books": [dict(r) for r in books],
        }

    @app.get("/api/v1/maktabah/admin/preorders.csv", dependencies=[Depends(require_admin)])
    def admin_preorders_csv() -> PlainTextResponse:
        import csv
        import io
        with db.connect() as conn:
            rows = conn.execute(
                "SELECT id, user_email, book_id, full_name, whatsapp, city, quantity, created_at FROM preorder_leads ORDER BY id DESC"
            ).fetchall()
        buf = io.StringIO()
        writer = csv.writer(buf)
        writer.writerow(["id", "user_email", "book_id", "full_name", "whatsapp", "city", "quantity", "created_at"])
        for r in rows:
            writer.writerow([r["id"], r["user_email"], r["book_id"], r["full_name"], r["whatsapp"], r["city"], r["quantity"], r["created_at"]])
        return PlainTextResponse(
            buf.getvalue(),
            media_type="text/csv; charset=utf-8",
            headers={"Content-Disposition": "attachment; filename=preorders_ngaji_tahawwulat.csv"},
        )

    @app.get("/api/v1/maktabah/admin/panel")
    def admin_panel_html() -> HTMLResponse:
        html = """<!doctype html>
<html lang="id">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Studio Admin · Maktabah Fikih Tahawwulat</title>
<style>
  :root{--bg:#ffffff;--subtle:#f6f6f4;--ink:#111214;--muted:#4b4f55;--line:#e5e5e1;--accent:#1e3a5f}
  *{box-sizing:border-box} body{font-family:-apple-system,BlinkMacSystemFont,'Inter',sans-serif;background:var(--bg);color:var(--ink);margin:0;padding:32px 24px;max-width:1040px;margin-inline:auto;line-height:1.55}
  h1{font-family:Georgia,serif;font-size:28px;margin:0 0 6px;letter-spacing:-0.4px}
  h2{font-size:15px;text-transform:uppercase;letter-spacing:0.8px;color:var(--muted);margin:0 0 14px}
  .top{display:flex;gap:10px;align-items:center;border-bottom:1px solid var(--line);padding-bottom:18px;margin-bottom:24px;flex-wrap:wrap}
  .tabs{display:flex;gap:20px;border-bottom:1px solid var(--line);margin-bottom:24px}
  .tab{background:none;border:none;border-bottom:2px solid transparent;padding:10px 2px;cursor:pointer;font-size:14px;color:var(--muted);font-weight:500}
  .tab.active{color:var(--ink);border-bottom-color:var(--accent);font-weight:600}
  .panel{display:none}.panel.active{display:block}
  .box{border:1px solid var(--line);border-radius:8px;padding:20px;margin-bottom:18px;background:#fff}
  .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:12px;margin-bottom:20px}
  .stat{border:1px solid var(--line);border-radius:6px;padding:14px;background:var(--subtle)}
  .stat b{display:block;font-size:24px;margin-top:4px;color:var(--ink)}
  input,select,textarea{padding:10px 12px;border-radius:6px;border:1px solid #8c9097;font:inherit;width:100%;background:#fff}
  textarea{min-height:140px;resize:vertical}
  .btn{background:var(--accent);color:#fff;border:1px solid var(--accent);border-radius:6px;padding:10px 16px;cursor:pointer;font-weight:600;font-size:14px}
  .btn.ghost{background:#fff;color:var(--ink);border-color:var(--line)}
  .row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
  table{width:100%;border-collapse:collapse;font-size:14px} th,td{text-align:left;padding:10px 8px;border-bottom:1px solid var(--line)}
  .msg{font-size:13px;color:var(--accent);margin-top:8px}
</style>
</head>
<body>
  <div class="top">
    <div style="flex:1"><h1>Studio Admin · Maktabah Fikih Tahawwulat</h1><div style="font-size:13px;color:var(--muted)">Kelola Kode Akses, Penjualan &amp; Katalog</div></div>
    <input id="tok" type="password" placeholder="X-Admin-Token" style="width:240px">
    <button id="btnLoad" class="btn">Muat Data</button>
  </div>
  <div class="tabs">
    <button class="tab active" data-tab="overview">01 · Ringkasan</button>
    <button class="tab" data-tab="articles">02 · Artikel Komunitas</button>
    <button class="tab" data-tab="courses">03 · Modul &amp; Upload PDF</button>
    <button class="tab" data-tab="codes">04 · Kode &amp; Penjualan</button>
  </div>
  <div id="tab-overview" class="panel active"><div class="grid" id="metrics"></div><div class="box"><h2>Artikel Terbaru</h2><div id="ovPosts">Klik Muat Data.</div></div></div>
  <div id="tab-articles" class="panel"><div class="box"><h2>Tulis Artikel</h2><div class="row" style="margin-bottom:10px"><select id="pType" style="width:160px"><option value="article">Artikel</option><option value="note">Catatan</option></select><input id="pTopic" value="Fikih Tahawwulat" style="width:220px"><input id="pBook" placeholder="book_id" style="width:180px"><label style="font-size:13px"><input id="pPin" type="checkbox" style="width:auto"> Sematkan</label><label style="font-size:13px"><input id="pPub" type="checkbox" checked style="width:auto"> Terbit</label></div><input id="pTitle" placeholder="Judul Artikel" style="margin-bottom:10px"><textarea id="pBody"></textarea><div class="row" style="margin-top:12px"><button id="btnCreatePost" class="btn">Terbitkan</button><span id="pMsg" class="msg"></span></div></div><div class="box"><h2>Daftar Tulisan</h2><div id="postsTable">-</div></div></div>
  <div id="tab-courses" class="panel"><div class="box"><h2>Modul Baru</h2><div class="row" style="margin-bottom:10px"><input id="cTitle" style="flex:2"><input id="cTitleAr" dir="rtl" style="flex:1"><label style="font-size:13px"><input id="cFree" type="checkbox" checked style="width:auto"> Gratis</label></div><input id="cSub" style="margin-bottom:10px"><button id="btnCreateCourse" class="btn">Simpan Modul</button><span id="cMsg" class="msg"></span></div><div class="box"><h2>Tambah Pelajaran &amp; PDF</h2><div class="row" style="margin-bottom:10px"><input id="lCourseId" style="width:180px"><input id="lSecTitle" style="flex:1"><input id="lTitle" style="flex:1"></div><textarea id="lSum" style="min-height:80px;margin-bottom:10px"></textarea><div class="row"><input id="lPdf" type="file" accept="application/pdf" style="width:320px"><button id="btnAddLesson" class="btn">Buat Pelajaran &amp; Unggah PDF</button><span id="lMsg" class="msg"></span></div></div><div class="box"><h2>Daftar Modul</h2><div id="coursesTable">-</div></div></div>
  <div id="tab-codes" class="panel">
    <div class="box">
      <h2>Buat Batch Kode Akses</h2>
      <div class="row">
        <select id="tType" style="width:160px"><option value="book">Kitab Satuan</option><option value="bundle">Paket Koleksi</option><option value="all_books">Semua Kitab</option></select>
        <input id="tId" value="syarh_al_usus" placeholder="book_id / bundle_id" style="width:180px">
        <input id="cnt" type="number" value="10" style="width:80px">
        <input id="uses" type="number" value="1" style="width:80px">
        <input id="pfx" value="USUS" style="width:90px">
        <input id="note" placeholder="Catatan pesantren/majelis" style="flex:1">
        <button id="btnGenCodes" class="btn">Buat Kode</button>
        <button id="btnDlCsv" class="btn ghost">Unduh CSV PO</button>
      </div>
      <pre id="outCodes" style="background:var(--subtle);padding:12px;border-radius:6px;display:none"></pre>
    </div>
    <div class="box"><h2>Penjualan Lunas</h2><div id="sales">-</div></div>
    <div class="box"><h2>Pre-Order Cetak Fisik</h2><div id="preorders">-</div></div>
  </div>
<script src="/api/v1/maktabah/admin/panel.js"></script>
</body>
</html>"""
        return HTMLResponse(
            html,
            headers={
                "Content-Security-Policy": "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; object-src 'none'; frame-ancestors 'none'",
                "X-Content-Type-Options": "nosniff",
            },
        )

    @app.get("/api/v1/maktabah/admin/panel.js")
    def admin_panel_js() -> Response:
        js = r"""
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const h = () => ({'Content-Type':'application/json','X-Admin-Token':document.getElementById('tok').value});
const hAuth = () => ({'X-Admin-Token':document.getElementById('tok').value});
function showTab(id, el){
  document.querySelectorAll('.panel').forEach(p=>p.classList.remove('active'));
  document.querySelectorAll('.tab').forEach(t=>t.classList.remove('active'));
  document.getElementById('tab-'+id).classList.add('active');
  el.classList.add('active');
}
async function loadAll(){
  const dashR = await fetch('/api/v1/maktabah/admin/dashboard',{headers:h()});
  if(!dashR.ok){alert('Admin Token tidak valid.');return;}
  const d = await dashR.json();
  document.getElementById('sales').innerHTML = '<table><tr><th>Jenis</th><th>ID</th><th>Pesanan</th><th>Total IDR</th></tr>' +
    (d.sales||[]).map(s=>`<tr><td>${esc(s.item_type)}</td><td>${esc(s.item_id)}</td><td>${esc(s.orders_count)}</td><td>Rp ${Number(s.revenue_idr||0).toLocaleString('id-ID')}</td></tr>`).join('') + '</table>';
  document.getElementById('preorders').innerHTML = '<table><tr><th>Kitab</th><th>Nama</th><th>WA</th><th>Kota</th><th>Jml</th></tr>' +
    (d.preorders||[]).map(p=>`<tr><td>${esc(p.book_id)}</td><td>${esc(p.full_name)}</td><td>${esc(p.whatsapp)}</td><td>${esc(p.city)}</td><td>${esc(p.quantity)}</td></tr>`).join('') + '</table>';
  try {
    const [ovR, postsR, cR] = await Promise.all([
      fetch('/api/v1/maktabah/admin/overview',{headers:h()}),
      fetch('/api/v1/maktabah/admin/community/posts',{headers:h()}),
      fetch('/api/v1/maktabah/courses',{headers:h()})
    ]);
    if (ovR.ok) {
      const ov = await ovR.json();
      document.getElementById('metrics').innerHTML = [
        ['Anggota', ov.users_count], ['Artikel Terbit', ov.published_posts], ['Draf', ov.draft_posts],
        ['Total Suka', ov.total_likes], ['Komentar', ov.total_comments], ['Modul', ov.courses_count], ['Pelajaran Selesai', ov.completed_lessons]
      ].map(([k,v])=>`<div class="stat"><span>${esc(k)}</span><b>${esc(v)}</b></div>`).join('');
    }
    if (postsR.ok) {
      const posts = (await postsR.json()).posts || [];
      const tbl = '<table><tr><th>ID</th><th>Judul</th><th>Topik</th><th>Status</th><th>Suka</th><th>Komen</th></tr>' +
        posts.map(p=>`<tr><td>${esc(p.id)}</td><td>${esc(p.title||'(Catatan)')}</td><td>${esc(p.topic)}</td><td>${p.is_published?'Terbit':'Draf'}</td><td>${esc(p.likes_count)}</td><td>${esc(p.comments_count)}</td></tr>`).join('') + '</table>';
      document.getElementById('postsTable').innerHTML = tbl;
      document.getElementById('ovPosts').innerHTML = tbl;
    }
    if (cR.ok) {
      const courses = (await cR.json()).courses || [];
      document.getElementById('coursesTable').innerHTML = '<table><tr><th>ID</th><th>Judul</th><th>Bab</th><th>Materi</th><th>Akses</th></tr>' +
        courses.map(c=>`<tr><td><code>${esc(c.course_id)}</code></td><td>${esc(c.title)}</td><td>${esc(c.sections_count)}</td><td>${esc(c.lessons_count)}</td><td>${c.is_free?'Gratis':'Berbayar'}</td></tr>`).join('') + '</table>';
    }
  } catch(_) {}
}
async function genCodes(){
  const r = await fetch('/api/v1/maktabah/admin/codes',{method:'POST',headers:h(),body:JSON.stringify({
    target_type:document.getElementById('tType').value, target_id:document.getElementById('tId').value,
    count:+document.getElementById('cnt').value, max_uses:+document.getElementById('uses').value,
    prefix:document.getElementById('pfx').value, note:document.getElementById('note').value
  })});
  const d = await r.json();
  const el = document.getElementById('outCodes'); el.style.display='block'; el.textContent = (d.codes||[]).join('\n');
}
async function dlCsv(){
  const r = await fetch('/api/v1/maktabah/admin/preorders.csv',{headers:hAuth()});
  const blob = await r.blob(); const a = document.createElement('a');
  a.href = URL.createObjectURL(blob); a.download = 'preorders_maktabah.csv'; a.click();
}
document.addEventListener('DOMContentLoaded', () => {
  document.getElementById('btnLoad')?.addEventListener('click', loadAll);
  document.getElementById('btnGenCodes')?.addEventListener('click', genCodes);
  document.getElementById('btnDlCsv')?.addEventListener('click', dlCsv);
  document.querySelectorAll('.tab').forEach(btn => btn.addEventListener('click', () => showTab(btn.dataset.tab, btn)));
});
"""
        return Response(content=js, media_type="application/javascript; charset=utf-8", headers={"X-Content-Type-Options": "nosniff"})

    @app.get("/account-delete", response_class=HTMLResponse)
    def web_account_delete_page() -> HTMLResponse:
        return HTMLResponse(build_account_delete_html())

    @app.post("/account-delete", response_class=HTMLResponse)
    async def web_account_delete_submit(request: Request) -> HTMLResponse:
        from urllib.parse import parse_qs

        raw_body = (await request.body()).decode("utf-8", errors="ignore")
        parsed = parse_qs(raw_body, keep_blank_values=True)
        email_raw = str((parsed.get("email") or [""])[0]).strip()
        password = str((parsed.get("password") or [""])[0])
        otp_code = str((parsed.get("otp_code") or [""])[0]).strip()
        action = str((parsed.get("action") or ["delete_now"])[0]).strip()
        confirm = str((parsed.get("confirm") or [""])[0]).strip()

        try:
            clean = normalize_email(email_raw)
        except ValueError as exc:
            return HTMLResponse(
                build_account_delete_html(error_message=str(exc), email_prefill=email_raw),
                status_code=400,
            )

        if action == "send_otp":
            _check_rate_limit(
                otp_rate_buckets,
                f"otp-del:{_client_ip(request)}:{clean}",
                max_hits=5,
                window_seconds=300.0,
                message="Terlalu banyak permintaan OTP penghapusan akun.",
            )
            code = create_otp_challenge(db, cfg, clean)
            try:
                send_otp_email(cfg, clean, code)
            except MailNotConfiguredError:
                pass
            return HTMLResponse(
                build_account_delete_html(
                    status_message=f"Kode OTP verifikasi telah dikirim ke {clean}.",
                    email_prefill=clean,
                )
            )

        if confirm != "1":
            return HTMLResponse(
                build_account_delete_html(
                    error_message="Centang konfirmasi penghapusan akun terlebih dahulu.",
                    email_prefill=clean,
                ),
                status_code=400,
            )

        existing = db.get_user(clean)
        if not existing:
            return HTMLResponse(
                build_account_delete_html(
                    error_message="Akun dengan email tersebut tidak ditemukan.",
                    email_prefill=clean,
                ),
                status_code=404,
            )

        verified = False
        pw_hash = str(existing.get("password_hash") or "").strip()
        if password and pw_hash and verify_password(password, pw_hash):
            verified = True
        elif otp_code and verify_otp_challenge(db, cfg, clean, otp_code):
            verified = True

        if not verified:
            return HTMLResponse(
                build_account_delete_html(
                    error_message="Verifikasi gagal. Masukkan kata sandi atau kode OTP yang benar.",
                    email_prefill=clean,
                ),
                status_code=401,
            )

        db.delete_user_account(clean)
        return HTMLResponse(
            build_account_delete_html(
                status_message=f"Akun {clean} beserta perangkat, markah, dan sesi aktif telah dihapus permanen.",
                email_prefill="",
                mode="deleted",
            )
        )

    enable_community = os.getenv(
        "MAKTABAH_ENABLE_COMMUNITY_COURSES",
        "1" if cfg.env != "production" else "0",
    ).strip() == "1"
    if enable_community:
        app.include_router(
            build_community_courses_router(cfg=cfg, db=db, get_current_user=get_current_user)
        )
    return app


app = create_app() if "pytest" not in sys.modules else None
