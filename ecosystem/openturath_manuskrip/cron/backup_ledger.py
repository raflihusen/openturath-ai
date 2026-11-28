"""Daily encrypted offsite backup of ONLY manuskrip.db + kuitansi.pdf (NEVER customer manuscript scans)."""
from __future__ import annotations

import argparse
import base64
import hashlib
import logging
import shutil
import sqlite3
import tarfile
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from cryptography.fernet import Fernet

from app.config import Settings, load_settings

logger = logging.getLogger("openturath.manuskrip.backup")


def _derive_fernet_key(raw_secret: str) -> bytes:
    digest = hashlib.sha256(raw_secret.encode("utf-8")).digest()
    return base64.urlsafe_b64encode(digest)


def create_encrypted_ledger_backup(
    settings: Settings | None = None,
    dest_dir: Path | None = None,
) -> dict[str, Any]:
    """Snapshot SQLite WAL safely + collect ONLY kuitansi.pdf files, then encrypt with Fernet (AES-128-CBC+HMAC)."""
    cfg = settings or load_settings()
    secret = cfg.backup_encryption_key or cfg.signing_secret
    if not secret:
        raise RuntimeError("BACKUP_ENCRYPTION_KEY wajib diisi.")

    out_dir = dest_dir or (cfg.data_dir / "backups")
    out_dir.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    included_files: list[str] = []

    with tempfile.TemporaryDirectory(prefix="otm_backup_") as tmp:
        tmp_path = Path(tmp)
        tar_path = tmp_path / f"manuskrip_ledger_{stamp}.tar.gz"

        # Online consistent SQLite backup snapshot
        snap_db = tmp_path / "manuskrip.db"
        if cfg.db_path.exists():
            src_conn = sqlite3.connect(str(cfg.db_path))
            dst_conn = sqlite3.connect(str(snap_db))
            try:
                src_conn.backup(dst_conn)
            finally:
                dst_conn.close()
                src_conn.close()

        with tarfile.open(tar_path, "w:gz") as tar:
            if snap_db.exists():
                tar.add(snap_db, arcname="manuskrip.db")
                included_files.append("manuskrip.db")

            # STRICTLY include ONLY kuitansi.pdf — NEVER full_in, trial_in, pages, or ZIP!
            if cfg.orders_dir.exists():
                for receipt in sorted(cfg.orders_dir.glob("*/final/kuitansi.pdf")):
                    rel = receipt.relative_to(cfg.orders_dir)
                    tar.add(receipt, arcname=f"receipts/{rel.parts[0]}_kuitansi.pdf")
                    included_files.append(f"receipts/{rel.parts[0]}_kuitansi.pdf")

        fernet = Fernet(_derive_fernet_key(secret))
        encrypted_bytes = fernet.encrypt(tar_path.read_bytes())
        enc_path = out_dir / f"manuskrip_ledger_{stamp}.tar.gz.enc"
        enc_path.write_bytes(encrypted_bytes)

    return {
        "backup_path": str(enc_path),
        "bytes": enc_path.stat().st_size,
        "included_files": included_files,
    }


def decrypt_ledger_backup(enc_path: Path, secret: str, extract_to: Path) -> list[str]:
    """Helper to verify backup integrity and restore ledger + receipts."""
    fernet = Fernet(_derive_fernet_key(secret))
    raw_tar = fernet.decrypt(enc_path.read_bytes())
    extract_to.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".tar.gz", delete=False) as tf:
        tf.write(raw_tar)
        tmp_tar = Path(tf.name)
    try:
        with tarfile.open(tmp_tar, "r:gz") as tar:
            names = tar.getnames()
            tar.extractall(path=extract_to, filter="data")
            return names
    finally:
        tmp_tar.unlink(missing_ok=True)


def main() -> None:
    parser = argparse.ArgumentParser(description="Encrypted ledger + kuitansi backup (zero customer scans)")
    parser.add_argument("--dest", type=Path, default=None)
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    res = create_encrypted_ledger_backup(dest_dir=args.dest)
    logger.info("Encrypted backup created: %s (%d files)", res["backup_path"], len(res["included_files"]))


if __name__ == "__main__":
    main()
