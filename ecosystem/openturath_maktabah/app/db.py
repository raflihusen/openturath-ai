"""Skema & akses SQLite WAL untuk Ngaji Tahawwulat."""
from __future__ import annotations

import json
import sqlite3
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
    has_tahqiq INTEGER NOT NULL DEFAULT 0,
    tahqiq_version TEXT NOT NULL DEFAULT '',
    has_translation INTEGER NOT NULL DEFAULT 0,
    pro_included INTEGER NOT NULL DEFAULT 1,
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
    scope TEXT NOT NULL DEFAULT 'book',
    source TEXT NOT NULL,
    source_ref TEXT NOT NULL DEFAULT '',
    granted_at TEXT NOT NULL,
    expires_at TEXT,
    status TEXT NOT NULL DEFAULT 'active',
    UNIQUE(user_email, book_id)
);

CREATE TABLE IF NOT EXISTS subscriptions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_email TEXT NOT NULL,
    plan_id TEXT NOT NULL,
    source TEXT NOT NULL, -- 'midtrans' | 'google_play' | 'redeem_code' | 'wakaf' | 'admin'
    external_token TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'active', -- 'active' | 'grace' | 'canceled' | 'expired' | 'revoked' | 'on_hold'
    starts_at TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    auto_renew INTEGER NOT NULL DEFAULT 0,
    months_credited INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_subscriptions_user ON subscriptions(user_email, status, expires_at);
CREATE INDEX IF NOT EXISTS idx_subscriptions_token ON subscriptions(external_token);

CREATE TABLE IF NOT EXISTS billing_events (
    event_key TEXT PRIMARY KEY,
    provider TEXT NOT NULL,
    event_type TEXT NOT NULL,
    user_email TEXT NOT NULL DEFAULT '',
    external_ref TEXT NOT NULL DEFAULT '',
    payload_json TEXT NOT NULL DEFAULT '{}',
    created_at TEXT NOT NULL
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
    target_type TEXT NOT NULL, -- 'book' | 'bundle' | 'all_books' | 'pro'
    target_id TEXT NOT NULL,
    duration_days INTEGER NOT NULL DEFAULT 0,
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
            if "has_tahqiq" not in cols:
                conn.execute(
                    "ALTER TABLE books ADD COLUMN has_tahqiq INTEGER NOT NULL DEFAULT 0"
                )
            if "tahqiq_version" not in cols:
                conn.execute(
                    "ALTER TABLE books ADD COLUMN tahqiq_version TEXT NOT NULL DEFAULT ''"
                )
            if "has_translation" not in cols:
                conn.execute(
                    "ALTER TABLE books ADD COLUMN has_translation INTEGER NOT NULL DEFAULT 0"
                )
            if "pro_included" not in cols:
                conn.execute(
                    "ALTER TABLE books ADD COLUMN pro_included INTEGER NOT NULL DEFAULT 1"
                )
            ent_cols = {
                str(r["name"])
                for r in conn.execute("PRAGMA table_info(entitlements)").fetchall()
            }
            if "scope" not in ent_cols:
                conn.execute(
                    "ALTER TABLE entitlements ADD COLUMN scope TEXT NOT NULL DEFAULT 'book'"
                )
            rc_cols = {
                str(r["name"])
                for r in conn.execute("PRAGMA table_info(redeem_codes)").fetchall()
            }
            if "duration_days" not in rc_cols:
                conn.execute(
                    "ALTER TABLE redeem_codes ADD COLUMN duration_days INTEGER NOT NULL DEFAULT 0"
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
            # Naikkan kuota baku akun standar dari 2 -> 3 perangkat
            conn.execute("UPDATE users SET max_devices = 3 WHERE max_devices < 3")

    def ensure_user(
        self,
        email: str,
        name: str = "",
        is_vip: bool = False,
        is_admin: bool = False,
    ) -> dict[str, Any]:
        clean = email.strip().lower()
        now = utc_now_iso()
        role = "admin" if is_admin else ("vip" if is_vip else "reader")
        vip_flag = 1 if (is_vip or is_admin) else 0
        with self.connect() as conn:
            conn.execute(
                """
                INSERT INTO users (email, name, role, is_vip, max_devices, created_at, updated_at)
                VALUES (?, ?, ?, ?, 3, ?, ?)
                ON CONFLICT(email) DO UPDATE SET
                    name = CASE WHEN excluded.name != '' THEN excluded.name ELSE users.name END,
                    role = CASE WHEN excluded.role = 'admin' THEN 'admin' ELSE users.role END,
                    is_vip = CASE WHEN excluded.is_vip = 1 THEN 1 ELSE users.is_vip END,
                    max_devices = CASE WHEN users.max_devices < 3 THEN 3 ELSE users.max_devices END,
                    updated_at = excluded.updated_at
                """,
                (clean, name.strip() or clean.split("@")[0], role, vip_flag, now, now),
            )
            row = conn.execute("SELECT * FROM users WHERE email = ?", (clean,)).fetchone()
            return dict(row)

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

    def delete_user_account(self, email: str) -> None:
        clean = email.strip().lower()
        with self.connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                conn.execute("DELETE FROM reading_sync WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM devices WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM otp_challenges WHERE email = ?", (clean,))
                conn.execute("DELETE FROM entitlements WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM subscriptions WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM redeem_redemptions WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM preorder_leads WHERE user_email = ?", (clean,))
                conn.execute("DELETE FROM user_forensic_editions WHERE user_email = ?", (clean,))
                conn.execute("UPDATE orders SET user_email = ? WHERE user_email = ?", (f"deleted:{hash(clean) & 0xffffffff:x}", clean))
                conn.execute("DELETE FROM users WHERE email = ?", (clean,))
                conn.execute("COMMIT;")
            except Exception:
                conn.execute("ROLLBACK;")
                raise

    @staticmethod
    def get_pro_status_in_conn(conn: sqlite3.Connection, email: str) -> dict[str, Any]:
        clean = email.strip().lower()
        now = utc_now_iso()
        u = conn.execute("SELECT is_vip FROM users WHERE email = ?", (clean,)).fetchone()
        is_vip = bool(u and int(u["is_vip"]) == 1)

        leg_row = conn.execute(
            """
            SELECT 1 FROM entitlements
            WHERE user_email = ? AND source = 'legacy_24m' AND status = 'active'
            LIMIT 1
            """,
            (clean,),
        ).fetchone()
        months_row = conn.execute(
            """
            SELECT COALESCE(SUM(months_credited), 0) AS total_months
            FROM subscriptions
            WHERE user_email = ? AND status != 'revoked'
            """,
            (clean,),
        ).fetchone()
        accumulated_months = int(months_row["total_months"]) if months_row else 0
        has_legacy_24m = bool(leg_row) or accumulated_months >= 24

        prior_sub = conn.execute(
            """
            SELECT 1 FROM subscriptions
            WHERE user_email = ? AND source IN ('midtrans', 'google_play')
            LIMIT 1
            """,
            (clean,),
        ).fetchone()
        eligible_for_intro = not is_vip and prior_sub is None

        if is_vip:
            return {
                "is_pro": True,
                "pro_plan_id": "vip",
                "pro_source": "vip",
                "pro_status": "active",
                "pro_expires_at": None,
                "auto_renew": False,
                "pro_months_accumulated": max(accumulated_months, 24),
                "has_legacy_24m": True,
                "eligible_for_intro": False,
            }

        sub = conn.execute(
            """
            SELECT * FROM subscriptions
            WHERE user_email = ? AND status IN ('active', 'grace', 'canceled') AND expires_at > ?
            ORDER BY expires_at DESC, id DESC
            LIMIT 1
            """,
            (clean, now),
        ).fetchone()
        if sub:
            return {
                "is_pro": True,
                "pro_plan_id": str(sub["plan_id"]),
                "pro_source": str(sub["source"]),
                "pro_status": str(sub["status"]),
                "pro_expires_at": str(sub["expires_at"]),
                "auto_renew": bool(int(sub["auto_renew"])),
                "pro_months_accumulated": accumulated_months,
                "has_legacy_24m": has_legacy_24m,
                "eligible_for_intro": eligible_for_intro,
            }

        latest = conn.execute(
            """
            SELECT * FROM subscriptions
            WHERE user_email = ?
            ORDER BY id DESC
            LIMIT 1
            """,
            (clean,),
        ).fetchone()
        return {
            "is_pro": False,
            "pro_plan_id": str(latest["plan_id"]) if latest else "",
            "pro_source": str(latest["source"]) if latest else "",
            "pro_status": str(latest["status"]) if latest else "none",
            "pro_expires_at": str(latest["expires_at"]) if latest else None,
            "auto_renew": False,
            "pro_months_accumulated": accumulated_months,
            "has_legacy_24m": has_legacy_24m,
            "eligible_for_intro": eligible_for_intro,
        }

    def get_pro_status(self, email: str) -> dict[str, Any]:
        with self.connect() as conn:
            return self.get_pro_status_in_conn(conn, email)

    @staticmethod
    def grant_subscription_in_conn(
        conn: sqlite3.Connection,
        email: str,
        plan_id: str,
        source: str,
        duration_days: int,
        months_credited: int = 1,
        external_token: str = "",
        auto_renew: bool = False,
        status: str = "active",
        expires_at_override: str | None = None,
        now_dt: datetime | None = None,
    ) -> dict[str, Any]:
        from datetime import datetime as _dt, timedelta as _td, timezone as _tz

        clean = email.strip().lower()
        ref_now = now_dt or _dt.now(_tz.utc)
        now_iso = ref_now.strftime("%Y-%m-%dT%H:%M:%SZ")

        if expires_at_override:
            expires_iso = expires_at_override
        else:
            existing_active = conn.execute(
                """
                SELECT expires_at FROM subscriptions
                WHERE user_email = ? AND status IN ('active', 'grace', 'canceled') AND expires_at > ?
                ORDER BY expires_at DESC LIMIT 1
                """,
                (clean, now_iso),
            ).fetchone()
            base_dt = ref_now
            if existing_active and existing_active["expires_at"]:
                try:
                    prev_dt = _dt.fromisoformat(str(existing_active["expires_at"]).replace("Z", "+00:00"))
                    if prev_dt.tzinfo is None:
                        prev_dt = prev_dt.replace(tzinfo=_tz.utc)
                    if prev_dt > base_dt:
                        base_dt = prev_dt
                except ValueError:
                    pass
            expires_iso = (base_dt + _td(days=max(1, int(duration_days)))).strftime("%Y-%m-%dT%H:%M:%SZ")

        if external_token:
            existing_tok = conn.execute(
                "SELECT id FROM subscriptions WHERE external_token = ? LIMIT 1",
                (external_token,),
            ).fetchone()
            if existing_tok:
                conn.execute(
                    """
                    UPDATE subscriptions
                    SET plan_id = ?, source = ?, status = ?, expires_at = ?, auto_renew = ?, updated_at = ?
                    WHERE id = ?
                    """,
                    (plan_id, source, status, expires_iso, 1 if auto_renew else 0, now_iso, existing_tok["id"]),
                )
            else:
                conn.execute(
                    """
                    INSERT INTO subscriptions (
                        user_email, plan_id, source, external_token, status,
                        starts_at, expires_at, auto_renew, months_credited, created_at, updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        clean, plan_id, source, external_token, status,
                        now_iso, expires_iso, 1 if auto_renew else 0, max(0, int(months_credited)),
                        now_iso, now_iso,
                    ),
                )
        else:
            conn.execute(
                """
                INSERT INTO subscriptions (
                    user_email, plan_id, source, external_token, status,
                    starts_at, expires_at, auto_renew, months_credited, created_at, updated_at
                ) VALUES (?, ?, ?, '', ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    clean, plan_id, source, status,
                    now_iso, expires_iso, 1 if auto_renew else 0, max(0, int(months_credited)),
                    now_iso, now_iso,
                ),
            )

        # Kebijakan Legacy 24 Bulan berturut-turut: buka hak milik permanen katalog non-revoked
        total_row = conn.execute(
            "SELECT COALESCE(SUM(months_credited), 0) AS total_months FROM subscriptions WHERE user_email = ? AND status != 'revoked'",
            (clean,),
        ).fetchone()
        total_months = int(total_row["total_months"]) if total_row else 0
        if total_months >= 24 and status != "revoked":
            conn.execute(
                """
                INSERT INTO entitlements (user_email, book_id, scope, source, source_ref, granted_at, expires_at, status)
                VALUES (?, 'all_books', 'legacy', 'legacy_24m', 'loyalty-24m', ?, NULL, 'active')
                ON CONFLICT(user_email, book_id) DO UPDATE SET
                    status = 'active',
                    scope = 'legacy',
                    source = 'legacy_24m',
                    expires_at = NULL
                """,
                (clean, now_iso),
            )

        return Database.get_pro_status_in_conn(conn, clean)

    @staticmethod
    def update_subscription_by_token(
        conn: sqlite3.Connection,
        external_token: str,
        status: str,
        expires_at: str | None = None,
        auto_renew: bool | None = None,
        increment_months: int = 0,
    ) -> str | None:
        now_iso = utc_now_iso()
        row = conn.execute(
            "SELECT * FROM subscriptions WHERE external_token = ? ORDER BY id DESC LIMIT 1",
            (external_token,),
        ).fetchone()
        if not row:
            return None
        new_exp = expires_at if expires_at is not None else str(row["expires_at"])
        new_ar = int(row["auto_renew"]) if auto_renew is None else (1 if auto_renew else 0)
        new_months = max(0, int(row["months_credited"]) + int(increment_months))
        conn.execute(
            """
            UPDATE subscriptions
            SET status = ?, expires_at = ?, auto_renew = ?, months_credited = ?, updated_at = ?
            WHERE id = ?
            """,
            (status, new_exp, new_ar, new_months, now_iso, row["id"]),
        )
        return str(row["user_email"])

    @staticmethod
    def record_billing_event_if_new(
        conn: sqlite3.Connection,
        event_key: str,
        provider: str,
        event_type: str,
        user_email: str = "",
        external_ref: str = "",
        payload: dict[str, Any] | None = None,
    ) -> bool:
        now = utc_now_iso()
        cur = conn.execute(
            """
            INSERT OR IGNORE INTO billing_events (
                event_key, provider, event_type, user_email, external_ref, payload_json, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (
                event_key,
                provider,
                event_type,
                user_email,
                external_ref,
                json.dumps(payload or {}, ensure_ascii=False),
                now,
            ),
        )
        return cur.rowcount == 1

    def user_can_access_book(self, email: str, book_id: str) -> tuple[bool, str, str | None]:
        """Kembalikan (bisa_akses, jenis_akses, batas_waktu_pro_atau_none)."""
        clean = email.strip().lower()
        with self.connect() as conn:
            u = conn.execute("SELECT is_vip FROM users WHERE email = ?", (clean,)).fetchone()
            if u and int(u["is_vip"]) == 1:
                return True, "vip", None
            b = conn.execute("SELECT is_free, pro_included FROM books WHERE book_id = ?", (book_id,)).fetchone()
            if b and int(b["is_free"]) == 1:
                return True, "free", None
            ent = conn.execute(
                """
                SELECT source, expires_at FROM entitlements
                WHERE user_email = ? AND (book_id = ? OR book_id = 'all_books') AND status = 'active'
                """,
                (clean, book_id),
            ).fetchall()
            now = utc_now_iso()
            for r in ent:
                exp = r["expires_at"]
                if not exp or exp > now:
                    return True, str(r["source"] or "owned"), str(exp) if exp else None
            pro = self.get_pro_status_in_conn(conn, clean)
            if pro["is_pro"] and (not b or int(b["pro_included"]) == 1):
                return True, "pro", pro["pro_expires_at"]
            return False, "none", None

    def user_owns_book(self, email: str, book_id: str) -> bool:
        ok, _, _ = self.user_can_access_book(email, book_id)
        return ok

    def list_owned_book_ids(self, email: str, *, permanent_only: bool = False) -> list[str]:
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
            elif not permanent_only:
                pro = self.get_pro_status_in_conn(conn, clean)
                if pro["is_pro"]:
                    pro_rows = conn.execute(
                        "SELECT book_id FROM books WHERE is_published = 1 AND pro_included = 1"
                    ).fetchall()
                    owned.update(str(r["book_id"]) for r in pro_rows)
            free_rows = conn.execute("SELECT book_id FROM books WHERE is_free = 1 AND is_published = 1").fetchall()
            owned.update(str(r["book_id"]) for r in free_rows)
            return sorted(owned)

    @staticmethod
    def grant_book_in_conn(conn: sqlite3.Connection, email: str, book_id: str, source: str, source_ref: str = "") -> None:
        clean = email.strip().lower()
        now = utc_now_iso()
        conn.execute(
            """
            INSERT INTO entitlements (user_email, book_id, scope, source, source_ref, granted_at, expires_at, status)
            VALUES (?, ?, 'book', ?, ?, ?, NULL, 'active')
            ON CONFLICT(user_email, book_id) DO UPDATE SET
                status = 'active',
                scope = 'book',
                source = excluded.source,
                source_ref = excluded.source_ref,
                expires_at = NULL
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
