"""FastAPI server (:8092) for OpenTurath Manuskrip — Upload, OTP, Sampling, Midtrans, Signed Download, Revisions."""
from __future__ import annotations

import json
import shutil
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, Query, Request, UploadFile
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from app.config import Settings, load_settings
from app.db import Database, utc_now_iso
from app.mailer import Mailer
from app.midtrans import create_or_get_snap_session, process_midtrans_webhook
from app.pricing import compute_estimate_quote
from app.security import (
    MAX_UPLOAD_BYTES,
    check_trial_abuse_guards,
    create_signed_download_token,
    download_gdrive_file_safe,
    extract_gdrive_file_id,
    generate_magic_token,
    generate_otp_code,
    is_disposable_email,
    normalize_email,
    register_trial_otp,
    validate_file_magic_bytes,
    verify_magic_token,
    verify_otp_hash,
    verify_signed_download_token,
    verify_turnstile_token,
)
from app.telegram_bot import TelegramOwnerBot


class VerifyOtpRequest(BaseModel):
    order_id: str
    otp_code: str = Field(min_length=6, max_length=6)


class UploadCompleteRequest(BaseModel):
    upload_id: str
    filename: str
    total_chunks: int = Field(ge=1, le=200)


class UploadDriveRequest(BaseModel):
    drive_file_id: str


class PaymentSessionRequest(BaseModel):
    phase: str
    force_regenerate: bool = False


class RevisionRequest(BaseModel):
    page_numbers: list[int] = Field(min_length=1, max_length=50)
    customer_note: str = Field(min_length=3, max_length=1000)


def create_app(settings: Settings | None = None) -> FastAPI:
    cfg = settings or load_settings()
    db = Database(cfg.db_path)
    mailer = Mailer(cfg)
    tg_bot = TelegramOwnerBot(cfg)

    app = FastAPI(title="OpenTurath Manuskrip API", version="2.0.0")
    app.state.settings = cfg
    app.state.db = db
    app.state.mailer = mailer
    app.state.tg_bot = tg_bot

    @app.middleware("http")
    async def security_headers(request: Request, call_next):
        response = await call_next(request)
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    def _order_dir(order_id: str) -> Path:
        d = cfg.orders_dir / order_id
        d.mkdir(parents=True, exist_ok=True)
        return d

    def _require_order_auth(
        order_id: str,
        x_order_token: str | None = Header(default=None),
        t: str | None = Query(default=None),
    ) -> dict[str, Any]:
        order = db.get_order(order_id)
        if not order:
            raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")
        raw_token = x_order_token or t or ""
        if not verify_magic_token(raw_token, order["magic_token_hash"]):
            raise HTTPException(status_code=403, detail="Token akses Magic Link tidak valid.")
        return order

    @app.get("/api/v1/health")
    def health() -> dict[str, Any]:
        return {
            "status": "ok",
            "service": "openturath-manuskrip-api",
            "version": "2.0.0",
            "ai_billing_tier": cfg.ai_studio_billing_tier,
            "telegram_bot": f"@{cfg.telegram_bot_username}",
        }

    @app.get("/api/v1/public-config")
    def public_config() -> dict[str, Any]:
        return {
            "whatsappNumber": cfg.owner_whatsapp,
            "supportEmail": cfg.support_email,
            "instagramHandle": cfg.instagram_handle,
            "turnstileSiteKey": cfg.turnstile_site_key,
            "midtransClientKey": cfg.midtrans_client_key,
            "midtransSnapUrl": cfg.midtrans_snap_js_url,
            "chunkSizeBytes": 15 * 1024 * 1024,
            "maxUploadBytes": MAX_UPLOAD_BYTES,
        }

    @app.post("/api/v1/trials/start")
    async def start_trial(
        request: Request,
        customer_name: str = Form(...),
        customer_email: str = Form(...),
        customer_wa: str = Form(""),
        script_type: str = Form("handwritten"),
        include_complete: bool = Form(False),
        estimated_pages: int = Form(0),
        notes: str = Form(""),
        selected_pages: str = Form(""),
        drive_file_id: str = Form(""),
        turnstile_token: str = Form(""),
        files: list[UploadFile] = File(default=[]),
    ) -> dict[str, Any]:
        client_ip = request.client.host if request.client else "unknown"
        if not await verify_turnstile_token(cfg.turnstile_secret_key, turnstile_token, client_ip):
            raise HTTPException(status_code=400, detail="Verifikasi Cloudflare Turnstile gagal.")

        try:
            email_norm = normalize_email(customer_email)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc

        if is_disposable_email(email_norm):
            raise HTTPException(status_code=400, detail="Email sementara (disposable) tidak diizinkan untuk uji coba gratis.")

        allowed, reason = check_trial_abuse_guards(db, email_norm, daily_limit=cfg.daily_free_trial_limit)
        if not allowed:
            raise HTTPException(status_code=429, detail=reason)

        if not files and not drive_file_id.strip():
            raise HTTPException(status_code=400, detail="Unggah 1–3 gambar/PDF contoh atau masukkan ID Google Drive.")

        order_id = db.next_order_id()
        odir = _order_dir(order_id)
        trial_in = odir / "trial_in"
        trial_in.mkdir(parents=True, exist_ok=True)

        saved_files: list[str] = []
        if drive_file_id.strip():
            fid = extract_gdrive_file_id(drive_file_id.strip())
            if not fid:
                shutil.rmtree(odir, ignore_errors=True)
                raise HTTPException(status_code=400, detail="ID berkas Google Drive tidak valid.")
            try:
                info = await download_gdrive_file_safe(fid, trial_in / "drive_trial_input.bin")
                ext = ".pdf" if info["mime"] == "application/pdf" else ".jpg"
                target = trial_in / f"drive_trial{ext}"
                Path(info["path"]).rename(target)
                saved_files.append(target.name)
            except ValueError as exc:
                shutil.rmtree(odir, ignore_errors=True)
                raise HTTPException(status_code=400, detail=str(exc)) from exc
        else:
            if len(files) > 3:
                shutil.rmtree(odir, ignore_errors=True)
                raise HTTPException(status_code=400, detail="Maksimal 3 berkas untuk uji coba gratis.")
            for idx, up in enumerate(files, start=1):
                safe_ext = Path(up.filename or "file.bin").suffix.lower() or ".bin"
                dest = trial_in / f"trial_{idx:02d}{safe_ext}"
                content = await up.read()
                if len(content) > 35 * 1024 * 1024:
                    shutil.rmtree(odir, ignore_errors=True)
                    raise HTTPException(status_code=413, detail="Ukuran berkas uji coba melebihi 35 MB.")
                dest.write_bytes(content)
                try:
                    validate_file_magic_bytes(dest)
                except ValueError as exc:
                    shutil.rmtree(odir, ignore_errors=True)
                    raise HTTPException(status_code=400, detail=str(exc)) from exc
                saved_files.append(dest.name)

        raw_token, token_hash = generate_magic_token()
        otp_code, otp_hash = generate_otp_code()
        now = utc_now_iso()
        clean_script = "printed" if script_type == "printed" else "handwritten"

        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO orders (
                    id, magic_token_hash, customer_name, customer_email, customer_email_norm, customer_wa,
                    script_type, include_complete, estimated_pages, notes, status, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'TRIAL_OTP_PENDING', ?, ?)
                """,
                (
                    order_id,
                    token_hash,
                    customer_name.strip()[:120],
                    customer_email.strip(),
                    email_norm,
                    customer_wa.strip()[:40],
                    clean_script,
                    1 if include_complete else 0,
                    max(0, int(estimated_pages)),
                    (notes.strip() + (f" [hal: {selected_pages}]" if selected_pages else "")).strip(),
                    now,
                    now,
                ),
            )
            # Store raw magic token temporarily encrypted/file-local only until OTP verified, then delete
            (odir / ".pending_token").write_text(raw_token, encoding="utf-8")

        register_trial_otp(db, order_id, email_norm, client_ip, otp_hash)
        mailer.send_otp(customer_email.strip(), customer_name.strip(), order_id, otp_code)

        resp: dict[str, Any] = {
            "order_id": order_id,
            "status": "TRIAL_OTP_PENDING",
            "files_received": saved_files,
            "message": "Kode OTP 6 digit telah dikirim ke email Anda.",
        }
        if cfg.env != "production":
            resp["dev_otp_code"] = otp_code
        return resp

    @app.post("/api/v1/trials/verify-otp")
    def verify_otp(body: VerifyOtpRequest) -> dict[str, Any]:
        order = db.get_order(body.order_id)
        if not order:
            raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")
        if order["status"] != "TRIAL_OTP_PENDING":
            raise HTTPException(status_code=400, detail="OTP untuk pesanan ini sudah diverifikasi.")

        with db.connect() as conn:
            guard = conn.execute(
                "SELECT * FROM trial_guards WHERE order_id = ? ORDER BY id DESC LIMIT 1",
                (body.order_id,),
            ).fetchone()
            if not guard:
                raise HTTPException(status_code=400, detail="Catatan OTP tidak ditemukan.")
            exp = datetime.strptime(guard["otp_expires_at"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            if datetime.now(timezone.utc) > exp:
                raise HTTPException(status_code=400, detail="Kode OTP telah kedaluwarsa. Silakan kirim ulang formulir.")
            if not verify_otp_hash(body.otp_code, guard["otp_hash"]):
                raise HTTPException(status_code=400, detail="Kode OTP 6 digit tidak cocok.")
            conn.execute("UPDATE trial_guards SET verified = 1 WHERE id = ?", (guard["id"],))

        db.transition_order(body.order_id, "TRIAL_QUEUED")
        tok_file = _order_dir(body.order_id) / ".pending_token"
        raw_token = tok_file.read_text(encoding="utf-8").strip() if tok_file.exists() else ""
        tok_file.unlink(missing_ok=True)
        magic_url = f"order.html?id={body.order_id}&t={raw_token}"
        return {
            "order_id": body.order_id,
            "status": "TRIAL_QUEUED",
            "magic_token": raw_token,
            "magic_url": magic_url,
        }

    @app.get("/api/v1/orders/{order_id}")
    def get_order_status(order: dict[str, Any] = Depends(_require_order_auth)) -> dict[str, Any]:
        oid = order["id"]
        metrics = db.get_queue_metrics(oid)
        dp_paid = db.get_paid_dp_amount(oid)
        quote = compute_estimate_quote(
            order["estimated_pages"],
            order["full_sample_avg_words"] or order["trial_avg_words"] or 250,
            order["script_type"],
            bool(order["include_complete"]),
        )
        purge_due = None
        if order.get("completed_at"):
            comp = datetime.strptime(order["completed_at"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            purge_due = (comp + timedelta(days=30)).strftime("%d %b %Y")

        return {
            "id": oid,
            "customer_name": order["customer_name"],
            "script_type": order["script_type"],
            "include_complete": bool(order["include_complete"]),
            "estimated_pages": order["estimated_pages"],
            "trial_avg_words": order["trial_avg_words"],
            "full_sample_avg_words": order["full_sample_avg_words"],
            "sampling_deviation_pct": order["sampling_deviation_pct"],
            "actual_word_count": order["actual_word_count"],
            "estimated_amount_idr": order["estimated_amount_idr"] or quote.estimated_amount_idr,
            "cap_amount_idr": order["cap_amount_idr"] or quote.cap_amount_idr,
            "dp_amount_idr": quote.dp_amount_idr,
            "dp_paid_idr": dp_paid,
            "final_amount_idr": order["final_amount_idr"],
            "status": order["status"],
            "completed_at": order["completed_at"],
            "purged_at": order["purged_at"],
            "purge_due_at": purge_due,
            **metrics,
        }

    @app.post("/api/v1/orders/{order_id}/upload-chunk")
    async def upload_chunk(
        order_id: str,
        upload_id: str = Form(...),
        chunk_index: int = Form(...),
        total_chunks: int = Form(...),
        filename: str = Form(...),
        chunk: UploadFile = File(...),
        order: dict[str, Any] = Depends(_require_order_auth),
    ) -> dict[str, Any]:
        if order["status"] != "TRIAL_DELIVERED":
            raise HTTPException(status_code=400, detail="Unggah kitab penuh hanya tersedia setelah sampel 3 halaman selesai.")
        if chunk_index < 0 or chunk_index >= total_chunks or total_chunks > 200:
            raise HTTPException(status_code=400, detail="Indeks potongan (chunk) tidak valid.")

        safe_uid = "".join(c for c in upload_id if c.isalnum() or c in "-_")[:48]
        cdir = _order_dir(order_id) / "chunks" / safe_uid
        cdir.mkdir(parents=True, exist_ok=True)
        data = await chunk.read()
        if len(data) > 20 * 1024 * 1024:
            raise HTTPException(status_code=413, detail="Ukuran satu potongan melebihi batas 20 MB.")
        (cdir / f"part_{chunk_index:04d}").write_bytes(data)
        return {"ok": True, "chunk_index": chunk_index, "received_bytes": len(data)}

    @app.post("/api/v1/orders/{order_id}/upload-complete")
    def upload_complete(
        order_id: str,
        body: UploadCompleteRequest,
        order: dict[str, Any] = Depends(_require_order_auth),
    ) -> dict[str, Any]:
        if order["status"] != "TRIAL_DELIVERED":
            raise HTTPException(status_code=400, detail="Status pesanan belum siap menerima kitab penuh.")

        safe_uid = "".join(c for c in body.upload_id if c.isalnum() or c in "-_")[:48]
        cdir = _order_dir(order_id) / "chunks" / safe_uid
        full_dir = _order_dir(order_id) / "full_in"
        full_dir.mkdir(parents=True, exist_ok=True)
        merged = full_dir / "full_manuscript.pdf"

        total_bytes = 0
        with merged.open("wb") as out:
            for idx in range(body.total_chunks):
                part = cdir / f"part_{idx:04d}"
                if not part.exists():
                    merged.unlink(missing_ok=True)
                    raise HTTPException(status_code=400, detail=f"Potongan unggahan ke-{idx} hilang.")
                raw = part.read_bytes()
                total_bytes += len(raw)
                if total_bytes > MAX_UPLOAD_BYTES:
                    merged.unlink(missing_ok=True)
                    raise HTTPException(status_code=413, detail="Ukuran gabungan berkas melebihi 500 MB.")
                out.write(raw)

        shutil.rmtree(cdir, ignore_errors=True)
        try:
            validate_file_magic_bytes(merged)
        except ValueError as exc:
            merged.unlink(missing_ok=True)
            raise HTTPException(status_code=400, detail=str(exc)) from exc

        db.transition_order(order_id, "FULL_SAMPLING")
        return {"ok": True, "order_id": order_id, "bytes": total_bytes, "status": "FULL_SAMPLING"}

    @app.post("/api/v1/orders/{order_id}/upload-drive")
    async def upload_drive(
        order_id: str,
        body: UploadDriveRequest,
        order: dict[str, Any] = Depends(_require_order_auth),
    ) -> dict[str, Any]:
        if order["status"] != "TRIAL_DELIVERED":
            raise HTTPException(status_code=400, detail="Status pesanan belum siap menerima kitab penuh.")
        full_dir = _order_dir(order_id) / "full_in"
        full_dir.mkdir(parents=True, exist_ok=True)
        try:
            info = await download_gdrive_file_safe(body.drive_file_id, full_dir / "full_manuscript.pdf")
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        db.transition_order(order_id, "FULL_SAMPLING")
        return {"ok": True, "order_id": order_id, "status": "FULL_SAMPLING", "bytes": info["bytes"]}

    @app.post("/api/v1/orders/{order_id}/payment-session")
    async def payment_session(
        order_id: str,
        body: PaymentSessionRequest,
        order: dict[str, Any] = Depends(_require_order_auth),
    ) -> dict[str, Any]:
        if body.phase == "dp_50":
            if order["status"] != "FULL_AWAITING_DP":
                raise HTTPException(status_code=400, detail="Pesanan belum berada pada tahap pembayaran DP 50%.")
            quote = compute_estimate_quote(
                order["estimated_pages"],
                order["full_sample_avg_words"] or order["trial_avg_words"] or 250,
                order["script_type"],
                bool(order["include_complete"]),
            )
            amount = quote.dp_amount_idr
        elif body.phase == "balance_50":
            if order["status"] != "AWAITING_BALANCE":
                raise HTTPException(status_code=400, detail="Pesanan belum berada pada tahap pelunasan.")
            dp_paid = db.get_paid_dp_amount(order_id)
            amount = max(0, int(order["final_amount_idr"] or order["estimated_amount_idr"] or 0) - dp_paid)
        else:
            raise HTTPException(status_code=400, detail="Fase pembayaran tidak dikenal.")

        if amount <= 0:
            raise HTTPException(status_code=400, detail="Tidak ada sisa tagihan yang perlu dibayar.")

        try:
            return await create_or_get_snap_session(
                db, cfg, order, body.phase, amount, force_regenerate=body.force_regenerate
            )
        except Exception as exc:
            raise HTTPException(status_code=502, detail=str(exc)) from exc

    @app.post("/api/v1/webhooks/midtrans")
    async def midtrans_webhook(request: Request) -> JSONResponse:
        payload = await request.json()
        try:
            result = process_midtrans_webhook(db, cfg, payload)
            return JSONResponse(result)
        except PermissionError as exc:
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        except KeyError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc

    @app.post("/api/v1/orders/{order_id}/download-link")
    def create_download_link(
        order_id: str,
        kind: str = Query("final_zip"),
        order: dict[str, Any] = Depends(_require_order_auth),
    ) -> dict[str, Any]:
        if kind not in {"trial", "final_zip", "receipt"}:
            raise HTTPException(status_code=400, detail="Jenis berkas unduhan tidak valid.")
        if kind == "final_zip" and order["status"] not in {"DELIVERED", "REVISION_PROCESSING"}:
            raise HTTPException(status_code=403, detail="Paket lengkap hanya dapat diunduh setelah pelunasan selesai.")
        if kind == "trial" and order["status"] in {"TRIAL_OTP_PENDING", "TRIAL_QUEUED", "TRIAL_PROCESSING", "PURGED_30D"}:
            raise HTTPException(status_code=403, detail="Sampel uji coba belum siap atau telah dihapus.")

        sig_token, exp = create_signed_download_token(cfg.signing_secret, order_id, kind, ttl_seconds=300)
        return {
            "url": f"/api/v1/downloads/{order_id}/{kind}?sig={sig_token}",
            "expires_epoch": exp,
            "ttl_seconds": 300,
        }

    @app.get("/api/v1/downloads/{order_id}/{kind}")
    def signed_download(order_id: str, kind: str, sig: str = Query(...)):
        if not verify_signed_download_token(cfg.signing_secret, order_id, kind, sig):
            raise HTTPException(status_code=403, detail="Tautan unduhan tidak valid atau sudah kedaluwarsa (>5 menit).")
        odir = _order_dir(order_id)
        mapping = {
            "trial": odir / "trial_out" / f"{order_id}_trial.zip",
            "final_zip": odir / "final" / f"{order_id}.zip",
            "receipt": odir / "final" / "kuitansi.pdf",
        }
        target = mapping.get(kind)
        if not target or not target.exists():
            raise HTTPException(status_code=404, detail="Berkas tidak ditemukan atau sudah dihapus.")
        return FileResponse(path=str(target), filename=target.name)

    @app.post("/api/v1/orders/{order_id}/revisions")
    def create_revision(
        order_id: str,
        body: RevisionRequest,
        order: dict[str, Any] = Depends(_require_order_auth),
    ) -> dict[str, Any]:
        if order["status"] != "DELIVERED":
            raise HTTPException(status_code=400, detail="Laporan revisi hanya tersedia setelah pesanan selesai dikirim.")
        pages = sorted({p for p in body.page_numbers if p > 0})
        if not pages:
            raise HTTPException(status_code=400, detail="Nomor halaman revisi tidak valid.")

        with db.connect() as conn:
            conn.execute(
                "INSERT INTO revisions (order_id, page_numbers_json, customer_note, status, created_at) VALUES (?, ?, ?, 'queued', ?)",
                (order_id, json.dumps(pages), body.customer_note.strip(), utc_now_iso()),
            )
        for pno in pages:
            db.upsert_page_checkpoint(order_id, "revision", pno, status="pending")
        db.transition_order(order_id, "REVISION_PROCESSING")
        return {"ok": True, "order_id": order_id, "pages": pages, "status": "REVISION_PROCESSING"}

    @app.post("/api/v1/orders/{order_id}/purge-now")
    def purge_now(order_id: str, order: dict[str, Any] = Depends(_require_order_auth)) -> dict[str, Any]:
        if order["status"] == "PURGED_30D":
            return {"ok": True, "order_id": order_id, "status": "PURGED_30D"}
        odir = _order_dir(order_id)
        for sub in ("chunks", "trial_in", "trial_out", "full_in", "pages", "revisions"):
            shutil.rmtree(odir / sub, ignore_errors=True)
        final_zip = odir / "final" / f"{order_id}.zip"
        final_zip.unlink(missing_ok=True)
        # Preserve kuitansi.pdf and SQLite ledger metadata!
        db.transition_order(order_id, "PURGED_30D", purged_at=utc_now_iso())
        return {"ok": True, "order_id": order_id, "status": "PURGED_30D"}

    @app.post("/api/v1/webhooks/telegram")
    async def telegram_webhook(
        request: Request,
        x_telegram_bot_api_secret_token: str | None = Header(default=None),
    ) -> dict[str, Any]:
        if cfg.telegram_webhook_secret and x_telegram_bot_api_secret_token != cfg.telegram_webhook_secret:
            raise HTTPException(status_code=403, detail="Secret token webhook Telegram tidak valid.")
        update = await request.json()
        try:
            return tg_bot.handle_callback(db, mailer, update)
        except PermissionError as exc:
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        except KeyError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc

    # In local/development mode, serve website/manuskrip directly on the same origin (:8092)
    if cfg.env != "production" and cfg.web_dir.exists():
        @app.get("/order/{order_id}")
        def dev_order_page(order_id: str):
            return FileResponse(path=str(cfg.web_dir / "order.html"))

        app.mount("/", StaticFiles(directory=str(cfg.web_dir), html=True), name="web")

    return app


app = create_app()
