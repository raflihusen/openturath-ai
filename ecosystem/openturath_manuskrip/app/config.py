"""Typed runtime configuration for OpenTurath Manuskrip (VPS isolated service)."""
from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path


def _bool(name: str, default: bool = False) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() in {"1", "true", "yes", "on"}


@dataclass(frozen=True)
class Settings:
    env: str
    base_url: str
    data_dir: Path
    storage_dir: Path
    assets_dir: Path
    web_dir: Path
    signing_secret: str

    owner_whatsapp: str
    support_email: str
    instagram_handle: str

    ai_studio_api_key: str
    ai_studio_billing_tier: str
    ai_studio_model: str
    hermes_oauth_enabled: bool
    hermes_oauth_credentials_path: str
    ai_input_cost_per_1m_idr: float
    ai_output_cost_per_1m_idr: float

    midtrans_is_production: bool
    midtrans_server_key: str
    midtrans_client_key: str
    midtrans_webhook_override_url: str

    telegram_bot_username: str
    telegram_bot_token: str
    telegram_owner_chat_id: str
    telegram_webhook_secret: str

    mail_provider: str
    mail_from: str
    resend_api_key: str
    smtp_host: str
    smtp_port: int
    smtp_user: str
    smtp_pass: str

    turnstile_site_key: str
    turnstile_secret_key: str
    daily_free_trial_limit: int

    backup_encryption_key: str
    r2_endpoint_url: str
    r2_bucket: str
    r2_access_key_id: str
    r2_secret_access_key: str

    @property
    def db_path(self) -> Path:
        return self.data_dir / "manuskrip.db"

    @property
    def orders_dir(self) -> Path:
        return self.storage_dir / "orders"

    @property
    def midtrans_snap_api_url(self) -> str:
        if self.midtrans_is_production:
            return "https://app.midtrans.com/snap/v1/transactions"
        return "https://app.sandbox.midtrans.com/snap/v1/transactions"

    @property
    def midtrans_snap_js_url(self) -> str:
        if self.midtrans_is_production:
            return "https://app.midtrans.com/snap/snap.js"
        return "https://app.sandbox.midtrans.com/snap/snap.js"


def load_settings() -> Settings:
    pkg_root = Path(__file__).resolve().parent.parent
    data_dir = Path(os.getenv("MANUSKRIP_DATA_DIR", str(pkg_root / "data")))
    storage_dir = Path(os.getenv("MANUSKRIP_STORAGE_DIR", str(pkg_root / "storage")))
    assets_dir = Path(os.getenv("MANUSKRIP_ASSETS_DIR", str(pkg_root / "assets")))
    default_web = pkg_root.parent.parent / "website" / "manuskrip"
    web_dir = Path(os.getenv("MANUSKRIP_WEB_DIR", str(default_web)))

    return Settings(
        env=os.getenv("MANUSKRIP_ENV", "development"),
        base_url=os.getenv("MANUSKRIP_BASE_URL", "https://manuskrip.openturath.id").rstrip("/"),
        data_dir=data_dir,
        storage_dir=storage_dir,
        assets_dir=assets_dir,
        web_dir=web_dir,
        signing_secret=os.getenv("MANUSKRIP_SIGNING_SECRET", "dev-insecure-signing-secret-change-in-prod"),
        owner_whatsapp=os.getenv("OWNER_WHATSAPP", "").strip(),
        support_email=os.getenv("SUPPORT_EMAIL", "manuskrip@openturath.id").strip(),
        instagram_handle=os.getenv("INSTAGRAM_HANDLE", "@openturath.id").strip(),
        ai_studio_api_key=os.getenv("AI_STUDIO_PAID_API_KEY", "").strip(),
        ai_studio_billing_tier=os.getenv("AI_STUDIO_BILLING_TIER", "paid").strip().lower(),
        ai_studio_model=os.getenv("AI_STUDIO_MODEL", "gemini-4-hydrogen").strip(),
        hermes_oauth_enabled=_bool("HERMES_OAUTH_ENABLED", False),
        hermes_oauth_credentials_path=os.getenv("HERMES_OAUTH_CREDENTIALS_PATH", "").strip(),
        ai_input_cost_per_1m_idr=float(os.getenv("AI_INPUT_COST_PER_1M_IDR", "20000")),
        ai_output_cost_per_1m_idr=float(os.getenv("AI_OUTPUT_COST_PER_1M_IDR", "80000")),
        midtrans_is_production=_bool("MIDTRANS_IS_PRODUCTION", False),
        midtrans_server_key=os.getenv("MIDTRANS_SERVER_KEY", "").strip(),
        midtrans_client_key=os.getenv("MIDTRANS_CLIENT_KEY", "").strip(),
        midtrans_webhook_override_url=os.getenv(
            "MIDTRANS_WEBHOOK_OVERRIDE_URL",
            "https://manuskrip.openturath.id/api/v1/webhooks/midtrans",
        ).strip(),
        telegram_bot_username=os.getenv("TELEGRAM_BOT_USERNAME", "claudehus_bot").lstrip("@").strip(),
        telegram_bot_token=os.getenv("TELEGRAM_BOT_TOKEN", "").strip(),
        telegram_owner_chat_id=os.getenv("TELEGRAM_OWNER_CHAT_ID", "").strip(),
        telegram_webhook_secret=os.getenv("TELEGRAM_WEBHOOK_SECRET", "").strip(),
        mail_provider=os.getenv("MAIL_PROVIDER", "console").strip().lower(),
        mail_from=os.getenv("MAIL_FROM", "OpenTurath Manuskrip <manuskrip@openturath.id>").strip(),
        resend_api_key=os.getenv("RESEND_API_KEY", "").strip(),
        smtp_host=os.getenv("SMTP_HOST", "").strip(),
        smtp_port=int(os.getenv("SMTP_PORT", "587")),
        smtp_user=os.getenv("SMTP_USER", "").strip(),
        smtp_pass=os.getenv("SMTP_PASS", "").strip(),
        turnstile_site_key=os.getenv("TURNSTILE_SITE_KEY", "").strip(),
        turnstile_secret_key=os.getenv("TURNSTILE_SECRET_KEY", "").strip(),
        daily_free_trial_limit=int(os.getenv("DAILY_FREE_TRIAL_LIMIT", "15")),
        backup_encryption_key=os.getenv("BACKUP_ENCRYPTION_KEY", "").strip(),
        r2_endpoint_url=os.getenv("R2_ENDPOINT_URL", "").strip(),
        r2_bucket=os.getenv("R2_BUCKET", "").strip(),
        r2_access_key_id=os.getenv("R2_ACCESS_KEY_ID", "").strip(),
        r2_secret_access_key=os.getenv("R2_SECRET_ACCESS_KEY", "").strip(),
    )
