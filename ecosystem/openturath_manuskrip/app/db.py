"""SQLite WAL ledger and state machine persistence for OpenTurath Manuskrip."""
from __future__ import annotations

import json
import sqlite3
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterator

VALID_STATUSES = (
    "TRIAL_OTP_PENDING",
    "TRIAL_QUEUED",
    "TRIAL_PROCESSING",
    "TRIAL_AWAITING_ACC",
    "TRIAL_DELIVERED",
    "FULL_SAMPLING",
    "FULL_AWAITING_DP",
    "FULL_QUEUED",
    "FULL_PROCESSING",
    "FULL_QC",
    "FULL_AWAITING_ACC",
    "AWAITING_BALANCE",
    "DELIVERED",
    "REVISION_PROCESSING",
    "PURGED_30D",
)

ALLOWED_TRANSITIONS: dict[str, set[str]] = {
    "TRIAL_OTP_PENDING": {"TRIAL_QUEUED", "PURGED_30D"},
    "TRIAL_QUEUED": {"TRIAL_PROCESSING", "PURGED_30D"},
    "TRIAL_PROCESSING": {"TRIAL_AWAITING_ACC", "TRIAL_QUEUED", "PURGED_30D"},
    "TRIAL_AWAITING_ACC": {"TRIAL_DELIVERED", "TRIAL_PROCESSING", "PURGED_30D"},
    "TRIAL_DELIVERED": {"FULL_SAMPLING", "PURGED_30D"},
    "FULL_SAMPLING": {"FULL_AWAITING_DP", "PURGED_30D"},
    "FULL_AWAITING_DP": {"FULL_QUEUED", "PURGED_30D"},
    "FULL_QUEUED": {"FULL_PROCESSING", "PURGED_30D"},
    "FULL_PROCESSING": {"FULL_QC", "FULL_QUEUED", "PURGED_30D"},
    "FULL_QC": {"FULL_AWAITING_ACC", "FULL_PROCESSING", "PURGED_30D"},
    "FULL_AWAITING_ACC": {"AWAITING_BALANCE", "FULL_PROCESSING", "DELIVERED", "PURGED_30D"},
    "AWAITING_BALANCE": {"DELIVERED", "PURGED_30D"},
    "DELIVERED": {"REVISION_PROCESSING", "PURGED_30D"},
    "REVISION_PROCESSING": {"FULL_AWAITING_ACC", "DELIVERED", "PURGED_30D"},
    "PURGED_30D": set(),
}

SCHEMA_SQL = """
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;
PRAGMA busy_timeout = 5000;

CREATE TABLE IF NOT EXISTS orders (
    id TEXT PRIMARY KEY,
    magic_token_hash TEXT NOT NULL,
    customer_name TEXT NOT NULL,
    customer_email TEXT NOT NULL,
    customer_email_norm TEXT NOT NULL,
    customer_wa TEXT DEFAULT '',
    script_type TEXT NOT NULL DEFAULT 'handwritten',
    include_complete INTEGER NOT NULL DEFAULT 0,
    estimated_pages INTEGER NOT NULL DEFAULT 0,
    trial_avg_words INTEGER NOT NULL DEFAULT 0,
    full_sample_avg_words INTEGER NOT NULL DEFAULT 0,
    sampling_deviation_pct REAL NOT NULL DEFAULT 0.0,
    actual_word_count INTEGER NOT NULL DEFAULT 0,
    estimated_amount_idr INTEGER NOT NULL DEFAULT 0,
    cap_amount_idr INTEGER NOT NULL DEFAULT 0,
    final_amount_idr INTEGER NOT NULL DEFAULT 0,
    ai_token_cost_idr INTEGER NOT NULL DEFAULT 0,
    notes TEXT DEFAULT '',
    status TEXT NOT NULL,
    owner_acc_at TEXT,
    reminder_h2_sent_at TEXT,
    reminder_h7_sent_at TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    completed_at TEXT,
    purged_at TEXT
);

CREATE TABLE IF NOT EXISTS order_pages (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id TEXT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    stage TEXT NOT NULL CHECK(stage IN ('trial','sample','full','revision')),
    page_no INTEGER NOT NULL,
    spread_side TEXT NOT NULL DEFAULT 'single' CHECK(spread_side IN ('single','right','left')),
    status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','running','done','flagged','failed')),
    word_count INTEGER NOT NULL DEFAULT 0,
    unreadable_marks INTEGER NOT NULL DEFAULT 0,
    has_hasyiyah INTEGER NOT NULL DEFAULT 0,
    qc_flags_json TEXT NOT NULL DEFAULT '[]',
    retry_count INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL,
    UNIQUE(order_id, stage, page_no, spread_side)
);

CREATE TABLE IF NOT EXISTS payments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id TEXT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    phase TEXT NOT NULL CHECK(phase IN ('dp_50','balance_50')),
    midtrans_order_id TEXT NOT NULL UNIQUE,
    midtrans_tx_id TEXT UNIQUE,
    amount_idr INTEGER NOT NULL CHECK(amount_idr > 0),
    payment_type TEXT DEFAULT '',
    status TEXT NOT NULL DEFAULT 'pending',
    snap_token TEXT DEFAULT '',
    redirect_url TEXT DEFAULT '',
    expires_at TEXT NOT NULL,
    paid_at TEXT,
    raw_webhook_json TEXT DEFAULT '',
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS revisions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id TEXT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    page_numbers_json TEXT NOT NULL,
    customer_note TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'queued',
    created_at TEXT NOT NULL,
    resolved_at TEXT
);

CREATE TABLE IF NOT EXISTS trial_guards (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id TEXT,
    email_norm_hash TEXT NOT NULL,
    ip_hash TEXT NOT NULL,
    otp_hash TEXT NOT NULL,
    otp_expires_at TEXT NOT NULL,
    verified INTEGER NOT NULL DEFAULT 0,
    trial_count INTEGER NOT NULL DEFAULT 1,
    last_trial_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS owner_actions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id TEXT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    telegram_msg_id TEXT DEFAULT '',
    action TEXT NOT NULL,
    note TEXT DEFAULT '',
    acted_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_order_pages_status ON order_pages(status);
CREATE INDEX IF NOT EXISTS idx_order_pages_order ON order_pages(order_id, stage);
CREATE INDEX IF NOT EXISTS idx_payments_order ON payments(order_id, phase, status);
CREATE INDEX IF NOT EXISTS idx_trial_guards_email ON trial_guards(email_norm_hash);
CREATE INDEX IF NOT EXISTS idx_trial_guards_date ON trial_guards(last_trial_at);
"""


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class Database:
    def __init__(self, db_path: Path):
        self.db_path = db_path
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._init_schema()

    @contextmanager
    def connect(self) -> Iterator[sqlite3.Connection]:
        conn = sqlite3.connect(str(self.db_path), timeout=15.0)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA foreign_keys = ON;")
        conn.execute("PRAGMA journal_mode = WAL;")
        try:
            yield conn
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

    def _init_schema(self) -> None:
        with self.connect() as conn:
            conn.executescript(SCHEMA_SQL)

    def next_order_id(self) -> str:
        today = datetime.now(timezone.utc).strftime("%Y%m%d")
        prefix = f"OTM-{today}-"
        with self.connect() as conn:
            row = conn.execute(
                "SELECT id FROM orders WHERE id LIKE ? ORDER BY id DESC LIMIT 1",
                (prefix + "%",),
            ).fetchone()
            seq = 1
            if row:
                try:
                    seq = int(row["id"].split("-")[-1]) + 1
                except ValueError:
                    seq = 1
            return f"{prefix}{seq:03d}"

    def get_order(self, order_id: str) -> dict[str, Any] | None:
        with self.connect() as conn:
            row = conn.execute("SELECT * FROM orders WHERE id = ?", (order_id,)).fetchone()
            return dict(row) if row else None

    def transition_order(self, order_id: str, new_status: str, **extra_fields: Any) -> dict[str, Any]:
        if new_status not in VALID_STATUSES:
            raise ValueError(f"Invalid status: {new_status}")
        with self.connect() as conn:
            row = conn.execute("SELECT * FROM orders WHERE id = ?", (order_id,)).fetchone()
            if not row:
                raise KeyError(f"Order not found: {order_id}")
            current = row["status"]
            if new_status != current and new_status not in ALLOWED_TRANSITIONS.get(current, set()):
                raise ValueError(f"Illegal state transition: {current} -> {new_status}")

            fields = {"status": new_status, "updated_at": utc_now_iso()}
            fields.update(extra_fields)
            set_clause = ", ".join(f"{k} = ?" for k in fields)
            conn.execute(
                f"UPDATE orders SET {set_clause} WHERE id = ?",
                [*fields.values(), order_id],
            )
            updated = conn.execute("SELECT * FROM orders WHERE id = ?", (order_id,)).fetchone()
            return dict(updated)

    def get_queue_metrics(self, order_id: str) -> dict[str, int]:
        """Dynamic queue ETA derived from actual pending/running order_pages across all orders."""
        with self.connect() as conn:
            ahead_row = conn.execute(
                """
                SELECT COUNT(*) AS cnt FROM order_pages
                WHERE status IN ('pending', 'running') AND order_id != ?
                """,
                (order_id,),
            ).fetchone()
            own_row = conn.execute(
                """
                SELECT
                    SUM(CASE WHEN stage = 'trial' AND status = 'done' THEN 1 ELSE 0 END) AS trial_done,
                    SUM(CASE WHEN stage = 'trial' THEN 1 ELSE 0 END) AS trial_total,
                    SUM(CASE WHEN stage = 'full' AND status = 'done' THEN 1 ELSE 0 END) AS full_done,
                    SUM(CASE WHEN stage = 'full' THEN 1 ELSE 0 END) AS full_total,
                    SUM(CASE WHEN status IN ('pending', 'running') THEN 1 ELSE 0 END) AS own_remaining
                FROM order_pages WHERE order_id = ?
                """,
                (order_id,),
            ).fetchone()

            pages_ahead = int(ahead_row["cnt"] or 0)
            own_rem = int(own_row["own_remaining"] or 0)
            # ~18 seconds average per page (render + AI Studio Paid Tier + Auto-QC)
            eta_minutes = max(2, round(((pages_ahead + max(1, own_rem)) * 18) / 60))
            return {
                "queue_pages_ahead": pages_ahead,
                "queue_eta_minutes": eta_minutes,
                "trial_done_pages": int(own_row["trial_done"] or 0),
                "trial_total_pages": int(own_row["trial_total"] or 0),
                "done_pages": int(own_row["full_done"] or 0),
                "full_total_pages": int(own_row["full_total"] or 0),
            }

    def get_paid_dp_amount(self, order_id: str) -> int:
        with self.connect() as conn:
            row = conn.execute(
                "SELECT COALESCE(SUM(amount_idr), 0) AS total FROM payments WHERE order_id = ? AND phase = 'dp_50' AND status = 'paid'",
                (order_id,),
            ).fetchone()
            return int(row["total"] or 0)

    def record_owner_action(self, order_id: str, action: str, telegram_msg_id: str = "", note: str = "") -> None:
        with self.connect() as conn:
            conn.execute(
                "INSERT INTO owner_actions (order_id, telegram_msg_id, action, note, acted_at) VALUES (?, ?, ?, ?, ?)",
                (order_id, str(telegram_msg_id), action, note, utc_now_iso()),
            )

    def upsert_page_checkpoint(
        self,
        order_id: str,
        stage: str,
        page_no: int,
        spread_side: str = "single",
        status: str = "done",
        word_count: int = 0,
        unreadable_marks: int = 0,
        has_hasyiyah: bool = False,
        qc_flags: list[str] | None = None,
        retry_count: int = 0,
    ) -> None:
        flags_json = json.dumps(qc_flags or [], ensure_ascii=False)
        with self.connect() as conn:
            conn.execute(
                """
                INSERT INTO order_pages
                    (order_id, stage, page_no, spread_side, status, word_count, unreadable_marks, has_hasyiyah, qc_flags_json, retry_count, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(order_id, stage, page_no, spread_side) DO UPDATE SET
                    status = excluded.status,
                    word_count = excluded.word_count,
                    unreadable_marks = excluded.unreadable_marks,
                    has_hasyiyah = excluded.has_hasyiyah,
                    qc_flags_json = excluded.qc_flags_json,
                    retry_count = excluded.retry_count,
                    updated_at = excluded.updated_at
                """,
                (
                    order_id,
                    stage,
                    page_no,
                    spread_side,
                    status,
                    int(word_count),
                    int(unreadable_marks),
                    1 if has_hasyiyah else 0,
                    flags_json,
                    int(retry_count),
                    utc_now_iso(),
                ),
            )
