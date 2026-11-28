"""Daily 02:00 WIB Cron Reaper: purge scans/zips at H+30 (keep metadata & kuitansi) + H+2/H+7 unpaid reminders.

Defaults to DRY-RUN. Pass --apply (or REAPER_APPLY=1) to execute deletions and send emails.
"""
from __future__ import annotations

import argparse
import logging
import os
import shutil
from datetime import datetime, timedelta, timezone
from typing import Any

from app.config import Settings, load_settings
from app.db import Database, utc_now_iso
from app.mailer import Mailer

logger = logging.getLogger("openturath.manuskrip.reaper")


def _parse_iso(ts: str | None) -> datetime | None:
    if not ts:
        return None
    try:
        return datetime.strptime(ts, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def run_reaper(
    settings: Settings | None = None,
    apply: bool = False,
    now_utc: datetime | None = None,
) -> dict[str, Any]:
    cfg = settings or load_settings()
    db = Database(cfg.db_path)
    mailer = Mailer(cfg)
    now = now_utc or datetime.now(timezone.utc)

    purged_orders: list[str] = []
    reminders_h2: list[str] = []
    reminders_h7: list[str] = []

    with db.connect() as conn:
        rows = conn.execute(
            "SELECT * FROM orders WHERE status != 'PURGED_30D'"
        ).fetchall()

    for row in rows:
        order = dict(row)
        oid = order["id"]
        ref_dt = _parse_iso(order.get("completed_at")) or _parse_iso(order.get("owner_acc_at")) or _parse_iso(order.get("updated_at"))
        if not ref_dt:
            continue
        age = now - ref_dt

        # 1. H+30 purge for DELIVERED, AWAITING_BALANCE (abandoned after DP), or stale TRIAL_DELIVERED
        if order["status"] in {"DELIVERED", "AWAITING_BALANCE", "TRIAL_DELIVERED"} and age >= timedelta(days=30):
            purged_orders.append(oid)
            if apply:
                odir = cfg.orders_dir / oid
                for sub in ("chunks", "trial_in", "trial_out", "full_in", "pages", "revisions", "trial_work", "sample_work", "full_work"):
                    shutil.rmtree(odir / sub, ignore_errors=True)
                (odir / "final" / f"{oid}.zip").unlink(missing_ok=True)
                # Keep kuitansi.pdf and SQLite row!
                db.transition_order(oid, "PURGED_30D", purged_at=utc_now_iso())
            continue

        # 2. H+2 & H+7 reminders for unpaid balance after owner ACC
        if order["status"] == "AWAITING_BALANCE":
            dp_paid = db.get_paid_dp_amount(oid)
            final_amt = int(order.get("final_amount_idr") or order.get("estimated_amount_idr") or 0)
            remaining = max(0, final_amt - dp_paid)

            if age >= timedelta(days=7) and not order.get("reminder_h7_sent_at"):
                reminders_h7.append(oid)
                if apply:
                    mailer.send_unpaid_reminder(order["customer_email"], order["customer_name"], oid, "H+7", remaining)
                    with db.connect() as conn:
                        conn.execute("UPDATE orders SET reminder_h7_sent_at = ? WHERE id = ?", (utc_now_iso(), oid))
            elif age >= timedelta(days=2) and not order.get("reminder_h2_sent_at"):
                reminders_h2.append(oid)
                if apply:
                    mailer.send_unpaid_reminder(order["customer_email"], order["customer_name"], oid, "H+2", remaining)
                    with db.connect() as conn:
                        conn.execute("UPDATE orders SET reminder_h2_sent_at = ? WHERE id = ?", (utc_now_iso(), oid))

    return {
        "apply": apply,
        "purged_orders": purged_orders,
        "reminders_h2": reminders_h2,
        "reminders_h7": reminders_h7,
        "outbox_count": len(mailer.outbox),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="OpenTurath Manuskrip H+30 Reaper & Unpaid Reminder")
    parser.add_argument("--apply", action="store_true", help="Execute deletions and send emails (default: dry-run)")
    args = parser.parse_args()
    do_apply = args.apply or os.getenv("REAPER_APPLY", "0") == "1"
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    report = run_reaper(apply=do_apply)
    logger.info("Reaper finished: %s", report)


if __name__ == "__main__":
    main()
