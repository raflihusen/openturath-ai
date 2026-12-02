"""Generator kunci produksi untuk Ngaji Tahawwulat (.env & --dart-define)."""
from __future__ import annotations

import secrets
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519

from app.otbook_crypto import b64u_encode


def main() -> None:
    kek = secrets.token_bytes(32)
    ed_priv = ed25519.Ed25519PrivateKey.generate()
    ed_seed = ed_priv.private_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PrivateFormat.Raw,
        encryption_algorithm=serialization.NoEncryption(),
    )
    ed_pub = ed_priv.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    signing_secret = secrets.token_urlsafe(48)
    admin_token = secrets.token_urlsafe(32)

    print("# === Tambahkan ke /opt/openturath_maktabah/.env (RAHASIA SERVER) ===")
    print(f"MAKTABAH_KEK_B64={b64u_encode(kek)}")
    print(f"MAKTABAH_ED25519_PRIVATE_KEY_B64={b64u_encode(ed_seed)}")
    print(f"MAKTABAH_SIGNING_SECRET={signing_secret}")
    print(f"MAKTABAH_ADMIN_TOKEN={admin_token}")
    print()
    print("# === Tambahkan ke flutter build --dart-define (PUBLIK KLIEN) ===")
    print(f"--dart-define=MAKTABAH_ED25519_PUB_B64={b64u_encode(ed_pub)}")


if __name__ == "__main__":
    main()
