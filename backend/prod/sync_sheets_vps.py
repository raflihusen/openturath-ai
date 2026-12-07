import datetime
import json
import sqlite3
import time
from google.auth.transport.requests import Request
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build

DB_PATH = "/home/ubuntu/openturath-backend/prod/openturath_prod.db"
TOKEN_FILE = "/home/ubuntu/finance-bot/google-token.json"
SS_ID = "1XOq8g2ejmbAWzZZ6164H7-wfysd4I8jF8tkk0airZoI"


def sanitize(val):
  if isinstance(val, str) and (val.startswith("=") or val.startswith("+")):
    return "'" + val
  return val


def sync_from_sqlite():
  print("==> Memulai Sinkronisasi Google Sheets Mandiri dari SQLite VPS...")

  # 1. Init Google Sheets Client
  with open(TOKEN_FILE) as f:
    token_data = json.load(f)
  creds = Credentials.from_authorized_user_info(token_data)
  if creds.expired and creds.refresh_token:
    creds.refresh(Request())
  sheets = build("sheets", "v4", credentials=creds)

  # 2. Baca Data dari SQLite Lokal VPS (Zero Firestore Cost)
  conn = sqlite3.connect(DB_PATH)
  conn.row_factory = sqlite3.Row
  c = conn.cursor()

  now_utc = datetime.datetime.now(datetime.timezone.utc)

  # Query Pelanggan & Hak Akses
  c.execute("""
        SELECT u.*, 
               GROUP_CONCAT(g.scope || ' (' || COALESCE(g.expires_at_utc, 'VIP') || ')', ' | ') as grants_str
        FROM users u
        LEFT JOIN access_grants g ON u.id = g.user_id AND g.is_active = 1
        GROUP BY u.id
        ORDER BY u.is_vip DESC, u.subscription_expiry_utc DESC
    """)
  users = c.fetchall()

  headers_cust = [
      "No",
      "Nama Pelanggan",
      "Email",
      "Status VIP",
      "Status Paket",
      "Sisa Waktu Aktif",
      "Tanggal Kedaluwarsa",
      "Detail Hak Akses Modul",
  ]
  cust_rows = [headers_cust]

  idx = 1
  for u in users:
    is_vip = bool(u["is_vip"])
    vip_str = "👑 VIP PERMANEN" if is_vip else "Bukan VIP"
    exp_str = u["subscription_expiry_utc"] or "-"
    days_left = "-"

    if is_vip:
      days_left = "♾️ Seumur Hidup (VIP)"
      exp_str = "Permanen"
    elif u["subscription_expiry_utc"]:
      try:
        exp_dt = datetime.datetime.fromisoformat(u["subscription_expiry_utc"])
        diff = (exp_dt - now_utc).days
        if diff > 0:
          days_left = f"🟢 {diff} hari lagi"
        elif diff == 0:
          days_left = "🔴 Hari ini berakhir"
        else:
          days_left = f"⚪ Habis ({abs(diff)} hari lalu)"
      except Exception:
        pass
    else:
      days_left = "⚪ Akun Trial (Belum Bayar)"

    cust_rows.append([
        idx,
        sanitize(u["name"] or "-"),
        sanitize(u["email"]),
        vip_str,
        u["plan"].upper(),
        days_left,
        exp_str,
        sanitize(u["grants_str"] or "Tidak ada modul aktif"),
    ])
    idx += 1

  # Query Transaksi
  c.execute("SELECT * FROM orders ORDER BY created_at_utc DESC")
  orders = c.fetchall()
  headers_tx = [
      "ID Invoice",
      "Tanggal & Waktu",
      "Nama Pelanggan",
      "Email",
      "Produk / Modul",
      "Nominal (Rp)",
      "Gateway",
      "Status",
  ]
  tx_rows = [headers_tx]
  for o in orders:
    tx_rows.append([
        sanitize(o["id"]),
        o["created_at_utc"][:19],
        sanitize(o["customer_name"]),
        sanitize(o["customer_email"]),
        o["product_id"],
        o["amount_idr"],
        o["gateway"],
        o["status"].upper(),
    ])

  conn.close()

  # 3. Tulis Hasil ke Google Sheets
  sheets.spreadsheets().values().update(
      spreadsheetId=SS_ID,
      range="'Database Pelanggan'!A1",
      valueInputOption="USER_ENTERED",
      body={"values": cust_rows},
  ).execute()
  print(
      f"✅ Sukses update 'Database Pelanggan' ({len(cust_rows)-1} baris) dari"
      " SQLite VPS!"
  )

  sheets.spreadsheets().values().update(
      spreadsheetId=SS_ID,
      range="'Riwayat Transaksi'!A1",
      valueInputOption="USER_ENTERED",
      body={"values": tx_rows},
  ).execute()
  print(
      f"✅ Sukses update 'Riwayat Transaksi' ({len(tx_rows)-1} baris) dari"
      " SQLite VPS!"
  )

  print("🎉 SINKRONISASI SHEETS MANDIRI SUKSES (BIAYA FIRESTORE 100% NOL)!")


if __name__ == "__main__":
  sync_from_sqlite()
