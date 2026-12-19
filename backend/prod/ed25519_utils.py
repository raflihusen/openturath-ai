"""Ed25519 signing and verification utilities for OTA manifests & Dynamic Config Bundles.

Closes SEC-07 (tamper-proof update manifests) and secures Server-Driven Dynamic Config
without relying solely on TLS trust.
"""
from __future__ import annotations

import base64
import json
import os
from typing import Any

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)

DEFAULT_PRIVATE_KEY_PATH = os.environ.get(
    "OT_ED25519_PRIVATE_KEY_PATH",
    "/home/ubuntu/openturath-backend/secrets/ed25519_private.pem",
)
DEFAULT_PUBLIC_KEY_B64_PATH = os.environ.get(
    "OT_ED25519_PUBLIC_KEY_PATH",
    "/home/ubuntu/openturath-backend/secrets/ed25519_public.b64",
)


def canonical_json_bytes(payload: Any) -> bytes:
    """Deterministic UTF-8 JSON encoding matching Dart's canonical signer check."""
    return json.dumps(
        payload,
        ensure_ascii=False,
        separators=(",", ":"),
        sort_keys=True,
    ).encode("utf-8")


def generate_keypair_bytes() -> tuple[bytes, str]:
    """Returns (private_pem_bytes, raw_32byte_public_key_base64)."""
    priv = Ed25519PrivateKey.generate()
    priv_pem = priv.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )
    pub_raw = priv.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    return priv_pem, base64.b64encode(pub_raw).decode("ascii")


def load_or_create_signing_key(
    private_key_path: str | None = None,
    public_key_b64_path: str | None = None,
) -> tuple[Ed25519PrivateKey, str] | tuple[None, str | None]:
    """Loads Ed25519 private key from env or PEM file; creates once if secrets dir exists."""
    private_key_path = private_key_path or os.environ.get(
        "OT_ED25519_PRIVATE_KEY_PATH", DEFAULT_PRIVATE_KEY_PATH
    )
    public_key_b64_path = public_key_b64_path or os.environ.get(
        "OT_ED25519_PUBLIC_KEY_PATH", DEFAULT_PUBLIC_KEY_B64_PATH
    )
    env_priv_b64 = os.environ.get("OT_ED25519_PRIVATE_KEY_B64", "").strip()
    if env_priv_b64:
        raw = base64.b64decode(env_priv_b64)
        priv = Ed25519PrivateKey.from_private_bytes(raw)
        pub_b64 = base64.b64encode(
            priv.public_key().public_bytes(
                encoding=serialization.Encoding.Raw,
                format=serialization.PublicFormat.Raw,
            )
        ).decode("ascii")
        return priv, pub_b64

    if os.path.exists(private_key_path):
        with open(private_key_path, "rb") as f:
            priv = serialization.load_pem_private_key(f.read(), password=None)
        if not isinstance(priv, Ed25519PrivateKey):
            raise ValueError("Private key is not Ed25519")
        pub_b64 = base64.b64encode(
            priv.public_key().public_bytes(
                encoding=serialization.Encoding.Raw,
                format=serialization.PublicFormat.Raw,
            )
        ).decode("ascii")
        return priv, pub_b64

    if os.environ.get("OT_ENV", "").strip().lower() in ("prod", "production"):
        # Fail closed in production instead of silently rotating keys and breaking pinned clients.
        return None, None

    parent = os.path.dirname(private_key_path)
    if parent and os.path.isdir(parent):
        priv_pem, pub_b64 = generate_keypair_bytes()
        with open(private_key_path, "wb") as f:
            f.write(priv_pem)
        os.chmod(private_key_path, 0o600)
        if public_key_b64_path:
            with open(public_key_b64_path, "w", encoding="utf-8") as f:
                f.write(pub_b64 + "\n")
            os.chmod(public_key_b64_path, 0o644)
        priv = serialization.load_pem_private_key(priv_pem, password=None)
        return priv, pub_b64  # type: ignore[return-value]

    return None, None


def sign_payload_envelope(payload: dict[str, Any], private_key: Ed25519PrivateKey) -> dict[str, Any]:
    """Attaches a deterministic Ed25519 `signature` over payload (excluding `signature`/`key_id`)."""
    unsigned = {k: v for k, v in payload.items() if k not in ("signature", "key_id")}
    sig = private_key.sign(canonical_json_bytes(unsigned))
    pub_b64 = base64.b64encode(
        private_key.public_key().public_bytes(
            encoding=serialization.Encoding.Raw,
            format=serialization.PublicFormat.Raw,
        )
    ).decode("ascii")
    out = dict(unsigned)
    out["key_id"] = pub_b64[:12]
    out["signature"] = base64.b64encode(sig).decode("ascii")
    return out


def verify_payload_envelope(payload: dict[str, Any], public_key_b64: str) -> bool:
    sig_b64 = str(payload.get("signature") or "").strip()
    if not sig_b64 or not public_key_b64:
        return False
    try:
        pub = Ed25519PublicKey.from_public_bytes(base64.b64decode(public_key_b64))
        sig = base64.b64decode(sig_b64)
        unsigned = {k: v for k, v in payload.items() if k not in ("signature", "key_id")}
        pub.verify(sig, canonical_json_bytes(unsigned))
        return True
    except (InvalidSignature, ValueError, Exception):
        return False
