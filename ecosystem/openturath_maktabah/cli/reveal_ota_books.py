#!/usr/bin/env python3
"""
Reveal/Hide Kitab OTA di VPS Produksi (Maktabah Fikih Tahawwulat).

Mengatur flag `is_published` di `data/maktabah.db` agar kitab OTA dapat
dimunculkan bertahap (satu-satu / per batch kecil) tanpa menyentuh berkas
`.otbook`, sampul, TOC, maupun indeks FTS. Katalog publik, lisensi,
checkout, TOC, dan pencarian server semuanya hanya melayani kitab dengan
`is_published = 1`, jadi perubahan langsung terlihat tanpa restart service.

Penggunaan di VPS (`/opt/openturath_maktabah`), contoh:
  PYTHONPATH=. .venv/bin/python cli/reveal_ota_books.py --list
  PYTHONPATH=. .venv/bin/python cli/reveal_ota_books.py --next 3
  PYTHONPATH=. .venv/bin/python cli/reveal_ota_books.py --show jani_alqitaf
  PYTHONPATH=. .venv/bin/python cli/reveal_ota_books.py --hide jani_alqitaf

Catatan: `load_settings()` hanya membaca environment variable; skrip ini
memuat `.env` side-file aplikasi bila `python-dotenv` tersedia.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

try:  # Muat .env aplikasi bila tersedia (identik dengan EnvironmentFile systemd).
    from dotenv import load_dotenv

    load_dotenv(Path(__file__).resolve().parent.parent / ".env")
except Exception:
    pass

from app.config import load_settings
from app.db import Database, utc_now_iso


def _published_count(conn) -> int:
    return int(conn.execute("SELECT COUNT(*) FROM books WHERE is_published = 1").fetchone()[0])


def _set_published(conn, book_ids: list[str], published: int) -> list[str]:
    now = utc_now_iso()
    changed: list[str] = []
    for bid in book_ids:
        cur = conn.execute(
            "UPDATE books SET is_published = ?, updated_at = ? WHERE book_id = ? AND is_published != ?",
            (published, now, bid, published),
        )
        if cur.rowcount:
            changed.append(bid)
    return changed


def main() -> None:
    parser = argparse.ArgumentParser(description="Munculkan/sembunyikan kitab OTA secara bertahap di katalog produksi")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--list", action="store_true", help="Tampilkan kitab yang sedang tersembunyi (is_published=0)")
    group.add_argument("--next", type=int, metavar="N", help="Munculkan N kitab tersembunyi berikutnya (urut sort_order)")
    group.add_argument("--show", nargs="+", metavar="BOOK_ID", help="Munculkan kitab tertentu")
    group.add_argument("--hide", nargs="+", metavar="BOOK_ID", help="Sembunyikan kitab tertentu")
    args = parser.parse_args()

    cfg = load_settings()
    db = Database(cfg.db_path)

    with db.connect() as conn:
        if args.list:
            rows = conn.execute(
                "SELECT book_id, series_id, sort_order FROM books WHERE is_published = 0 ORDER BY sort_order ASC, book_id ASC"
            ).fetchall()
            print(f"Tersembunyi: {len(rows)} kitab")
            for r in rows:
                print(f"  {r['book_id']}  [{r['series_id']}] sort={r['sort_order']}")
            print(f"Terbit saat ini: {_published_count(conn)}")
            return

        if args.next is not None:
            if args.next <= 0:
                parser.error("--next harus bilangan positif")
            rows = conn.execute(
                "SELECT book_id FROM books WHERE is_published = 0 ORDER BY sort_order ASC, book_id ASC LIMIT ?",
                (args.next,),
            ).fetchall()
            targets = [r["book_id"] for r in rows]
            changed = _set_published(conn, targets, 1)
            print(f"Dimunculkan ({len(changed)}): {', '.join(changed) or '-'}")
        elif args.show:
            changed = _set_published(conn, list(args.show), 1)
            print(f"Dimunculkan: {', '.join(changed) or '-'}")
        else:  # args.hide
            changed = _set_published(conn, list(args.hide), 0)
            print(f"Disembunyikan: {', '.join(changed) or '-'}")

        print(f"Total terbit sekarang: {_published_count(conn)}")


if __name__ == "__main__":
    main()
