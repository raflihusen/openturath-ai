"""Skrip seed/registrasi kitab perdana Syarh al-Usus ke maktabah.db lokal."""
from __future__ import annotations

import json
from pathlib import Path

from app.config import load_settings
from app.db import Database, utc_now_iso
from app.otbook_crypto import b64u_decode, encrypt_kek_secret


def seed_syarh_al_usus() -> None:
    cfg = load_settings()
    db = Database(cfg.db_path)
    manifest_path = cfg.books_storage_dir / "syarh_al_usus" / "syarh_al_usus_v1_manifest.secret.json"
    if not manifest_path.exists():
        raise FileNotFoundError(f"Jalankan cli.pack_book terlebih dahulu: {manifest_path}")

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    cek = b64u_decode(manifest["cek_b64"])
    wrapped_cek = encrypt_kek_secret(cfg.kek, cek, manifest["book_id"], manifest["book_version"])
    now = utc_now_iso()

    with db.connect() as conn:
        conn.execute(
            """
            INSERT INTO books (
                book_id, book_version, series_id, series_title_id, series_title_ar,
                title_ar, title_id, title_en, author_ar, author_id, editor_ar, publisher_ar,
                language, synopsis_ar, synopsis_id, page_count, printed_page_offset, sample_pages,
                dimensions_cm, lessons_count, footnotes_count, toc_count, has_reflow,
                is_free, is_published, price_idr, regular_price_idr, price_usd,
                otbook_object_key, otbook_size, otbook_sha256, sample_object_key, cover_object_key,
                wrapped_cek_b64, sort_order, created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?)
            ON CONFLICT(book_id) DO UPDATE SET
                book_version = excluded.book_version,
                otbook_object_key = excluded.otbook_object_key,
                otbook_size = excluded.otbook_size,
                otbook_sha256 = excluded.otbook_sha256,
                sample_object_key = excluded.sample_object_key,
                cover_object_key = excluded.cover_object_key,
                wrapped_cek_b64 = excluded.wrapped_cek_b64,
                updated_at = excluded.updated_at
            """,
            (
                "syarh_al_usus",
                int(manifest["book_version"]),
                "fikih_tahawwulat",
                "Seri Fikih Tahawwulat",
                "سلسلة فقه التحولات",
                "شرح الأسس والمنطلقات",
                "Syarh al-Usus wa al-Munthalaqat",
                "Explanation of al-Usus wa al-Munthalaqat",
                "الحبيب أبو بكر العدني بن علي المشهور",
                "Al-Habib Abu Bakr al-'Adni ibn 'Ali al-Masyhur",
                "رفلي حسين",
                "مكتبة التراث المفتوح",
                "ar",
                "تسعةٌ وثلاثون درسًا علميًّا مستفيضًا في شرح كتاب «الأسس والمنطلقات» في فقه التحولات، مع ٧٧٨ حاشيةً محقّقةً و١١ مخططًا توضيحيًّا وخمسة فهارس علمية.",
                "Tiga puluh sembilan pelajaran ilmiah mendalam yang mensyarah kitab al-Usus wa al-Munthalaqat dalam disiplin Fikih Tahawwulat, lengkap dengan 778 catatan kaki tahkik, 11 infografis, dan 5 indeks ilmiah.",
                int(manifest["page_count"]),
                int(manifest["printed_page_offset"]),
                int(manifest["sample_pages"]),
                "17 × 24 cm",
                39,
                778,
                int(manifest["toc_count"]),
                1 if manifest["has_reflow"] else 0,
                149000,
                249000,
                9.0,
                f"syarh_al_usus/{manifest['otbook_filename']}",
                int(manifest["otbook_size"]),
                manifest["otbook_sha256"],
                f"syarh_al_usus/{manifest['sample_filename']}",
                f"syarh_al_usus/{manifest['cover_filename']}",
                wrapped_cek,
                now,
                now,
            ),
        )
    print(f"Registered syarh_al_usus into {cfg.db_path}")


if __name__ == "__main__":
    seed_syarh_al_usus()
