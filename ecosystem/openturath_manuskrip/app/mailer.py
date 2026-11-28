"""Transactional email dispatcher (manuskrip@openturath.id via Resend, SMTP, or local memory outbox)."""
from __future__ import annotations

import logging
import smtplib
from email.message import EmailMessage
from typing import Any

import httpx

from app.config import Settings

logger = logging.getLogger("openturath.manuskrip.mailer")


class Mailer:
    def __init__(self, settings: Settings):
        self.settings = settings
        self.outbox: list[dict[str, str]] = []  # Used in console/test mode

    def send(self, to_email: str, subject: str, body_text: str, body_html: str | None = None) -> dict[str, Any]:
        provider = self.settings.mail_provider
        record = {"to": to_email, "subject": subject, "body_text": body_text}

        if provider == "resend" and self.settings.resend_api_key:
            payload: dict[str, Any] = {
                "from": self.settings.mail_from,
                "to": [to_email],
                "subject": subject,
                "text": body_text,
            }
            if body_html:
                payload["html"] = body_html
            with httpx.Client(timeout=15.0) as client:
                resp = client.post(
                    "https://api.resend.com/emails",
                    headers={"Authorization": f"Bearer {self.settings.resend_api_key}"},
                    json=payload,
                )
                if resp.status_code >= 400:
                    logger.error("Resend email failed (%s): %s", resp.status_code, resp.text[:200])
                    raise RuntimeError(f"Gagal mengirim email via Resend ({resp.status_code}).")
                return {"provider": "resend", "id": resp.json().get("id", "")}

        if provider == "smtp" and self.settings.smtp_host:
            msg = EmailMessage()
            msg["From"] = self.settings.mail_from
            msg["To"] = to_email
            msg["Subject"] = subject
            msg.set_content(body_text)
            if body_html:
                msg.add_alternative(body_html, subtype="html")
            with smtplib.SMTP(self.settings.smtp_host, self.settings.smtp_port, timeout=15) as server:
                server.starttls()
                if self.settings.smtp_user:
                    server.login(self.settings.smtp_user, self.settings.smtp_pass)
                server.send_message(msg)
            return {"provider": "smtp", "status": "sent"}

        # Default console / test capture
        self.outbox.append(record)
        logger.info("[MAIL-DEV] to=%s subject=%s", to_email, subject)
        return {"provider": "console", "captured": True}

    def send_otp(self, to_email: str, customer_name: str, order_id: str, otp_code: str) -> dict[str, Any]:
        body = (
            f"Assalamualaikum {customer_name},\n\n"
            f"Kode OTP 6 digit untuk uji coba 3 halaman gratis OpenTurath Manuskrip (pesanan {order_id}):\n\n"
            f"    {otp_code}\n\n"
            f"Kode berlaku selama 15 menit. Jangan bagikan kode ini kepada siapa pun.\n\n"
            f"Salam hormat,\nOpenTurath Manuskrip"
        )
        return self.send(to_email, f"Kode OTP {otp_code} untuk Pesanan {order_id}", body)

    def send_trial_delivered(self, to_email: str, customer_name: str, order_id: str, magic_url: str, avg_words: int) -> dict[str, Any]:
        body = (
            f"Assalamualaikum {customer_name},\n\n"
            f"Hasil uji coba 3 halaman gratis untuk pesanan {order_id} telah selesai diaudit.\n"
            f"Rata-rata kepadatan naskah: {avg_words} kata/halaman.\n\n"
            f"Buka halaman status Anda untuk mengunduh sampel dan mengunggah kitab penuh:\n{magic_url}\n\n"
            f"Salam hormat,\nOpenTurath Manuskrip"
        )
        return self.send(to_email, f"Sampel 3 Halaman Siap: {order_id}", body)

    def send_balance_invoice(self, to_email: str, customer_name: str, order_id: str, magic_url: str, actual_words: int, remaining_idr: int) -> dict[str, Any]:
        body = (
            f"Assalamualaikum {customer_name},\n\n"
            f"Transkripsi penuh kitab Anda ({order_id}) telah selesai dan lolos pemeriksaan kualitas.\n"
            f"Jumlah kata aktual: {actual_words:,} kata.\n"
            f"Sisa pelunasan: Rp {remaining_idr:,}.\n\n"
            f"Buka halaman status untuk melunasi via Midtrans lalu mengunduh paket ZIP dan kuitansi resmi:\n{magic_url}\n\n"
            f"Salam hormat,\nOpenTurath Manuskrip"
        )
        return self.send(to_email, f"Hasil Siap & Invoice Pelunasan: {order_id}", body)

    def send_unpaid_reminder(self, to_email: str, customer_name: str, order_id: str, day_label: str, remaining_idr: int) -> dict[str, Any]:
        body = (
            f"Assalamualaikum {customer_name},\n\n"
            f"Pengingat ({day_label}): hasil transkripsi pesanan {order_id} sudah siap diunduh.\n"
            f"Sisa pelunasan sebesar Rp {remaining_idr:,}. Sesuai kebijakan privasi kami, berkas naskah akan dihapus otomatis 30 hari sejak selesai.\n\n"
            f"Silakan buka kembali tautan status Magic Link dari email sebelumnya untuk menyelesaikan pelunasan.\n\n"
            f"Salam hormat,\nOpenTurath Manuskrip"
        )
        return self.send(to_email, f"Pengingat Pelunasan ({day_label}): {order_id}", body)
