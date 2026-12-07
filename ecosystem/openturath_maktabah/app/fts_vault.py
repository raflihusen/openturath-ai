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

from app.arabic_text import normalize_arabic_search

MAX_SNIPPET_WORDS = 20
MAX_SEARCH_HITS = 40
_HI_OPEN = "\uE000"
_HI_CLOSE = "\uE001"
_MD_ARTIFACT_RE = re.compile(r"(?:^|\s)#{1,6}(?=\s|$)|[*_`\\]")


def _clean_snippet_source(text: str) -> str:
    """Bersihkan artefak Markdown (`###`, `*`, `\\`) dari cuplikan tanpa mengubah kata Arab."""
    cleaned = _MD_ARTIFACT_RE.sub(" ", text)
    return re.sub(r"\s+", " ", cleaned).strip()


def truncate_snippet_words(snippet: str, max_words: int = MAX_SNIPPET_WORDS) -> str:
    """Memastikan cuplikan API tetap pendek agar naskah Word tidak bisa disedot per halaman."""
    words = snippet.strip().split()
    if len(words) <= max_words:
        return " ".join(words)
    return " ".join(words[:max_words]) + " …"


def _extract_exact_phrase_snippet(display_text: str, query_words: list[str]) -> str | None:
    """Mencari kecocokan frasa persis berurutan pada `display_text` dan mengembalikan cuplikan singkat."""
    raw_words = _clean_snippet_source(display_text).split()
    if not raw_words or not query_words:
        return None
    norm_words = [normalize_arabic_search(w) for w in raw_words]
    n = len(query_words)

    for i in range(0, len(norm_words) - n + 1):
        # Lompati token kosong / hanya tanda baca jika ada, atau cek perbandingan lurus token kata
        if all(
            norm_words[i + k] == query_words[k]
            for k in range(n)
        ):
            before = max(0, i - 7)
            after = min(len(raw_words), i + n + 7)
            # Patuhi batas MAX_SNIPPET_WORDS
            while (after - before) > MAX_SNIPPET_WORDS:
                if (after - (i + n)) > (i - before):
                    after -= 1
                else:
                    before += 1
            parts: list[str] = []
            if before > 0:
                parts.append("…")
            for idx in range(before, after):
                token = raw_words[idx]
                if idx == i:
                    token = f"{_HI_OPEN}{token}"
                if idx == i + n - 1:
                    token = f"{token}{_HI_CLOSE}"
                parts.append(token)
            if after < len(raw_words):
                parts.append("…")
            return truncate_snippet_words(" ".join(parts))

    # Fallback jika ada satu raw word (misal terhubung tatwil/simbol) menghasilkan >= 2 norm subtokens
    flat_norms: list[str] = []
    flat_raw_idx: list[int] = []
    for raw_idx, nw in enumerate(norm_words):
        for sub in nw.split():
            if sub:
                flat_norms.append(sub)
                flat_raw_idx.append(raw_idx)
    for i in range(0, len(flat_norms) - n + 1):
        if flat_norms[i : i + n] == query_words:
            start_raw = flat_raw_idx[i]
            end_raw = flat_raw_idx[i + n - 1]
            before = max(0, start_raw - 5)
            after = min(len(raw_words), end_raw + 6)
            while (after - before) > MAX_SNIPPET_WORDS:
                if (after - (end_raw + 1)) > (start_raw - before):
                    after -= 1
                else:
                    before += 1
            parts = []
            if before > 0:
                parts.append("…")
            for idx in range(before, after):
                token = raw_words[idx]
                if idx == start_raw:
                    token = f"{_HI_OPEN}{token}"
                if idx == end_raw:
                    token = f"{token}{_HI_CLOSE}"
                parts.append(token)
            if after < len(raw_words):
                parts.append("…")
            return truncate_snippet_words(" ".join(parts))

    return None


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
        tokens = [
            re.sub(r'["*()]', "", tok).strip()
            for tok in norm.split()
        ]
        tokens = [t for t in tokens if t]
        if not tokens:
            return ""
        # Pencarian frasa persis ala Maktabah Syamilah (kata & urutan berurutan, toleran harakat/hamzah)
        phrase = " ".join(tokens[:12])
        return f'"{phrase}"'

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

        query_words = [
            re.sub(r'["*()]', "", tok).strip()
            for tok in normalize_arabic_search(query).split()
        ]
        query_words = [t for t in query_words if t][:12]

        placeholders = ",".join("?" for _ in target_books)
        sql = f"""
            SELECT book_id,
                   pdf_page,
                   printed_page,
                   chapter,
                   display_text,
                   snippet(pages_fts, 4, '\uE000', '\uE001', ' … ', 14) AS fallback_snip
            FROM pages_fts
            WHERE norm_text MATCH ?
              AND book_id IN ({placeholders})
            ORDER BY rank
            LIMIT ?
        """
        fetch_cap = min(160, capped_limit * 4) if len(query_words) >= 2 else capped_limit
        params: list[Any] = [fts_query, *target_books, fetch_cap]
        with self._connect() as conn:
            rows = conn.execute(sql, params).fetchall()

        hits: list[dict[str, Any]] = []
        for r in rows:
            display_txt = str(r["display_text"] or "")
            exact_snip = _extract_exact_phrase_snippet(display_txt, query_words)
            if exact_snip is None and len(query_words) >= 2:
                # Hindari false positive akibat kata terpisah tanpa urutan persis
                continue
            final_snip = exact_snip or _clean_snippet_source(
                truncate_snippet_words(str(r["fallback_snip"] or ""))
            )
            hits.append(
                {
                    "book_id": str(r["book_id"]),
                    "pdf_page": int(r["pdf_page"]),
                    "printed_page": int(r["printed_page"]),
                    "chapter": str(r["chapter"] or ""),
                    "snippet": final_snip,
                }
            )
            if len(hits) >= capped_limit:
                break
        return hits
