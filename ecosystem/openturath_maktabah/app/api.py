"""FastAPI Backend Microservice untuk Ngaji Tahawwulat (/api/v1/maktabah/*)."""
from __future__ import annotations

import json
import secrets
import time
from collections import defaultdict, deque
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, Header, HTTPException, Query, Request
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, PlainTextResponse
from pydantic import BaseModel, Field

from app.community_courses import build_community_courses_router
from app.config import Settings, load_settings
from app.db import Database, utc_now_iso
from app.mailer import MailNotConfiguredError, send_otp_email
from app.midtrans import create_checkout_session, fulfill_paid_order, verify_midtrans_signature
from app.otbook_crypto import (
    decrypt_kek_secret,
    encrypt_kek_secret,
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
    item_type: str = Field(..., pattern="^(book|bundle)$")
    item_id: str = Field(..., min_length=1)
    customer_name: str = ""
    customer_phone: str = ""


class PreorderIn(BaseModel):
    book_id: str
    full_name: str = ""
    whatsapp: str = ""
    city: str = ""
    quantity: int = Field(default=1, ge=1, le=500)


class SyncStateIn(BaseModel):
    book_id: str
    last_pdf_page: int = Field(default=1, ge=1)
    last_printed_page: int = Field(default=1, ge=1)
    last_scroll_ratio: float = Field(default=0.0, ge=0.0, le=1.0)
    reader_layout: str = Field(default="rtlSinglePage", max_length=40)
    zoom_scale: float = Field(default=1.0, ge=0.5, le=5.0)
    fit_width: bool = True
    bookmarks: list[dict[str, Any]] = Field(default_factory=list)
    notes: list[dict[str, Any]] = Field(default_factory=list)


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
    target_type: str = Field(..., pattern="^(book|bundle|all_books)$")
    target_id: str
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
    fts_vault = ServerFtsVault(cfg.data_dir / "fts_vault.db")
    search_rate_buckets: dict[str, deque[float]] = defaultdict(deque)
    login_rate_buckets: dict[str, deque[float]] = defaultdict(deque)

    def _serialize_user(user: dict[str, Any], owned: list[str]) -> dict[str, Any]:
        return {
            "email": user["email"],
            "name": user["name"],
            "role": user["role"],
            "is_vip": bool(user["is_vip"]),
            "is_admin": user["role"] == "admin" or is_admin_email(user["email"]),
            "max_devices": int(user["max_devices"]),
            "has_password": bool(str(user.get("password_hash") or "").strip()),
            "owned_book_ids": owned,
        }

    def _extract_refreshed_token(authorization: str | None) -> str | None:
        if not authorization or not authorization.lower().startswith("bearer "):
            return None
        payload = verify_session_token(cfg, authorization.split(" ", 1)[1].strip())
        if not payload:
            return None
        return maybe_refresh_token(cfg, payload)

    app = FastAPI(
        title="Ngaji Tahawwulat Maktabah API",
        version="1.0.0",
        docs_url="/api/v1/maktabah/docs" if cfg.env != "production" else None,
        redoc_url=None,
    )
    app.state.settings = cfg
    app.state.db = db
    app.state.storage = storage

    def get_current_user(authorization: str | None = Header(default=None)) -> dict[str, Any]:
        if not authorization or not authorization.lower().startswith("bearer "):
            raise HTTPException(status_code=401, detail={"reason": "unauthenticated", "message": "Silakan masuk terlebih dahulu."})
        token = authorization.split(" ", 1)[1].strip()
        payload = verify_session_token(cfg, token)
        if not payload or not payload.get("email"):
            raise HTTPException(status_code=401, detail={"reason": "session_expired", "message": "Sesi akun telah kedaluwarsa."})
        email = str(payload["email"])
        return db.ensure_user(email, is_vip=is_vip_email(email), is_admin=is_admin_email(email))

    def require_admin(x_admin_token: str | None = Header(default=None)) -> None:
        if not x_admin_token or x_admin_token != cfg.admin_token:
            raise HTTPException(status_code=403, detail="Admin token tidak valid.")

    @app.get("/api/v1/maktabah/health")
    def health() -> dict[str, Any]:
        mail_ready = cfg.mail_provider.strip().lower() != "console" or cfg.env != "production"
        return {
            "ok": True,
            "service": "openturath-maktabah",
            "env": cfg.env,
            "mail_provider": cfg.mail_provider,
            "mail_ready": mail_ready,
            "ed25519_pub_b64": cfg.ed25519_pub_b64,
        }

    @app.post("/api/v1/maktabah/auth/request-otp")
    def request_otp(body: RequestOtpIn) -> dict[str, Any]:
        try:
            clean = normalize_email(body.email)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail={"reason": "invalid_email", "message": str(exc)}) from exc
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
            with db.connect() as conn:
                conn.execute(
                    "DELETE FROM otp_challenges WHERE id = (SELECT MAX(id) FROM otp_challenges WHERE email = ? AND consumed_at IS NULL)",
                    (clean,),
                )
            raise HTTPException(
                status_code=502,
                detail={
                    "reason": "mail_delivery_failed",
                    "message": f"Gagal mengirim email OTP: {exc}",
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
        token = issue_session_token(cfg, clean)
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

        client_ip = (request.client.host if request.client else "") or "unknown"
        bucket_key = f"{client_ip}:{clean}"
        now_ts = time.monotonic()
        bucket = login_rate_buckets[bucket_key]
        while bucket and now_ts - bucket[0] > 300.0:
            bucket.popleft()
        if len(bucket) >= 12:
            raise HTTPException(
                status_code=429,
                detail={
                    "reason": "rate_limited",
                    "message": "Terlalu banyak percobaan masuk. Coba lagi dalam beberapa menit atau gunakan Kode OTP.",
                },
            )
        bucket.append(now_ts)

        existing = db.get_user(clean)
        if not existing:
            raise HTTPException(
                status_code=401,
                detail={
                    "reason": "invalid_credentials",
                    "message": "Email belum terdaftar atau kata sandi belum diatur. Masuk dengan Kode Email OTP.",
                },
            )
        stored_hash = str(existing.get("password_hash") or "").strip()
        if not stored_hash:
            raise HTTPException(
                status_code=401,
                detail={
                    "reason": "password_not_set",
                    "message": "Akun ini belum mengatur kata sandi. Silakan masuk lewat Kode Email OTP lalu atur kata sandi.",
                },
            )
        if not verify_password(body.password, stored_hash):
            raise HTTPException(
                status_code=401,
                detail={
                    "reason": "invalid_credentials",
                    "message": "Email atau kata sandi salah.",
                },
            )

        user = db.ensure_user(clean, is_vip=is_vip_email(clean), is_admin=is_admin_email(clean))
        token = issue_session_token(cfg, clean)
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
        try:
            pw_hash = hash_password(body.password)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail={"reason": "weak_password", "message": str(exc)}) from exc
        db.set_user_password(user["email"], pw_hash)
        updated = db.get_user(user["email"]) or user
        owned = db.list_owned_book_ids(user["email"])
        return {
            "success": True,
            "has_password": True,
            "user": _serialize_user(updated, owned),
        }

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
        refreshed = _extract_refreshed_token(authorization)
        if refreshed:
            resp["refreshed_token"] = refreshed
        return resp

    @app.get("/api/v1/maktabah/catalog")
    def catalog(authorization: str | None = Header(default=None)) -> dict[str, Any]:
        owned_ids: set[str] = set()
        if authorization and authorization.lower().startswith("bearer "):
            payload = verify_session_token(cfg, authorization.split(" ", 1)[1].strip())
            if payload and payload.get("email"):
                owned_ids = set(db.list_owned_book_ids(str(payload["email"])))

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
            is_owned = bid in owned_ids or bool(r["is_free"])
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
                    "is_free": bool(r["is_free"]),
                    "is_owned": is_owned,
                    "price_idr": int(r["price_idr"]),
                    "regular_price_idr": int(r["regular_price_idr"]),
                    "price_usd": float(r["price_usd"]),
                    "otbook_size": int(r["otbook_size"]),
                    "otbook_sha256": r["otbook_sha256"],
                    "sample_url": storage.build_public_url(r["sample_object_key"]) if r["sample_object_key"] else "",
                    "cover_url": storage.build_public_url(r["cover_object_key"]) if r["cover_object_key"] else "",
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
        }
        refreshed = _extract_refreshed_token(authorization)
        if refreshed:
            resp["refreshed_token"] = refreshed
        return resp

    @app.post("/api/v1/maktabah/redeem-code")
    def redeem_code(body: RedeemCodeIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        norm_code = body.code.strip().upper().replace(" ", "")
        if not norm_code:
            raise HTTPException(status_code=400, detail={"reason": "invalid_code", "message": "Masukkan kode akses yang valid."})

        now = utc_now_iso()
        with db.connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                rc = conn.execute("SELECT * FROM redeem_codes WHERE code = ?", (norm_code,)).fetchone()
                if not rc:
                    conn.execute("ROLLBACK;")
                    raise HTTPException(status_code=404, detail={"reason": "not_found", "message": "Kode akses tidak ditemukan."})
                if int(rc["is_active"]) != 1:
                    conn.execute("ROLLBACK;")
                    raise HTTPException(status_code=400, detail={"reason": "inactive", "message": "Kode akses tidak aktif."})
                if rc["expires_at"] and rc["expires_at"] < now:
                    conn.execute("ROLLBACK;")
                    raise HTTPException(status_code=400, detail={"reason": "expired", "message": "Kode akses telah kedaluwarsa."})

                already = conn.execute(
                    "SELECT id FROM redeem_redemptions WHERE code = ? AND user_email = ?",
                    (norm_code, user["email"]),
                ).fetchone()
                if already:
                    conn.execute("ROLLBACK;")
                    raise HTTPException(status_code=409, detail={"reason": "already_redeemed", "message": "Kode akses ini sudah pernah Anda klaim."})

                if int(rc["used_count"]) >= int(rc["max_uses"]):
                    conn.execute("ROLLBACK;")
                    raise HTTPException(status_code=409, detail={"reason": "quota", "message": "Kuota kode akses ini sudah habis."})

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
            except Exception:
                conn.execute("ROLLBACK;")
                raise

        target_type = str(rc["target_type"])
        target_id = str(rc["target_id"])
        if target_type == "bundle":
            granted = db.grant_bundle(user["email"], target_id, "redeem_code", norm_code)
        elif target_type == "all_books":
            db.grant_book(user["email"], "all_books", "redeem_code", norm_code)
            granted = db.list_owned_book_ids(user["email"])
        else:
            db.grant_book(user["email"], target_id, "redeem_code", norm_code)
            granted = [target_id]

        return {"success": True, "granted_books": granted, "owned_book_ids": db.list_owned_book_ids(user["email"])}

    @app.post("/api/v1/maktabah/license")
    def issue_license(body: LicenseRequestIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        email = str(user["email"])
        with db.connect() as conn:
            book = conn.execute("SELECT * FROM books WHERE book_id = ? AND is_published = 1", (body.book_id,)).fetchone()
        if not book:
            raise HTTPException(status_code=404, detail={"reason": "book_not_found", "message": "Kitab tidak ditemukan."})

        if not db.user_owns_book(email, body.book_id):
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
                    conn.execute(
                        """
                        UPDATE devices
                        SET device_pub_key = ?, brand = ?, model = ?, platform = ?, last_seen_at = ?
                        WHERE id = ?
                        """,
                        (body.device_pub_key, body.brand, body.model, body.platform, now, existing["id"]),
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
                conn.execute("COMMIT;")
            except HTTPException:
                raise
            except Exception:
                conn.execute("ROLLBACK;")
                raise

        cek = decrypt_kek_secret(cfg.kek, str(book["wrapped_cek_b64"]), str(book["book_id"]), int(book["book_version"]))
        license_id = f"LIC-{secrets.token_hex(8).upper()}"
        eph_pub_b64, wrap_nonce_b64, wrapped_cek_b64 = wrap_cek_for_device(
            cek=cek,
            device_pub_key_b64=body.device_pub_key,
            user_id=email,
            device_hash=body.device_hash,
            book_id=str(book["book_id"]),
            book_version=int(book["book_version"]),
            license_id=license_id,
        )
        valid_until = (now_dt + timedelta(days=cfg.license_grace_days)).strftime("%Y-%m-%dT%H:%M:%SZ")
        payload = {
            "license_id": license_id,
            "user_email": email,
            "book_id": str(book["book_id"]),
            "book_version": int(book["book_version"]),
            "device_hash": body.device_hash,
            "eph_pub_b64": eph_pub_b64,
            "wrap_nonce_b64": wrap_nonce_b64,
            "wrapped_cek_b64": wrapped_cek_b64,
            "watermark_label": mask_watermark_label(str(user["name"]), email),
            "otbook_sha256": str(book["otbook_sha256"]),
            "otbook_size": int(book["otbook_size"]),
            "issued_at": now,
            "valid_until": valid_until,
        }
        signature_b64 = sign_license_payload(cfg.ed25519_priv_seed, payload)
        download_url = storage.build_download_url(str(book["otbook_object_key"]), email)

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
        return {"success": True}

    @app.post("/api/v1/maktabah/checkout")
    async def checkout(body: CheckoutIn, user: dict[str, Any] = Depends(get_current_user)) -> dict[str, Any]:
        email = str(user["email"])
        with db.connect() as conn:
            if body.item_type == "book":
                item = conn.execute("SELECT * FROM books WHERE book_id = ? AND is_published = 1", (body.item_id,)).fetchone()
                if not item:
                    raise HTTPException(status_code=404, detail="Kitab tidak ditemukan.")
                if db.user_owns_book(email, body.item_id):
                    raise HTTPException(status_code=409, detail={"reason": "already_owned", "message": "Anda sudah memiliki kitab ini."})
                amount_idr = int(item["price_idr"])
                item_title = str(item["title_id"])
            else:
                bundle = conn.execute("SELECT * FROM bundles WHERE bundle_id = ? AND is_active = 1", (body.item_id,)).fetchone()
                if not bundle:
                    raise HTTPException(status_code=404, detail="Bundel tidak ditemukan.")
                b_ids = [str(x) for x in json.loads(bundle["book_ids_json"])]
                owned = set(db.list_owned_book_ids(email))
                remaining = [x for x in b_ids if x not in owned]
                if not remaining:
                    raise HTTPException(status_code=409, detail={"reason": "already_owned", "message": "Seluruh kitab dalam bundel sudah Anda miliki."})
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
        return {"success": True, **dict(row), "owned_book_ids": db.list_owned_book_ids(user["email"])}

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

        if cfg.midtrans_server_key:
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
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO reading_sync (
                    user_email, book_id, last_pdf_page, last_printed_page,
                    last_scroll_ratio, reader_layout, zoom_scale, fit_width,
                    bookmarks_json, notes_json, updated_at
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(user_email, book_id) DO UPDATE SET
                    last_pdf_page = excluded.last_pdf_page,
                    last_printed_page = excluded.last_printed_page,
                    last_scroll_ratio = excluded.last_scroll_ratio,
                    reader_layout = excluded.reader_layout,
                    zoom_scale = excluded.zoom_scale,
                    fit_width = excluded.fit_width,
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
        if key.endswith(".otbook") or key.endswith(".secret.json"):
            raise HTTPException(status_code=403, detail="Akses berkas terenkripsi wajib menggunakan URL bertanda tangan.")
        try:
            path = storage.resolve_local_path(key)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        if not path.exists():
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
                    is_free, is_published, price_idr, regular_price_idr, price_usd,
                    otbook_object_key, otbook_size, otbook_sha256, sample_object_key, cover_object_key,
                    wrapped_cek_b64, sort_order, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(book_id) DO UPDATE SET
                    book_version = excluded.book_version,
                    title_ar = excluded.title_ar,
                    title_id = excluded.title_id,
                    page_count = excluded.page_count,
                    printed_page_offset = excluded.printed_page_offset,
                    toc_count = excluded.toc_count,
                    has_reflow = excluded.has_reflow,
                    price_idr = excluded.price_idr,
                    regular_price_idr = excluded.regular_price_idr,
                    otbook_object_key = excluded.otbook_object_key,
                    otbook_size = excluded.otbook_size,
                    otbook_sha256 = excluded.otbook_sha256,
                    sample_object_key = excluded.sample_object_key,
                    cover_object_key = excluded.cover_object_key,
                    wrapped_cek_b64 = excluded.wrapped_cek_b64,
                    updated_at = excluded.updated_at
                """,
                (
                    body.book_id, body.book_version, body.series_id, body.series_title_id, body.series_title_ar,
                    body.title_ar, body.title_id, body.title_en, body.author_ar, body.author_id, body.editor_ar, body.publisher_ar,
                    body.language, body.synopsis_ar, body.synopsis_id, body.page_count, body.printed_page_offset, body.sample_pages,
                    body.dimensions_cm, body.lessons_count, body.footnotes_count, body.toc_count, 1 if body.has_reflow else 0,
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
                    INSERT INTO redeem_codes (code, target_type, target_id, max_uses, used_count, note, is_active, created_at)
                    VALUES (?, ?, ?, ?, 0, ?, 1, ?)
                    """,
                    (code, body.target_type, body.target_id, body.max_uses, body.note, now),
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
        return {"success": True, "book_id": book_id, "entries": entries}

    @app.post("/api/v1/maktabah/search")
    def search_books_vault(
        body: SearchVaultIn,
        request: Request,
        authorization: str | None = Header(default=None),
    ) -> dict[str, Any]:
        caller_key = f"ip:{request.client.host if request.client else 'unknown'}"
        allowed_ids: list[str]
        if authorization and authorization.lower().startswith("bearer "):
            payload = verify_session_token(cfg, authorization.split(" ", 1)[1].strip())
            if payload and payload.get("email"):
                email = str(payload["email"])
                db.ensure_user(email, is_vip=is_vip_email(email), is_admin=is_admin_email(email))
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

        now_ts = time.monotonic()
        bucket = search_rate_buckets[caller_key]
        while bucket and now_ts - bucket[0] > 60.0:
            bucket.popleft()
        if len(bucket) >= 30:
            raise HTTPException(
                status_code=429,
                detail={"reason": "rate_limited", "message": "Terlalu banyak permintaan pencarian. Coba lagi beberapa detik."},
            )
        bucket.append(now_ts)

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

    @app.get("/api/v1/maktabah/admin/panel", response_class=HTMLResponse)
    def admin_panel_html() -> str:
        return """<!doctype html>
<html lang="id">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Studio Admin · Ngaji Tahawwulat</title>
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
    <div style="flex:1"><h1>Studio Admin · Ngaji Tahawwulat</h1><div style="font-size:13px;color:var(--muted)">Kelola Artikel Komunitas, Modul PDF+TOC, Kode Akses & Penjualan</div></div>
    <input id="tok" type="password" placeholder="X-Admin-Token" style="width:240px">
    <button class="btn" onclick="loadAll()">Muat Data</button>
  </div>
  <div class="tabs">
    <button class="tab active" onclick="showTab('overview',this)">01 · Ringkasan</button>
    <button class="tab" onclick="showTab('articles',this)">02 · Artikel Komunitas</button>
    <button class="tab" onclick="showTab('courses',this)">03 · Modul & Upload PDF</button>
    <button class="tab" onclick="showTab('codes',this)">04 · Kode & Penjualan</button>
  </div>

  <div id="tab-overview" class="panel active">
    <div class="grid" id="metrics"></div>
    <div class="box"><h2>Artikel Terbaru</h2><div id="ovPosts">Klik Muat Data.</div></div>
  </div>

  <div id="tab-articles" class="panel">
    <div class="box">
      <h2>Tulis / Terbitkan Artikel Komunitas</h2>
      <div class="row" style="margin-bottom:10px">
        <select id="pType" style="width:160px"><option value="article">Artikel</option><option value="note">Catatan Singkat</option></select>
        <input id="pTopic" value="Fikih Tahawwulat" placeholder="Topik" style="width:220px">
        <input id="pBook" placeholder="Tautan book_id (opsional)" style="width:180px">
        <label style="font-size:13px"><input id="pPin" type="checkbox" style="width:auto"> Sematkan</label>
        <label style="font-size:13px"><input id="pPub" type="checkbox" checked style="width:auto"> Langsung Terbit</label>
      </div>
      <input id="pTitle" placeholder="Judul Artikel" style="margin-bottom:10px">
      <textarea id="pBody" placeholder="Tulis isi artikel (mendukung paragraf Arab & > kutipan)…"></textarea>
      <div class="row" style="margin-top:12px">
        <button class="btn" onclick="createPost()">Terbitkan</button>
        <span id="pMsg" class="msg"></span>
      </div>
    </div>
    <div class="box"><h2>Daftar Tulisan (Terbit & Draf)</h2><div id="postsTable">-</div></div>
  </div>

  <div id="tab-courses" class="panel">
    <div class="box">
      <h2>1 · Buat Modul Baru</h2>
      <div class="row" style="margin-bottom:10px">
        <input id="cTitle" placeholder="Judul Modul (mis. Modul 01: Dasar Fikih Tahawwulat)" style="flex:2">
        <input id="cTitleAr" placeholder="Judul Arab (opsional)" style="flex:1" dir="rtl">
        <label style="font-size:13px"><input id="cFree" type="checkbox" checked style="width:auto"> Gratis</label>
      </div>
      <input id="cSub" placeholder="Ringkasan singkat modul" style="margin-bottom:10px">
      <button class="btn" onclick="createCourse()">Simpan Modul</button>
      <span id="cMsg" class="msg"></span>
    </div>
    <div class="box">
      <h2>2 · Tambah Bab, Pelajaran & Unggah PDF (Ekstrak TOC Otomatis)</h2>
      <div class="row" style="margin-bottom:10px">
        <input id="lCourseId" placeholder="course_id" style="width:180px">
        <input id="lSecTitle" placeholder="Nama Bab (mis. Bab 1: Muqaddimah)" style="flex:1">
        <input id="lTitle" placeholder="Judul Pelajaran" style="flex:1">
      </div>
      <textarea id="lSum" placeholder="Ringkasan pelajaran (opsional)" style="min-height:80px;margin-bottom:10px"></textarea>
      <div class="row">
        <input id="lPdf" type="file" accept="application/pdf" style="width:320px">
        <button class="btn" onclick="addLessonAndUpload()">Buat Pelajaran & Unggah PDF</button>
        <span id="lMsg" class="msg"></span>
      </div>
    </div>
    <div class="box"><h2>Daftar Modul Aktif</h2><div id="coursesTable">-</div></div>
  </div>

  <div id="tab-codes" class="panel">
    <div class="box">
      <h2>Buat Batch Kode Akses</h2>
      <div class="row">
        <select id="tType" style="width:160px"><option value="book">Kitab Satuan</option><option value="bundle">Bundel</option><option value="all_books">Semua Kitab</option></select>
        <input id="tId" value="syarh_al_usus" placeholder="book_id / bundle_id" style="width:180px">
        <input id="cnt" type="number" value="10" style="width:80px">
        <input id="uses" type="number" value="1" style="width:80px">
        <input id="pfx" value="USUS" style="width:90px">
        <input id="note" placeholder="Catatan pesantren/majelis" style="flex:1">
        <button class="btn" onclick="genCodes()">Buat Kode</button>
        <button class="btn ghost" onclick="dlCsv()">Unduh CSV PO</button>
      </div>
      <pre id="outCodes" style="background:var(--subtle);padding:12px;border-radius:6px;display:none"></pre>
    </div>
    <div class="box"><h2>Penjualan Lunas</h2><div id="sales">-</div></div>
    <div class="box"><h2>Pre-Order Cetak Fisik</h2><div id="preorders">-</div></div>
  </div>

<script>
const h = () => ({'Content-Type':'application/json','X-Admin-Token':document.getElementById('tok').value});
const hAuth = () => ({'X-Admin-Token':document.getElementById('tok').value});
function showTab(id, el){
  document.querySelectorAll('.panel').forEach(p=>p.classList.remove('active'));
  document.querySelectorAll('.tab').forEach(t=>t.classList.remove('active'));
  document.getElementById('tab-'+id).classList.add('active');
  el.classList.add('active');
}
async function loadAll(){
  const [ovR, postsR, cR, dashR] = await Promise.all([
    fetch('/api/v1/maktabah/admin/overview',{headers:h()}),
    fetch('/api/v1/maktabah/admin/community/posts',{headers:h()}),
    fetch('/api/v1/maktabah/courses',{headers:h()}),
    fetch('/api/v1/maktabah/admin/dashboard',{headers:h()})
  ]);
  if(!ovR.ok){alert('Admin Token tidak valid.');return;}
  const ov = await ovR.json();
  document.getElementById('metrics').innerHTML = [
    ['Anggota', ov.users_count], ['Artikel Terbit', ov.published_posts], ['Draf', ov.draft_posts],
    ['Total Suka', ov.total_likes], ['Komentar', ov.total_comments], ['Modul', ov.courses_count], ['Pelajaran Selesai', ov.completed_lessons]
  ].map(([k,v])=>`<div class="stat"><span>${k}</span><b>${v}</b></div>`).join('');
  const posts = (await postsR.json()).posts || [];
  const tbl = '<table><tr><th>ID</th><th>Judul</th><th>Topik</th><th>Status</th><th>Suka</th><th>Komen</th><th>Aksi</th></tr>' +
    posts.map(p=>`<tr><td>${p.id}</td><td>${p.title||'(Catatan)'}</td><td>${p.topic}</td><td>${p.is_published?'Terbit':'Draf'}</td><td>${p.likes_count}</td><td>${p.comments_count}</td><td><button class="btn ghost" onclick="delPost(${p.id})">Hapus</button></td></tr>`).join('') + '</table>';
  document.getElementById('postsTable').innerHTML = tbl;
  document.getElementById('ovPosts').innerHTML = tbl;
  const courses = (await cR.json()).courses || [];
  document.getElementById('coursesTable').innerHTML = '<table><tr><th>ID</th><th>Judul</th><th>Bab</th><th>Materi</th><th>Akses</th></tr>' +
    courses.map(c=>`<tr><td><code>${c.course_id}</code></td><td>${c.title}</td><td>${c.sections_count}</td><td>${c.lessons_count}</td><td>${c.is_free?'Gratis':'Berbayar'}</td></tr>`).join('') + '</table>';
  const d = await dashR.json();
  document.getElementById('sales').innerHTML = '<table><tr><th>Jenis</th><th>ID</th><th>Pesanan</th><th>Total IDR</th></tr>' +
    d.sales.map(s=>`<tr><td>${s.item_type}</td><td>${s.item_id}</td><td>${s.orders_count}</td><td>Rp ${s.revenue_idr.toLocaleString('id-ID')}</td></tr>`).join('') + '</table>';
  document.getElementById('preorders').innerHTML = '<table><tr><th>Kitab</th><th>Nama</th><th>WA</th><th>Kota</th><th>Jml</th></tr>' +
    d.preorders.map(p=>`<tr><td>${p.book_id}</td><td>${p.full_name}</td><td>${p.whatsapp}</td><td>${p.city}</td><td>${p.quantity}</td></tr>`).join('') + '</table>';
}
async function createPost(){
  const r = await fetch('/api/v1/maktabah/community/posts',{method:'POST',headers:h(),body:JSON.stringify({
    post_type:document.getElementById('pType').value, title:document.getElementById('pTitle').value,
    topic:document.getElementById('pTopic').value, linked_book_id:document.getElementById('pBook').value,
    body_md:document.getElementById('pBody').value, is_pinned:document.getElementById('pPin').checked,
    is_published:document.getElementById('pPub').checked
  })});
  document.getElementById('pMsg').textContent = r.ok ? 'Tersimpan!' : 'Gagal menyimpan';
  if(r.ok){document.getElementById('pTitle').value='';document.getElementById('pBody').value='';loadAll();}
}
async function delPost(id){
  if(!confirm('Hapus tulisan #'+id+'?')) return;
  await fetch('/api/v1/maktabah/community/posts/'+id,{method:'DELETE',headers:h()}); loadAll();
}
async function createCourse(){
  const r = await fetch('/api/v1/maktabah/admin/courses',{method:'POST',headers:h(),body:JSON.stringify({
    title:document.getElementById('cTitle').value, title_ar:document.getElementById('cTitleAr').value,
    subtitle:document.getElementById('cSub').value, is_free:document.getElementById('cFree').checked
  })});
  const d = await r.json();
  document.getElementById('cMsg').textContent = r.ok ? 'Modul dibuat: '+d.course_id : 'Gagal';
  if(r.ok){document.getElementById('lCourseId').value=d.course_id;loadAll();}
}
async function addLessonAndUpload(){
  const cid = document.getElementById('lCourseId').value.trim();
  const sR = await fetch(`/api/v1/maktabah/admin/courses/${cid}/sections`,{method:'POST',headers:h(),body:JSON.stringify({title:document.getElementById('lSecTitle').value||'Bab 1'})});
  const sD = await sR.json();
  const lR = await fetch(`/api/v1/maktabah/admin/courses/${cid}/lessons`,{method:'POST',headers:h(),body:JSON.stringify({
    section_id:sD.section_id, title:document.getElementById('lTitle').value, lesson_type:'pdf',
    summary_md:document.getElementById('lSum').value, is_preview:true
  })});
  const lD = await lR.json();
  const fileEl = document.getElementById('lPdf');
  if(fileEl.files.length){
    const fd = new FormData(); fd.append('file', fileEl.files[0]);
    const uR = await fetch(`/api/v1/maktabah/admin/courses/${cid}/lessons/${lD.lesson_id}/upload-pdf`,{method:'POST',headers:hAuth(),body:fd});
    const uD = await uR.json();
    document.getElementById('lMsg').textContent = uR.ok ? `PDF terunggah (${uD.pdf_page_count} hal, ${uD.toc_count} TOC)` : 'Gagal unggah PDF';
  } else {
    document.getElementById('lMsg').textContent = 'Pelajaran dibuat tanpa PDF.';
  }
  loadAll();
}
async function genCodes(){
  const r = await fetch('/api/v1/maktabah/admin/codes',{method:'POST',headers:h(),body:JSON.stringify({
    target_type:document.getElementById('tType').value, target_id:document.getElementById('tId').value,
    count:+document.getElementById('cnt').value, max_uses:+document.getElementById('uses').value,
    prefix:document.getElementById('pfx').value, note:document.getElementById('note').value
  })});
  const d = await r.json();
  const el = document.getElementById('outCodes'); el.style.display='block'; el.textContent = (d.codes||[]).join('\\n');
}
async function dlCsv(){
  const r = await fetch('/api/v1/maktabah/admin/preorders.csv',{headers:h()});
  const blob = await r.blob(); const a = document.createElement('a');
  a.href = URL.createObjectURL(blob); a.download = 'preorders_ngaji_tahawwulat.csv'; a.click();
}
</script>
</body>
</html>"""

    app.include_router(
        build_community_courses_router(cfg=cfg, db=db, get_current_user=get_current_user)
    )
    return app


app = create_app()
