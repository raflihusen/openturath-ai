"""Kriptografi inti dan format kontainer `.otbook` v1 untuk Ngaji Tahawwulat.

Spesifikasi Biner `.otbook` v1:
  [0..4)    magic = b"OTBK"
  [4..6)    version = uint16 LE (1)
  [6..8)    flags = uint16 LE (bit0=toc, bit1=search_index, bit2=reflow_ast)
  [8..12)   chunk_size = uint32 LE (default 65536)
  [12..20)  original_pdf_size = uint64 LE
  [20..24)  total_pdf_chunks = uint32 LE
  [24..28)  header_json_len = uint32 LE
  [28..28+header_json_len) header_json (UTF-8 non-secret metadata & stream offsets)
  Followed by:
    - pdf_chunks stream: `total_pdf_chunks` blok berurutan, masing-masing:
        nonce(12) + ciphertext(plain_len) + tag(16)
      dengan AAD = f"{book_id}:{book_version}:pdf:{chunk_idx}".encode()
    - toc stream (opsional): nonce(12) + AES-GCM(toc_json_gz) + tag(16)
    - search_index stream (opsional): nonce(12) + AES-GCM(search_json_gz) + tag(16)
    - reflow_ast stream (opsional): nonce(12) + AES-GCM(reflow_json_gz) + tag(16)
"""
from __future__ import annotations

import base64
import gzip
import hashlib
import hmac
import json
import os
import random
import re
import secrets
import struct
from dataclasses import dataclass
from typing import Any

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ed25519, x25519
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

OTBOOK_MAGIC = b"OTBK"
OTBOOK_VERSION = 1
OTBOOK_V2 = 2
SUPPORTED_OTBOOK_VERSIONS = {OTBOOK_VERSION, OTBOOK_V2}
DEFAULT_CHUNK_SIZE = 65536  # 64 KB
GCM_NONCE_LEN = 12
GCM_TAG_LEN = 16
OTBOOK_KDF_SALT = b"otbook-v1"
WRAP_KDF_SALT = b"otbook-wrap-v1"

FLAG_HAS_TOC = 1 << 0
FLAG_HAS_SEARCH = 1 << 1
FLAG_HAS_REFLOW = 1 << 2
FLAG_HAS_SSE = 1 << 3
FLAG_HAS_KWIC = 1 << 4


def _clean_kwic_fragment(text: str) -> str:
    cleaned = re.sub(r"^#{1,6}\s*", "", text)
    cleaned = cleaned.replace("**", "").replace("__", "").replace("`", "")
    return re.sub(r"\s+", " ", cleaned).strip()


def build_kwic_shards_payload(
    *,
    cek: bytes,
    book_id: str,
    book_version: int,
    search_pages: list[dict[str, Any]],
) -> dict[str, Any]:
    """Menyusun fragmen konteks Syamilah terfragmentasi & teracak per halaman
    tanpa naskah Word berurutan ataupun metadata paragraf."""
    seed_bytes = hashlib.sha256(
        derive_stream_key(cek, book_id, book_version, "kwic-shuffle")
    ).digest()
    rng = random.Random(int.from_bytes(seed_bytes[:8], "big"))

    page_shards: list[list[str]] = []
    for row in search_pages:
        body = _clean_kwic_fragment(str(row.get("display_text") or ""))
        words = body.split()
        if not words:
            page_shards.append([])
            continue
        shards: list[str] = []
        # Iris menjadi potongan 30 kata berjeda 14 kata (16 kata tumpang tindih anti potong frasa panjang),
        # lalu acak urutannya agar tidak dapat dirangkai ulang menjadi naskah Word utuh.
        step = 14
        window = 30
        for start in range(0, len(words), step):
            seg = " ".join(words[start : min(len(words), start + window)]).strip()
            if seg:
                shards.append(seg)
            if start + window >= len(words):
                break
        if len(shards) > 1:
            rng.shuffle(shards)
        page_shards.append(shards)

    return {"v": 1, "pages": page_shards}


def hmac_sse_token(sse_key: bytes, normalized_token: str) -> str:
    """Meng-HMAC-kan 1 kata Arab ternormalisasi menjadi tag buta 8-byte (Zero-Word-On-Client)."""
    digest = hmac.new(sse_key, normalized_token.encode("utf-8"), hashlib.sha256).digest()
    return b64u_encode(digest[:8])


def encrypt_stream_payload(
    *,
    cek: bytes,
    book_id: str,
    book_version: int,
    stream_name: str,
    payload: Any,
) -> bytes:
    """Mengompres & mengenkripsi payload JSON stream menggunakan kunci turunan HKDF + AES-GCM."""
    stream_key = derive_stream_key(cek, book_id, book_version, stream_name)
    gz = gzip.compress(
        json.dumps(payload, separators=(",", ":"), ensure_ascii=False).encode("utf-8"),
        compresslevel=6,
    )
    return encrypt_blob(stream_key, gz, f"{book_id}:{book_version}:{stream_name}".encode("utf-8"))


def build_sse_payload(
    *,
    cek: bytes,
    book_id: str,
    book_version: int,
    search_pages: list[dict[str, Any]],
    toc_entries: list[dict[str, Any]],
    include_stems: bool = False,
) -> dict[str, Any]:
    """Menyusun indeks pencarian terbutakan v3 (kata-per-kata eksak untuk Frasa Persis Syamilah)."""
    from app.arabic_text import arabic_light_stem

    sse_key = derive_stream_key(cek, book_id, book_version, "sse_token")
    sorted_toc = sorted(toc_entries, key=lambda e: int(e.get("pdf_page", 1)))

    def _chapter_id_for_pdf_page(pdf_pg: int) -> int:
        best_id = 0
        for e in sorted_toc:
            if int(e.get("pdf_page", 1)) <= pdf_pg:
                best_id = int(e.get("id", 0))
            else:
                break
        return best_id

    pages_meta: list[list[int]] = []
    tokens_map: dict[str, list[int]] = {}
    stems_map: dict[str, list[int]] = {}
    for row in search_pages:
        pdf_pg = int(row.get("pdf_page", 1))
        printed_pg = int(row.get("printed_page", pdf_pg))
        chap_id = _chapter_id_for_pdf_page(pdf_pg)
        row_idx = len(pages_meta)
        pages_meta.append([pdf_pg, printed_pg, chap_id])

        norm_text = str(row.get("norm_text") or "")
        seen_tags: set[str] = set()
        seen_stems: set[str] = set()
        for tok in norm_text.split():
            if len(tok) < 2:
                continue
            tag = hmac_sse_token(sse_key, tok)
            if tag not in seen_tags:
                seen_tags.add(tag)
                tokens_map.setdefault(tag, []).append(row_idx)
            if include_stems:
                stem = arabic_light_stem(tok)
                if stem and len(stem) >= 2:
                    stag = hmac_sse_token(sse_key, f"s|{stem}")
                    if stag not in seen_stems:
                        seen_stems.add(stag)
                        stems_map.setdefault(stag, []).append(row_idx)

    out: dict[str, Any] = {
        "v": 3,
        "pages": pages_meta,
        "tokens": tokens_map,
    }
    if include_stems:
        out["stems"] = stems_map
    return out


def b64u_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode("ascii").rstrip("=")


def b64u_decode(text: str) -> bytes:
    pad = "=" * ((4 - len(text) % 4) % 4)
    return base64.urlsafe_b64decode(text + pad)


def derive_stream_key(cek: bytes, book_id: str, book_version: int, stream_name: str) -> bytes:
    if len(cek) != 32:
        raise ValueError("CEK harus 32 byte (AES-256).")
    info = f"{book_id}:{book_version}:{stream_name}".encode("utf-8")
    return HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=OTBOOK_KDF_SALT,
        info=info,
    ).derive(cek)


def encrypt_blob(key: bytes, plaintext: bytes, aad: bytes) -> bytes:
    nonce = secrets.token_bytes(GCM_NONCE_LEN)
    ct_and_tag = AESGCM(key).encrypt(nonce, plaintext, aad)
    return nonce + ct_and_tag


def decrypt_blob(key: bytes, blob: bytes, aad: bytes) -> bytes:
    if len(blob) < GCM_NONCE_LEN + GCM_TAG_LEN:
        raise ValueError("Blob terenkripsi korup atau terpotong.")
    nonce = blob[:GCM_NONCE_LEN]
    ct_and_tag = blob[GCM_NONCE_LEN:]
    return AESGCM(key).decrypt(nonce, ct_and_tag, aad)


def encrypt_kek_secret(kek: bytes, cek: bytes, book_id: str, book_version: int) -> str:
    """Membungkus CEK kitab memakai KEK server sebelum disimpan di SQLite."""
    aad = f"kek:{book_id}:{book_version}".encode("utf-8")
    return b64u_encode(encrypt_blob(kek, cek, aad))


def decrypt_kek_secret(kek: bytes, wrapped_b64: str, book_id: str, book_version: int) -> bytes:
    aad = f"kek:{book_id}:{book_version}".encode("utf-8")
    return decrypt_blob(kek, b64u_decode(wrapped_b64), aad)


def wrap_cek_for_device(
    cek: bytes,
    device_pub_key_b64: str,
    user_id: str,
    device_hash: str,
    book_id: str,
    book_version: int,
    license_id: str,
) -> tuple[str, str, str]:
    """Membungkus CEK khusus untuk kunci publik X25519 milik satu perangkat."""
    device_pub_bytes = b64u_decode(device_pub_key_b64)
    device_pub = x25519.X25519PublicKey.from_public_bytes(device_pub_bytes)
    eph_priv = x25519.X25519PrivateKey.generate()
    eph_pub_bytes = eph_priv.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    shared_secret = eph_priv.exchange(device_pub)
    info = f"{user_id}:{device_hash}:{book_id}:{book_version}".encode("utf-8")
    wrap_key = HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=WRAP_KDF_SALT,
        info=info,
    ).derive(shared_secret)
    nonce = secrets.token_bytes(GCM_NONCE_LEN)
    aad = license_id.encode("utf-8")
    wrapped = AESGCM(wrap_key).encrypt(nonce, cek, aad)
    return b64u_encode(eph_pub_bytes), b64u_encode(nonce), b64u_encode(wrapped)


def unwrap_cek_on_device(
    device_priv_bytes: bytes,
    eph_pub_b64: str,
    wrap_nonce_b64: str,
    wrapped_cek_b64: str,
    user_id: str,
    device_hash: str,
    book_id: str,
    book_version: int,
    license_id: str,
) -> bytes:
    """Dekripsi CEK di sisi perangkat (dipakai untuk uji roundtrip & verifikasi)."""
    device_priv = x25519.X25519PrivateKey.from_private_bytes(device_priv_bytes)
    eph_pub = x25519.X25519PublicKey.from_public_bytes(b64u_decode(eph_pub_b64))
    shared_secret = device_priv.exchange(eph_pub)
    info = f"{user_id}:{device_hash}:{book_id}:{book_version}".encode("utf-8")
    wrap_key = HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=WRAP_KDF_SALT,
        info=info,
    ).derive(shared_secret)
    return AESGCM(wrap_key).decrypt(
        b64u_decode(wrap_nonce_b64),
        b64u_decode(wrapped_cek_b64),
        license_id.encode("utf-8"),
    )


def canonical_json_bytes(payload: dict[str, Any]) -> bytes:
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def sign_license_payload(ed25519_priv_seed: bytes, payload: dict[str, Any]) -> str:
    priv = ed25519.Ed25519PrivateKey.from_private_bytes(ed25519_priv_seed)
    sig = priv.sign(canonical_json_bytes(payload))
    return b64u_encode(sig)


def verify_license_signature(ed25519_pub_bytes: bytes, payload: dict[str, Any], signature_b64: str) -> bool:
    pub = ed25519.Ed25519PublicKey.from_public_bytes(ed25519_pub_bytes)
    try:
        pub.verify(b64u_decode(signature_b64), canonical_json_bytes(payload))
        return True
    except Exception:
        return False


def ed25519_public_from_seed(seed: bytes) -> bytes:
    priv = ed25519.Ed25519PrivateKey.from_private_bytes(seed)
    return priv.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )


@dataclass
class OtbookPackageResult:
    otbook_bytes: bytes
    sha256_hex: str
    file_size: int
    original_pdf_size: int
    total_chunks: int


def build_otbook_container(
    *,
    book_id: str,
    book_version: int,
    cek: bytes,
    pdf_bytes: bytes,
    page_count: int,
    printed_page_offset: int = 0,
    toc_entries: list[dict[str, Any]] | None = None,
    search_pages: list[dict[str, Any]] | None = None,
    reflow_payload: dict[str, Any] | None = None,
    sse_payload: dict[str, Any] | None = None,
    kwic_payload: dict[str, Any] | None = None,
    container_version: int = OTBOOK_VERSION,
    chunk_size: int = DEFAULT_CHUNK_SIZE,
) -> OtbookPackageResult:
    """Mengemas PDF + TOC + indeks FTS5 + Reflow AST menjadi kontainer `.otbook` v1."""
    if len(cek) != 32:
        raise ValueError("CEK harus 32 byte.")
    if not pdf_bytes:
        raise ValueError("PDF kosong.")

    original_pdf_size = len(pdf_bytes)
    total_chunks = (original_pdf_size + chunk_size - 1) // chunk_size

    pdf_key = derive_stream_key(cek, book_id, book_version, "pdf")
    encrypted_chunks: list[bytes] = []
    for idx in range(total_chunks):
        start = idx * chunk_size
        end = min(start + chunk_size, original_pdf_size)
        plain_chunk = pdf_bytes[start:end]
        aad = f"{book_id}:{book_version}:pdf:{idx}".encode("utf-8")
        encrypted_chunks.append(encrypt_blob(pdf_key, plain_chunk, aad))
    pdf_stream_bytes = b"".join(encrypted_chunks)

    flags = 0
    extra_streams: list[tuple[str, bytes]] = []
    stream_meta: dict[str, dict[str, int]] = {}

    if toc_entries is not None:
        flags |= FLAG_HAS_TOC
        toc_key = derive_stream_key(cek, book_id, book_version, "toc")
        toc_gz = gzip.compress(json.dumps(toc_entries, ensure_ascii=False).encode("utf-8"), compresslevel=6)
        toc_blob = encrypt_blob(toc_key, toc_gz, f"{book_id}:{book_version}:toc".encode("utf-8"))
        extra_streams.append(("toc", toc_blob))

    if search_pages is not None:
        flags |= FLAG_HAS_SEARCH
        search_key = derive_stream_key(cek, book_id, book_version, "search")
        search_gz = gzip.compress(json.dumps(search_pages, ensure_ascii=False).encode("utf-8"), compresslevel=6)
        search_blob = encrypt_blob(search_key, search_gz, f"{book_id}:{book_version}:search".encode("utf-8"))
        extra_streams.append(("search", search_blob))

    if reflow_payload is not None:
        flags |= FLAG_HAS_REFLOW
        reflow_key = derive_stream_key(cek, book_id, book_version, "reflow")
        reflow_gz = gzip.compress(json.dumps(reflow_payload, ensure_ascii=False).encode("utf-8"), compresslevel=6)
        reflow_blob = encrypt_blob(reflow_key, reflow_gz, f"{book_id}:{book_version}:reflow".encode("utf-8"))
        extra_streams.append(("reflow", reflow_blob))

    if sse_payload is not None:
        flags |= FLAG_HAS_SSE
        sse_blob = encrypt_stream_payload(
            cek=cek,
            book_id=book_id,
            book_version=book_version,
            stream_name="sse",
            payload=sse_payload,
        )
        extra_streams.append(("sse", sse_blob))

    if kwic_payload is not None:
        flags |= FLAG_HAS_KWIC
        kwic_blob = encrypt_stream_payload(
            cek=cek,
            book_id=book_id,
            book_version=book_version,
            stream_name="kwic",
            payload=kwic_payload,
        )
        extra_streams.append(("kwic", kwic_blob))

    # Iterasi 2 langkah agar offset absolut di header_json persis akurat
    stream_meta["pdf"] = {"offset": 0, "length": len(pdf_stream_bytes)}
    cursor = len(pdf_stream_bytes)
    for name, blob in extra_streams:
        stream_meta[name] = {"offset": cursor, "length": len(blob)}
        cursor += len(blob)

    def _make_header(base_offset: int) -> bytes:
        adjusted = {
            name: {"offset": base_offset + info["offset"], "length": info["length"]}
            for name, info in stream_meta.items()
        }
        payload = {
            "format": "otbook",
            "version": container_version,
            "book_id": book_id,
            "book_version": book_version,
            "page_count": page_count,
            "printed_page_offset": printed_page_offset,
            "chunk_size": chunk_size,
            "chunk_overhead": GCM_NONCE_LEN + GCM_TAG_LEN,
            "original_pdf_size": original_pdf_size,
            "total_pdf_chunks": total_chunks,
            "streams": adjusted,
        }
        return json.dumps(payload, separators=(",", ":"), ensure_ascii=False).encode("utf-8")

    # Hitung panjang header dengan dummy offset dulu lalu sesuaikan jika jumlah digit berubah
    fixed_prefix_len = 28
    dummy_header = _make_header(100000)
    real_base = fixed_prefix_len + len(dummy_header)
    header_bytes = _make_header(real_base)
    while fixed_prefix_len + len(header_bytes) != real_base:
        real_base = fixed_prefix_len + len(header_bytes)
        header_bytes = _make_header(real_base)

    prefix = struct.pack(
        "<4sHHIQII",
        OTBOOK_MAGIC,
        container_version,
        flags,
        chunk_size,
        original_pdf_size,
        total_chunks,
        len(header_bytes),
    )
    assert len(prefix) == 28

    out = bytearray()
    out.extend(prefix)
    out.extend(header_bytes)
    out.extend(pdf_stream_bytes)
    for _, blob in extra_streams:
        out.extend(blob)

    raw_bytes = bytes(out)
    return OtbookPackageResult(
        otbook_bytes=raw_bytes,
        sha256_hex=hashlib.sha256(raw_bytes).hexdigest(),
        file_size=len(raw_bytes),
        original_pdf_size=original_pdf_size,
        total_chunks=total_chunks,
    )


class OtbookReader:
    """Pembaca random-access & verifikator kontainer `.otbook` v1."""

    def __init__(self, otbook_bytes: bytes, cek: bytes) -> None:
        if len(otbook_bytes) < 28 or otbook_bytes[:4] != OTBOOK_MAGIC:
            raise ValueError("Bukan berkas .otbook yang valid.")
        magic, version, flags, chunk_size, orig_size, total_chunks, header_len = struct.unpack(
            "<4sHHIQII", otbook_bytes[:28]
        )
        if version not in SUPPORTED_OTBOOK_VERSIONS:
            raise ValueError(f"Versi .otbook tidak didukung: {version}")
        self.data = otbook_bytes
        self.cek = cek
        self.flags = flags
        self.chunk_size = chunk_size
        self.original_pdf_size = orig_size
        self.total_chunks = total_chunks
        self.header = json.loads(otbook_bytes[28 : 28 + header_len].decode("utf-8"))
        self.book_id = str(self.header["book_id"])
        self.book_version = int(self.header["book_version"])

    def read_pdf_chunk(self, chunk_idx: int) -> bytes:
        if chunk_idx < 0 or chunk_idx >= self.total_chunks:
            raise IndexError("Indeks chunk di luar batas.")
        pdf_meta = self.header["streams"]["pdf"]
        overhead = int(self.header["chunk_overhead"])
        full_enc_chunk = self.chunk_size + overhead
        start = int(pdf_meta["offset"]) + chunk_idx * full_enc_chunk
        if chunk_idx < self.total_chunks - 1:
            end = start + full_enc_chunk
        else:
            last_plain_len = self.original_pdf_size - chunk_idx * self.chunk_size
            end = start + last_plain_len + overhead
        pdf_key = derive_stream_key(self.cek, self.book_id, self.book_version, "pdf")
        aad = f"{self.book_id}:{self.book_version}:pdf:{chunk_idx}".encode("utf-8")
        return decrypt_blob(pdf_key, self.data[start:end], aad)

    def read_all_pdf_bytes(self) -> bytes:
        return b"".join(self.read_pdf_chunk(i) for i in range(self.total_chunks))

    def read_stream_json(self, stream_name: str) -> Any:
        meta = self.header["streams"].get(stream_name)
        if not meta:
            return None
        start = int(meta["offset"])
        end = start + int(meta["length"])
        key = derive_stream_key(self.cek, self.book_id, self.book_version, stream_name)
        aad = f"{self.book_id}:{self.book_version}:{stream_name}".encode("utf-8")
        gz_bytes = decrypt_blob(key, self.data[start:end], aad)
        return json.loads(gzip.decompress(gz_bytes).decode("utf-8"))


_PDF_ID_TRAILER_RE = re.compile(
    rb"/ID\s*\[\s*<([0-9a-fA-F]{32})>\s*<([0-9a-fA-F]{32})>\s*\]"
)


def compute_buyer_forensic_hex32(signing_secret: str, email: str, book_id: str, book_version: int) -> str:
    msg = f"forensic-pdf-v1|{email.strip().lower()}|{book_id}|{book_version}".encode("utf-8")
    return hmac.new(signing_secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()[:32]


def embed_pdf_forensic_id(pdf_bytes: bytes, forensic_hex32: str) -> bytes:
    """Menyematkan sidik jari forensik 32-hex tak kasatmata ke bagian kedua /ID trailer PDF
    tanpa menggeser offset byte tabel xref, sehingga PDF tetap valid namun unik per pembeli.
    """
    tag_bytes = forensic_hex32.lower().encode("ascii")
    if len(tag_bytes) != 32:
        raise ValueError("Forensic tag harus 32 karakter hex.")
    tail_start = max(0, len(pdf_bytes) - 2048)
    tail = pdf_bytes[tail_start:]
    matches = list(_PDF_ID_TRAILER_RE.finditer(tail))
    if matches:
        m = matches[-1]
        s2, e2 = tail_start + m.start(2), tail_start + m.end(2)
        return pdf_bytes[:s2] + tag_bytes + pdf_bytes[e2:]
    marker = f"\n%OTF-{forensic_hex32.lower()}\n".encode("ascii")
    return pdf_bytes + marker


def repackage_forensic_otbook(
    *,
    master_otbook_bytes: bytes,
    master_cek: bytes,
    buyer_cek: bytes,
    forensic_hex32: str,
    fts_pages: list[dict[str, Any]] | None = None,
) -> OtbookPackageResult:
    """Membangun salinan `.otbook` ber-CEK unik dan bertanda forensik tak kasatmata
    untuk satu pembeli sah kitab eksklusif, tanpa menyertakan stream `reflow` atau `stems`.
    """
    reader = OtbookReader(master_otbook_bytes, master_cek)
    raw_pdf = reader.read_all_pdf_bytes()
    forensic_pdf = embed_pdf_forensic_id(raw_pdf, forensic_hex32)
    toc_entries = reader.read_stream_json("toc")
    if not isinstance(toc_entries, list):
        toc_entries = []
    page_count = int(reader.header.get("page_count") or 0)
    printed_offset = int(reader.header.get("printed_page_offset") or 0)
    container_ver = int(reader.header.get("version") or OTBOOK_V2)

    sse_payload = None
    kwic_payload = None
    if fts_pages:
        sse_payload = build_sse_payload(
            cek=buyer_cek,
            book_id=reader.book_id,
            book_version=reader.book_version,
            search_pages=fts_pages,
            toc_entries=toc_entries,
            include_stems=False,
        )
        kwic_payload = build_kwic_shards_payload(
            cek=buyer_cek,
            book_id=reader.book_id,
            book_version=reader.book_version,
            search_pages=fts_pages,
        )
    else:
        orig_kwic = reader.read_stream_json("kwic")
        if isinstance(orig_kwic, dict):
            kwic_payload = orig_kwic

    return build_otbook_container(
        book_id=reader.book_id,
        book_version=reader.book_version,
        cek=buyer_cek,
        pdf_bytes=forensic_pdf,
        page_count=page_count,
        printed_page_offset=printed_offset,
        toc_entries=toc_entries,
        search_pages=None,
        reflow_payload=None,
        sse_payload=sse_payload,
        kwic_payload=kwic_payload,
        container_version=container_ver,
        chunk_size=reader.chunk_size,
    )
