"""Skema & akses SQLite WAL untuk Ngaji Tahawwulat."""
from __future__ import annotations

import hashlib
import hmac
import json
import sqlite3
import time
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterator


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


SCHEMA_SQL = """
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;
PRAGMA synchronous = NORMAL;

CREATE TABLE IF NOT EXISTS users (
    email TEXT PRIMARY KEY,
    name TEXT NOT NULL DEFAULT '',
    role TEXT NOT NULL DEFAULT 'reader',
    is_vip INTEGER NOT NULL DEFAULT 0,
    max_devices INTEGER NOT NULL DEFAULT 3,
    password_hash TEXT NOT NULL DEFAULT '',
    token_version INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS otp_challenges (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    email TEXT NOT NULL,
    code_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TEXT NOT NULL,
    consumed_at TEXT,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS books (
    book_id TEXT PRIMARY KEY,
    book_version INTEGER NOT NULL DEFAULT 1,
    series_id TEXT NOT NULL DEFAULT 'fikih_tahawwulat',
    series_title_id TEXT NOT NULL DEFAULT 'Seri Fikih Tahawwulat',
    series_title_ar TEXT NOT NULL DEFAULT 'سلسلة فقه التحولات',
    title_ar TEXT NOT NULL,
    title_id TEXT NOT NULL,
    title_en TEXT NOT NULL DEFAULT '',
    author_ar TEXT NOT NULL,
    author_id TEXT NOT NULL DEFAULT '',
    editor_ar TEXT NOT NULL DEFAULT '',
    publisher_ar TEXT NOT NULL DEFAULT '',
    language TEXT NOT NULL DEFAULT 'ar',
    synopsis_ar TEXT NOT NULL DEFAULT '',
    synopsis_id TEXT NOT NULL DEFAULT '',
    page_count INTEGER NOT NULL DEFAULT 0,
    printed_page_offset INTEGER NOT NULL DEFAULT 0,
    sample_pages INTEGER NOT NULL DEFAULT 30,
    dimensions_cm TEXT NOT NULL DEFAULT '17 × 24 cm',
    lessons_count INTEGER NOT NULL DEFAULT 0,
    footnotes_count INTEGER NOT NULL DEFAULT 0,
    toc_count INTEGER NOT NULL DEFAULT 0,
    has_reflow INTEGER NOT NULL DEFAULT 0,
    is_free INTEGER NOT NULL DEFAULT 0,
    is_published INTEGER NOT NULL DEFAULT 1,
    price_idr INTEGER NOT NULL DEFAULT 0,
    regular_price_idr INTEGER NOT NULL DEFAULT 0,
    price_usd REAL NOT NULL DEFAULT 0,
    otbook_object_key TEXT NOT NULL DEFAULT '',
    otbook_size INTEGER NOT NULL DEFAULT 0,
    otbook_sha256 TEXT NOT NULL DEFAULT '',
    sample_object_key TEXT NOT NULL DEFAULT '',
    cover_object_key TEXT NOT NULL DEFAULT '',
    wrapped_cek_b64 TEXT NOT NULL DEFAULT '',
    sort_order INTEGER NOT NULL DEFAULT 100,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS bundles (
    bundle_id TEXT PRIMARY KEY,
    title_id TEXT NOT NULL,
    title_ar TEXT NOT NULL DEFAULT '',
    title_en TEXT NOT NULL DEFAULT '',
    description_id TEXT NOT NULL DEFAULT '',
    book_ids_json TEXT NOT NULL,
    price_idr INTEGER NOT NULL,
    regular_price_idr INTEGER NOT NULL DEFAULT 0,
    is_active INTEGER NOT NULL DEFAULT 1,
    sort_order INTEGER NOT NULL DEFAULT 10,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS entitlements (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_email TEXT NOT NULL,
    book_id TEXT NOT NULL,
    source TEXT NOT NULL,
    source_ref TEXT NOT NULL DEFAULT '',
    granted_at TEXT NOT NULL,
    expires_at TEXT,
    status TEXT NOT NULL DEFAULT 'active',
    UNIQUE(user_email, book_id)
);

CREATE TABLE IF NOT EXISTS devices (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_email TEXT NOT NULL,
    device_hash TEXT NOT NULL,
    device_pub_key TEXT NOT NULL,
    brand TEXT NOT NULL DEFAULT '',
    model TEXT NOT NULL DEFAULT '',
    platform TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'active',
    first_seen_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL,
    revoked_at TEXT,
    UNIQUE(user_email, device_hash)
);

CREATE TABLE IF NOT EXISTS redeem_codes (
    code TEXT PRIMARY KEY,
    target_type TEXT NOT NULL, -- 'book' | 'bundle' | 'all_books'
    target_id TEXT NOT NULL,
    max_uses INTEGER NOT NULL DEFAULT 1,
    used_count INTEGER NOT NULL DEFAULT 0,
    note TEXT NOT NULL DEFAULT '',
    is_active INTEGER NOT NULL DEFAULT 1,
    expires_at TEXT,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS redeem_redemptions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    code TEXT NOT NULL,
    user_email TEXT NOT NULL,
    device_hash TEXT NOT NULL DEFAULT '',
    redeemed_at TEXT NOT NULL,
    UNIQUE(code, user_email)
);

CREATE TABLE IF NOT EXISTS orders (
    order_id TEXT PRIMARY KEY,
    midtrans_order_id TEXT UNIQUE NOT NULL,
    user_email TEXT NOT NULL,
    item_type TEXT NOT NULL, -- 'book' | 'bundle'
    item_id TEXT NOT NULL,
    book_ids_snapshot_json TEXT NOT NULL DEFAULT '[]',
    amount_idr INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending', -- 'pending' | 'paid' | 'failed' | 'expired'
    snap_token TEXT NOT NULL DEFAULT '',
    redirect_url TEXT NOT NULL DEFAULT '',
    midtrans_tx_id TEXT UNIQUE,
    created_at TEXT NOT NULL,
    paid_at TEXT
);

CREATE TABLE IF NOT EXISTS user_forensic_editions (
    user_email TEXT NOT NULL,
    book_id TEXT NOT NULL,
    book_version INTEGER NOT NULL,
    forensic_tag TEXT NOT NULL,
    otbook_object_key TEXT NOT NULL,
    otbook_sha256 TEXT NOT NULL,
    otbook_size INTEGER NOT NULL,
    wrapped_cek_b64 TEXT NOT NULL,
    created_at TEXT NOT NULL,
    PRIMARY KEY (user_email, book_id, book_version)
);

CREATE TABLE IF NOT EXISTS license_audit_log (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_email TEXT NOT NULL,
    book_id TEXT NOT NULL,
    device_hash TEXT NOT NULL,
    pub_key_fpr TEXT NOT NULL,
    action TEXT NOT NULL DEFAULT 'issued',
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS reading_sync (
    user_email TEXT NOT NULL,
    book_id TEXT NOT NULL,
    last_pdf_page INTEGER NOT NULL DEFAULT 1,
    last_printed_page INTEGER NOT NULL DEFAULT 1,
    last_scroll_ratio REAL NOT NULL DEFAULT 0.0,
    reader_layout TEXT NOT NULL DEFAULT 'rtlSinglePage',
    zoom_scale REAL NOT NULL DEFAULT 1.0,
    fit_width INTEGER NOT NULL DEFAULT 1,
    is_completed INTEGER NOT NULL DEFAULT 0,
    completed_at TEXT NOT NULL DEFAULT '',
    bookmarks_json TEXT NOT NULL DEFAULT '[]',
    notes_json TEXT NOT NULL DEFAULT '[]',
    updated_at TEXT NOT NULL,
    PRIMARY KEY (user_email, book_id)
);

CREATE TABLE IF NOT EXISTS banners (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    banner_key TEXT UNIQUE NOT NULL,
    badge_ar TEXT NOT NULL DEFAULT '',
    badge_id TEXT NOT NULL DEFAULT '',
    title_ar TEXT NOT NULL DEFAULT '',
    title_id TEXT NOT NULL,
    subtitle_id TEXT NOT NULL DEFAULT '',
    cta_label_id TEXT NOT NULL DEFAULT '',
    action_type TEXT NOT NULL DEFAULT 'open_catalog',
    action_target TEXT NOT NULL DEFAULT '',
    priority INTEGER NOT NULL DEFAULT 10,
    is_active INTEGER NOT NULL DEFAULT 1,
    starts_at TEXT,
    ends_at TEXT,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS preorder_leads (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_email TEXT NOT NULL,
    book_id TEXT NOT NULL,
    full_name TEXT NOT NULL DEFAULT '',
    whatsapp TEXT NOT NULL DEFAULT '',
    city TEXT NOT NULL DEFAULT '',
    quantity INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS deleted_accounts (
    email_hash TEXT PRIMARY KEY,
    deleted_at INTEGER NOT NULL,
    next_token_version INTEGER NOT NULL DEFAULT 2
);

CREATE INDEX IF NOT EXISTS idx_otp_challenges_email_created ON otp_challenges(email, created_at);
CREATE INDEX IF NOT EXISTS idx_license_audit_log_user_created ON license_audit_log(user_email, created_at);
CREATE INDEX IF NOT EXISTS idx_orders_user_email ON orders(user_email);

-- ── PILAR 2: KOMUNITAS & ARTIKEL PENULIS ──
CREATE TABLE IF NOT EXISTS community_posts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    slug TEXT UNIQUE NOT NULL,
    author_email TEXT NOT NULL,
    author_name TEXT NOT NULL DEFAULT '',
    post_type TEXT NOT NULL DEFAULT 'article', -- 'article' | 'note'
    title TEXT NOT NULL DEFAULT '',
    excerpt TEXT NOT NULL DEFAULT '',
    body_md TEXT NOT NULL,
    cover_image_url TEXT NOT NULL DEFAULT '',
    topic TEXT NOT NULL DEFAULT 'Fikih Tahawwulat',
    linked_book_id TEXT NOT NULL DEFAULT '',
    linked_lesson_id TEXT NOT NULL DEFAULT '',
    is_pinned INTEGER NOT NULL DEFAULT 0,
    is_published INTEGER NOT NULL DEFAULT 1,
    likes_count INTEGER NOT NULL DEFAULT 0,
    comments_count INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS community_likes (
    post_id INTEGER NOT NULL,
    user_email TEXT NOT NULL,
    created_at TEXT NOT NULL,
    PRIMARY KEY (post_id, user_email),
    FOREIGN KEY (post_id) REFERENCES community_posts(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS community_bookmarks (
    post_id INTEGER NOT NULL,
    user_email TEXT NOT NULL,
    created_at TEXT NOT NULL,
    PRIMARY KEY (post_id, user_email),
    FOREIGN KEY (post_id) REFERENCES community_posts(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS community_comments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    post_id INTEGER NOT NULL,
    parent_comment_id INTEGER,
    user_email TEXT NOT NULL,
    user_name TEXT NOT NULL DEFAULT '',
    is_author INTEGER NOT NULL DEFAULT 0,
    body TEXT NOT NULL,
    created_at TEXT NOT NULL,
    deleted_at TEXT,
    FOREIGN KEY (post_id) REFERENCES community_posts(id) ON DELETE CASCADE
);

-- ── PILAR 3: MODUL BELAJAR FIKIH TAHAWWULAT (UDEMY-STYLE) ──
CREATE TABLE IF NOT EXISTS courses (
    course_id TEXT PRIMARY KEY,
    order_index INTEGER NOT NULL DEFAULT 1,
    title TEXT NOT NULL,
    title_ar TEXT NOT NULL DEFAULT '',
    subtitle TEXT NOT NULL DEFAULT '',
    description_md TEXT NOT NULL DEFAULT '',
    cover_url TEXT NOT NULL DEFAULT '',
    is_free INTEGER NOT NULL DEFAULT 1,
    price_idr INTEGER NOT NULL DEFAULT 0,
    regular_price_idr INTEGER NOT NULL DEFAULT 0,
    is_published INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS course_sections (
    section_id TEXT PRIMARY KEY,
    course_id TEXT NOT NULL,
    order_index INTEGER NOT NULL DEFAULT 1,
    title TEXT NOT NULL,
    title_ar TEXT NOT NULL DEFAULT '',
    FOREIGN KEY (course_id) REFERENCES courses(course_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS course_lessons (
    lesson_id TEXT PRIMARY KEY,
    section_id TEXT NOT NULL,
    course_id TEXT NOT NULL,
    order_index INTEGER NOT NULL DEFAULT 1,
    title TEXT NOT NULL,
    title_ar TEXT NOT NULL DEFAULT '',
    lesson_type TEXT NOT NULL DEFAULT 'pdf', -- 'pdf' | 'article' | 'audio'
    summary_md TEXT NOT NULL DEFAULT '',
    pdf_object_key TEXT NOT NULL DEFAULT '',
    pdf_url TEXT NOT NULL DEFAULT '',
    pdf_page_count INTEGER NOT NULL DEFAULT 0,
    toc_json TEXT NOT NULL DEFAULT '[]',
    audio_url TEXT NOT NULL DEFAULT '',
    duration_minutes INTEGER NOT NULL DEFAULT 0,
    is_preview INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    FOREIGN KEY (section_id) REFERENCES course_sections(section_id) ON DELETE CASCADE,
    FOREIGN KEY (course_id) REFERENCES courses(course_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS course_lesson_progress (
    user_email TEXT NOT NULL,
    course_id TEXT NOT NULL,
    lesson_id TEXT NOT NULL,
    is_completed INTEGER NOT NULL DEFAULT 0,
    last_pdf_page INTEGER NOT NULL DEFAULT 1,
    updated_at TEXT NOT NULL,
    PRIMARY KEY (user_email, lesson_id)
);

CREATE TABLE IF NOT EXISTS course_enrollments (
    user_email TEXT NOT NULL,
    course_id TEXT NOT NULL,
    source TEXT NOT NULL DEFAULT 'free',
    granted_at TEXT NOT NULL,
    PRIMARY KEY (user_email, course_id)
);

CREATE TABLE IF NOT EXISTS course_lesson_comments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    course_id TEXT NOT NULL,
    lesson_id TEXT NOT NULL,
    parent_comment_id INTEGER,
    user_email TEXT NOT NULL,
    user_name TEXT NOT NULL DEFAULT '',
    is_author INTEGER NOT NULL DEFAULT 0,
    body TEXT NOT NULL,
    created_at TEXT NOT NULL,
    deleted_at TEXT,
    FOREIGN KEY (lesson_id) REFERENCES course_lessons(lesson_id) ON DELETE CASCADE
);
"""


class Database:
    def __init__(self, path: Path) -> None:
        self.path = path
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self._init_schema()

    @contextmanager
    def connect(self) -> Iterator[sqlite3.Connection]:
        conn = sqlite3.connect(str(self.path), timeout=30.0, isolation_level=None)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA foreign_keys = ON;")
        try:
            yield conn
        finally:
            conn.close()

    def _init_schema(self) -> None:
        with self.connect() as conn:
            conn.executescript(SCHEMA_SQL)
            # Migrasi aman kolom baru pada maktabah.db yang sudah ada
            user_cols = {
                str(r["name"])
                for r in conn.execute("PRAGMA table_info(users)").fetchall()
            }
            if "password_hash" not in user_cols:
                conn.execute(
                    "ALTER TABLE users ADD COLUMN password_hash TEXT NOT NULL DEFAULT ''"
                )
            if "token_version" not in user_cols:
                conn.execute(
                    "ALTER TABLE users ADD COLUMN token_version INTEGER NOT NULL DEFAULT 1"
                )
            order_cols = {
                str(r["name"])
                for r in conn.execute("PRAGMA table_info(orders)").fetchall()
            }
            if "book_ids_snapshot_json" not in order_cols:
                conn.execute(
                    "ALTER TABLE orders ADD COLUMN book_ids_snapshot_json TEXT NOT NULL DEFAULT '[]'"
                )
            cols = {
                str(r["name"])
                for r in conn.execute("PRAGMA table_info(books)").fetchall()
            }
            if "audio_tracks_json" not in cols:
                conn.execute(
                    "ALTER TABLE books ADD COLUMN audio_tracks_json TEXT NOT NULL DEFAULT '[]'"
                )
            sync_cols = {
                str(r["name"])
                for r in conn.execute("PRAGMA table_info(reading_sync)").fetchall()
            }
            if "last_scroll_ratio" not in sync_cols:
                conn.execute(
                    "ALTER TABLE reading_sync ADD COLUMN last_scroll_ratio REAL NOT NULL DEFAULT 0.0"
                )
            if "reader_layout" not in sync_cols:
                conn.execute(
                    "ALTER TABLE reading_sync ADD COLUMN reader_layout TEXT NOT NULL DEFAULT 'rtlSinglePage'"
                )
            if "zoom_scale" not in sync_cols:
                conn.execute(
                    "ALTER TABLE reading_sync ADD COLUMN zoom_scale REAL NOT NULL DEFAULT 1.0"
                )
            if "fit_width" not in sync_cols:
                conn.execute(
                    "ALTER TABLE reading_sync ADD COLUMN fit_width INTEGER NOT NULL DEFAULT 1"
                )
            if "is_completed" not in sync_cols:
                conn.execute(
                    "ALTER TABLE reading_sync ADD COLUMN is_completed INTEGER NOT NULL DEFAULT 0"
                )
            if "completed_at" not in sync_cols:
                conn.execute(
                    "ALTER TABLE reading_sync ADD COLUMN completed_at TEXT NOT NULL DEFAULT ''"
                )
            banner_cols = {
                str(r["name"])
                for r in conn.execute("PRAGMA table_info(banners)").fetchall()
            }
            if "image_url" not in banner_cols:
                conn.execute(
                    "ALTER TABLE banners ADD COLUMN image_url TEXT NOT NULL DEFAULT ''"
                )
            if "visual_preset" not in banner_cols:
                conn.execute(
                    "ALTER TABLE banners ADD COLUMN visual_preset TEXT NOT NULL DEFAULT 'book_spotlight'"
                )
            if "accent_book_ids_json" not in banner_cols:
                conn.execute(
                    "ALTER TABLE banners ADD COLUMN accent_book_ids_json TEXT NOT NULL DEFAULT '[]'"
                )
            for col in (
                "badge_en",
                "title_en",
                "subtitle_ar",
                "subtitle_en",
                "cta_label_ar",
                "cta_label_en",
            ):
                if col not in banner_cols:
                    conn.execute(
                        f"ALTER TABLE banners ADD COLUMN {col} TEXT NOT NULL DEFAULT ''"
                    )
            # Naikkan kuota baku akun standar dari 2 -> 3 perangkat
            conn.execute("UPDATE users SET max_devices = 3 WHERE max_devices < 3")

    def ensure_user(
        self,
        email: str,
        name: str = "",
        is_vip: bool = False,
        is_admin: bool = False,
        min_token_version: int = 1,
    ) -> dict[str, Any]:
        clean = email.strip().lower()
        now = utc_now_iso()
        role = "admin" if is_admin else ("vip" if is_vip else "reader")
        vip_flag = 1 if (is_vip or is_admin) else 0
        init_tv = max(1, int(min_token_version))
        with self.connect() as conn:
            conn.execute(
                """
                INSERT INTO users (email, name, role, is_vip, max_devices, token_version, created_at, updated_at)
                VALUES (?, ?, ?, ?, 3, ?, ?, ?)
                ON CONFLICT(email) DO UPDATE SET
                    name = CASE WHEN excluded.name != '' THEN excluded.name ELSE users.name END,
                    role = CASE WHEN excluded.role = 'admin' THEN 'admin' ELSE users.role END,
                    is_vip = CASE WHEN excluded.is_vip = 1 THEN 1 ELSE users.is_vip END,
                    max_devices = CASE WHEN users.max_devices < 3 THEN 3 ELSE users.max_devices END,
                    token_version = CASE WHEN users.token_version < excluded.token_version THEN excluded.token_version ELSE users.token_version END,
                    updated_at = excluded.updated_at
                """,
                (clean, name.strip() or clean.split("@")[0], role, vip_flag, init_tv, now, now),
            )
            row = conn.execute("SELECT * FROM users WHERE email = ?", (clean,)).fetchone()
            return dict(row)

    @staticmethod
    def _email_hmac(email: str, signing_secret: str = "") -> str:
        clean = email.strip().lower().encode("utf-8")
        if signing_secret:
            return hmac.new(signing_secret.encode("utf-8"), clean, hashlib.sha256).hexdigest()
        return hashlib.sha256(clean).hexdigest()

    def get_deleted_account_info(self, email: str, signing_secret: str = "") -> dict[str, int] | None:
        ehash = self._email_hmac(email, signing_secret)
        with self.connect() as conn:
            row = conn.execute(
                "SELECT deleted_at, next_token_version FROM deleted_accounts WHERE email_hash = ?",
                (ehash,),
            ).fetchone()
            return {"deleted_at": int(row["deleted_at"]), "next_token_version": int(row["next_token_version"])} if row else None

    def clear_deleted_account(self, email: str, signing_secret: str = "") -> int:
        ehash = self._email_hmac(email, signing_secret)
        with self.connect() as conn:
            row = conn.execute(
                "SELECT next_token_version FROM deleted_accounts WHERE email_hash = ?",
                (ehash,),
            ).fetchone()
            if not row:
                return 1
            next_tv = max(2, int(row["next_token_version"]))
            conn.execute("DELETE FROM deleted_accounts WHERE email_hash = ?", (ehash,))
            return next_tv

    def get_user(self, email: str) -> dict[str, Any] | None:
        clean = email.strip().lower()
        with self.connect() as conn:
            row = conn.execute("SELECT * FROM users WHERE email = ?", (clean,)).fetchone()
            return dict(row) if row else None

    def set_user_password(self, email: str, password_hash: str, *, bump_token_version: bool = False) -> int:
        clean = email.strip().lower()
        now = utc_now_iso()
        with self.connect() as conn:
            if bump_token_version:
                conn.execute(
                    "UPDATE users SET password_hash = ?, token_version = COALESCE(token_version, 1) + 1, updated_at = ? WHERE email = ?",
                    (password_hash, now, clean),
                )
            else:
                conn.execute(
                    "UPDATE users SET password_hash = ?, updated_at = ? WHERE email = ?",
                    (password_hash, now, clean),
                )
            row = conn.execute("SELECT token_version FROM users WHERE email = ?", (clean,)).fetchone()
            return int(row["token_version"]) if row else 1

    def bump_token_version(self, email: str) -> int:
        clean = email.strip().lower()
        now = utc_now_iso()
        with self.connect() as conn:
            conn.execute(
                "UPDATE users SET token_version = COALESCE(token_version, 1) + 1, updated_at = ? WHERE email = ?",
                (now, clean),
            )
            row = conn.execute("SELECT token_version FROM users WHERE email = ?", (clean,)).fetchone()
            return int(row["token_version"]) if row else 1

    def delete_user_account(self, email: str, signing_secret: str = "") -> list[str]:
        clean = email.strip().lower()
        ehash = self._email_hmac(clean, signing_secret)
        now_ts = int(time.time())
        forensic_keys: list[str] = []
        with self.connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                user_row = conn.execute("SELECT token_version FROM users WHERE email = ?", (clean,)).fetchone()
                next_tv = (int(user_row["token_version"]) + 1) if user_row else 2
                f_rows = conn.execute(
                    "SELECT otbook_object_key FROM user_forensic_editions WHERE user_email = ?",
                    (clean,),
                ).fetchall()
                forensic_keys = [str(r["otbook_object_key"]) for r in f_rows if r["otbook_object_key"]]
                conn.execute("DELETE FROM reading_sync WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM devices WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM otp_challenges WHERE email = ?", (clean,))
                conn.execute("DELETE FROM entitlements WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM redeem_redemptions WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM preorder_leads WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM user_forensic_editions WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM license_audit_log WHERE user_email = ?", (clean,))
                conn.execute("UPDATE orders SET user_email = ? WHERE user_email = ?", (f"deleted:{ehash[:16]}", clean))
                conn.execute(
                    """
                    INSERT INTO deleted_accounts (email_hash, deleted_at, next_token_version)
                    VALUES (?, ?, ?)
                    ON CONFLICT(email_hash) DO UPDATE SET
                        deleted_at = excluded.deleted_at,
                        next_token_version = CASE
                            WHEN excluded.next_token_version > deleted_accounts.next_token_version
                            THEN excluded.next_token_version
                            ELSE deleted_accounts.next_token_version + 1
                        END
                    """,
                    (ehash, now_ts, next_tv),
                )
                conn.execute("DELETE FROM users WHERE email = ?", (clean,))
                conn.execute("COMMIT;")
            except Exception:
                conn.execute("ROLLBACK;")
                raise
        return forensic_keys

    def user_owns_book(self, email: str, book_id: str) -> bool:
        clean = email.strip().lower()
        with self.connect() as conn:
            u = conn.execute("SELECT is_vip FROM users WHERE email = ?", (clean,)).fetchone()
            if u and int(u["is_vip"]) == 1:
                return True
            b = conn.execute("SELECT is_free FROM books WHERE book_id = ?", (book_id,)).fetchone()
            if b and int(b["is_free"]) == 1:
                return True
            ent = conn.execute(
                """
                SELECT status, expires_at FROM entitlements
                WHERE user_email = ? AND (book_id = ? OR book_id = 'all_books') AND status = 'active'
                """,
                (clean, book_id),
            ).fetchall()
            now = utc_now_iso()
            for r in ent:
                exp = r["expires_at"]
                if not exp or exp > now:
                    return True
            return False

    def list_owned_book_ids(self, email: str) -> list[str]:
        clean = email.strip().lower()
        with self.connect() as conn:
            u = conn.execute("SELECT is_vip FROM users WHERE email = ?", (clean,)).fetchone()
            if u and int(u["is_vip"]) == 1:
                rows = conn.execute("SELECT book_id FROM books WHERE is_published = 1").fetchall()
                return [str(r["book_id"]) for r in rows]
            now = utc_now_iso()
            rows = conn.execute(
                """
                SELECT book_id, expires_at FROM entitlements
                WHERE user_email = ? AND status = 'active'
                """,
                (clean,),
            ).fetchall()
            owned = set()
            has_all = False
            for r in rows:
                exp = r["expires_at"]
                if not exp or exp > now:
                    if r["book_id"] == "all_books":
                        has_all = True
                    else:
                        owned.add(str(r["book_id"]))
            if has_all:
                all_rows = conn.execute("SELECT book_id FROM books WHERE is_published = 1").fetchall()
                owned.update(str(r["book_id"]) for r in all_rows)
            free_rows = conn.execute("SELECT book_id FROM books WHERE is_free = 1 AND is_published = 1").fetchall()
            owned.update(str(r["book_id"]) for r in free_rows)
            return sorted(owned)

    @staticmethod
    def grant_book_in_conn(conn: sqlite3.Connection, email: str, book_id: str, source: str, source_ref: str = "") -> None:
        clean = email.strip().lower()
        now = utc_now_iso()
        conn.execute(
            """
            INSERT INTO entitlements (user_email, book_id, source, source_ref, granted_at, status)
            VALUES (?, ?, ?, ?, ?, 'active')
            ON CONFLICT(user_email, book_id) DO UPDATE SET
                status = 'active',
                source = excluded.source,
                source_ref = excluded.source_ref
            """,
            (clean, book_id, source, source_ref, now),
        )

    @staticmethod
    def grant_bundle_in_conn(conn: sqlite3.Connection, email: str, bundle_id: str, source: str, source_ref: str = "") -> list[str]:
        b = conn.execute("SELECT book_ids_json FROM bundles WHERE bundle_id = ?", (bundle_id,)).fetchone()
        if not b:
            raise KeyError(f"Bundel {bundle_id} tidak ditemukan.")
        book_ids = [str(x) for x in json.loads(b["book_ids_json"])]
        for bid in book_ids:
            Database.grant_book_in_conn(conn, email, bid, source, source_ref)
        return book_ids

    def grant_book(self, email: str, book_id: str, source: str, source_ref: str = "") -> None:
        with self.connect() as conn:
            self.grant_book_in_conn(conn, email, book_id, source, source_ref)

    def grant_bundle(self, email: str, bundle_id: str, source: str, source_ref: str = "") -> list[str]:
        with self.connect() as conn:
            return self.grant_bundle_in_conn(conn, email, bundle_id, source, source_ref)
