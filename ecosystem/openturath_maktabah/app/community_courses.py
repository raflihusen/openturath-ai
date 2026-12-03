"""Router FastAPI untuk Komunitas Artikel, Modul Belajar & Studio Admin Ngaji Tahawwulat."""
from __future__ import annotations

import html
import json
import re
import secrets
import time
from collections import defaultdict
from pathlib import Path
from typing import Any, Callable

from fastapi import APIRouter, Depends, File, Header, HTTPException, Query, UploadFile
from fastapi.responses import FileResponse, HTMLResponse
from pydantic import BaseModel, Field

from app.config import Settings
from app.db import Database, utc_now_iso
from app.security import is_admin_email, is_vip_email, verify_session_token


def _slugify(text: str) -> str:
    base = re.sub(r"[^a-z0-9]+", "-", text.lower().strip()).strip("-")
    if not base:
        base = "tulisan"
    return f"{base[:48]}-{secrets.token_hex(3)}"


def _reading_minutes(body: str) -> int:
    words = len(body.split())
    return max(1, (words + 179) // 180)


def _extract_pdf_toc_and_pages(pdf_path: Path) -> tuple[int, list[dict[str, Any]]]:
    """Mengekstrak jumlah halaman dan Daftar Isi (outline/TOC) otomatis dari PDF."""
    try:
        import pymupdf  # type: ignore

        doc = pymupdf.open(str(pdf_path))
        page_count = len(doc)
        toc = [
            {
                "id": idx + 1,
                "level": int(lvl),
                "title": str(title).strip(),
                "pdf_page": max(1, int(page)),
                "printed_page": max(1, int(page)),
            }
            for idx, (lvl, title, page) in enumerate(doc.get_toc(simple=True))
            if str(title).strip()
        ]
        doc.close()
        return page_count, toc
    except Exception:
        pass

    try:
        import pypdf  # type: ignore

        reader = pypdf.PdfReader(str(pdf_path))
        page_count = len(reader.pages)
        toc: list[dict[str, Any]] = []

        def walk(items: Any, level: int) -> None:
            for item in items:
                if isinstance(item, list):
                    walk(item, level + 1)
                else:
                    try:
                        title = str(getattr(item, "title", "")).strip()
                        page_num = reader.get_destination_page_number(item) + 1
                        if title:
                            toc.append({
                                "id": len(toc) + 1,
                                "level": level,
                                "title": title,
                                "pdf_page": max(1, page_num),
                                "printed_page": max(1, page_num),
                            })
                    except Exception:
                        continue

        outline = getattr(reader, "outline", None)
        if outline:
            walk(outline, 1)
        return page_count, toc
    except Exception:
        return 0, []


class CreatePostIn(BaseModel):
    post_type: str = Field(default="article", pattern="^(article|note)$")
    title: str = ""
    excerpt: str = ""
    body_md: str = Field(..., min_length=1, max_length=60000)
    cover_image_url: str = ""
    topic: str = "Fikih Tahawwulat"
    linked_book_id: str = ""
    linked_lesson_id: str = ""
    is_pinned: bool = False
    is_published: bool = True


class UpdatePostIn(BaseModel):
    post_type: str | None = Field(default=None, pattern="^(article|note)$")
    title: str | None = None
    excerpt: str | None = None
    body_md: str | None = None
    cover_image_url: str | None = None
    topic: str | None = None
    linked_book_id: str | None = None
    linked_lesson_id: str | None = None
    is_pinned: bool | None = None
    is_published: bool | None = None


class CreateCommentIn(BaseModel):
    body: str = Field(..., min_length=1, max_length=4000)
    parent_comment_id: int | None = None


class CreateCourseIn(BaseModel):
    course_id: str = ""
    order_index: int = 1
    title: str = Field(..., min_length=2, max_length=200)
    title_ar: str = ""
    subtitle: str = ""
    description_md: str = ""
    cover_url: str = ""
    is_free: bool = True
    price_idr: int = 0
    regular_price_idr: int = 0
    is_published: bool = True


class CreateSectionIn(BaseModel):
    section_id: str = ""
    order_index: int = 1
    title: str = Field(..., min_length=1, max_length=200)
    title_ar: str = ""


class CreateLessonIn(BaseModel):
    lesson_id: str = ""
    section_id: str
    order_index: int = 1
    title: str = Field(..., min_length=1, max_length=220)
    title_ar: str = ""
    lesson_type: str = Field(default="pdf", pattern="^(pdf|article|audio)$")
    summary_md: str = ""
    pdf_url: str = ""
    pdf_page_count: int = 0
    toc: list[dict[str, Any]] = Field(default_factory=list)
    audio_url: str = ""
    duration_minutes: int = 0
    is_preview: bool = False


class UpdateTocIn(BaseModel):
    toc: list[dict[str, Any]] = Field(default_factory=list)


class LessonProgressIn(BaseModel):
    is_completed: bool | None = None
    last_pdf_page: int | None = Field(default=None, ge=1)


def build_community_courses_router(
    cfg: Settings,
    db: Database,
    get_current_user: Callable[..., dict[str, Any]],
) -> APIRouter:
    router = APIRouter(prefix="/api/v1/maktabah", tags=["community", "courses", "admin-studio"])
    lessons_storage_dir = cfg.storage_dir / "lessons"
    lessons_storage_dir.mkdir(parents=True, exist_ok=True)

    # Anti-spam sliding window rate limiter (in-memory per user & action)
    rate_buckets: dict[str, list[float]] = defaultdict(list)

    def check_rate_limit(key: str, max_hits: int, window_sec: float = 60.0) -> None:
        now = time.monotonic()
        bucket = [t for t in rate_buckets[key] if now - t < window_sec]
        if len(bucket) >= max_hits:
            raise HTTPException(
                status_code=429,
                detail={"reason": "rate_limited", "message": "Terlalu cepat. Tunggu beberapa saat lalu coba lagi."},
            )
        bucket.append(now)
        rate_buckets[key] = bucket

    def optional_user(authorization: str | None = Header(default=None)) -> dict[str, Any] | None:
        if not authorization or not authorization.lower().startswith("bearer "):
            return None
        token = authorization.split(" ", 1)[1].strip()
        payload = verify_session_token(cfg, token)
        if not payload or not payload.get("email"):
            return None
        email = str(payload["email"])
        return db.ensure_user(email, is_vip=is_vip_email(email), is_admin=is_admin_email(email))

    def _is_user_admin(user: dict[str, Any] | None) -> bool:
        if not user:
            return False
        return str(user.get("role", "")) == "admin" or is_admin_email(str(user.get("email", "")))

    def require_author_or_admin(
        authorization: str | None = Header(default=None),
        x_admin_token: str | None = Header(default=None),
    ) -> dict[str, Any]:
        if x_admin_token and x_admin_token == cfg.admin_token:
            return {"email": "admin@openturath.id", "name": "Penulis Ngaji Tahawwulat", "role": "admin", "is_vip": 1}
        user = optional_user(authorization)
        if _is_user_admin(user):
            return user  # type: ignore[return-value]
        raise HTTPException(
            status_code=403,
            detail={"reason": "admin_only", "message": "Hanya akun Admin/Penulis yang dapat mengelola konten ini."},
        )

    def _serialize_post(
        row: Any,
        liked_ids: set[int],
        bookmarked_ids: set[int],
        include_body: bool = False,
    ) -> dict[str, Any]:
        d = dict(row)
        pid = int(d["id"])
        excerpt = d["excerpt"].strip()
        if not excerpt:
            plain = re.sub(r"[#*_`>\[\]()]", "", d["body_md"]).strip()
            excerpt = plain[:220] + ("…" if len(plain) > 220 else "")
        out = {
            "id": pid,
            "slug": d["slug"],
            "author_email": d["author_email"],
            "author_name": d["author_name"] or "Penulis",
            "post_type": d["post_type"],
            "title": d["title"],
            "excerpt": excerpt,
            "cover_image_url": d["cover_image_url"],
            "topic": d["topic"],
            "linked_book_id": d["linked_book_id"],
            "linked_lesson_id": d["linked_lesson_id"],
            "is_pinned": bool(d["is_pinned"]),
            "is_published": bool(d["is_published"]),
            "likes_count": int(d["likes_count"]),
            "comments_count": int(d["comments_count"]),
            "reading_minutes": _reading_minutes(d["body_md"]),
            "liked_by_me": pid in liked_ids,
            "bookmarked_by_me": pid in bookmarked_ids,
            "share_url": f"{cfg.base_url}/api/v1/maktabah/share/post/{d['slug']}",
            "created_at": d["created_at"],
            "updated_at": d["updated_at"],
        }
        if include_body:
            out["body_md"] = d["body_md"]
        return out

    # ══════════════════════════════════════════════════════════════════════════
    # ADMIN STUDIO OVERVIEW & MANAGEMENT
    # ══════════════════════════════════════════════════════════════════════════

    @router.get("/admin/overview")
    def admin_overview(admin: dict[str, Any] = Depends(require_author_or_admin)) -> dict[str, Any]:
        del admin
        with db.connect() as conn:
            users_count = int(conn.execute("SELECT COUNT(*) AS n FROM users").fetchone()["n"])
            pub_posts = int(conn.execute("SELECT COUNT(*) AS n FROM community_posts WHERE is_published = 1").fetchone()["n"])
            draft_posts = int(conn.execute("SELECT COUNT(*) AS n FROM community_posts WHERE is_published = 0").fetchone()["n"])
            total_likes = int(conn.execute("SELECT COUNT(*) AS n FROM community_likes").fetchone()["n"])
            total_comments = int(conn.execute("SELECT COUNT(*) AS n FROM community_comments WHERE deleted_at IS NULL").fetchone()["n"])
            courses_count = int(conn.execute("SELECT COUNT(*) AS n FROM courses").fetchone()["n"])
            lessons_count = int(conn.execute("SELECT COUNT(*) AS n FROM course_lessons").fetchone()["n"])
            completed_lessons = int(
                conn.execute("SELECT COUNT(*) AS n FROM course_lesson_progress WHERE is_completed = 1").fetchone()["n"]
            )
        return {
            "users_count": users_count,
            "published_posts": pub_posts,
            "draft_posts": draft_posts,
            "total_likes": total_likes,
            "total_comments": total_comments,
            "courses_count": courses_count,
            "lessons_count": lessons_count,
            "completed_lessons": completed_lessons,
        }

    @router.get("/admin/community/posts")
    def admin_list_all_posts(
        admin: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del admin
        with db.connect() as conn:
            rows = conn.execute(
                "SELECT * FROM community_posts ORDER BY is_published ASC, is_pinned DESC, updated_at DESC LIMIT 100"
            ).fetchall()
        return {"posts": [_serialize_post(r, set(), set(), include_body=True) for r in rows]}

    # ══════════════════════════════════════════════════════════════════════════
    # PILAR 2 — KOMUNITAS & ARTIKEL
    # ══════════════════════════════════════════════════════════════════════════

    @router.get("/community/posts")
    def list_community_posts(
        post_type: str = Query(default=""),
        topic: str = Query(default=""),
        bookmarked_only: bool = Query(default=False),
        limit: int = Query(default=30, ge=1, le=100),
        user: dict[str, Any] | None = Depends(optional_user),
    ) -> dict[str, Any]:
        email = str(user["email"]) if user else ""
        with db.connect() as conn:
            liked_ids = {
                int(r["post_id"])
                for r in (
                    conn.execute("SELECT post_id FROM community_likes WHERE user_email = ?", (email,)).fetchall()
                    if email
                    else []
                )
            }
            bookmarked_ids = {
                int(r["post_id"])
                for r in (
                    conn.execute("SELECT post_id FROM community_bookmarks WHERE user_email = ?", (email,)).fetchall()
                    if email
                    else []
                )
            }
            where = ["is_published = 1"]
            params: list[Any] = []
            if post_type in {"article", "note"}:
                where.append("post_type = ?")
                params.append(post_type)
            if topic.strip():
                where.append("topic = ?")
                params.append(topic.strip())
            if bookmarked_only:
                if not email:
                    return {"posts": [], "topics": []}
                where.append("id IN (SELECT post_id FROM community_bookmarks WHERE user_email = ?)")
                params.append(email)

            sql = f"""
                SELECT * FROM community_posts
                WHERE {' AND '.join(where)}
                ORDER BY is_pinned DESC, created_at DESC
                LIMIT ?
            """
            params.append(limit)
            rows = conn.execute(sql, tuple(params)).fetchall()
            topics = [
                str(r["topic"])
                for r in conn.execute(
                    "SELECT DISTINCT topic FROM community_posts WHERE is_published = 1 AND topic != '' ORDER BY topic"
                ).fetchall()
            ]
        return {
            "posts": [_serialize_post(r, liked_ids, bookmarked_ids, include_body=False) for r in rows],
            "topics": topics,
        }

    @router.get("/community/posts/{post_id}")
    def get_community_post(
        post_id: int,
        user: dict[str, Any] | None = Depends(optional_user),
    ) -> dict[str, Any]:
        email = str(user["email"]) if user else ""
        with db.connect() as conn:
            row = conn.execute("SELECT * FROM community_posts WHERE id = ?", (post_id,)).fetchone()
            if not row:
                raise HTTPException(status_code=404, detail="Tulisan tidak ditemukan.")
            if int(row["is_published"]) == 0 and not _is_user_admin(user):
                raise HTTPException(status_code=404, detail="Tulisan tidak ditemukan.")
            liked_ids = (
                {post_id}
                if email
                and conn.execute(
                    "SELECT 1 FROM community_likes WHERE post_id = ? AND user_email = ?", (post_id, email)
                ).fetchone()
                else set()
            )
            bookmarked_ids = (
                {post_id}
                if email
                and conn.execute(
                    "SELECT 1 FROM community_bookmarks WHERE post_id = ? AND user_email = ?", (post_id, email)
                ).fetchone()
                else set()
            )
            c_rows = conn.execute(
                """
                SELECT * FROM community_comments
                WHERE post_id = ? AND deleted_at IS NULL
                ORDER BY created_at ASC
                """,
                (post_id,),
            ).fetchall()
        comments = [
            {
                "id": int(c["id"]),
                "post_id": int(c["post_id"]),
                "parent_comment_id": int(c["parent_comment_id"]) if c["parent_comment_id"] is not None else None,
                "user_email": c["user_email"],
                "user_name": c["user_name"] or c["user_email"].split("@")[0],
                "is_author": bool(c["is_author"]),
                "body": c["body"],
                "created_at": c["created_at"],
            }
            for c in c_rows
        ]
        return {
            "post": _serialize_post(row, liked_ids, bookmarked_ids, include_body=True),
            "comments": comments,
        }

    @router.post("/community/posts")
    def create_community_post(
        body: CreatePostIn,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        now = utc_now_iso()
        slug = _slugify(body.title or body.body_md[:40])
        with db.connect() as conn:
            cur = conn.execute(
                """
                INSERT INTO community_posts (
                    slug, author_email, author_name, post_type, title, excerpt, body_md,
                    cover_image_url, topic, linked_book_id, linked_lesson_id,
                    is_pinned, is_published, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    slug,
                    author["email"],
                    author.get("name") or "Penulis",
                    body.post_type,
                    body.title.strip(),
                    body.excerpt.strip(),
                    body.body_md.strip(),
                    body.cover_image_url.strip(),
                    body.topic.strip() or "Fikih Tahawwulat",
                    body.linked_book_id.strip(),
                    body.linked_lesson_id.strip(),
                    1 if body.is_pinned else 0,
                    1 if body.is_published else 0,
                    now,
                    now,
                ),
            )
            pid = int(cur.lastrowid)
            row = conn.execute("SELECT * FROM community_posts WHERE id = ?", (pid,)).fetchone()
        return {"success": True, "post": _serialize_post(row, set(), set(), include_body=True)}

    @router.patch("/community/posts/{post_id}")
    def update_community_post(
        post_id: int,
        body: UpdatePostIn,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        with db.connect() as conn:
            row = conn.execute("SELECT * FROM community_posts WHERE id = ?", (post_id,)).fetchone()
            if not row:
                raise HTTPException(status_code=404, detail="Tulisan tidak ditemukan.")
            updates = []
            params: list[Any] = []
            for field in (
                "post_type",
                "title",
                "excerpt",
                "body_md",
                "cover_image_url",
                "topic",
                "linked_book_id",
                "linked_lesson_id",
            ):
                val = getattr(body, field)
                if val is not None:
                    updates.append(f"{field} = ?")
                    params.append(val.strip())
            if body.is_pinned is not None:
                updates.append("is_pinned = ?")
                params.append(1 if body.is_pinned else 0)
            if body.is_published is not None:
                updates.append("is_published = ?")
                params.append(1 if body.is_published else 0)
            updates.append("updated_at = ?")
            params.append(utc_now_iso())
            params.append(post_id)
            conn.execute(f"UPDATE community_posts SET {', '.join(updates)} WHERE id = ?", tuple(params))
            updated = conn.execute("SELECT * FROM community_posts WHERE id = ?", (post_id,)).fetchone()
        return {"success": True, "post": _serialize_post(updated, set(), set(), include_body=True)}

    @router.delete("/community/posts/{post_id}")
    def delete_community_post(
        post_id: int,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        with db.connect() as conn:
            conn.execute("DELETE FROM community_posts WHERE id = ?", (post_id,))
        return {"success": True}

    @router.post("/community/posts/{post_id}/like")
    def toggle_post_like(
        post_id: int,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        email = str(user["email"])
        check_rate_limit(f"like:{email}", max_hits=40, window_sec=60.0)
        with db.connect() as conn:
            exists = conn.execute("SELECT id FROM community_posts WHERE id = ?", (post_id,)).fetchone()
            if not exists:
                raise HTTPException(status_code=404, detail="Tulisan tidak ditemukan.")
            liked = conn.execute(
                "SELECT 1 FROM community_likes WHERE post_id = ? AND user_email = ?",
                (post_id, email),
            ).fetchone()
            if liked:
                conn.execute(
                    "DELETE FROM community_likes WHERE post_id = ? AND user_email = ?",
                    (post_id, email),
                )
                now_liked = False
            else:
                conn.execute(
                    "INSERT OR IGNORE INTO community_likes (post_id, user_email, created_at) VALUES (?, ?, ?)",
                    (post_id, email, utc_now_iso()),
                )
                now_liked = True
            count = int(
                conn.execute("SELECT COUNT(*) AS c FROM community_likes WHERE post_id = ?", (post_id,)).fetchone()["c"]
            )
            conn.execute("UPDATE community_posts SET likes_count = ? WHERE id = ?", (count, post_id))
        return {"success": True, "liked": now_liked, "likes_count": count}

    @router.post("/community/posts/{post_id}/bookmark")
    def toggle_post_bookmark(
        post_id: int,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        email = str(user["email"])
        with db.connect() as conn:
            exists = conn.execute("SELECT id FROM community_posts WHERE id = ?", (post_id,)).fetchone()
            if not exists:
                raise HTTPException(status_code=404, detail="Tulisan tidak ditemukan.")
            saved = conn.execute(
                "SELECT 1 FROM community_bookmarks WHERE post_id = ? AND user_email = ?",
                (post_id, email),
            ).fetchone()
            if saved:
                conn.execute(
                    "DELETE FROM community_bookmarks WHERE post_id = ? AND user_email = ?",
                    (post_id, email),
                )
                now_saved = False
            else:
                conn.execute(
                    "INSERT OR IGNORE INTO community_bookmarks (post_id, user_email, created_at) VALUES (?, ?, ?)",
                    (post_id, email, utc_now_iso()),
                )
                now_saved = True
        return {"success": True, "bookmarked": now_saved}

    @router.post("/community/posts/{post_id}/comments")
    def add_post_comment(
        post_id: int,
        body: CreateCommentIn,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        email = str(user["email"])
        check_rate_limit(f"comment:{email}", max_hits=10, window_sec=60.0)
        is_author = 1 if _is_user_admin(user) else 0
        now = utc_now_iso()
        with db.connect() as conn:
            post = conn.execute("SELECT id FROM community_posts WHERE id = ?", (post_id,)).fetchone()
            if not post:
                raise HTTPException(status_code=404, detail="Tulisan tidak ditemukan.")
            if body.parent_comment_id is not None:
                parent = conn.execute(
                    "SELECT id FROM community_comments WHERE id = ? AND post_id = ? AND deleted_at IS NULL",
                    (body.parent_comment_id, post_id),
                ).fetchone()
                if not parent:
                    raise HTTPException(status_code=400, detail="Komentar induk tidak ditemukan.")
            cur = conn.execute(
                """
                INSERT INTO community_comments (
                    post_id, parent_comment_id, user_email, user_name, is_author, body, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    post_id,
                    body.parent_comment_id,
                    email,
                    user.get("name") or email.split("@")[0],
                    is_author,
                    body.body.strip(),
                    now,
                ),
            )
            cid = int(cur.lastrowid)
            count = int(
                conn.execute(
                    "SELECT COUNT(*) AS c FROM community_comments WHERE post_id = ? AND deleted_at IS NULL",
                    (post_id,),
                ).fetchone()["c"]
            )
            conn.execute("UPDATE community_posts SET comments_count = ? WHERE id = ?", (count, post_id))
        return {
            "success": True,
            "comments_count": count,
            "comment": {
                "id": cid,
                "post_id": post_id,
                "parent_comment_id": body.parent_comment_id,
                "user_email": email,
                "user_name": user.get("name") or email.split("@")[0],
                "is_author": bool(is_author),
                "body": body.body.strip(),
                "created_at": now,
            },
        }

    @router.delete("/community/comments/{comment_id}")
    def delete_post_comment(
        comment_id: int,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        email = str(user["email"])
        is_admin = _is_user_admin(user)
        with db.connect() as conn:
            c = conn.execute("SELECT * FROM community_comments WHERE id = ?", (comment_id,)).fetchone()
            if not c:
                raise HTTPException(status_code=404, detail="Komentar tidak ditemukan.")
            if str(c["user_email"]) != email and not is_admin:
                raise HTTPException(status_code=403, detail="Tidak berhak menghapus komentar ini.")
            conn.execute("UPDATE community_comments SET deleted_at = ? WHERE id = ?", (utc_now_iso(), comment_id))
            pid = int(c["post_id"])
            count = int(
                conn.execute(
                    "SELECT COUNT(*) AS c FROM community_comments WHERE post_id = ? AND deleted_at IS NULL",
                    (pid,),
                ).fetchone()["c"]
            )
            conn.execute("UPDATE community_posts SET comments_count = ? WHERE id = ?", (count, pid))
        return {"success": True, "comments_count": count}

    @router.get("/share/post/{slug}", response_class=HTMLResponse)
    def share_post_preview(slug: str) -> str:
        with db.connect() as conn:
            row = conn.execute("SELECT * FROM community_posts WHERE slug = ? AND is_published = 1", (slug,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Tulisan tidak ditemukan.")
        title = html.escape(str(row["title"] or "Catatan Ngaji Tahawwulat"))
        excerpt = html.escape(str(row["excerpt"] or row["body_md"][:200]))
        topic = html.escape(str(row["topic"] or "Fikih Tahawwulat"))
        author = html.escape(str(row["author_name"] or "Penulis"))
        cover = html.escape(str(row["cover_image_url"] or ""))
        paragraphs = []
        for blk in re.split(r"\n\s*\n", str(row["body_md"]).strip()):
            clean = blk.strip()
            if not clean:
                continue
            ar_cnt = len(re.findall(r"[\u0600-\u06FF]", clean))
            is_ar = ar_cnt > 4 and ar_cnt >= len(clean) * 0.28
            dir_attr = ' dir="rtl" class="ar"' if is_ar else ""
            paragraphs.append(f"<p{dir_attr}>{html.escape(clean).replace(chr(10), '<br>')}</p>")
        body_html = "\n".join(paragraphs)
        og_img = f'<meta property="og:image" content="{cover}">' if cover else ""
        return f"""<!doctype html>
<html lang="id"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title} · Ngaji Tahawwulat</title>
<meta property="og:type" content="article">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{excerpt}">
{og_img}
<style>
  body{{font-family:-apple-system,BlinkMacSystemFont,'Inter',sans-serif;background:#fff;color:#111214;max-width:660px;margin:0 auto;padding:48px 20px 80px;line-height:1.75}}
  .brand{{font-size:12px;letter-spacing:1.2px;text-transform:uppercase;color:#1e3a5f;font-weight:700;margin-bottom:24px}}
  h1{{font-family:Georgia,serif;font-size:32px;line-height:1.22;margin:0 0 12px;letter-spacing:-0.4px}}
  .meta{{color:#4b4f55;font-size:13px;border-bottom:1px solid #e5e5e1;padding-bottom:16px;margin-bottom:28px}}
  p{{margin:0 0 18px;font-size:16px}}
  p.ar{{font-family:'Amiri','Scheherazade New',serif;font-size:22px;line-height:1.95}}
  .cta{{margin-top:40px;padding-top:20px;border-top:1px solid #e5e5e1;font-size:14px;color:#4b4f55}}
  .cta strong{{color:#111214}}
</style>
</head><body>
<div class="brand">NGAJI TAHAWWULAT · {topic}</div>
<h1>{title}</h1>
<div class="meta">{author} · {_reading_minutes(str(row['body_md']))} menit baca</div>
<article>{body_html}</article>
<div class="cta"><strong>Ikuti diskusi lengkap & modul belajar</strong> di aplikasi resmi <strong>Ngaji Tahawwulat</strong>.</div>
</body></html>"""

    # ══════════════════════════════════════════════════════════════════════════
    # PILAR 3 — MODUL BELAJAR FIKIH TAHAWWULAT (UDEMY-STYLE + PDF + TOC + Q&A)
    # ══════════════════════════════════════════════════════════════════════════

    def _user_has_course_access(conn: Any, user: dict[str, Any] | None, course_row: Any) -> bool:
        if int(course_row["is_free"]) == 1:
            return True
        if not user:
            return False
        if int(user.get("is_vip", 0)) == 1 or user.get("role") in {"admin", "vip"}:
            return True
        enr = conn.execute(
            "SELECT 1 FROM course_enrollments WHERE user_email = ? AND course_id = ?",
            (user["email"], course_row["course_id"]),
        ).fetchone()
        return enr is not None

    @router.get("/courses")
    def list_courses(user: dict[str, Any] | None = Depends(optional_user)) -> dict[str, Any]:
        email = str(user["email"]) if user else ""
        with db.connect() as conn:
            c_rows = conn.execute(
                "SELECT * FROM courses WHERE is_published = 1 ORDER BY order_index ASC, created_at ASC"
            ).fetchall()
            out = []
            for c in c_rows:
                cid = str(c["course_id"])
                sec_count = int(
                    conn.execute("SELECT COUNT(*) AS n FROM course_sections WHERE course_id = ?", (cid,)).fetchone()["n"]
                )
                les_count = int(
                    conn.execute("SELECT COUNT(*) AS n FROM course_lessons WHERE course_id = ?", (cid,)).fetchone()["n"]
                )
                done_count = 0
                if email:
                    done_count = int(
                        conn.execute(
                            "SELECT COUNT(*) AS n FROM course_lesson_progress WHERE user_email = ? AND course_id = ? AND is_completed = 1",
                            (email, cid),
                        ).fetchone()["n"]
                    )
                out.append({
                    "course_id": cid,
                    "order_index": int(c["order_index"]),
                    "title": c["title"],
                    "title_ar": c["title_ar"],
                    "subtitle": c["subtitle"],
                    "description_md": c["description_md"],
                    "cover_url": c["cover_url"],
                    "is_free": bool(c["is_free"]),
                    "price_idr": int(c["price_idr"]),
                    "regular_price_idr": int(c["regular_price_idr"]),
                    "has_access": _user_has_course_access(conn, user, c),
                    "sections_count": sec_count,
                    "lessons_count": les_count,
                    "completed_lessons": done_count,
                })
        return {"courses": out}

    @router.get("/courses/{course_id}")
    def get_course_detail(
        course_id: str,
        user: dict[str, Any] | None = Depends(optional_user),
    ) -> dict[str, Any]:
        email = str(user["email"]) if user else ""
        with db.connect() as conn:
            c = conn.execute("SELECT * FROM courses WHERE course_id = ?", (course_id,)).fetchone()
            if not c:
                raise HTTPException(status_code=404, detail="Modul tidak ditemukan.")
            has_access = _user_has_course_access(conn, user, c)
            s_rows = conn.execute(
                "SELECT * FROM course_sections WHERE course_id = ? ORDER BY order_index ASC",
                (course_id,),
            ).fetchall()
            l_rows = conn.execute(
                "SELECT * FROM course_lessons WHERE course_id = ? ORDER BY order_index ASC",
                (course_id,),
            ).fetchall()
            prog_rows = (
                conn.execute(
                    "SELECT * FROM course_lesson_progress WHERE user_email = ? AND course_id = ?",
                    (email, course_id),
                ).fetchall()
                if email
                else []
            )
        prog_map = {str(p["lesson_id"]): dict(p) for p in prog_rows}
        lessons_by_sec: dict[str, list[dict[str, Any]]] = {}
        completed_total = 0
        for l in l_rows:
            lid = str(l["lesson_id"])
            p = prog_map.get(lid)
            done = bool(p and int(p["is_completed"]) == 1)
            if done:
                completed_total += 1
            unlocked = has_access or bool(l["is_preview"])
            pdf_download_url = ""
            if unlocked:
                if l["pdf_object_key"]:
                    pdf_download_url = f"{cfg.base_url}/api/v1/maktabah/courses/{course_id}/lessons/{lid}/pdf"
                elif l["pdf_url"]:
                    pdf_download_url = str(l["pdf_url"])
            try:
                toc_items = json.loads(l["toc_json"] or "[]")
            except Exception:
                toc_items = []
            lessons_by_sec.setdefault(str(l["section_id"]), []).append({
                "lesson_id": lid,
                "section_id": str(l["section_id"]),
                "course_id": course_id,
                "order_index": int(l["order_index"]),
                "title": l["title"],
                "title_ar": l["title_ar"],
                "lesson_type": l["lesson_type"],
                "summary_md": l["summary_md"] if unlocked else "",
                "pdf_url": pdf_download_url,
                "pdf_page_count": int(l["pdf_page_count"]),
                "toc": toc_items,
                "audio_url": l["audio_url"] if unlocked else "",
                "duration_minutes": int(l["duration_minutes"]),
                "is_preview": bool(l["is_preview"]),
                "is_unlocked": unlocked,
                "is_completed": done,
                "last_pdf_page": int(p["last_pdf_page"]) if p else 1,
            })

        sections = [
            {
                "section_id": str(s["section_id"]),
                "order_index": int(s["order_index"]),
                "title": s["title"],
                "title_ar": s["title_ar"],
                "lessons": lessons_by_sec.get(str(s["section_id"]), []),
            }
            for s in s_rows
        ]
        return {
            "course": {
                "course_id": course_id,
                "order_index": int(c["order_index"]),
                "title": c["title"],
                "title_ar": c["title_ar"],
                "subtitle": c["subtitle"],
                "description_md": c["description_md"],
                "cover_url": c["cover_url"],
                "is_free": bool(c["is_free"]),
                "price_idr": int(c["price_idr"]),
                "regular_price_idr": int(c["regular_price_idr"]),
                "has_access": has_access,
                "sections_count": len(sections),
                "lessons_count": len(l_rows),
                "completed_lessons": completed_total,
            },
            "sections": sections,
        }

    @router.post("/courses/{course_id}/lessons/{lesson_id}/progress")
    def update_lesson_progress(
        course_id: str,
        lesson_id: str,
        body: LessonProgressIn,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        email = str(user["email"])
        now = utc_now_iso()
        with db.connect() as conn:
            lesson = conn.execute(
                "SELECT lesson_id FROM course_lessons WHERE course_id = ? AND lesson_id = ?",
                (course_id, lesson_id),
            ).fetchone()
            if not lesson:
                raise HTTPException(status_code=404, detail="Pelajaran tidak ditemukan.")
            existing = conn.execute(
                "SELECT * FROM course_lesson_progress WHERE user_email = ? AND lesson_id = ?",
                (email, lesson_id),
            ).fetchone()
            next_done = (
                (1 if body.is_completed else 0)
                if body.is_completed is not None
                else (int(existing["is_completed"]) if existing else 0)
            )
            next_page = (
                body.last_pdf_page
                if body.last_pdf_page is not None
                else (int(existing["last_pdf_page"]) if existing else 1)
            )
            conn.execute(
                """
                INSERT INTO course_lesson_progress (user_email, course_id, lesson_id, is_completed, last_pdf_page, updated_at)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(user_email, lesson_id) DO UPDATE SET
                    is_completed = excluded.is_completed,
                    last_pdf_page = excluded.last_pdf_page,
                    updated_at = excluded.updated_at
                """,
                (email, course_id, lesson_id, next_done, next_page, now),
            )
        return {"success": True, "is_completed": bool(next_done), "last_pdf_page": next_page}

    @router.get("/courses/{course_id}/lessons/{lesson_id}/comments")
    def list_lesson_comments(course_id: str, lesson_id: str) -> dict[str, Any]:
        with db.connect() as conn:
            rows = conn.execute(
                """
                SELECT * FROM course_lesson_comments
                WHERE course_id = ? AND lesson_id = ? AND deleted_at IS NULL
                ORDER BY created_at ASC
                """,
                (course_id, lesson_id),
            ).fetchall()
        return {
            "comments": [
                {
                    "id": int(c["id"]),
                    "post_id": 0,
                    "parent_comment_id": int(c["parent_comment_id"]) if c["parent_comment_id"] is not None else None,
                    "user_email": c["user_email"],
                    "user_name": c["user_name"] or c["user_email"].split("@")[0],
                    "is_author": bool(c["is_author"]),
                    "body": c["body"],
                    "created_at": c["created_at"],
                }
                for c in rows
            ]
        }

    @router.post("/courses/{course_id}/lessons/{lesson_id}/comments")
    def add_lesson_comment(
        course_id: str,
        lesson_id: str,
        body: CreateCommentIn,
        user: dict[str, Any] = Depends(get_current_user),
    ) -> dict[str, Any]:
        email = str(user["email"])
        check_rate_limit(f"lcomment:{email}", max_hits=10, window_sec=60.0)
        is_author = 1 if _is_user_admin(user) else 0
        now = utc_now_iso()
        with db.connect() as conn:
            les = conn.execute(
                "SELECT lesson_id FROM course_lessons WHERE course_id = ? AND lesson_id = ?",
                (course_id, lesson_id),
            ).fetchone()
            if not les:
                raise HTTPException(status_code=404, detail="Pelajaran tidak ditemukan.")
            cur = conn.execute(
                """
                INSERT INTO course_lesson_comments (
                    course_id, lesson_id, parent_comment_id, user_email, user_name, is_author, body, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    course_id,
                    lesson_id,
                    body.parent_comment_id,
                    email,
                    user.get("name") or email.split("@")[0],
                    is_author,
                    body.body.strip(),
                    now,
                ),
            )
            cid = int(cur.lastrowid)
        return {
            "success": True,
            "comment": {
                "id": cid,
                "post_id": 0,
                "parent_comment_id": body.parent_comment_id,
                "user_email": email,
                "user_name": user.get("name") or email.split("@")[0],
                "is_author": bool(is_author),
                "body": body.body.strip(),
                "created_at": now,
            },
        }

    @router.get("/courses/{course_id}/lessons/{lesson_id}/pdf")
    def download_lesson_pdf(
        course_id: str,
        lesson_id: str,
        user: dict[str, Any] | None = Depends(optional_user),
    ) -> FileResponse:
        with db.connect() as conn:
            c = conn.execute("SELECT * FROM courses WHERE course_id = ?", (course_id,)).fetchone()
            l = conn.execute(
                "SELECT * FROM course_lessons WHERE course_id = ? AND lesson_id = ?",
                (course_id, lesson_id),
            ).fetchone()
            if not c or not l:
                raise HTTPException(status_code=404, detail="Materi PDF tidak ditemukan.")
            unlocked = _user_has_course_access(conn, user, c) or bool(l["is_preview"])
            if not unlocked:
                raise HTTPException(status_code=403, detail="Akses modul diperlukan untuk membuka materi ini.")
            obj_key = str(l["pdf_object_key"])
        if not obj_key:
            raise HTTPException(status_code=404, detail="Berkas PDF belum diunggah.")
        safe_name = Path(obj_key).name
        file_path = lessons_storage_dir / safe_name
        if not file_path.exists():
            raise HTTPException(status_code=404, detail="Berkas PDF tidak ditemukan di penyimpanan.")
        return FileResponse(path=file_path, media_type="application/pdf", filename=safe_name)

    # ── Admin Course CRUD & PDF/TOC Management ──
    @router.post("/admin/courses")
    def admin_create_course(
        body: CreateCourseIn,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        cid = body.course_id.strip() or _slugify(body.title)
        now = utc_now_iso()
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO courses (
                    course_id, order_index, title, title_ar, subtitle, description_md,
                    cover_url, is_free, price_idr, regular_price_idr, is_published, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(course_id) DO UPDATE SET
                    order_index = excluded.order_index,
                    title = excluded.title,
                    title_ar = excluded.title_ar,
                    subtitle = excluded.subtitle,
                    description_md = excluded.description_md,
                    cover_url = excluded.cover_url,
                    is_free = excluded.is_free,
                    price_idr = excluded.price_idr,
                    regular_price_idr = excluded.regular_price_idr,
                    is_published = excluded.is_published,
                    updated_at = excluded.updated_at
                """,
                (
                    cid,
                    body.order_index,
                    body.title.strip(),
                    body.title_ar.strip(),
                    body.subtitle.strip(),
                    body.description_md.strip(),
                    body.cover_url.strip(),
                    1 if body.is_free else 0,
                    body.price_idr,
                    body.regular_price_idr,
                    1 if body.is_published else 0,
                    now,
                    now,
                ),
            )
        return {"success": True, "course_id": cid}

    @router.delete("/admin/courses/{course_id}")
    def admin_delete_course(
        course_id: str,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        with db.connect() as conn:
            conn.execute("DELETE FROM courses WHERE course_id = ?", (course_id,))
        return {"success": True}

    @router.post("/admin/courses/{course_id}/sections")
    def admin_create_section(
        course_id: str,
        body: CreateSectionIn,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        sid = body.section_id.strip() or f"sec_{secrets.token_hex(4)}"
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO course_sections (section_id, course_id, order_index, title, title_ar)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(section_id) DO UPDATE SET
                    order_index = excluded.order_index,
                    title = excluded.title,
                    title_ar = excluded.title_ar
                """,
                (sid, course_id, body.order_index, body.title.strip(), body.title_ar.strip()),
            )
        return {"success": True, "section_id": sid}

    @router.delete("/admin/sections/{section_id}")
    def admin_delete_section(
        section_id: str,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        with db.connect() as conn:
            conn.execute("DELETE FROM course_sections WHERE section_id = ?", (section_id,))
        return {"success": True}

    @router.post("/admin/courses/{course_id}/lessons")
    def admin_create_lesson(
        course_id: str,
        body: CreateLessonIn,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        lid = body.lesson_id.strip() or f"les_{secrets.token_hex(4)}"
        now = utc_now_iso()
        with db.connect() as conn:
            conn.execute(
                """
                INSERT INTO course_lessons (
                    lesson_id, section_id, course_id, order_index, title, title_ar,
                    lesson_type, summary_md, pdf_url, pdf_page_count, toc_json,
                    audio_url, duration_minutes, is_preview, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(lesson_id) DO UPDATE SET
                    section_id = excluded.section_id,
                    order_index = excluded.order_index,
                    title = excluded.title,
                    title_ar = excluded.title_ar,
                    lesson_type = excluded.lesson_type,
                    summary_md = excluded.summary_md,
                    pdf_url = excluded.pdf_url,
                    pdf_page_count = excluded.pdf_page_count,
                    toc_json = excluded.toc_json,
                    audio_url = excluded.audio_url,
                    duration_minutes = excluded.duration_minutes,
                    is_preview = excluded.is_preview,
                    updated_at = excluded.updated_at
                """,
                (
                    lid,
                    body.section_id,
                    course_id,
                    body.order_index,
                    body.title.strip(),
                    body.title_ar.strip(),
                    body.lesson_type,
                    body.summary_md.strip(),
                    body.pdf_url.strip(),
                    body.pdf_page_count,
                    json.dumps(body.toc, ensure_ascii=False),
                    body.audio_url.strip(),
                    body.duration_minutes,
                    1 if body.is_preview else 0,
                    now,
                    now,
                ),
            )
        return {"success": True, "lesson_id": lid}

    @router.delete("/admin/lessons/{lesson_id}")
    def admin_delete_lesson(
        lesson_id: str,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        with db.connect() as conn:
            conn.execute("DELETE FROM course_lessons WHERE lesson_id = ?", (lesson_id,))
        return {"success": True}

    @router.patch("/admin/courses/{course_id}/lessons/{lesson_id}/toc")
    def admin_update_lesson_toc(
        course_id: str,
        lesson_id: str,
        body: UpdateTocIn,
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        with db.connect() as conn:
            row = conn.execute(
                "SELECT lesson_id FROM course_lessons WHERE course_id = ? AND lesson_id = ?",
                (course_id, lesson_id),
            ).fetchone()
            if not row:
                raise HTTPException(status_code=404, detail="Pelajaran tidak ditemukan.")
            conn.execute(
                "UPDATE course_lessons SET toc_json = ?, updated_at = ? WHERE course_id = ? AND lesson_id = ?",
                (json.dumps(body.toc, ensure_ascii=False), utc_now_iso(), course_id, lesson_id),
            )
        return {"success": True, "toc_count": len(body.toc)}

    @router.post("/admin/courses/{course_id}/lessons/{lesson_id}/upload-pdf")
    async def admin_upload_lesson_pdf(
        course_id: str,
        lesson_id: str,
        file: UploadFile = File(...),
        author: dict[str, Any] = Depends(require_author_or_admin),
    ) -> dict[str, Any]:
        del author
        raw = await file.read()
        if not raw.startswith(b"%PDF"):
            raise HTTPException(status_code=400, detail="Berkas harus berupa PDF yang valid.")
        safe_name = f"{re.sub(r'[^a-zA-Z0-9_-]', '_', course_id)}_{re.sub(r'[^a-zA-Z0-9_-]', '_', lesson_id)}.pdf"
        dest = lessons_storage_dir / safe_name
        dest.write_bytes(raw)
        page_count, auto_toc = _extract_pdf_toc_and_pages(dest)
        with db.connect() as conn:
            row = conn.execute(
                "SELECT toc_json FROM course_lessons WHERE course_id = ? AND lesson_id = ?",
                (course_id, lesson_id),
            ).fetchone()
            if not row:
                raise HTTPException(status_code=404, detail="Pelajaran tidak ditemukan.")
            existing_toc = json.loads(row["toc_json"] or "[]")
            final_toc = auto_toc if auto_toc else existing_toc
            conn.execute(
                """
                UPDATE course_lessons
                SET pdf_object_key = ?, pdf_page_count = ?, toc_json = ?, updated_at = ?
                WHERE course_id = ? AND lesson_id = ?
                """,
                (
                    safe_name,
                    page_count,
                    json.dumps(final_toc, ensure_ascii=False),
                    utc_now_iso(),
                    course_id,
                    lesson_id,
                ),
            )
        return {
            "success": True,
            "pdf_object_key": safe_name,
            "pdf_page_count": page_count,
            "toc_count": len(final_toc),
            "toc": final_toc,
        }

    return router
