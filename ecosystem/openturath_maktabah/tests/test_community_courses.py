"""Pengujian menyeluruh API Komunitas (Artikel/Like/Komentar/Share) & Modul Belajar."""
from __future__ import annotations

from pathlib import Path
from fastapi.testclient import TestClient

from app.api import create_app
from app.config import load_settings


def _make_client(tmp_path: Path, monkeypatch) -> tuple[TestClient, str]:
    monkeypatch.setenv("MAKTABAH_ENV", "development")
    monkeypatch.setenv("MAKTABAH_DATA_DIR", str(tmp_path / "data"))
    monkeypatch.setenv("MAKTABAH_STORAGE_DIR", str(tmp_path / "storage"))
    monkeypatch.setenv("MAKTABAH_ADMIN_TOKEN", "test-admin-secret")
    monkeypatch.setenv("MAIL_PROVIDER", "console")
    app = create_app(load_settings())
    return TestClient(app), "test-admin-secret"


def _login_user(client: TestClient, email: str, name: str = "Penuntut Ilmu") -> str:
    r1 = client.post("/api/v1/maktabah/auth/request-otp", json={"email": email})
    assert r1.status_code == 200
    code = r1.json()["dev_otp"]
    r2 = client.post("/api/v1/maktabah/auth/verify-otp", json={"email": email, "code": code, "name": name})
    assert r2.status_code == 200
    return r2.json()["token"]


def test_community_article_like_bookmark_threaded_comments_and_share(tmp_path: Path, monkeypatch):
    client, admin_tok = _make_client(tmp_path, monkeypatch)
    user_tok = _login_user(client, "santri@example.com", "Ahmad")

    # 1. Penulis menerbitkan artikel
    create_res = client.post(
        "/api/v1/maktabah/community/posts",
        headers={"X-Admin-Token": admin_tok},
        json={
            "post_type": "article",
            "title": "Pengantar Fikih Tahawwulat",
            "body_md": "Fikih Tahawwulat membahas sunnah perubahan zaman secara ilmiah.",
            "topic": "Dasar Tahawwulat",
            "is_pinned": True,
        },
    )
    assert create_res.status_code == 200
    post = create_res.json()["post"]
    pid = post["id"]
    slug = post["slug"]

    # 2. Anggota biasa tidak bisa membuat postingan penulis
    forbidden = client.post(
        "/api/v1/maktabah/community/posts",
        headers={"Authorization": f"Bearer {user_tok}"},
        json={"post_type": "note", "body_md": "Halo"},
    )
    assert forbidden.status_code == 403

    # 3. Like & Bookmark toggle
    like1 = client.post(f"/api/v1/maktabah/community/posts/{pid}/like", headers={"Authorization": f"Bearer {user_tok}"})
    assert like1.status_code == 200 and like1.json()["liked"] is True and like1.json()["likes_count"] == 1

    bm = client.post(f"/api/v1/maktabah/community/posts/{pid}/bookmark", headers={"Authorization": f"Bearer {user_tok}"})
    assert bm.status_code == 200 and bm.json()["bookmarked"] is True

    # 4. Komentar utama + balasan berutas (2 tingkat)
    c1 = client.post(
        f"/api/v1/maktabah/community/posts/{pid}/comments",
        headers={"Authorization": f"Bearer {user_tok}"},
        json={"body": "MasyaAllah, sangat mencerahkan!"},
    )
    assert c1.status_code == 200
    c1_id = c1.json()["comment"]["id"]

    c2 = client.post(
        f"/api/v1/maktabah/community/posts/{pid}/comments",
        headers={"Authorization": f"Bearer {user_tok}"},
        json={"body": "Apakah ada lanjutannya di Modul 01?", "parent_comment_id": c1_id},
    )
    assert c2.status_code == 200 and c2.json()["comments_count"] == 2

    # 5. Detail artikel mengembalikan status liked_by_me, bookmarked_by_me, dan komentar
    detail = client.get(f"/api/v1/maktabah/community/posts/{pid}", headers={"Authorization": f"Bearer {user_tok}"})
    assert detail.status_code == 200
    assert detail.json()["post"]["liked_by_me"] is True
    assert detail.json()["post"]["bookmarked_by_me"] is True
    assert len(detail.json()["comments"]) == 2
    for cm in detail.json()["comments"]:
        assert "user_email" not in cm
        assert cm["user_name"]

    # 6. Halaman Share OpenGraph publik merender judul
    share = client.get(f"/api/v1/maktabah/share/post/{slug}")
    assert share.status_code == 200
    assert "Pengantar Fikih Tahawwulat" in share.text


def test_courses_syllabus_pdf_toc_and_progress(tmp_path: Path, monkeypatch):
    client, admin_tok = _make_client(tmp_path, monkeypatch)
    user_tok = _login_user(client, "pelajar@example.com", "Zaid")

    # 1. Buat Modul, Bab, & Pelajaran dengan TOC
    rc = client.post(
        "/api/v1/maktabah/admin/courses",
        headers={"X-Admin-Token": admin_tok},
        json={
            "course_id": "modul_01_asas",
            "order_index": 1,
            "title": "Modul 01: Dasar-Dasar Fikih Tahawwulat",
            "title_ar": "مبادئ فقه التحولات",
            "subtitle": "Memahami empat rukun agama dan peta sunnah zaman.",
            "is_free": True,
        },
    )
    assert rc.status_code == 200

    rs = client.post(
        "/api/v1/maktabah/admin/courses/modul_01_asas/sections",
        headers={"X-Admin-Token": admin_tok},
        json={"section_id": "sec_1", "order_index": 1, "title": "Bab 1: Muqaddimah"},
    )
    assert rs.status_code == 200

    rl = client.post(
        "/api/v1/maktabah/admin/courses/modul_01_asas/lessons",
        headers={"X-Admin-Token": admin_tok},
        json={
            "lesson_id": "les_1",
            "section_id": "sec_1",
            "order_index": 1,
            "title": "Pelajaran 1: Pengertian Tahawwulat",
            "lesson_type": "pdf",
            "summary_md": "Ringkasan pelajaran pertama.",
            "pdf_page_count": 12,
            "toc": [{"id": 1, "level": 1, "title": "Definisi Bahasa & Istilah", "pdf_page": 2, "printed_page": 2}],
            "duration_minutes": 15,
            "is_preview": True,
        },
    )
    assert rl.status_code == 200

    # 2. Unggah PDF materi pelajaran
    up = client.post(
        "/api/v1/maktabah/admin/courses/modul_01_asas/lessons/les_1/upload-pdf",
        headers={"X-Admin-Token": admin_tok},
        files={"file": ("materi1.pdf", b"%PDF-1.4\n%fake-minimal-pdf\n", "application/pdf")},
    )
    assert up.status_code == 200

    # 3. Simpan progres selesai & halaman terakhir
    pr = client.post(
        "/api/v1/maktabah/courses/modul_01_asas/lessons/les_1/progress",
        headers={"Authorization": f"Bearer {user_tok}"},
        json={"is_completed": True, "last_pdf_page": 5},
    )
    assert pr.status_code == 200 and pr.json()["is_completed"] is True

    # 4. Verifikasi katalog modul & detail kurikulum mengembalikan progres & PDF URL
    listing = client.get("/api/v1/maktabah/courses", headers={"Authorization": f"Bearer {user_tok}"})
    assert listing.status_code == 200
    assert listing.json()["courses"][0]["completed_lessons"] == 1

    detail = client.get("/api/v1/maktabah/courses/modul_01_asas", headers={"Authorization": f"Bearer {user_tok}"})
    assert detail.status_code == 200
    les = detail.json()["sections"][0]["lessons"][0]
    assert les["is_completed"] is True
    assert les["last_pdf_page"] == 5
    assert les["toc"][0]["title"] == "Definisi Bahasa & Istilah"
    assert "/lessons/les_1/pdf" in les["pdf_url"]

    pdf_res = client.get("/api/v1/maktabah/courses/modul_01_asas/lessons/les_1/pdf")
    assert pdf_res.status_code == 200 and pdf_res.content.startswith(b"%PDF")

    # 5. Diskusi Q&A per pelajaran
    lc = client.post(
        "/api/v1/maktabah/courses/modul_01_asas/lessons/les_1/comments",
        headers={"Authorization": f"Bearer {user_tok}"},
        json={"body": "Ustadz, bagaimana membedakan fikih waqi dan tahawwulat?"},
    )
    assert lc.status_code == 200
    l_list = client.get("/api/v1/maktabah/courses/modul_01_asas/lessons/les_1/comments")
    assert l_list.status_code == 200 and len(l_list.json()["comments"]) == 1

    # 6. Edit TOC manual & analitik Admin
    toc_up = client.patch(
        "/api/v1/maktabah/admin/courses/modul_01_asas/lessons/les_1/toc",
        headers={"X-Admin-Token": admin_tok},
        json={"toc": [{"id": 1, "level": 1, "title": "Bab Baru", "pdf_page": 3, "printed_page": 3}]},
    )
    assert toc_up.status_code == 200 and toc_up.json()["toc_count"] == 1

    ov = client.get("/api/v1/maktabah/admin/overview", headers={"X-Admin-Token": admin_tok})
    assert ov.status_code == 200 and ov.json()["courses_count"] == 1 and ov.json()["completed_lessons"] == 1


def test_strict_admin_vs_vip_role_separation(tmp_path: Path, monkeypatch):
    client, _ = _make_client(tmp_path, monkeypatch)
    # VIP non-admin (mis. ramah@ptct.net) tidak boleh membuat artikel
    vip_tok = _login_user(client, "ramah@ptct.net", "VIP Reader")
    res_vip = client.post(
        "/api/v1/maktabah/community/posts",
        headers={"Authorization": f"Bearer {vip_tok}"},
        json={"post_type": "note", "body_md": "Percobaan VIP"},
    )
    assert res_vip.status_code == 403

    # Email Admin (mas.raflihusen@gmail.com) mendapat is_admin=True & boleh menerbitkan
    admin_tok = _login_user(client, "mas.raflihusen@gmail.com", "Rafli Husen")
    me = client.get("/api/v1/maktabah/me", headers={"Authorization": f"Bearer {admin_tok}"})
    assert me.status_code == 200 and me.json()["user"]["is_admin"] is True

    res_adm = client.post(
        "/api/v1/maktabah/community/posts",
        headers={"Authorization": f"Bearer {admin_tok}"},
        json={"post_type": "article", "title": "Artikel Resmi", "body_md": "Konten resmi penulis.", "is_published": False},
    )
    assert res_adm.status_code == 200 and res_adm.json()["post"]["is_published"] is False

    # Draf tampil di /admin/community/posts, tidak bocor di feed publik
    pub_feed = client.get("/api/v1/maktabah/community/posts")
    assert len(pub_feed.json()["posts"]) == 0
    adm_feed = client.get("/api/v1/maktabah/admin/community/posts", headers={"Authorization": f"Bearer {admin_tok}"})
    assert len(adm_feed.json()["posts"]) == 1

