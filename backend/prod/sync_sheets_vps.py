import datetime
import json
import sqlite3
from google.auth.transport.requests import Request
from google.oauth2.credentials import Credentials
from googleapiclient.discovery import build
from prod.constants import DB_PATH, parse_iso_utc

TOKEN_FILE = "/home/ubuntu/finance-bot/google-token.json"
SS_ID = "1XOq8g2ejmbAWzZZ6164H7-wfysd4I8jF8tkk0airZoI"


def sanitize(val):
  if isinstance(val, str) and val and val[0] in ("=", "+", "-", "@", "\t", "\r", "\n"):
    return "'" + val
  return val


def sync_from_sqlite():
  print("==> Memulai Sinkronisasi Google Sheets Mandiri dari SQLite VPS...")

  with open(TOKEN_FILE) as f:
    token_data = json.load(f)
  creds = Credentials.from_authorized_user_info(token_data)
  if creds.expired and creds.refresh_token:
    creds.refresh(Request())
  sheets = build("sheets", "v4", credentials=creds)

  conn = sqlite3.connect(DB_PATH, timeout=15.0)
  conn.row_factory = sqlite3.Row
  conn.execute("PRAGMA busy_timeout = 10000")
  try:
    c = conn.cursor()
    now_utc = datetime.datetime.now(datetime.timezone.utc)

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

    for idx, u in enumerate(users, start=1):
      is_vip = bool(u["is_vip"])
      vip_str = "VIP PERMANEN" if is_vip else "Bukan VIP"
      exp_str = u["subscription_expiry_utc"] or "-"
      days_left = "-"

      if is_vip:
        days_left = "Seumur Hidup (VIP)"
        exp_str = "Permanen"
      elif u["subscription_expiry_utc"]:
        try:
          exp_dt = parse_iso_utc(u["subscription_expiry_utc"])
          if exp_dt is not None:
            diff = (exp_dt - now_utc).days
            if diff > 0:
              days_left = f"{diff} hari lagi"
            elif diff == 0:
              days_left = "Hari ini berakhir"
            else:
              days_left = f"Habis ({abs(diff)} hari lalu)"
        except Exception:
          pass
      else:
        days_left = "Akun Trial (Belum Bayar)"

      cust_rows.append([
          idx,
          sanitize(u["name"] or "-"),
          sanitize(u["email"]),
          vip_str,
          (u["plan"] or "-").upper(),
          days_left,
          exp_str,
          sanitize(u["grants_str"] or "Tidak ada modul aktif"),
      ])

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
          (o["created_at_utc"] or "")[:19],
          sanitize(o["customer_name"]),
          sanitize(o["customer_email"]),
          o["product_id"],
          o["amount_idr"],
          o["gateway"],
          (o["status"] or "").upper(),
      ])
  finally:
    conn.close()

  for sheet_range, rows in (
      ("'Database Pelanggan'!A:H", cust_rows),
      ("'Riwayat Transaksi'!A:H", tx_rows),
  ):
    sheets.spreadsheets().values().clear(spreadsheetId=SS_ID, range=sheet_range).execute()
    sheets.spreadsheets().values().update(
        spreadsheetId=SS_ID,
        range=sheet_range.split(":")[0].replace("!A", "!A1"),
        valueInputOption="RAW",
        body={"values": rows},
    ).execute()

  print(f"Sukses update 'Database Pelanggan' ({len(cust_rows)-1} baris) dari SQLite VPS!")
  print(f"Sukses update 'Riwayat Transaksi' ({len(tx_rows)-1} baris) dari SQLite VPS!")
  print("SINKRONISASI SHEETS MANDIRI SUKSES (BIAYA FIRESTORE 100% NOL)!")
