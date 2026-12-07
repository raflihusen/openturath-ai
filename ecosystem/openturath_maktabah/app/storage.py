"""Storage layer ganda: Local Signed File Serving (dev/self-host) dan Cloudflare R2 Presigned URL."""
from __future__ import annotations

import hashlib
import hmac
import time
from pathlib import Path

import boto3
from botocore.config import Config as BotoConfig

from app.config import Settings


class BookStorage:
    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self._s3 = None
        if settings.storage_backend == "r2" and settings.r2_endpoint_url:
            self._s3 = boto3.client(
                "s3",
                endpoint_url=settings.r2_endpoint_url,
                aws_access_key_id=settings.r2_access_key_id,
                aws_secret_access_key=settings.r2_secret_access_key,
                config=BotoConfig(signature_version="s3v4"),
                region_name="auto",
            )

    def resolve_local_path(self, object_key: str) -> Path:
        clean = object_key.lstrip("/")
        if ".." in Path(clean).parts:
            raise ValueError("Object key tidak valid.")
        target = (self.settings.books_storage_dir / clean).resolve()
        base = self.settings.books_storage_dir.resolve()
        if not target.is_relative_to(base):
            raise ValueError("Object key di luar direktori storage.")
        return target

    def sign_local_download_token(self, object_key: str, email: str, ttl_seconds: int = 900) -> tuple[int, str]:
        exp = int(time.time()) + ttl_seconds
        msg = f"{object_key}|{email.lower()}|{exp}".encode("utf-8")
        sig = hmac.new(self.settings.signing_secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()
        return exp, sig

    def verify_local_download_token(self, object_key: str, email: str, exp: int, sig: str) -> bool:
        if int(time.time()) > exp:
            return False
        msg = f"{object_key}|{email.lower()}|{exp}".encode("utf-8")
        expected = hmac.new(self.settings.signing_secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()
        return hmac.compare_digest(expected, sig)

    def build_download_url(self, object_key: str, email: str, ttl_seconds: int = 900) -> str:
        if self._s3 is not None:
            return self._s3.generate_presigned_url(
                "get_object",
                Params={"Bucket": self.settings.r2_bucket, "Key": object_key},
                ExpiresIn=ttl_seconds,
            )
        exp, sig = self.sign_local_download_token(object_key, email, ttl_seconds)
        from urllib.parse import quote
        return (
            f"{self.settings.base_url}/api/v1/maktabah/files/protected"
            f"?key={quote(object_key)}&email={quote(email.lower())}&exp={exp}&sig={sig}"
        )

    def build_public_url(self, object_key: str) -> str:
        if self._s3 is not None:
            return self._s3.generate_presigned_url(
                "get_object",
                Params={"Bucket": self.settings.r2_bucket, "Key": object_key},
                ExpiresIn=3600,
            )
        from urllib.parse import quote
        return f"{self.settings.base_url}/api/v1/maktabah/files/public?key={quote(object_key)}"
