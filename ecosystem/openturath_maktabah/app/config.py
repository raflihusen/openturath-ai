"""Konfigurasi runtime untuk Ngaji Tahawwulat (ecosystem/openturath_maktabah)."""
from __future__ import annotations

import hashlib
import os
from dataclasses import dataclass
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric import ed25519
from cryptography.hazmat.primitives import serialization

from app.otbook_crypto import b64u_decode, b64u_encode, ed25519_public_from_seed


def _bool(name: str, default: bool = False) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() in {"1", "true", "yes", "on"}


@dataclass(frozen=True)
class Settings:
    env: str
    base_url: str
    port: int
    data_dir: Path
    storage_dir: Path
    kek: bytes
    ed25519_priv_seed: bytes
    ed25519_pub_bytes: bytes
    signing_secret: str
    admin_token: str

    storage_backend: str
    r2_endpoint_url: str
    r2_bucket: str
    r2_access_key_id: str
    r2_secret_access_key: str

    default_max_devices: int
    license_grace_days: int

    midtrans_is_production: bool
    midtrans_server_key: str
    midtrans_client_key: str
    midtrans_webhook_override_url: str

    mail_provider: str
    mail_from: str
    resend_api_key: str
    smtp_host: str
    smtp_port: int
    smtp_user: str
    smtp_pass: str

    telegram_bot_token: str
    telegram_owner_chat_id: str
    midtrans_webhook_keys: tuple[str, ...] = ()

    @property
    def db_path(self) -> Path:
        return self.data_dir / "maktabah.db"

    @property
    def books_storage_dir(self) -> Path:
        return self.storage_dir / "books"

    @property
    def ed25519_pub_b64(self) -> str:
        return b64u_encode(self.ed25519_pub_bytes)

    @property
    def midtrans_snap_api_url(self) -> str:
        if self.midtrans_is_production:
            return "https://app.midtrans.com/snap/v1/transactions"
        return "https://app.sandbox.midtrans.com/snap/v1/transactions"

    @property
    def midtrans_status_api_base(self) -> str:
        if self.midtrans_is_production:
            return "https://api.midtrans.com"
        return "https://api.sandbox.midtrans.com"


def _resolve_dev_keys(data_dir: Path, signing_secret: str) -> tuple[bytes, bytes]:
    """Kunci deterministik pengembangan atau muat dari file lokal aman di data_dir."""
    key_file = data_dir / ".dev_keys.json"
    if key_file.exists():
        import json
        raw = json.loads(key_file.read_text(encoding="utf-8"))
        return b64u_decode(raw["kek_b64"]), b64u_decode(raw["ed25519_seed_b64"])

    # Bangkitkan dari seed dev deterministik hanya jika mode development
    kek = hashlib.sha256(f"dev-kek:{signing_secret}".encode("utf-8")).digest()
    ed_priv = ed25519.Ed25519PrivateKey.generate()
    ed_seed = ed_priv.private_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PrivateFormat.Raw,
        encryption_algorithm=serialization.NoEncryption(),
    )
    data_dir.mkdir(parents=True, exist_ok=True)
    import json
    key_file.write_text(
        json.dumps({"kek_b64": b64u_encode(kek), "ed25519_seed_b64": b64u_encode(ed_seed)}),
        encoding="utf-8",
    )
    return kek, ed_seed


def load_settings() -> Settings:
    pkg_root = Path(__file__).resolve().parent.parent
    data_dir = Path(os.getenv("MAKTABAH_DATA_DIR", str(pkg_root / "data")))
    storage_dir = Path(os.getenv("MAKTABAH_STORAGE_DIR", str(pkg_root / "storage")))
    env = os.getenv("MAKTABAH_ENV", "production").strip().lower()
    signing_secret = os.getenv(
        "MAKTABAH_SIGNING_SECRET",
        "dev-insecure-maktabah-secret-change-in-prod",
    )
    admin_token = os.getenv("MAKTABAH_ADMIN_TOKEN", "dev-admin-token-change-in-prod").strip()
    mail_provider = os.getenv("MAIL_PROVIDER", "console").strip().lower()
    midtrans_server_key = os.getenv("MIDTRANS_SERVER_KEY", "").strip()
    webhook_key_list: list[str] = []
    if midtrans_server_key:
        webhook_key_list.append(midtrans_server_key)
    for raw_wk in (
        os.getenv("MIDTRANS_WEBHOOK_SERVER_KEY", ""),
        os.getenv("MIDTRANS_WEBHOOK_SIGNING_KEYS", ""),
    ):
        for part in raw_wk.split(","):
            clean_part = part.strip()
            if clean_part and clean_part not in webhook_key_list:
                webhook_key_list.append(clean_part)
    midtrans_webhook_keys = tuple(webhook_key_list)

    if env == "production":
        bad: list[str] = []
        if signing_secret == "dev-insecure-maktabah-secret-change-in-prod" or len(signing_secret) < 32:
            bad.append("MAKTABAH_SIGNING_SECRET")
        if admin_token == "dev-admin-token-change-in-prod" or len(admin_token) < 32:
            bad.append("MAKTABAH_ADMIN_TOKEN")
        if not midtrans_server_key and os.getenv("MAKTABAH_ALLOW_NO_MIDTRANS", "0") != "1":
            bad.append("MIDTRANS_SERVER_KEY")
        if mail_provider == "console" and os.getenv("MAKTABAH_ALLOW_CONSOLE_MAIL", "0") != "1":
            bad.append("MAIL_PROVIDER")
        if bad:
            raise RuntimeError("Konfigurasi produksi tidak aman (fail-closed): " + ", ".join(bad))

    kek_raw = os.getenv("MAKTABAH_KEK_B64", "").strip()
    ed_raw = os.getenv("MAKTABAH_ED25519_PRIVATE_KEY_B64", "").strip()
    if kek_raw and ed_raw:
        kek = b64u_decode(kek_raw)
        ed_seed = b64u_decode(ed_raw)
    else:
        if env == "production":
            raise RuntimeError("MAKTABAH_KEK_B64 dan MAKTABAH_ED25519_PRIVATE_KEY_B64 wajib diisi di production.")
        dev_kek, dev_seed = _resolve_dev_keys(data_dir, signing_secret)
        kek = b64u_decode(kek_raw) if kek_raw else dev_kek
        ed_seed = b64u_decode(ed_raw) if ed_raw else dev_seed

    if len(kek) != 32:
        raise RuntimeError("MAKTABAH_KEK_B64 harus tepat 32 byte.")
    if len(ed_seed) != 32:
        raise RuntimeError("MAKTABAH_ED25519_PRIVATE_KEY_B64 harus tepat 32 byte.")

    return Settings(
        env=env,
        base_url=os.getenv("MAKTABAH_BASE_URL", "https://maktabah.openturath.id").rstrip("/"),
        port=int(os.getenv("MAKTABAH_PORT", "8094")),
        data_dir=data_dir,
        storage_dir=storage_dir,
        kek=kek,
        ed25519_priv_seed=ed_seed,
        ed25519_pub_bytes=ed25519_public_from_seed(ed_seed),
        signing_secret=signing_secret,
        admin_token=admin_token,
        storage_backend=os.getenv("MAKTABAH_STORAGE_BACKEND", "local").strip().lower(),
        r2_endpoint_url=os.getenv("R2_ENDPOINT_URL", "").strip(),
        r2_bucket=os.getenv("R2_BUCKET", "ngaji-tahawwulat-vault").strip(),
        r2_access_key_id=os.getenv("R2_ACCESS_KEY_ID", "").strip(),
        r2_secret_access_key=os.getenv("R2_SECRET_ACCESS_KEY", "").strip(),
        default_max_devices=int(os.getenv("MAKTABAH_DEFAULT_MAX_DEVICES", "3")),
        license_grace_days=int(os.getenv("MAKTABAH_LICENSE_GRACE_DAYS", "45")),
        midtrans_is_production=_bool("MIDTRANS_IS_PRODUCTION", False),
        midtrans_server_key=midtrans_server_key,
        midtrans_webhook_keys=midtrans_webhook_keys,
        midtrans_client_key=os.getenv("MIDTRANS_CLIENT_KEY", "").strip(),
        midtrans_webhook_override_url=os.getenv(
            "MIDTRANS_WEBHOOK_OVERRIDE_URL",
            "https://maktabah.openturath.id/api/v1/maktabah/midtrans/webhook",
        ).strip(),
        mail_provider=mail_provider,
        mail_from=os.getenv("MAIL_FROM", "Maktabah Fikih Tahawwulat <maktabah@openturath.id>").strip(),
        resend_api_key=os.getenv("RESEND_API_KEY", "").strip(),
        smtp_host=os.getenv("SMTP_HOST", "").strip(),
        smtp_port=int(os.getenv("SMTP_PORT", "587")),
        smtp_user=os.getenv("SMTP_USER", "").strip(),
        smtp_pass=os.getenv("SMTP_PASS", "").strip(),
        telegram_bot_token=os.getenv("TELEGRAM_BOT_TOKEN", "").strip(),
        telegram_owner_chat_id=os.getenv("TELEGRAM_OWNER_CHAT_ID", "").strip(),
    )
