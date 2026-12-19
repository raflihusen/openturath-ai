#!/usr/bin/env python3
"""OpenTurath Owner Telegram Bot (Database Pelanggan).
Autonomous, 100% SQLite WAL backed, Zero-Google-Cloud.
"""

from __future__ import annotations

import datetime
import hashlib
import html
import json
import logging
import os
import re
import secrets
import sqlite3
import sys
import time
import requests

_BACKEND_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _BACKEND_ROOT not in sys.path:
    sys.path.insert(0, _BACKEND_ROOT)
from prod.constants import (
    DB_PATH as CONST_DB_PATH,
    PRIVATE_PUBLIC_NOTEBOOKS,
    SERVER_PRICING,
    invalidate_vip_cache,
    is_user_vip,
    normalize_canonical_scope,
)
from prod.fulfillment import fulfill_paid_order_atomic, get_user_identifiers, validate_referral_for_order
from prod.reaper_worker import HEALTH_STATE_PATH, run_session_healthcheck

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s"
)

class _TokenRedactingFilter(logging.Filter):
    def filter(self, record):
        if isinstance(record.msg, str):
            record.msg = re.sub(r"bot\d{6,}:[A-Za-z0-9_-]{20,}", "bot[REDACTED]", record.msg)
        if record.args:
            record.args = tuple(
                re.sub(r"bot\d{6,}:[A-Za-z0-9_-]{20,}", "bot[REDACTED]", str(a)) if isinstance(a, str) else a
                for a in record.args
            )
        return True

logger = logging.getLogger("owner_bot")
logger.addFilter(_TokenRedactingFilter())

DB_PATH = CONST_DB_PATH or "/home/ubuntu/openturath-backend/prod/openturath_prod.db"
ENV_PATH = "/home/ubuntu/openturath-access/secrets/owner_bot.env"
OFFSET_FILE = "/home/ubuntu/openturath-backend/prod/bot_offset.txt"


def _connect_db(with_row_factory: bool = False) -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, timeout=15.0)
    if with_row_factory:
        conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA journal_mode = WAL")
    conn.execute("PRAGMA busy_timeout = 10000")
    return conn

def load_env() -> dict[str, str]:
    env = {}
    if os.path.exists(ENV_PATH):
        with open(ENV_PATH) as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    k, v = line.split("=", 1)
                    env[k.strip()] = v.strip().strip('"').strip("'")
    return env

CONFIG = load_env()
TOKEN = CONFIG.get("TELEGRAM_BOT_TOKEN", "")
OWNERS = {x.strip() for x in CONFIG.get("OWNER_TELEGRAM_IDS", "2015667548").split(",") if x.strip()}

def get_offset() -> int:
    if os.path.exists(OFFSET_FILE):
        try:
            with open(OFFSET_FILE) as f:
                return int(f.read().strip())
        except Exception:
            return 0
    return 0

def save_offset(offset: int):
    try:
        with open(OFFSET_FILE, "w") as f:
            f.write(str(offset))
    except Exception:
        pass

def send_msg(chat_id: int | str, text: str, reply_to: int | None = None):
    url = f"https://api.telegram.org/bot{TOKEN}/sendMessage"
    parse_mode: str | None = "HTML"
    for attempt in range(1, 4):
        payload: dict[str, object] = {
            "chat_id": chat_id,
            "text": text[:4000],
            "disable_web_page_preview": True,
        }
        if parse_mode:
            payload["parse_mode"] = parse_mode
        if reply_to:
            payload["reply_to_message_id"] = reply_to
        try:
            resp = requests.post(
                url,
                json=payload,
                headers={"Connection": "close"},
                timeout=12,
            )
            if resp.status_code == 200:
                return
            if resp.status_code == 400 and parse_mode == "HTML" and "parse" in resp.text.lower():
                parse_mode = None
                continue
            logger.warning("Telegram sendMessage HTTP %s (attempt %d/3): %s", resp.status_code, attempt, resp.text[:200])
        except Exception as e:
            if attempt == 3:
                logger.error("Failed to send telegram message after 3 attempts: %s", e)
            else:
                logger.warning("Telegram sendMessage retry %d/3: %s", attempt, e)
        time.sleep(1.2 * attempt)

def cmd_help() -> str:
    return (
        "🕌 <b>Bot Database Pelanggan OpenTurath</b>\n\n"
        "Gunakan perintah berikut untuk memantau & mengelola akses santri:\n"
        "• <code>/status email</code> — Cek status & paket aktif user\n"
        "• <code>/terbaru</code> — 10 pembayaran lunas & pending terbaru\n"
        "• <code>/order ID</code> — Cek email & status dari Order ID (OT-...)\n"
        "• <code>/cari nama/email</code> — Cari data pelanggan di database\n"
        "• <code>/habis</code> — Daftar akses yang akan kedaluwarsa (3 hari ke depan)\n"
        "• <code>/sistem</code> — Ringkasan finansial, omset & kesehatan server\n"
        "• <code>/vip email alasan</code> — Angkat pengguna jadi VIP permanen\n"
        "• <code>/cabut email</code> — Cabut hak akses pengguna (VIP kebal)\n"
        "• <code>/aktifkan email scope plan nominal [kode_ref]</code> — Aktifkan order transfer manual WA/Arab\n"
        "• <code>/stats_referral</code> — Statistik konversi referral & deteksi kecurangan\n"
        "• <code>/cabut_referral kode</code> — Nonaktifkan kode referral\n"
        "• <code>/buat_kode_pesantren scope jumlah durasi single|shared [kode]</code> — Terbitkan kode pesantren\n"
        "• <code>/cabut_kode kode</code> — Nonaktifkan kode voucher/pesantren\n"
        "• <code>/vip_buka email scope</code> — Buka akses AI privat khusus (mis. hasyim_asyari)\n"
        "• <code>/voucher kode</code> — Cek statistik penggunaan voucher\n"
        "• <code>/health</code> — Cek kesehatan sesi Google Master NotebookLM\n"
    )

def cmd_status(arg: str) -> str:
    email = arg.strip().lower()
    if not email:
        return "⚠️ Masukkan email yang ingin dicek. Contoh: <code>/status santri@gmail.com</code>"
        
    conn = _connect_db(with_row_factory=True)
    c = conn.cursor()
    
    # 1. Cek User
    c.execute("SELECT * FROM users WHERE lower(email) = ?", (email,))
    u = c.fetchone()
    
    # 2. Cek VIP
    c.execute("SELECT * FROM vip_registry WHERE lower(email) = ?", (email,))
    vip = c.fetchone()
    
    # 3. Cek Active Grants
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    c.execute("""
        SELECT scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active
        FROM access_grants
        WHERE (user_id = ? OR lower(user_id) = ?) AND is_active = 1
        ORDER BY expires_at_utc DESC
    """, (u["id"] if u else email, email))
    grants = c.fetchall()
    
    conn.close()
    
    if not u and not vip and not grants:
        return f"❌ Pengguna <b>{html.escape(email)}</b> tidak ditemukan di database."
        
    status_lines = [f"👤 <b>Data Pelanggan:</b> <code>{html.escape(email)}</code>"]
    if u:
        status_lines.append(f"• <b>Nama:</b> {html.escape(u['name'] or '-')}")
        status_lines.append(f"• <b>Plan:</b> {html.escape(u['plan'] or '-')}")
        status_lines.append(f"• <b>Kedaluwarsa Akun:</b> {u['subscription_expiry_utc'][:16].replace('T', ' ') if u['subscription_expiry_utc'] else '-'}")
        
    if vip:
        status_lines.append(f"• 🌟 <b>Status VIP:</b> AKTIF (Permanen)\n  Catatan: {html.escape(vip['notes'] or 'Guru Mulia / Asatidz')}")
        
    if grants:
        status_lines.append("\n📦 <b>Hak Akses Aktif (Grants):</b>")
        for g in grants:
            exp = g["expires_at_utc"][:16].replace("T", " ") if g["expires_at_utc"] else "Selamanya"
            status_lines.append(f"  - <b>{g['scope']}</b> ({g['kind']}) s/d <code>{exp}</code>")
    else:
        status_lines.append("\n⚠️ <b>Tidak ada grant aktif.</b> (Paywall Aktif)")
        
    return "\n".join(status_lines)

def cmd_sistem() -> str:
    conn = _connect_db()
    c = conn.cursor()
    c.execute("SELECT COUNT(*) FROM users")
    total_users = c.fetchone()[0]
    c.execute("SELECT COUNT(*) FROM vip_registry")
    total_vips = c.fetchone()[0]
    c.execute("SELECT COUNT(*), COALESCE(SUM(amount_idr), 0) FROM orders WHERE lower(status) IN ('paid', 'settlement', 'success')")
    row_tx = c.fetchone()
    total_tx = row_tx[0]
    total_rev = row_tx[1]
    c.execute("SELECT COUNT(*) FROM voucher_claims")
    total_claims = c.fetchone()[0]
    c.execute("SELECT COUNT(*) FROM provisioning_outbox WHERE status IN ('pending', 'retry')")
    pending_outbox = c.fetchone()[0]
    conn.close()

    session_status = "⚠️ Belum dicek"
    if os.path.exists(HEALTH_STATE_PATH):
        try:
            st = json.load(open(HEALTH_STATE_PATH))
            session_status = "🟢 AKTIF (6/6 Master OK)" if st.get("healthy") else f"🔴 BERMASALAH ({st.get('code', 'unknown')})"
        except Exception:
            pass
    
    return (
        "📊 <b>Statistik Sistem OpenTurath (Real-Time VPS):</b>\n\n"
        f"• 👥 <b>Total Pelanggan Terdaftar:</b> {total_users:,} akun\n"
        f"• 🌟 <b>VIP Guru Mulia & Asatidz:</b> {total_vips} orang\n"
        f"• 💳 <b>Transaksi Pembelian Sukses:</b> {total_tx:,} transaksi\n"
        f"• 💰 <b>Total Omset Penjualan Riil:</b> Rp {total_rev:,}\n"
        f"• 🎟️ <b>Klaim Voucher Promo:</b> {total_claims:,} klaim\n"
        f"• 📬 <b>Antrean Provisioning Retry:</b> {pending_outbox} item\n"
        f"• 🔐 <b>Sesi Google Master NotebookLM:</b> {session_status}\n\n"
        "🟢 <b>Status Backend:</b> 100% Autonomous SQLite WAL"
    )

def cmd_cari(query: str) -> str:
    q = f"%{query.strip().lower()}%"
    conn = _connect_db(with_row_factory=True)
    c = conn.cursor()
    c.execute("SELECT id, name, email, plan, subscription_expiry_utc FROM users WHERE lower(email) LIKE ? OR lower(name) LIKE ? LIMIT 10", (q, q))
    rows = c.fetchall()
    conn.close()
    
    if not rows:
        return f"🔍 Tidak ditemukan pelanggan dengan kata kunci <i>{html.escape(query)}</i>."
        
    res = [f"🔍 <b>Hasil Pencarian ({len(rows)} ditemukan):</b>"]
    for r in rows:
        email = r["email"] or "-"
        plan = r["plan"] or "trial"
        exp = r["subscription_expiry_utc"][:10] if r["subscription_expiry_utc"] else "-"
        res.append(f"• <code>{email}</code> | {r['name']} | <b>{plan}</b> ({exp})")
    return "\n".join(res)

def cmd_habis() -> str:
    conn = _connect_db(with_row_factory=True)
    c = conn.cursor()
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    three_days = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=3)).isoformat()
    c.execute("""
        SELECT ag.user_id, COALESCE(u.email, ag.user_id) as email, ag.scope, ag.expires_at_utc
        FROM access_grants ag
        LEFT JOIN users u ON ag.user_id = u.id
        WHERE ag.is_active = 1 AND ag.expires_at_utc > ? AND ag.expires_at_utc <= ?
        ORDER BY ag.expires_at_utc ASC
        LIMIT 15
    """, (now_iso, three_days))
    rows = c.fetchall()
    conn.close()
    
    if not rows:
        return "✅ Tidak ada akses pelanggan yang akan kedaluwarsa dalam 3 hari ke depan."
        
    res = ["⏳ <b>Pelanggan yang Akan Berakhir (3 Hari ke Depan):</b>"]
    for r in rows:
        exp = (r["expires_at_utc"] or "")[:16].replace("T", " ")
        res.append(f"• <code>{html.escape(str(r['email'] or '-'))}</code>\n  Modul: {html.escape(str(r['scope'] or '-'))} | Exp: <code>{html.escape(exp)}</code>")
    return "\n".join(res)

def cmd_vip(arg: str) -> str:
    parts = arg.strip().split(maxsplit=1)
    if not parts:
        return "⚠️ Format: <code>/vip email catatan</code>"
    email = parts[0].strip().lower()
    notes = parts[1] if len(parts) > 1 else "VIP Sah via Telegram Bot"
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    
    conn = _connect_db()
    c = conn.cursor()
    c.execute(
        "INSERT OR REPLACE INTO vip_registry (email, name, kind, granted_by, notes, created_at_utc) VALUES (?, ?, 'VIP_PERMANENT', 'owner_bot', ?, ?)",
        (email, email.split("@")[0], notes, now_iso),
    )
    existing_u = c.execute("SELECT id FROM users WHERE lower(email) = ?", (email,)).fetchone()
    if existing_u:
        c.execute("UPDATE users SET is_vip = 1, role = 'vip', plan = 'vip_permanent', updated_at_utc = ? WHERE lower(email) = ?", (now_iso, email))
        uid = existing_u[0]
    else:
        uid = f"user_{email}"
        c.execute(
            "INSERT INTO users (id, email, name, role, is_vip, plan, subscription_expiry_utc, created_at_utc, updated_at_utc) VALUES (?, ?, ?, 'vip', 1, 'vip_permanent', NULL, ?, ?)",
            (uid, email, email.split("@")[0], now_iso, now_iso),
        )
    # Enqueue NotebookLM sharing for all active non-private masters.
    from prod.constants import get_share_notebooks_for_scope, resolve_entity_for_notebook_id
    for ent, nid in get_share_notebooks_for_scope("all_ai", active_only=False):
        real_ent = resolve_entity_for_notebook_id(nid, fallback_scope=ent, conn=conn)
        c.execute(
            "INSERT OR REPLACE INTO provisioning_outbox (id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc) VALUES (?, ?, ?, ?, ?, 1, 0, 'pending', NULL, NULL, ?, ?)",
            (f"vip_{uid}_{nid[:8]}", uid, email, nid, real_ent, now_iso, now_iso),
        )
    conn.commit()
    conn.close()
    invalidate_vip_cache()
    return f"🌟 <b>Sukses!</b> Akun <code>{html.escape(email)}</code> telah diangkat sebagai <b>VIP Permanen</b> (Hukum Sakral Rule 5) &amp; dijadwalkan berbagi ke seluruh Master Notebook."

def cmd_cabut(email: str) -> str:
    email = email.strip().lower()
    if not email:
        return "⚠️ Format: <code>/cabut email</code>"
        
    conn = _connect_db(with_row_factory=True)
    if is_user_vip(conn, email=email, use_cache=False):
        conn.close()
        return f"🛡️ <b>DITOLAK (HUKUM VIP MUTLAK):</b> Akun <code>{html.escape(email)}</code> adalah VIP Permanen / Asatidz / Masyayikh dan dilarang keras dicabut."
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    c = conn.cursor()
    from prod.constants import get_user_identifiers, get_revoke_notebook_ids_for_scope, resolve_entity_for_notebook_id
    all_uids = get_user_identifiers(email, conn)
    uid_eff = all_uids[0] if all_uids else f"user_{email}"
    revoked_nids: set[str] = set()
    if all_uids:
        ph = ",".join("?" for _ in all_uids)
        for row in c.execute(f"SELECT scope FROM access_grants WHERE user_id IN ({ph}) AND is_active = 1", tuple(all_uids)).fetchall():
            revoked_nids.update(get_revoke_notebook_ids_for_scope(row["scope"]))
        c.execute(f"UPDATE access_grants SET is_active = 0, updated_at_utc = ? WHERE user_id IN ({ph})", (now_iso, *all_uids))
    for srow in c.execute("SELECT notebook_id FROM seat_assignments WHERE lower(email) = ?", (email,)).fetchall():
        if srow["notebook_id"]:
            revoked_nids.add(srow["notebook_id"])
    for mrow in c.execute("SELECT notebook_id FROM access_memberships WHERE lower(email) = ? AND present_on_google = 1", (email,)).fetchall():
        if mrow["notebook_id"]:
            revoked_nids.add(mrow["notebook_id"])
    for nid in sorted(revoked_nids):
        real_ent = resolve_entity_for_notebook_id(nid, fallback_scope="", conn=conn)
        c.execute(
            "INSERT OR REPLACE INTO provisioning_outbox (id, user_id, email, notebook_id, entity, desired, attempts, status, last_error, next_retry_at_utc, created_at_utc, updated_at_utc) VALUES (?, ?, ?, ?, ?, 0, 0, 'pending', 'owner_cabut', NULL, ?, ?)",
            (f"cabut_{uid_eff}_{nid[:8]}", uid_eff, email, nid, real_ent, now_iso, now_iso),
        )
    c.execute("UPDATE users SET plan = 'trial', subscription_expiry_utc = NULL, updated_at_utc = ? WHERE lower(email) = ? AND is_vip = 0", (now_iso, email))
    conn.commit()
    conn.close()
    invalidate_vip_cache()
    return f"🔒 <b>Akses Dicabut!</b> Pengguna <code>{html.escape(email)}</code> diturunkan ke <b>trial / paywall</b> ({len(revoked_nids)} notebook dijadwalkan dicabut di Google)."

def cmd_health() -> str:
    st = run_session_healthcheck(force_alert=False, bypass_cache=True)
    if st.get("healthy"):
        res = st.get("last_result") or {}
        return (
            "🟢 <b>Sesi Google Master NotebookLM SEHAT</b>\n"
            f"• <b>Akun Master:</b> <code>{st.get('owner_account', 'hus180402@gmail.com')}</code>\n"
            f"• <b>Visible notebooks:</b> {res.get('visibleNotebookCount', '?')}\n"
            f"• <b>Master Aktif:</b> 6/6 OK | <b>Katalog 24 Master:</b> {res.get('presentAll24', '?')}/24"
        )
    return (
        "🔴 <b>Sesi Google Master NotebookLM BERMASALAH</b>\n"
        f"• <b>Akun Master Target:</b> <code>{st.get('owner_account', 'hus180402@gmail.com')}</code>\n"
        f"• <b>Code:</b> <code>{html.escape(str(st.get('code', 'unknown')))}</code>\n"
        "• Segera refresh <code>storage_state.json</code> untuk <code>hus180402@gmail.com</code>!"
    )

def cmd_voucher(code: str) -> str:
    code = code.strip().upper()
    if not code:
        return "⚠️ Format: <code>/voucher KODE</code>"
        
    conn = _connect_db(with_row_factory=True)
    c = conn.cursor()
    c.execute("SELECT * FROM redeem_codes WHERE code = ?", (code,))
    v = c.fetchone()
    c.execute("SELECT COUNT(*) FROM voucher_claims WHERE code = ?", (code,))
    real_claims = c.fetchone()[0]
    conn.close()
    
    if not v:
        return f"❌ Kode voucher <b>{code}</b> tidak ditemukan di database."
        
    status = "AKTIF" if v["is_active"] else "NONAKTIF"
    max_txt = "Tanpa Batas" if (v["max_uses"] is None or int(v["max_uses"]) < 0) else f"{v['max_uses']} akun"
    return (
        f"🎟️ <b>Statistik Voucher {html.escape(code)}:</b>\n"
        f"• Status: <b>{status}</b>\n"
        f"• Paket: {html.escape(str(v['promo_family']))}\n"
        f"• Scope: <code>{html.escape(str(v['entitlement_scope'] or '-'))}</code>\n"
        f"• Durasi: {'Tanpa Batas Waktu' if ('permanent_grant' in v.keys() and v['permanent_grant']) else str(v['duration_days']) + ' Hari'}\n"
        f"• Kuota Terpakai: {real_claims} / {max_txt}\n"
    )


def cmd_aktifkan(arg: str) -> str:
    """Manual activation for WA / Arab bank transfer orders passing through fulfill_paid_order_atomic."""
    parts = arg.strip().split()
    if len(parts) < 4:
        return (
            "⚠️ Format: <code>/aktifkan &lt;email&gt; &lt;scope&gt; &lt;plan&gt; &lt;nominal&gt; [kode_referral]</code>\n"
            "Contoh: <code>/aktifkan santri@gmail.com fiqh_syafii tholib_1m 49000 OTR-AHMAD7</code>"
        )
    email = parts[0].strip().lower()
    scope = normalize_canonical_scope(parts[1].strip().lower())
    plan = parts[2].strip().lower()
    try:
        amount = int(re.sub(r"[^0-9]", "", parts[3]))
    except ValueError:
        return "⚠️ Nominal harus berupa angka Rupiah."
    ref_code = parts[4].strip().upper() if len(parts) >= 5 else None
    if "@" not in email:
        return "⚠️ Email tidak valid."
    if scope not in SERVER_PRICING or plan not in SERVER_PRICING[scope]:
        return f"⚠️ Kombinasi scope <code>{html.escape(scope)}</code> / plan <code>{html.escape(plan)}</code> tidak valid."
    if amount <= 0:
        return "⚠️ Nominal wajib > 0."

    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    oid = f"OT-MAN-{hashlib.sha256(f'{now_iso}{email}{secrets.token_hex(4)}'.encode()).hexdigest()[:10].upper()}"
    conn = _connect_db(with_row_factory=True)
    try:
        if ref_code:
            uids = get_user_identifiers(email, conn)
            v_ref = validate_referral_for_order(
                conn,
                code=ref_code,
                referee_email=email,
                referee_user_ids=uids,
                referee_plan=plan,
                referee_amount_idr=amount,
            )
            if not v_ref.get("valid"):
                return f"❌ Kode referral ditolak: {html.escape(str(v_ref.get('message') or v_ref.get('reason')))}"
            ref_code = str(v_ref["code"])

        conn.execute(
            """
            INSERT INTO orders (
                id, user_id, customer_name, customer_email, product_id, plan,
                amount_idr, status, source, gateway, referral_code, created_at_utc, updated_at_utc
            ) VALUES (?, NULL, ?, ?, ?, ?, ?, 'pending', 'admin', 'manual', ?, ?, ?)
            """,
            (oid, email.split("@")[0], email, scope, plan, amount, ref_code, now_iso, now_iso),
        )
        conn.commit()
        res = fulfill_paid_order_atomic(
            db=conn,
            order_id=oid,
            gross_amount_val=float(amount),
            transaction_id=f"manual_{oid}",
            payment_type="manual_transfer",
            signature_hash="",
            raw_payload={"manual": True, "order_id": oid, "email": email, "amount": amount},
            actor="manual_wa_transfer",
            notif_header="[AKTIVASI MANUAL TRANSFER BERHASIL]",
        )
        bonus_info = f" (+{res['referral_bonus_days']} hari referral)" if res.get("referral_bonus_days") else ""
        return (
            f"✅ <b>Aktivasi Manual Berhasil</b>\n"
            f"• Order: <code>{html.escape(oid)}</code>\n"
            f"• Email: <code>{html.escape(email)}</code>\n"
            f"• Paket: <code>{html.escape(scope)}</code> ({html.escape(plan)}) · Rp {amount:,}{bonus_info}\n"
            f"• Berlaku s/d: <code>{html.escape(str(res.get('expires_at_utc', ''))[:19])} UTC</code>"
        )
    except Exception as exc:
        return f"❌ Gagal aktivasi manual: <code>{html.escape(str(exc))}</code>"
    finally:
        conn.close()


def cmd_stats_referral() -> str:
    conn = _connect_db(with_row_factory=True)
    c = conn.cursor()
    total_codes = c.execute("SELECT COUNT(*) FROM referral_codes WHERE is_active = 1").fetchone()[0]
    clicks = c.execute("SELECT COUNT(*) FROM referral_events WHERE event_type IN ('landing_view', 'copy_click')").fetchone()[0]
    counts = {
        r["status"]: r[1]
        for r in c.execute("SELECT status, COUNT(*) FROM referral_redemptions GROUP BY status").fetchall()
    }
    rev_row = c.execute(
        "SELECT COALESCE(SUM(referee_amount_idr), 0) FROM referral_redemptions WHERE status IN ('pending_settlement', 'credited')"
    ).fetchone()
    top_rows = c.execute(
        """
        SELECT code, referrer_email,
               SUM(CASE WHEN status IN ('pending_settlement', 'credited') THEN 1 ELSE 0 END) AS ok_cnt,
               SUM(CASE WHEN status = 'revoked' THEN 1 ELSE 0 END) AS rev_cnt
        FROM referral_redemptions
        GROUP BY code COLLATE NOCASE
        ORDER BY ok_cnt DESC, rev_cnt DESC
        LIMIT 8
        """
    ).fetchall()
    conn.close()
    ok_total = int(counts.get("pending_settlement", 0)) + int(counts.get("credited", 0))
    lines = [
        "🤝 <b>Statistik Sistem Referral OpenTurath</b>",
        f"• Kode Aktif: <b>{total_codes:,}</b> | Klik Landing/Copy: <b>{clicks:,}</b>",
        f"• Konversi Sah: <b>{ok_total:,}</b> (Pending 7h: <b>{counts.get('pending_settlement', 0)}</b>, Cair: <b>{counts.get('credited', 0)}</b>, Refund/Revoke: <b>{counts.get('revoked', 0)}</b>)",
        f"• Omset dari Referral: <b>Rp {int(rev_row[0] or 0):,}</b>",
        "\n🏆 <b>Kode Teratas:</b>",
    ]
    if not top_rows:
        lines.append("• Belum ada konversi.")
    for r in top_rows:
        lines.append(
            f"• <code>{html.escape(r['code'])}</code> ({html.escape(r['referrer_email'])}) — Sah: <b>{r['ok_cnt']}</b> | Refund: <b>{r['rev_cnt']}</b>"
        )
    return "\n".join(lines)


def cmd_cabut_referral(arg: str) -> str:
    code = arg.strip().upper()
    if not code:
        return "⚠️ Format: <code>/cabut_referral KODE</code>"
    conn = _connect_db(with_row_factory=True)
    cur = conn.execute("UPDATE referral_codes SET is_active = 0 WHERE code = ? COLLATE NOCASE", (code,))
    conn.commit()
    conn.close()
    if cur.rowcount == 0:
        return f"❌ Kode referral <code>{html.escape(code)}</code> tidak ditemukan."
    return f"🔒 Kode referral <code>{html.escape(code)}</code> telah dinonaktifkan."


def cmd_buat_kode_pesantren(arg: str) -> str:
    parts = arg.strip().split()
    if len(parts) < 4:
        return (
            "⚠️ Format: <code>/buat_kode_pesantren &lt;scope&gt; &lt;jumlah|unlimited&gt; &lt;durasi_hari|permanen&gt; &lt;single|shared&gt; [KODE]</code>\n"
            "Contoh: <code>/buat_kode_pesantren hasyim_asyari unlimited permanen shared KHHA83</code>"
        )
    scope = normalize_canonical_scope(parts[0].strip().lower())
    if scope not in PRIVATE_PUBLIC_NOTEBOOKS:
        return f"⚠️ Scope <code>{html.escape(scope)}</code> bukan modul privat pesantren."
    qty_raw = parts[1].strip().lower()
    dur_raw = parts[2].strip().lower()
    mode = parts[3].strip().lower()
    custom_code = parts[4].strip().upper().replace(" ", "").replace("-", "") if len(parts) >= 5 else ""

    unlimited = qty_raw in ("unlimited", "-1", "inf", "tanpabatas")
    try:
        max_uses = -1 if unlimited else max(1, int(qty_raw))
        is_perm = dur_raw in ("permanen", "permanent", "0", "unlimited", "tanpabatas")
        duration_days = 36500 if is_perm else max(1, int(dur_raw))
    except ValueError:
        return "⚠️ Jumlah dan durasi harus berupa angka valid (atau <code>unlimited</code>/<code>permanen</code>)."
    if mode not in ("single", "shared"):
        return "⚠️ Mode harus <code>single</code> atau <code>shared</code>."

    conn = _connect_db(with_row_factory=True)
    try:
        if mode == "single":
            count = 1 if unlimited else min(max_uses, 500)
            alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
            created: list[str] = []
            for _ in range(count):
                c_val = f"KHHA-{''.join(secrets.choice(alphabet) for _ in range(6))}".replace("-", "")
                conn.execute(
                    """
                    INSERT INTO redeem_codes (
                        code, promo_family, duration_days, duration_minutes, entitlement_scope,
                        max_uses, current_uses, is_active, expires_at_utc, bypass_device_limit, permanent_grant
                    ) VALUES (?, 'private_scholar_single', ?, 0, ?, 1, 0, 1, NULL, 1, ?)
                    """,
                    (c_val, duration_days, scope, 1 if is_perm else 0),
                )
                created.append(c_val)
            conn.commit()
            preview = "\n".join(f"<code>{c}</code>" for c in created[:25])
            return f"🏫 <b>{len(created)} Kode Unik 1x Pakai Terbit ({html.escape(scope)}):</b>\n{preview}"

        code_val = custom_code or f"PESANTREN{secrets.token_hex(2).upper()}"
        existing_code = conn.execute("SELECT 1 FROM redeem_codes WHERE upper(code) = upper(?)", (code_val,)).fetchone()
        if existing_code:
            return f"⚠️ Kode <code>{html.escape(code_val)}</code> sudah terdaftar. Gunakan kode lain atau cabut terlebih dahulu dengan <code>/cabut_kode</code>."
        conn.execute(
            """
            INSERT INTO redeem_codes (
                code, promo_family, duration_days, duration_minutes, entitlement_scope,
                max_uses, current_uses, is_active, expires_at_utc, bypass_device_limit, permanent_grant
            ) VALUES (?, ?, ?, 0, ?, ?, 0, 1, NULL, 1, ?)
            """,
            (
                code_val,
                "private_scholar_unlimited" if unlimited else "private_scholar_shared",
                duration_days,
                scope,
                max_uses,
                1 if is_perm else 0,
            ),
        )
        conn.commit()
        return (
            f"🏫 <b>Kode Pesantren Aktif</b>\n"
            f"• Kode: <code>{html.escape(code_val)}</code>\n"
            f"• Scope: <code>{html.escape(scope)}</code>\n"
            f"• Batas Pakai: <b>{'Tanpa Batas' if unlimited else str(max_uses) + ' akun'}</b>\n"
            f"• Masa Berlaku: <b>{'Permanen' if is_perm else str(duration_days) + ' Hari'}</b>"
        )
    finally:
        conn.close()


def cmd_cabut_kode(arg: str) -> str:
    code = arg.strip().upper().replace(" ", "").replace("-", "")
    if not code:
        return "⚠️ Format: <code>/cabut_kode KODE</code>"
    conn = _connect_db()
    cur = conn.execute("UPDATE redeem_codes SET is_active = 0 WHERE code = ? COLLATE NOCASE", (code,))
    conn.commit()
    conn.close()
    if cur.rowcount == 0:
        return f"❌ Kode <code>{html.escape(code)}</code> tidak ditemukan."
    return f"🔒 Kode <code>{html.escape(code)}</code> telah dinonaktifkan."


def cmd_vip_buka(arg: str) -> str:
    parts = arg.strip().split()
    if len(parts) < 2:
        return "⚠️ Format: <code>/vip_buka &lt;email&gt; &lt;scope&gt;</code>"
    email = parts[0].strip().lower()
    scope = normalize_canonical_scope(parts[1].strip().lower())
    if scope not in PRIVATE_PUBLIC_NOTEBOOKS:
        return f"⚠️ Scope <code>{html.escape(scope)}</code> bukan modul privat pesantren."
    now_iso = datetime.datetime.now(datetime.timezone.utc).isoformat()
    conn = _connect_db(with_row_factory=True)
    u = conn.execute("SELECT id FROM users WHERE lower(email) = ?", (email,)).fetchone()
    uid = u["id"] if u else f"user_{email}"
    conn.execute(
        """
        INSERT OR IGNORE INTO users (id, email, name, role, is_vip, plan, created_at_utc, updated_at_utc)
        VALUES (?, ?, ?, 'user', 0, 'trial', ?, ?)
        """,
        (uid, email, email.split("@")[0], now_iso, now_iso),
    )
    conn.execute(
        """
        INSERT OR REPLACE INTO access_grants (
            id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc, is_active, created_at_utc, updated_at_utc
        ) VALUES (?, ?, ?, 'voucher', 'OWNER_MANUAL_PRIVATE', ?, NULL, 1, ?, ?)
        """,
        (f"grant_priv_{scope}_{uid}", uid, scope, now_iso, now_iso, now_iso),
    )
    conn.commit()
    conn.close()
    return f"🔓 Modul privat <code>{html.escape(scope)}</code> dibuka permanen untuk <code>{html.escape(email)}</code>."


def cmd_terbaru() -> str:
    conn = _connect_db(with_row_factory=True)
    c = conn.cursor()
    paid_rows = c.execute(
        "SELECT id, customer_email, product_id, plan, amount_idr, status, updated_at_utc "
        "FROM orders WHERE lower(status) IN ('paid', 'settlement', 'success') "
        "ORDER BY updated_at_utc DESC LIMIT 10"
    ).fetchall()
    pend_rows = c.execute(
        "SELECT id, customer_email, product_id, plan, amount_idr, status, created_at_utc "
        "FROM orders WHERE lower(status) = 'pending' "
        "ORDER BY created_at_utc DESC LIMIT 8"
    ).fetchall()
    conn.close()

    lines = ["💳 <b>10 Pembayaran Lunas Terbaru:</b>"]
    if not paid_rows:
        lines.append("• Belum ada data.")
    for r in paid_rows:
        ts = (r["updated_at_utc"] or "")[:16].replace("T", " ")
        lines.append(
            f"• <code>{html.escape(r['customer_email'] or '-')}</code>\n"
            f"  Order: <code>{r['id']}</code> | <b>{r['product_id']}</b> ({r['plan']}) | Rp {int(r['amount_idr'] or 0):,} | {ts} UTC"
        )
    lines.append("\n⏳ <b>Checkout Pending Terbaru:</b>")
    for r in pend_rows:
        ts = (r["created_at_utc"] or "")[:16].replace("T", " ")
        lines.append(
            f"• <code>{html.escape(r['customer_email'] or '-')}</code> — <code>{r['id']}</code> (Rp {int(r['amount_idr'] or 0):,}, {r['product_id']}, {ts} UTC)"
        )
    return "\n".join(lines)

def cmd_order(oid: str) -> str:
    oid = oid.strip()
    if not oid:
        return "⚠️ Format: <code>/order OT-XXXX</code>"
    conn = _connect_db(with_row_factory=True)
    r = conn.execute("SELECT * FROM orders WHERE upper(id) = upper(?)", (oid,)).fetchone()
    g = conn.execute("SELECT * FROM access_grants WHERE upper(source_reference) = upper(?)", (oid,)).fetchone() if r else None
    conn.close()
    if not r:
        return f"❌ Order <code>{html.escape(oid)}</code> tidak ditemukan di database VPS."
    grant_info = f"AKTIF s/d {g['expires_at_utc'][:16].replace('T', ' ')} UTC" if (g and g['is_active']) else "Belum ada grant aktif"
    return (
        f"🧾 <b>Detail Order:</b> <code>{html.escape(r['id'])}</code>\n"
        f"• <b>Email:</b> <code>{html.escape(r['customer_email'] or '-')}</code>\n"
        f"• <b>Nama:</b> {html.escape(r['customer_name'] or '-')}\n"
        f"• <b>Produk:</b> {html.escape(r['product_id'] or '-')} ({html.escape(r['plan'] or '-')})\n"
        f"• <b>Nominal:</b> Rp {int(r['amount_idr'] or 0):,}\n"
        f"• <b>Status DB:</b> <b>{html.escape(r['status'] or '-')}</b>\n"
        f"• <b>Hak Akses:</b> {grant_info}\n"
        f"• <b>Dibuat:</b> {(r['created_at_utc'] or '')[:19].replace('T', ' ')} UTC"
    )

def handle_update(up: dict):
    msg = up.get("message") or {}
    chat_id = msg.get("chat", {}).get("id")
    user_id = str(msg.get("from", {}).get("id"))
    text = (msg.get("text") or "").strip()
    msg_id = msg.get("message_id")
    
    if not chat_id or not text:
        return
        
    # Validasi Pemilik + batasi ke chat pribadi agar PII tidak bocor di grup
    chat_type = (msg.get("chat") or {}).get("type", "")
    if user_id not in OWNERS:
        send_msg(chat_id, "⛔ <i>Akses dibatasi hanya untuk Owner OpenTurath.</i>", msg_id)
        return
    if chat_type and chat_type != "private":
        send_msg(chat_id, "⛔ <i>Perintah Owner hanya diizinkan di chat pribadi.</i>", msg_id)
        return
        
    cmd_parts = text.split(maxsplit=1)
    cmd = cmd_parts[0].lower()
    arg = cmd_parts[1] if len(cmd_parts) > 1 else ""
    
    # Strip bot username if mentioned e.g. /status@openturath_bot
    if "@" in cmd:
        cmd = cmd.split("@")[0]
        
    if cmd in ["/start", "/help"]:
        reply = cmd_help()
    elif cmd in ["/status", "status"]:
        reply = cmd_status(arg)
    elif cmd in ["/sistem", "sistem", "/stat"]:
        reply = cmd_sistem()
    elif cmd in ["/terbaru", "terbaru"]:
        reply = cmd_terbaru()
    elif cmd in ["/order", "order"]:
        reply = cmd_order(arg)
    elif cmd in ["/cari", "cari"]:
        reply = cmd_cari(arg)
    elif cmd in ["/habis", "habis"]:
        reply = cmd_habis()
    elif cmd in ["/vip", "vip"]:
        reply = cmd_vip(arg)
    elif cmd in ["/cabut", "cabut"]:
        reply = cmd_cabut(arg)
    elif cmd in ["/voucher", "voucher"]:
        reply = cmd_voucher(arg)
    elif cmd in ["/aktifkan", "aktifkan"]:
        reply = cmd_aktifkan(arg)
    elif cmd in ["/stats_referral", "stats_referral"]:
        reply = cmd_stats_referral()
    elif cmd in ["/cabut_referral", "cabut_referral"]:
        reply = cmd_cabut_referral(arg)
    elif cmd in ["/buat_kode_pesantren", "buat_kode_pesantren"]:
        reply = cmd_buat_kode_pesantren(arg)
    elif cmd in ["/cabut_kode", "cabut_kode"]:
        reply = cmd_cabut_kode(arg)
    elif cmd in ["/vip_buka", "vip_buka"]:
        reply = cmd_vip_buka(arg)
    elif cmd in ["/health", "health"]:
        reply = cmd_health()
    else:
        # Default fallback: coba cari jika mengetik nama/email langsung
        if "@" in text:
            reply = cmd_status(text)
        elif text.upper().startswith("OT-"):
            reply = cmd_order(text)
        else:
            reply = cmd_help()
            
    send_msg(chat_id, reply, msg_id)

def main():
    if not TOKEN:
        logger.error("TELEGRAM_BOT_TOKEN belum disetel di %s", ENV_PATH)
        return
        
    logger.info("🚀 Bot Database Pelanggan (@openturath_bot) berjalan (SQLite Autonomous Mode)...")
    offset = get_offset()
    
    # Hapus webhook jika ada agar long polling bisa jalan
    try:
        requests.post(f"https://api.telegram.org/bot{TOKEN}/deleteWebhook", json={"drop_pending_updates": False}, timeout=10)
    except Exception:
        pass
        
    while True:
        try:
            url = f"https://api.telegram.org/bot{TOKEN}/getUpdates"
            r = requests.get(
                url,
                params={"offset": offset, "timeout": 25},
                headers={"Connection": "close"},
                timeout=35,
            )
            if r.status_code == 200:
                data = r.json()
                if data.get("ok"):
                    for up in data.get("result", []):
                        next_offset = up["update_id"] + 1
                        try:
                            handle_update(up)
                        except Exception as h_err:
                            logger.error("handle_update error on %s: %s", up.get("update_id"), h_err, exc_info=True)
                        finally:
                            offset = next_offset
                            save_offset(offset)
            elif r.status_code in [409, 502, 503, 504]:
                time.sleep(5)
            else:
                time.sleep(2)
        except (requests.exceptions.ConnectionError, requests.exceptions.Timeout) as e:
            logger.warning("Transient Telegram poll reconnect: %s", e)
            time.sleep(2)
        except Exception as e:
            logger.error("Polling error: %s", e)
            time.sleep(3)

if __name__ == "__main__":
    main()
