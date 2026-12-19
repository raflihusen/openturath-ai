"""Atomic Seat Allocator, VIP Master Reserve (1800/1995), Anti-Domino Error Classifier,
and Draining Recovery Engine for OpenTurath 20,000-User Scale (24 Masters + Clones).
"""
from __future__ import annotations

import datetime
import hashlib
import json
import logging
import random
import sqlite3
import time
from typing import Any

from prod.constants import (
    OFFICIAL_24_MASTERS,
    VIRTUAL_BUNDLE_IDS,
    get_share_notebooks_for_scope,
    normalize_canonical_scope,
)

logger = logging.getLogger("openturath_seat_allocator")

# Authoritative capacity policy (20,000-user rollover architecture)
MASTER_REGULAR_LIMIT = 1800       # Regular/voucher cap on Master (reserves 195 seats exclusively for VIP!)
MASTER_VIP_LIMIT = 1995           # VIP cap on Master before spilling over to Clone #01+
CLONE_ADMISSION_LIMIT = 1995      # Cap per Clone (#01..#13)
HARD_VIEWER_LIMIT = 2000          # Hard Google NotebookLM viewer ceiling
CAPACITY_FULL_THRESHOLD = 1990    # Observed viewer count that marks a notebook draining
DRAINING_RECOVERY_THRESHOLD = 1900  # Observed viewer count below which a draining notebook returns to active


class CapacityExhaustedError(RuntimeError):
    def __init__(self, entity: str, message: str = "paid_waiting_capacity"):
        super().__init__(f"{message}: {entity}")
        self.entity = entity


def _now_utc() -> datetime.datetime:
    return datetime.datetime.now(datetime.timezone.utc)


def _now_iso() -> str:
    return _now_utc().isoformat()


def classify_sharing_error(
    parsed: dict[str, Any] | None = None,
    stderr: str = "",
    exc: Exception | None = None,
) -> tuple[str, int | None]:
    """Strictly separates transient HTTP 429 / rate-limit errors from actual
    notebook viewer capacity full errors (ANTI-DOMINO EFFECT).

    Returns (error_code, observed_viewers_or_none) where error_code is one of:
    - 'rate_limited'               (HTTP 429 / Too Many Requests / Temporarily Unavailable -> NEVER draining!)
    - 'capacity_full'              (Actual notebook viewer capacity full OR observed >= 1990 -> draining + relocate)
    - 'authentication_unavailable' (Expired Google master cookie)
    - 'notebook_not_found'         (Notebook deleted/missing on Google)
    - 'provider_unavailable'       (Other transient provider/network error -> NEVER draining!)
    """
    parsed = parsed or {}
    code = str(parsed.get("code") or "").strip().lower()
    observed = parsed.get("observedViewers")
    if observed is not None:
        try:
            observed = int(observed)
        except Exception:
            observed = None

    combined = " ".join([
        str(parsed.get("error") or ""),
        str(parsed.get("category") or ""),
        str(stderr or ""),
        str(exc or ""),
    ]).lower()

    if code == "authentication_unavailable":
        return "authentication_unavailable", None
    if code == "notebook_not_found":
        return "notebook_not_found", None

    # 1. HTTP 429 / Rate Limit / Transient Throttle ALWAYS wins over generic quota/limit words!
    if code == "rate_limited" or any(term in combined for term in (
        "429",
        "too many requests",
        "rate limit",
        "rate_limit",
        "ratelimit",
        "temporarily unavailable",
        "try again later",
        "throttl",
        "resource_exhausted",
        "resource exhausted",
        "quota exceeded",
    )):
        return "rate_limited", None

    # 2. ONLY classify as capacity_full when explicitly confirmed by adapter or observed >= 1990
    if code == "capacity_full" or (observed is not None and observed >= CAPACITY_FULL_THRESHOLD):
        return "capacity_full", observed or CAPACITY_FULL_THRESHOLD

    if any(term in combined for term in (
        "hard viewer capacity",
        "notebook viewer capacity full",
        "maximum number of viewers",
        "maximum viewers",
        "viewer capacity reached",
        "max collaborators",
        "maximum number of collaborators",
        "collaborator limit",
        "sharing limit for this notebook",
    )):
        return "capacity_full", observed

    return "provider_unavailable", None


def compute_backoff_seconds(attempt: int, is_rate_limited: bool = False) -> float:
    """Exponential backoff with jitter (stronger for HTTP 429 rate-limits)."""
    exp = min(max(1, int(attempt)), 6)
    if is_rate_limited:
        base = min(300.0, 4.0 * (2 ** (exp - 1)))
        return round(min(300.0, base + random.uniform(1.0, 4.0)), 2)
    base = min(300.0, 2.0 * (2 ** (exp - 1)))
    return round(min(300.0, base + random.uniform(0.5, 2.0)), 2)


def _begin_immediate(conn: sqlite3.Connection, max_retries: int = 6) -> None:
    """Acquires an immediate SQLite write lock across concurrent Uvicorn workers / reaper."""
    if conn.in_transaction:
        return
    for i in range(max_retries):
        try:
            conn.execute("BEGIN IMMEDIATE")
            return
        except sqlite3.OperationalError as exc:
            if "locked" in str(exc).lower() or "busy" in str(exc).lower():
                time.sleep(0.05 * (i + 1) + random.uniform(0.01, 0.05))
                continue
            raise
    conn.execute("BEGIN IMMEDIATE")


def ensure_seat_schema(conn: sqlite3.Connection) -> None:
    """Idempotently ensures rollover columns and seat_assignments table exist."""
    c = conn.cursor()
    nc_cols = {r[1] for r in c.execute("PRAGMA table_info(notebook_catalog)").fetchall()}
    for col, ddl in [
        ("clone_index", "ALTER TABLE notebook_catalog ADD COLUMN clone_index INTEGER NOT NULL DEFAULT 0"),
        ("status", "ALTER TABLE notebook_catalog ADD COLUMN status TEXT NOT NULL DEFAULT 'active'"),
        ("is_public", "ALTER TABLE notebook_catalog ADD COLUMN is_public INTEGER NOT NULL DEFAULT 0"),
        ("regular_limit", "ALTER TABLE notebook_catalog ADD COLUMN regular_limit INTEGER NOT NULL DEFAULT 1995"),
        ("admission_limit", "ALTER TABLE notebook_catalog ADD COLUMN admission_limit INTEGER NOT NULL DEFAULT 1995"),
        ("sources_count", "ALTER TABLE notebook_catalog ADD COLUMN sources_count INTEGER NOT NULL DEFAULT 0"),
        ("observed_at_utc", "ALTER TABLE notebook_catalog ADD COLUMN observed_at_utc TEXT"),
        ("updated_at_utc", "ALTER TABLE notebook_catalog ADD COLUMN updated_at_utc TEXT"),
    ]:
        if col not in nc_cols:
            c.execute(ddl)

    po_cols = {r[1] for r in c.execute("PRAGMA table_info(provisioning_outbox)").fetchall()}
    if "next_retry_at_utc" not in po_cols:
        c.execute("ALTER TABLE provisioning_outbox ADD COLUMN next_retry_at_utc TEXT")

    c.execute("""
        CREATE TABLE IF NOT EXISTS seat_assignments (
            id TEXT PRIMARY KEY,
            user_id TEXT NOT NULL,
            email TEXT NOT NULL,
            entity TEXT NOT NULL,
            scope TEXT NOT NULL,
            notebook_id TEXT NOT NULL REFERENCES notebook_catalog(id),
            status TEXT NOT NULL DEFAULT 'provisioning',
            revision INTEGER NOT NULL DEFAULT 1,
            history_json TEXT NOT NULL DEFAULT '[]',
            verified_at_utc TEXT,
            created_at_utc TEXT NOT NULL,
            updated_at_utc TEXT NOT NULL,
            UNIQUE(email, entity)
        )
    """)
    c.execute("CREATE INDEX IF NOT EXISTS idx_seat_email_entity ON seat_assignments(lower(email), upper(entity))")
    c.execute("CREATE INDEX IF NOT EXISTS idx_seat_notebook ON seat_assignments(notebook_id)")
    conn.commit()


def _seat_limit_for_notebook(row: sqlite3.Row, is_vip: bool) -> int:
    """Computes effective admission cap for a notebook row.

    - Master (is_master=1):
      - Regular/voucher user: 1,800 (strictly reserves 195 exclusive seats for VIP!)
      - VIP user: 1,995 (may use VIP reserve; spills over to Clone #01+ if full)
    - Clone #01..#13 (is_master=0):
      - All users: 1,995
    """
    is_master = bool(row["is_master"])
    adm = int(row["admission_limit"] or CLONE_ADMISSION_LIMIT)
    reg = int(row["regular_limit"] or (MASTER_REGULAR_LIMIT if is_master else CLONE_ADMISSION_LIMIT))
    if is_master:
        if is_vip:
            return min(HARD_VIEWER_LIMIT, adm, MASTER_VIP_LIMIT)
        return min(HARD_VIEWER_LIMIT, reg, MASTER_REGULAR_LIMIT)
    return min(HARD_VIEWER_LIMIT, adm, CLONE_ADMISSION_LIMIT)


def _select_next_healthy_candidate(
    c: sqlite3.Cursor,
    entity: str,
    is_vip: bool,
    exclude_ids: set[str] | None = None,
) -> sqlite3.Row | None:
    exclude = exclude_ids or set()
    rows = c.execute(
        """
        SELECT id, title, entity, scope, is_master, clone_index, current_viewers,
               regular_limit, admission_limit, max_capacity, status, is_public
        FROM notebook_catalog
        WHERE upper(entity) = upper(?)
          AND is_active = 1
          AND status = 'active'
          AND is_public = 0
        ORDER BY is_master DESC, clone_index ASC
        """,
        (entity,),
    ).fetchall()
    for row in rows:
        if row["id"] in exclude:
            continue
        limit = _seat_limit_for_notebook(row, is_vip=is_vip)
        if int(row["current_viewers"] or 0) < limit:
            return row
    return None


def _reserve_entity_in_tx(
    c: sqlite3.Cursor,
    user_id: str,
    email_clean: str,
    entity: str,
    scope: str,
    is_vip: bool,
    now_iso: str,
    outbox_prefix: str = "outbox",
    enqueue_if_ready: bool = False,
) -> dict[str, Any]:
    """Internal helper executed inside an active BEGIN IMMEDIATE transaction."""
    # 1. Sticky reuse from seat_assignments
    existing = c.execute(
        """
        SELECT sa.id, sa.notebook_id, sa.status, sa.revision, sa.history_json,
               nc.is_master, nc.clone_index, nc.status AS nb_status, nc.is_public, nc.is_active
        FROM seat_assignments sa
        JOIN notebook_catalog nc ON nc.id = sa.notebook_id
        WHERE lower(sa.email) = ? AND upper(sa.entity) = upper(?)
        LIMIT 1
        """,
        (email_clean, entity),
    ).fetchone()

    if (
        existing
        and existing["is_active"] == 1
        and existing["is_public"] == 0
        and existing["nb_status"] in ("active", "draining")
        and existing["status"] in ("ready", "provisioning")
    ):
        nid = existing["notebook_id"]
        # Check if already verified present on Google
        mem = c.execute(
            """
            SELECT present_on_google FROM access_memberships
            WHERE lower(email) = ? AND notebook_id = ? LIMIT 1
            """,
            (email_clean, nid),
        ).fetchone()
        already_verified = bool(mem and mem["present_on_google"] == 1 and existing["status"] == "ready")
        ob_id = None
        if (not already_verified) or enqueue_if_ready:
            ob_id = f"{outbox_prefix}_{hashlib.sha256(f'{email_clean}_{entity}_{nid}'.encode()).hexdigest()[:14]}"
            c.execute(
                """
                INSERT OR REPLACE INTO provisioning_outbox (
                    id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc
                ) VALUES (?, ?, ?, ?, ?, 1, 0, 'pending', NULL, NULL, ?, ?)
                """,
                (ob_id, user_id, email_clean, nid, entity, now_iso, now_iso),
            )
        return {
            "entity": entity,
            "notebook_id": nid,
            "is_master": bool(existing["is_master"]),
            "clone_index": int(existing["clone_index"] or 0),
            "outbox_id": ob_id,
            "reused": True,
            "already_verified": already_verified,
        }

    # 2. Sticky reuse from verified access_memberships (e.g. imported Master/Clone viewer)
    mem_row = c.execute(
        """
        SELECT am.notebook_id, nc.is_master, nc.clone_index, nc.status AS nb_status, nc.is_public, nc.is_active
        FROM access_memberships am
        JOIN notebook_catalog nc ON nc.id = am.notebook_id
        WHERE lower(am.email) = ? AND upper(am.entity) = upper(?)
          AND am.present_on_google = 1
          AND nc.is_active = 1 AND nc.is_public = 0 AND nc.status IN ('active', 'draining')
        ORDER BY nc.is_master DESC, nc.clone_index ASC
        LIMIT 1
        """,
        (email_clean, entity),
    ).fetchone()

    if mem_row:
        nid = mem_row["notebook_id"]
        sa_id = f"seat_{hashlib.sha256(f'{email_clean}_{entity}'.encode()).hexdigest()[:16]}"
        c.execute(
            """
            INSERT INTO seat_assignments (
                id, user_id, email, entity, scope, notebook_id, status, revision, history_json, verified_at_utc, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, ?, ?, ?, 'ready', 1, ?, ?, ?, ?)
            ON CONFLICT(email, entity) DO UPDATE SET
                user_id=excluded.user_id, notebook_id=excluded.notebook_id, status='ready',
                verified_at_utc=excluded.verified_at_utc, updated_at_utc=excluded.updated_at_utc
            """,
            (sa_id, user_id, email_clean, entity, scope, nid, json.dumps([nid]), now_iso, now_iso, now_iso),
        )
        return {
            "entity": entity,
            "notebook_id": nid,
            "is_master": bool(mem_row["is_master"]),
            "clone_index": int(mem_row["clone_index"] or 0),
            "outbox_id": None,
            "reused": True,
            "already_verified": True,
        }

    # 3. Waterfall allocation: Master (1800 regular / 1995 VIP) -> Clone #01..#13 (1995)
    cand = _select_next_healthy_candidate(c, entity=entity, is_vip=is_vip)
    if not cand:
        raise CapacityExhaustedError(entity)

    nid = cand["id"]
    c.execute(
        "UPDATE notebook_catalog SET current_viewers = current_viewers + 1, updated_at_utc = ? WHERE id = ?",
        (now_iso, nid),
    )

    prev_rev = int(existing["revision"] or 0) if existing else 0
    try:
        prev_hist = json.loads(existing["history_json"]) if (existing and existing["history_json"]) else []
    except Exception:
        prev_hist = []
    if nid not in prev_hist:
        prev_hist.append(nid)

    sa_id = f"seat_{hashlib.sha256(f'{email_clean}_{entity}'.encode()).hexdigest()[:16]}"
    c.execute(
        """
        INSERT INTO seat_assignments (
            id, user_id, email, entity, scope, notebook_id, status, revision, history_json, verified_at_utc, created_at_utc, updated_at_utc
        ) VALUES (?, ?, ?, ?, ?, ?, 'provisioning', ?, ?, NULL, ?, ?)
        ON CONFLICT(email, entity) DO UPDATE SET
            user_id=excluded.user_id, scope=excluded.scope, notebook_id=excluded.notebook_id,
            status='provisioning', revision=excluded.revision, history_json=excluded.history_json,
            updated_at_utc=excluded.updated_at_utc
        """,
        (sa_id, user_id, email_clean, entity, scope, nid, prev_rev + 1, json.dumps(prev_hist), now_iso, now_iso),
    )

    ob_id = f"{outbox_prefix}_{hashlib.sha256(f'{email_clean}_{entity}_{nid}_{prev_rev+1}'.encode()).hexdigest()[:14]}"
    c.execute(
        """
        INSERT OR REPLACE INTO provisioning_outbox (
            id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc
        ) VALUES (?, ?, ?, ?, ?, 1, 0, 'pending', NULL, NULL, ?, ?)
        """,
        (ob_id, user_id, email_clean, nid, entity, now_iso, now_iso),
    )

    return {
        "entity": entity,
        "notebook_id": nid,
        "is_master": bool(cand["is_master"]),
        "clone_index": int(cand["clone_index"] or 0),
        "outbox_id": ob_id,
        "reused": False,
        "already_verified": False,
    }


def reserve_seat_atomic(
    conn: sqlite3.Connection,
    user_id: str,
    email: str,
    entity: str,
    scope: str,
    is_vip: bool = False,
    outbox_prefix: str = "outbox",
    enqueue_if_ready: bool = False,
) -> dict[str, Any]:
    """Atomically reserves a sticky seat for a single entity using BEGIN IMMEDIATE."""
    email_clean = (email or "").strip().lower()
    if not email_clean or "@" not in email_clean:
        raise ValueError("Valid email required for seat reservation")
    now_iso = _now_iso()
    _begin_immediate(conn)
    try:
        res = _reserve_entity_in_tx(
            conn.cursor(),
            user_id=user_id,
            email_clean=email_clean,
            entity=entity,
            scope=scope,
            is_vip=is_vip,
            now_iso=now_iso,
            outbox_prefix=outbox_prefix,
            enqueue_if_ready=enqueue_if_ready,
        )
        conn.commit()
        return res
    except Exception:
        conn.rollback()
        raise


def reserve_seats_for_scope_atomic(
    conn: sqlite3.Connection,
    user_id: str,
    email: str,
    scope: str,
    is_vip: bool = False,
    outbox_prefix: str = "outbox",
    in_existing_tx: bool = False,
) -> list[dict[str, Any]]:
    """Atomically reserves seats across ALL entities belonging to a scope
    (single module, fiqh_tahawwulat=5, all_specialists=19, all_access=24).

    Never emits virtual bundle IDs. If in_existing_tx=False, wraps in BEGIN IMMEDIATE.
    """
    email_clean = (email or "").strip().lower()
    if not email_clean or "@" not in email_clean:
        return []
    targets = get_share_notebooks_for_scope(scope, active_only=False)
    if not targets:
        return []

    now_iso = _now_iso()
    if not in_existing_tx:
        _begin_immediate(conn)
    try:
        c = conn.cursor()
        allocations: list[dict[str, Any]] = []
        for entity, _master_nid in targets:
            if entity.lower() in VIRTUAL_BUNDLE_IDS:
                continue
            ent_scope = (OFFICIAL_24_MASTERS.get(entity) or {}).get("scope") or normalize_canonical_scope(scope)
            try:
                alloc = _reserve_entity_in_tx(
                    c,
                    user_id=user_id,
                    email_clean=email_clean,
                    entity=entity,
                    scope=ent_scope,
                    is_vip=is_vip,
                    now_iso=now_iso,
                    outbox_prefix=outbox_prefix,
                )
                allocations.append(alloc)
            except CapacityExhaustedError as cap_err:
                logger.error("Capacity exhausted for entity=%s email=%s: %s", entity, email_clean, cap_err)
                # Continue reserving remaining entities in bundle; alert operator via caller
        if not in_existing_tx:
            conn.commit()
        return allocations
    except Exception:
        if not in_existing_tx:
            conn.rollback()
        raise


def relocate_on_capacity_full(
    conn: sqlite3.Connection,
    user_id: str,
    email: str,
    entity: str,
    scope: str,
    full_notebook_id: str,
    is_vip: bool = False,
    observed_viewers: int | None = None,
    old_outbox_id: str | None = None,
) -> dict[str, Any] | None:
    """Marks a genuinely full notebook 'draining' WITHOUT leaking seat count and
    atomically relocates the user to the next healthy active private clone.

    MUST ONLY be called on verified 'capacity_full' — NEVER on HTTP 429 rate-limit!
    """
    email_clean = (email or "").strip().lower()
    now_iso = _now_iso()
    _begin_immediate(conn)
    try:
        c = conn.cursor()
        old_nb = c.execute(
            "SELECT current_viewers FROM notebook_catalog WHERE id = ?",
            (full_notebook_id,),
        ).fetchone()
        if old_nb:
            # Release the failed seat reservation first, then anchor at observed/draining floor
            released_count = max(0, int(old_nb["current_viewers"] or 0) - 1)
            draining_count = max(released_count, int(observed_viewers or CAPACITY_FULL_THRESHOLD))
            c.execute(
                """
                UPDATE notebook_catalog
                SET status = 'draining', current_viewers = ?, observed_at_utc = ?, updated_at_utc = ?
                WHERE id = ?
                """,
                (draining_count, now_iso, now_iso, full_notebook_id),
            )

        sa = c.execute(
            "SELECT id, revision, history_json FROM seat_assignments WHERE lower(email) = ? AND upper(entity) = upper(?)",
            (email_clean, entity),
        ).fetchone()
        try:
            hist = json.loads(sa["history_json"]) if (sa and sa["history_json"]) else []
        except Exception:
            hist = []
        exclude = set(hist) | {full_notebook_id}

        cand = _select_next_healthy_candidate(c, entity=entity, is_vip=is_vip, exclude_ids=exclude)
        if not cand:
            if old_outbox_id:
                c.execute(
                    "UPDATE provisioning_outbox SET status = 'review_required', last_error = 'paid_waiting_capacity', updated_at_utc = ? WHERE id = ?",
                    (now_iso, old_outbox_id),
                )
            conn.commit()
            logger.error("Relocation failed: no healthy clone available for entity=%s email=%s", entity, email_clean)
            return None

        new_nid = cand["id"]
        new_rev = (int(sa["revision"] or 0) if sa else 0) + 1
        if new_nid not in hist:
            hist.append(new_nid)

        c.execute(
            "UPDATE notebook_catalog SET current_viewers = current_viewers + 1, updated_at_utc = ? WHERE id = ?",
            (now_iso, new_nid),
        )
        sa_id = sa["id"] if sa else f"seat_{hashlib.sha256(f'{email_clean}_{entity}'.encode()).hexdigest()[:16]}"
        c.execute(
            """
            INSERT INTO seat_assignments (
                id, user_id, email, entity, scope, notebook_id, status, revision, history_json, verified_at_utc, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, ?, ?, ?, 'provisioning', ?, ?, NULL, ?, ?)
            ON CONFLICT(email, entity) DO UPDATE SET
                notebook_id=excluded.notebook_id, status='provisioning', revision=excluded.revision,
                history_json=excluded.history_json, updated_at_utc=excluded.updated_at_utc
            """,
            (sa_id, user_id, email_clean, entity, scope, new_nid, new_rev, json.dumps(hist), now_iso, now_iso),
        )
        if old_outbox_id:
            c.execute(
                "UPDATE provisioning_outbox SET status = 'superseded', last_error = 'auto_failover_capacity_full', updated_at_utc = ? WHERE id = ?",
                (now_iso, old_outbox_id),
            )
        new_ob_id = f"reloc_{hashlib.sha256(f'{email_clean}_{entity}_{new_nid}_{new_rev}'.encode()).hexdigest()[:14]}"
        c.execute(
            """
            INSERT OR REPLACE INTO provisioning_outbox (
                id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc
            ) VALUES (?, ?, ?, ?, ?, 1, 0, 'pending', NULL, NULL, ?, ?)
            """,
            (new_ob_id, user_id, email_clean, new_nid, entity, now_iso, now_iso),
        )
        conn.commit()
        logger.warning(
            "Relocated %s (%s) from full notebook %s -> %s (clone_index=%s)",
            email_clean, entity, full_notebook_id[:8], new_nid[:8], cand["clone_index"],
        )
        return {
            "entity": entity,
            "notebook_id": new_nid,
            "is_master": bool(cand["is_master"]),
            "clone_index": int(cand["clone_index"] or 0),
            "outbox_id": new_ob_id,
            "relocated_from": full_notebook_id,
        }
    except Exception:
        conn.rollback()
        raise


def mark_seat_verified(
    conn: sqlite3.Connection,
    user_id: str,
    email: str,
    entity: str,
    notebook_id: str,
    observed_viewers: int | None = None,
    outbox_id: str | None = None,
    attempts: int = 1,
) -> None:
    """Marks a seat & outbox job verified ready after Google confirms viewer presence."""
    email_clean = (email or "").strip().lower()
    now_iso = _now_iso()
    _begin_immediate(conn)
    try:
        c = conn.cursor()
        mem_id = f"mem_{hashlib.sha256(f'{email_clean}_{notebook_id}'.encode()).hexdigest()[:16]}"
        c.execute(
            """
            INSERT OR REPLACE INTO access_memberships (
                id, user_id, email, notebook_id, entity, role, present_on_google, synced_at_utc
            ) VALUES (?, ?, ?, ?, ?, 'reader', 1, ?)
            """,
            (mem_id, user_id, email_clean, notebook_id, entity, now_iso),
        )
        c.execute(
            """
            UPDATE seat_assignments
            SET status = 'ready', verified_at_utc = ?, updated_at_utc = ?
            WHERE lower(email) = ? AND upper(entity) = upper(?) AND notebook_id = ?
            """,
            (now_iso, now_iso, email_clean, entity, notebook_id),
        )
        if observed_viewers is not None:
            new_status_sql = ", status = 'draining'" if observed_viewers >= CAPACITY_FULL_THRESHOLD else ""
            c.execute(
                f"""
                UPDATE notebook_catalog
                SET current_viewers = CASE WHEN current_viewers > ? THEN current_viewers ELSE ? END,
                    observed_at_utc = ?, updated_at_utc = ?{new_status_sql}
                WHERE id = ?
                """,
                (observed_viewers, observed_viewers, now_iso, now_iso, notebook_id),
            )
        if outbox_id:
            c.execute(
                """
                UPDATE provisioning_outbox
                SET status = 'completed', attempts = ?, claimed_by = NULL, claimed_at_utc = NULL, last_error = NULL, next_retry_at_utc = NULL, updated_at_utc = ?
                WHERE id = ?
                """,
                (attempts, now_iso, outbox_id),
            )
        conn.commit()
    except Exception:
        conn.rollback()
        raise


def mark_seat_revoked(
    conn: sqlite3.Connection,
    email: str,
    notebook_id: str,
    observed_viewers: int | None = None,
) -> None:
    """Updates membership, seat_assignments, and decrements occupied ONLY after verified Google removal."""
    email_clean = (email or "").strip().lower()
    now_iso = _now_iso()
    _begin_immediate(conn)
    try:
        c = conn.cursor()
        prev_mem = c.execute(
            "SELECT present_on_google FROM access_memberships WHERE lower(email) = ? AND notebook_id = ? LIMIT 1",
            (email_clean, notebook_id),
        ).fetchone()
        was_present = bool(prev_mem and prev_mem["present_on_google"] == 1)

        c.execute(
            "UPDATE access_memberships SET present_on_google = 0, synced_at_utc = ? WHERE lower(email) = ? AND notebook_id = ?",
            (now_iso, email_clean, notebook_id),
        )
        c.execute(
            """
            UPDATE seat_assignments
            SET status = 'revoked', updated_at_utc = ?
            WHERE lower(email) = ? AND notebook_id = ?
            """,
            (now_iso, email_clean, notebook_id),
        )
        if observed_viewers is not None:
            c.execute(
                "UPDATE notebook_catalog SET current_viewers = ?, observed_at_utc = ?, updated_at_utc = ? WHERE id = ?",
                (max(0, int(observed_viewers)), now_iso, now_iso, notebook_id),
            )
        elif was_present:
            c.execute(
                "UPDATE notebook_catalog SET current_viewers = CASE WHEN current_viewers > 0 THEN current_viewers - 1 ELSE 0 END, updated_at_utc = ? WHERE id = ?",
                (now_iso, notebook_id),
            )
        conn.commit()
    except Exception:
        conn.rollback()
        raise


def reconcile_draining_notebook_result(
    conn: sqlite3.Connection,
    notebook_id: str,
    is_public: bool,
    observed_viewers: int,
) -> str:
    """Updates a draining notebook from live observe() and restores it to 'active'
    when observed_viewers < DRAINING_RECOVERY_THRESHOLD (1900) and private.
    Returns the resulting status ('active', 'draining', or 'quarantined').
    """
    now_iso = _now_iso()
    if is_public:
        new_status = "quarantined"
    elif observed_viewers < DRAINING_RECOVERY_THRESHOLD:
        new_status = "active"
    else:
        new_status = "draining"

    _begin_immediate(conn)
    try:
        conn.execute(
            """
            UPDATE notebook_catalog
            SET current_viewers = ?, is_public = ?, status = ?, observed_at_utc = ?, updated_at_utc = ?
            WHERE id = ?
            """,
            (max(0, int(observed_viewers)), 1 if is_public else 0, new_status, now_iso, now_iso, notebook_id),
        )
        conn.commit()
        return new_status
    except Exception:
        conn.rollback()
        raise
