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


def _otp_bodies(code: str, lang: str = "id") -> tuple[str, str, str]:
    spaced = " ".join(list(code.strip()))
    norm_lang = (lang or "id").strip().lower()
    if norm_lang.startswith("ar"):
        html_lang = "ar"
        html_dir = ' dir="rtl"'
        subject = "رمز الدخول إلى مكتبة فقه التحولات"
        heading = "رمز التحقق للدخول"
        intro = (
            "السلام عليكم ورحمة الله. أدخل الرمز المكوّن من ٦ أرقام التالي في تطبيق "
            '<strong style="color:#111214;">مكتبة فقه التحولات</strong> لمتابعة الدخول إلى حسابك.'
        )
        validity = "صالح لمدة ١٥ دقيقة &middot; للاستخدام مرة واحدة"
        security_note = (
            "حفاظًا على أمان خزينة كتبك وتراخيص أجهزتك، لا تشارك هذا الرمز مع أي شخص. "
            "إذا لم تطلب هذا الرمز، يمكنك تجاهل هذه الرسالة."
        )
        footer_brand = "مكتبة فقه التحولات &middot; التراث الرقمي للحبيب أبي بكر العدني"
        text_body = (
            "السلام عليكم ورحمة الله،\n\n"
            "إليك رمز التحقق المكوّن من 6 أرقام للدخول إلى مكتبة فقه التحولات:\n\n"
            f"    {code}\n\n"
            "الرمز صالح لمدة 15 دقيقة وللاستخدام مرة واحدة فقط.\n"
            "لا تشارك هذا الرمز مع أي شخص. إذا لم تطلبه، فتجاهل هذه الرسالة.\n\n"
            "مكتبة فقه التحولات · https://maktabah.openturath.id\n"
        )
    elif norm_lang.startswith("en"):
        html_lang = "en"
        html_dir = ""
        subject = "Sign-in Code for Maktabah Fiqh al-Tahawwulat"
        heading = "Sign-in Verification Code"
        intro = (
            "Assalamu'alaikum warahmatullah. Enter the 6-digit code below in the "
            '<strong style="color:#111214;">Maktabah Fikih Tahawwulat</strong> app to continue signing in.'
        )
        validity = "Valid for 15 minutes &middot; One-time use"
        security_note = (
            "To protect your book vault and device licenses, never share this code with anyone. "
            "If you did not request this code, you can safely ignore this email."
        )
        footer_brand = "Maktabah Fikih Tahawwulat &middot; Digital Library of Al-Habib Abu Bakr al-'Adni"
        text_body = (
            "Assalamu'alaikum warahmatullah,\n\n"
            "Here is your 6-digit verification code to sign in to Maktabah Fikih Tahawwulat:\n\n"
            f"    {code}\n\n"
            "This code expires in 15 minutes and can only be used once.\n"
            "Never share this code with anyone. If you did not request it, simply ignore this email.\n\n"
            "Maktabah Fikih Tahawwulat · https://maktabah.openturath.id\n"
        )
    else:
        html_lang = "id"
        html_dir = ""
        subject = "Kode Masuk Maktabah Fikih Tahawwulat"
        heading = "Kode Verifikasi Masuk"
        intro = (
            "Assalamu'alaikum warahmatullah. Masukkan 6 digit kode berikut pada aplikasi "
            '<strong style="color:#111214;">Maktabah Fikih Tahawwulat</strong> untuk melanjutkan akses akun Anda.'
        )
        validity = "Berlaku selama 15 menit &middot; Sekali pakai"
        security_note = (
            "Demi keamanan brankas kitab dan lisensi perangkat Anda, jangan pernah membagikan kode ini "
            "kepada siapa pun. Jika Anda tidak meminta kode ini, Anda dapat mengabaikan pesan ini."
        )
        footer_brand = "Maktabah Fikih Tahawwulat &middot; Khazanah Digital Karya Al-Habib Abu Bakr al-'Adni"
        text_body = (
            "Assalamu'alaikum warahmatullah,\n\n"
            "Berikut kode verifikasi 6 digit Anda untuk masuk ke Maktabah Fikih Tahawwulat:\n\n"
            f"    {code}\n\n"
            "Kode berlaku selama 15 menit dan hanya untuk sekali pakai.\n"
            "Jangan pernah membagikan kode ini kepada siapa pun. Bila Anda tidak merasa\n"
            "meminta kode masuk, abaikan email ini dengan tenang.\n\n"
            "Maktabah Fikih Tahawwulat · https://maktabah.openturath.id\n"
        )

    emblem_url = "https://maktabah.openturath.id/api/v1/maktabah/files/public?key=brand/emblem_email.png"
    html_body = (
        f'<!doctype html><html lang="{html_lang}"{html_dir}><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1.0">'
        '<meta name="color-scheme" content="light">'
        "</head>"
        '<body style="margin:0;padding:0;background-color:#F6F5F1;'
        'font-family:-apple-system,BlinkMacSystemFont,\'Segoe UI\',Roboto,Helvetica,Arial,sans-serif;">'
        '<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" '
        'style="background-color:#F6F5F1;padding:36px 16px;">'
        "<tr><td align=\"center\">"
        '<table role="presentation" width="520" cellspacing="0" cellpadding="0" border="0" '
        'style="max-width:520px;width:100%;background-color:#FFFFFF;'
        'border:1px solid #E5E3DC;border-radius:16px;overflow:hidden;">'
        '<tr><td style="height:4px;background-color:#111214;font-size:0;line-height:0;">&nbsp;</td></tr>'
        '<tr><td align="center" style="padding:36px 32px 16px 32px;">'
        f'<img src="{emblem_url}" width="56" height="56" alt="Maktabah Fikih Tahawwulat" '
        'style="display:block;width:56px;height:56px;border-radius:14px;border:1px solid #E5E3DC;" />'
        '<p style="margin:16px 0 0 0;font-size:11px;font-weight:600;letter-spacing:2.2px;'
        'text-transform:uppercase;color:#6E6A63;">MAKTABAH FIKIH TAHAWWULAT</p>'
        f'<h1 style="margin:8px 0 0 0;font-size:22px;font-weight:700;letter-spacing:-0.3px;'
        f'color:#111214;line-height:1.3;">{heading}</h1>'
        "</td></tr>"
        '<tr><td align="center" style="padding:4px 36px 24px 36px;">'
        f'<p style="margin:0;font-size:14px;line-height:1.65;color:#4A4741;">{intro}</p>'
        "</td></tr>"
        '<tr><td align="center" style="padding:0 36px 24px 36px;">'
        '<table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" '
        'style="background-color:#FAF9F6;border:1.5px solid #1E1D1B;border-radius:12px;">'
        '<tr><td align="center" style="padding:22px 16px;" dir="ltr">'
        f'<span style="font-family:ui-monospace,SFMono-Regular,Menlo,Monaco,Consolas,monospace;'
        f'font-size:32px;font-weight:700;letter-spacing:8px;color:#111214;line-height:1.1;">{spaced}</span>'
        "</td></tr></table>"
        "</td></tr>"
        '<tr><td align="center" style="padding:0 36px 28px 36px;">'
        f'<p style="margin:0 0 8px 0;font-size:13px;font-weight:600;color:#111214;">{validity}</p>'
        f'<p style="margin:0;font-size:12px;line-height:1.6;color:#767168;">{security_note}</p>'
        "</td></tr>"
        '<tr><td style="padding:0 32px;"><div style="height:1px;background-color:#ECEAE4;"></div></td></tr>'
        '<tr><td align="center" style="padding:20px 32px 28px 32px;">'
        f'<p style="margin:0;font-size:11px;letter-spacing:0.6px;color:#8A847B;">{footer_brand}</p>'
        '<p style="margin:6px 0 0 0;font-size:11px;color:#9B958C;">maktabah.openturath.id</p>'
        "</td></tr>"
        "</table>"
        "</td></tr></table></body></html>"
    )
    return subject, text_body, html_body


def send_otp_email(settings: Settings, to_email: str, code: str, lang: str = "id") -> None:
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

    subject, text_body, html_body = _otp_bodies(code, lang=lang)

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
