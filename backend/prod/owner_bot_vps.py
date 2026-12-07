#!/usr/bin/env python3
"""OpenTurath Owner Telegram Bot (Database Pelanggan).
Autonomous, 100% SQLite WAL backed, Zero-Google-Cloud.
"""

from __future__ import annotations

import datetime
import html
import json
import logging
import os
import re
import sqlite3
import sys
import time
import requests

sys.path.insert(0, "/home/ubuntu/openturath-backend")
from prod.constants import invalidate_vip_cache, is_user_vip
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

DB_PATH = "/home/ubuntu/openturath-backend/prod/openturath_prod.db"
ENV_PATH = "/home/ubuntu/openturath-access/secrets/owner_bot.env"
OFFSET_FILE = "/home/ubuntu/openturath-backend/prod/bot_offset.txt"


def _connect_db(with_row_factory: bool = False) -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, timeout=15.0)
    if with_row_factory:
        conn.row_factory = sqlite3.Row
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
OWNERS = set(CONFIG.get("OWNER_TELEGRAM_IDS", "2015667548").split(","))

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
    payload = {
        "chat_id": chat_id,
        "text": text[:4000],
        "parse_mode": "HTML",
        "disable_web_page_preview": True
    }
    if reply_to:
        payload["reply_to_message_id"] = reply_to
    try:
        requests.post(url, json=payload, timeout=10)
    except Exception as e:
        logger.error("Failed to send telegram message: %s", e)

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
        exp = r["expires_at_utc"][:16].replace("T", " ")
        res.append(f"• <code>{r['email']}</code>\n  Modul: {r['scope']} | Exp: <code>{exp}</code>")
    return "\n".join(res)

def cmd_vip(arg: str) -> str:
    parts = arg.strip().split(maxsplit=1)
    if not parts:
        return "⚠️ Format: <code>/vip email catatan</code>"
    email = parts[0].strip().lower()
    notes = parts[1] if len(parts) > 1 else "VIP Sah via Telegram Bot"
    
    conn = _connect_db()
    c = conn.cursor()
    c.execute(
        "INSERT OR REPLACE INTO vip_registry (email, name, kind, granted_by, notes, created_at_utc) VALUES (?, ?, 'VIP_PERMANENT', 'owner_bot', ?, datetime('now'))",
        (email, email.split("@")[0], notes),
    )
    c.execute("UPDATE users SET is_vip = 1, role = 'vip', plan = 'vip_permanent' WHERE lower(email) = ?", (email,))
    conn.commit()
    conn.close()
    invalidate_vip_cache()
    return f"🌟 <b>Sukses!</b> Akun <code>{html.escape(email)}</code> telah diangkat sebagai <b>VIP Permanen</b> (Hukum Sakral Rule 5)."

def cmd_cabut(email: str) -> str:
    email = email.strip().lower()
    if not email:
        return "⚠️ Format: <code>/cabut email</code>"
        
    conn = _connect_db()
    if is_user_vip(conn, email=email, use_cache=False):
        conn.close()
        return f"🛡️ <b>DITOLAK (HUKUM VIP MUTLAK):</b> Akun <code>{html.escape(email)}</code> adalah VIP Permanen / Asatidz / Masyayikh dan dilarang keras dicabut."
    c = conn.cursor()
    c.execute("UPDATE access_grants SET is_active = 0 WHERE user_id = (SELECT id FROM users WHERE lower(email) = ?) OR lower(user_id) = ?", (email, email))
    c.execute("UPDATE users SET plan = 'trial', subscription_expiry_utc = NULL WHERE lower(email) = ? AND is_vip = 0", (email,))
    conn.commit()
    conn.close()
    invalidate_vip_cache()
    return f"🔒 <b>Akses Dicabut!</b> Pengguna <code>{html.escape(email)}</code> telah diturunkan ke status <b>trial / paywall</b>."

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
    return (
        f"🎟️ <b>Statistik Voucher {code}:</b>\n"
        f"• Status: <b>{status}</b>\n"
        f"• Paket: {v['promo_family']}\n"
        f"• Durasi: {v['duration_days']} Hari\n"
        f"• Kuota Terpakai: {real_claims} / {v['max_uses']} akun\n"
    )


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
        
    # Validasi Pemilik
    if user_id not in OWNERS:
        send_msg(chat_id, "⛔ <i>Akses dibatasi hanya untuk Owner OpenTurath.</i>", msg_id)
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
            r = requests.get(url, params={"offset": offset, "timeout": 30}, timeout=40)
            if r.status_code == 200:
                data = r.json()
                if data.get("ok"):
                    for up in data.get("result", []):
                        offset = up["update_id"] + 1
                        save_offset(offset)
                        handle_update(up)
            elif r.status_code in [409, 502]:
                time.sleep(5)
            else:
                time.sleep(2)
        except Exception as e:
            logger.error("Polling error: %s", e)
            time.sleep(3)

if __name__ == "__main__":
    main()
