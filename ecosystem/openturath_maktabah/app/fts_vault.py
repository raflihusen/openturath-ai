"""Server-Side FTS5 Vault untuk Pencarian Aman (Zero-Word-On-Client).

Seluruh teks bersih hasil ekstraksi Word `.docx` HANYA disimpan di database FTS5 sisi server.
Klien tidak pernah mengunduh paragraf lengkap; endpoint search hanya mengembalikan
cuplikan kontekstual singkat (maksimal 18 kata) + nomor halaman PDF agar pengguna langsung
melompat ke halaman kitab terenkripsi.
"""
from __future__ import annotations

import re
import sqlite3
from pathlib import Path
from typing import Any

from app.arabic_text import arabic_light_stem, expand_tahawwulat_concepts, normalize_arabic_search

MAX_SNIPPET_WORDS = 18
MAX_SEARCH_HITS = 40


def truncate_snippet_words(snippet: str, max_words: int = MAX_SNIPPET_WORDS) -> str:
    """Memastikan cuplikan API tetap pendek agar naskah Word tidak bisa disedot per halaman."""
    words = snippet.strip().split()
    if len(words) <= max_words:
        return " ".join(words)
    return " ".join(words[:max_words]) + " …"


class ServerFtsVault:
    def __init__(self, db_path: Path) -> None:
        self.db_path = db_path
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._init_schema()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(str(self.db_path), timeout=20.0, isolation_level=None)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_schema(self) -> None:
        with self._connect() as conn:
            conn.execute("PRAGMA journal_mode = WAL;")
            conn.execute(
                """
                CREATE VIRTUAL TABLE IF NOT EXISTS pages_fts USING fts5(
                    book_id UNINDEXED,
                    pdf_page UNINDEXED,
                    printed_page UNINDEXED,
                    chapter,
                    display_text,
                    norm_text
                );
                """
            )

    def replace_book_pages(self, book_id: str, pages: list[dict[str, Any]]) -> int:
        with self._connect() as conn:
            conn.execute("BEGIN IMMEDIATE;")
            try:
                conn.execute("DELETE FROM pages_fts WHERE book_id = ?", (book_id,))
                rows = [
                    (
                        book_id,
                        int(p.get("pdf_page", 1)),
                        int(p.get("printed_page", p.get("pdf_page", 1))),
                        str(p.get("chapter") or ""),
                        str(p.get("display_text") or ""),
                        str(p.get("norm_text") or ""),
                    )
                    for p in pages
                    if str(p.get("norm_text") or "").strip()
                ]
                conn.executemany(
                    """
                    INSERT INTO pages_fts (book_id, pdf_page, printed_page, chapter, display_text, norm_text)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    rows,
                )
                conn.execute("COMMIT;")
                return len(rows)
            except Exception:
                conn.execute("ROLLBACK;")
                raise

    @staticmethod
    def build_fts_query(raw_query: str) -> str:
        norm = normalize_arabic_search(raw_query)
        exp = expand_tahawwulat_concepts(norm)
        words = exp["words"]
        if not words:
            return ""
        # Bangun grup AND untuk tiap kata kueri agar kata ganda akurat + tangkap akar & sinonim konsep
        groups: list[str] = []
        concepts = exp["concepts"]
        has_latin = any("a" <= ch <= "z" for ch in norm)
        for tok in words[:5]:
            safe_tok = re.sub(r'["*()]', "", tok)
            if not safe_tok:
                continue
            stem = re.sub(r'["*()]', "", arabic_light_stem(safe_tok))
            alts = [f'"{safe_tok}"*']
            if stem and stem != safe_tok and len(stem) >= 3:
                alts.append(f'"{stem}"*')
            if has_latin and concepts:
                for c in concepts[:4]:
                    cs = re.sub(r'["*()]', "", c)
                    if cs and f'"{cs}"*' not in alts:
                        alts.append(f'"{cs}"*')
            if len(alts) == 1:
                groups.append(alts[0])
            else:
                groups.append("(" + " OR ".join(alts) + ")")

        # Jika kueri murni Arab tanpa Latin dan ada konsep terkait, tambahkan grup opsional ringan
        if not groups and concepts:
            return "(" + " OR ".join(f'"{re.sub(r"""["*()]""", "", c)}"*' for c in concepts[:5]) + ")"
        return " AND ".join(groups)

    def search(
        self,
        *,
        query: str,
        allowed_book_ids: list[str],
        book_id: str | None = None,
        limit: int = 30,
    ) -> list[dict[str, Any]]:
        fts_query = self.build_fts_query(query)
        if not fts_query or not allowed_book_ids:
            return []

        capped_limit = max(1, min(MAX_SEARCH_HITS, int(limit)))
        if book_id:
            if book_id not in allowed_book_ids:
                return []
            target_books = [book_id]
        else:
            target_books = list(dict.fromkeys(allowed_book_ids))

        placeholders = ",".join("?" for _ in target_books)
        sql = f"""
            SELECT book_id,
                   pdf_page,
                   printed_page,
                   chapter,
                   snippet(pages_fts, 4, '«', '»', ' … ', 14) AS raw_snip
            FROM pages_fts
            WHERE norm_text MATCH ?
              AND book_id IN ({placeholders})
            ORDER BY rank
            LIMIT ?
        """
        params: list[Any] = [fts_query, *target_books, capped_limit]
        with self._connect() as conn:
            rows = conn.execute(sql, params).fetchall()

        hits: list[dict[str, Any]] = []
        for r in rows:
            hits.append(
                {
                    "book_id": str(r["book_id"]),
                    "pdf_page": int(r["pdf_page"]),
                    "printed_page": int(r["printed_page"]),
                    "chapter": str(r["chapter"] or ""),
                    "snippet": truncate_snippet_words(str(r["raw_snip"] or "")),
                }
            )
        return hits
