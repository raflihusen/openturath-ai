"""Pengirim email OTP untuk Ngaji Tahawwulat (mendukung console, Resend API, dan SMTP TLS/SSL)."""
from __future__ import annotations

import logging
import smtplib
from email.message import EmailMessage

import httpx

from app.config import Settings

logger = logging.getLogger("openturath_maktabah.mailer")


class MailNotConfiguredError(RuntimeError):
    """Dilempar saat mode produksi belum mengatur MAIL_PROVIDER (SMTP / Resend)."""


def _otp_bodies(code: str) -> tuple[str, str, str]:
    subject = f"Kode Masuk Ngaji Tahawwulat: {code}"
    text_body = (
        "Assalamu'alaikum warahmatullah,\n\n"
        f"Kode verifikasi 6 digit Anda untuk masuk ke Ngaji Tahawwulat adalah:\n\n"
        f"    {code}\n\n"
        "Berlaku selama 15 menit. Jangan bagikan kode ini kepada siapa pun.\n"
    )
    html_body = (
        '<div style="font-family:system-ui,-apple-system,sans-serif;max-width:480px;'
        'margin:0 auto;padding:24px;border:1px solid #e5e5e3;border-radius:12px;">'
        '<p style="margin:0 0 8px;font-size:12px;letter-spacing:1.2px;color:#666;">'
        "NGAJI TAHAWWULAT · MAKTABAH DIGITAL</p>"
        '<h2 style="margin:0 0 12px;font-size:20px;color:#111;">Kode Verifikasi Masuk</h2>'
        '<p style="margin:0 0 16px;color:#333;line-height:1.5;">'
        "Masukkan 6 digit kode berikut pada aplikasi Ngaji Tahawwulat:</p>"
        f'<div style="font-size:32px;font-weight:700;letter-spacing:6px;padding:14px 18px;'
        f'background:#f5f4f0;border-radius:8px;text-align:center;color:#111;">{code}</div>'
        '<p style="margin:16px 0 0;font-size:13px;color:#666;">'
        "Berlaku selama 15 menit. Jangan pernah membagikan kode ini kepada siapa pun.</p>"
        "</div>"
    )
    return subject, text_body, html_body


def send_otp_email(settings: Settings, to_email: str, code: str) -> None:
    """Kirim kode OTP sesuai MAIL_PROVIDER (`console`, `resend`, atau `smtp`)."""
    provider = settings.mail_provider.strip().lower()
    if provider == "console":
        if settings.env != "production":
            logger.info("OTP console (%s): %s", to_email, code)
            return
        logger.error(
            "MAIL_PROVIDER=console pada mode production: OTP untuk %s ditolak (503).",
            to_email,
        )
        raise MailNotConfiguredError(
            "Server belum mengaktifkan penyedia email (Resend / SMTP) pada mode produksi."
        )

    subject, text_body, html_body = _otp_bodies(code)

    if provider == "resend":
        if not settings.resend_api_key:
            raise RuntimeError("RESEND_API_KEY belum diisi.")
        resp = httpx.post(
            "https://api.resend.com/emails",
            headers={
                "Authorization": f"Bearer {settings.resend_api_key}",
                "Content-Type": "application/json",
            },
            json={
                "from": settings.mail_from,
                "to": [to_email],
                "subject": subject,
                "text": text_body,
                "html": html_body,
            },
            timeout=12.0,
        )
        if resp.status_code >= 300:
            raise RuntimeError(f"Resend gagal ({resp.status_code}): {resp.text[:200]}")
        return

    if provider == "smtp":
        if not settings.smtp_host:
            raise RuntimeError("SMTP_HOST belum diisi.")
        msg = EmailMessage()
        msg["Subject"] = subject
        msg["From"] = settings.mail_from
        msg["To"] = to_email
        msg.set_content(text_body)
        msg.add_alternative(html_body, subtype="html")

        if settings.smtp_port == 465:
            with smtplib.SMTP_SSL(settings.smtp_host, settings.smtp_port, timeout=15) as server:
                if settings.smtp_user and settings.smtp_pass:
                    server.login(settings.smtp_user, settings.smtp_pass)
                server.send_message(msg)
        else:
            with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=15) as server:
                server.ehlo()
                try:
                    server.starttls()
                    server.ehlo()
                except smtplib.SMTPNotSupportedError:
                    pass
                if settings.smtp_user and settings.smtp_pass:
                    server.login(settings.smtp_user, settings.smtp_pass)
                server.send_message(msg)
        return

    raise RuntimeError(f"MAIL_PROVIDER tidak dikenal: {provider}")
