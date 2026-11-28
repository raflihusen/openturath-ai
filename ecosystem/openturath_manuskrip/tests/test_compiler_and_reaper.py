"""Unit tests for compiler (.docx RTL, .pdf, .txt, kuitansi.pdf, ZIP), H+30 reaper, and encrypted ledger backup."""
import zipfile
from dataclasses import replace
from datetime import datetime, timedelta, timezone
from pathlib import Path

from app.config import load_settings
from app.db import Database
from cron.backup_ledger import create_encrypted_ledger_backup, decrypt_ledger_backup
from cron.reaper_30d import run_reaper
from worker.compiler import package_order_zip


def test_compiler_produces_rtl_docx_pdf_txt_receipt_and_zip(tmp_path: Path):
    order = {
        "id": "OTM-20261202-001",
        "customer_name": "Peneliti Turath",
        "customer_email": "p@example.com",
        "script_type": "handwritten",
        "include_complete": True,
        "actual_word_count": 1240,
        "cap_amount_idr": 55000,
        "final_amount_idr": 49600,
    }
    pages = [
        {
            "page_no": 1,
            "spread_side": "single",
            "word_count": 40,
            "paragraphs": ["شكر نعمة البصر. لا تستسهلون."],
            "verses": [["تموت الخبايا في الزوايا وما لها", "من الناس بين الناس في الناس ذاكر"]],
            "footnotes": ["(١) رتوش: تعبير حضرمي دارج."],
            "qc_flags": [],
            "notes": [],
            "unreadable_marks": 0,
        }
    ]
    res = package_order_zip(order, pages, tmp_path / "final", "OTM-20261202-001.zip", include_receipt=True, dp_paid_idr=25000)
    zip_path = Path(res["zip_path"])
    assert zip_path.exists()
    with zipfile.ZipFile(zip_path) as zf:
        names = set(zf.namelist())
        assert "OTM-20261202-001.docx" in names
        assert "OTM-20261202-001.pdf" in names
        assert "OTM-20261202-001.txt" in names
        assert "OTM-20261202-001_laporan_naskah.txt" in names
        assert "kuitansi.pdf" in names

    # Check .docx contains RTL w:bidi and 2-syatr w:bidiVisual XML
    with zipfile.ZipFile(res["docx_path"]) as dz:
        doc_xml = dz.read("word/document.xml").decode("utf-8")
        assert "w:bidi" in doc_xml
        assert "w:bidiVisual" in doc_xml
        assert "Scheherazade New" in doc_xml


def test_reaper_30d_and_encrypted_backup_excludes_scans(tmp_path: Path):
    base = load_settings()
    settings = replace(
        base,
        env="test",
        data_dir=tmp_path / "data",
        storage_dir=tmp_path / "storage",
        backup_encryption_key="test-backup-secret-key",
    )
    db = Database(settings.db_path)

    old_ts = (datetime.now(timezone.utc) - timedelta(days=32)).strftime("%Y-%m-%dT%H:%M:%SZ")
    h3_ts = (datetime.now(timezone.utc) - timedelta(days=3)).strftime("%Y-%m-%dT%H:%M:%SZ")

    with db.connect() as conn:
        conn.execute(
            """
            INSERT INTO orders (id, magic_token_hash, customer_name, customer_email, customer_email_norm,
                status, estimated_amount_idr, final_amount_idr, completed_at, created_at, updated_at)
            VALUES ('OTM-OLD-001', 'h', 'A', 'a@example.com', 'a@example.com', 'DELIVERED', 100000, 100000, ?, ?, ?)
            """,
            (old_ts, old_ts, old_ts),
        )
        conn.execute(
            """
            INSERT INTO orders (id, magic_token_hash, customer_name, customer_email, customer_email_norm,
                status, estimated_amount_idr, final_amount_idr, owner_acc_at, created_at, updated_at)
            VALUES ('OTM-UNPAID-002', 'h', 'B', 'b@example.com', 'b@example.com', 'AWAITING_BALANCE', 200000, 200000, ?, ?, ?)
            """,
            (h3_ts, h3_ts, h3_ts),
        )

    # Place customer scan + ZIP + receipt on disk
    old_dir = settings.orders_dir / "OTM-OLD-001"
    (old_dir / "full_in").mkdir(parents=True)
    (old_dir / "final").mkdir(parents=True)
    (old_dir / "full_in" / "secret_scan.pdf").write_bytes(b"%PDF-1.7 secret")
    (old_dir / "final" / "OTM-OLD-001.zip").write_bytes(b"PK\x03\x04zip")
    (old_dir / "final" / "kuitansi.pdf").write_bytes(b"%PDF-1.7 kuitansi")

    # 1. Encrypted backup BEFORE purge must still exclude customer scans & ZIP!
    bkp = create_encrypted_ledger_backup(settings, dest_dir=tmp_path / "backups")
    extracted = decrypt_ledger_backup(Path(bkp["backup_path"]), settings.backup_encryption_key, tmp_path / "restored")
    assert "manuskrip.db" in extracted
    assert "receipts/OTM-OLD-001_kuitansi.pdf" in extracted
    assert all("secret_scan" not in n and not n.endswith(".zip") for n in extracted)

    # 2. Reaper dry-run leaves files untouched
    dry = run_reaper(settings, apply=False)
    assert "OTM-OLD-001" in dry["purged_orders"]
    assert "OTM-UNPAID-002" in dry["reminders_h2"]
    assert (old_dir / "full_in" / "secret_scan.pdf").exists()

    # 3. Reaper --apply deletes scans & ZIP, preserves kuitansi.pdf, transitions to PURGED_30D, sends H+2 reminder
    real = run_reaper(settings, apply=True)
    assert "OTM-OLD-001" in real["purged_orders"]
    assert not (old_dir / "full_in").exists()
    assert not (old_dir / "final" / "OTM-OLD-001.zip").exists()
    assert (old_dir / "final" / "kuitansi.pdf").exists()
    assert db.get_order("OTM-OLD-001")["status"] == "PURGED_30D"
    assert db.get_order("OTM-UNPAID-002")["reminder_h2_sent_at"] is not None
