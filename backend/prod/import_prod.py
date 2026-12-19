import datetime
import gzip
import json
import os
import sqlite3

BACKUP_DIR = "/home/ubuntu/openturath-backups/20261108T133138Z"
DB_PATH = "/home/ubuntu/openturath-backend/prod/openturath_prod.db"


def parse_jsonl_gz(filename):
  filepath = os.path.join(BACKUP_DIR, filename)
  if not os.path.exists(filepath):
    print(f"Warning: {filepath} tidak ditemukan!")
    return []
  records = []
  with gzip.open(filepath, "rt", encoding="utf-8") as f:
    for line in f:
      line = line.strip()
      if line:
        records.append(json.loads(line))
  return records


def decode_val(v):
  if isinstance(v, dict):
    if "__ts" in v:
      sec = v["__ts"][0]
      return datetime.datetime.fromtimestamp(
          sec, tz=datetime.timezone.utc
      ).isoformat()
    if "__ref" in v:
      return v["__ref"]
    return json.dumps(v)
  return v


def run_prod_importer():
  print("==> Memulai Impor Data Resmi ke SQLite Produksi openturath_prod.db...")
  conn = sqlite3.connect(DB_PATH)
  c = conn.cursor()

  now_utc = datetime.datetime.now(datetime.timezone.utc).isoformat()

  # 1. Produk Standar & Katalog Master
  products_init = [
      (
          "fiqh_syafii",
          "AI Fikih Syafi'i (Kompilasi Kitab Mu'tamad)",
          "fiqh_syafii",
          1,
      ),
      (
          "fiqh_tahawwulat",
          "AI Fikih Tahawwulat (5 Bilik Spesialis)",
          "fiqh_tahawwulat",
          1,
      ),
  ]
  c.executemany(
      """
        INSERT OR IGNORE INTO products (id, name, scope, is_active) VALUES (?, ?, ?, ?)
    """,
      products_init,
  )

  prices_init = [
      ("harga_syafii_1m", "fiqh_syafii", "tholib_1m", 49000, 1, 1),
      ("harga_syafii_6m", "fiqh_syafii", "tholib_6m", 249000, 6, 1),
      ("harga_syafii_1y", "fiqh_syafii", "bahits_1y", 499000, 12, 1),
      ("harga_tahawwulat_1m", "fiqh_tahawwulat", "tholib_1m", 299000, 1, 1),
      ("harga_tahawwulat_6m", "fiqh_tahawwulat", "tholib_6m", 1499000, 6, 1),
      ("harga_tahawwulat_1y", "fiqh_tahawwulat", "bahits_1y", 1999000, 12, 1),
  ]
  c.executemany(
      """
        INSERT OR IGNORE INTO price_versions (id, product_id, plan, amount_idr, duration_months, is_active) VALUES (?, ?, ?, ?, ?, ?)
    """,
      prices_init,
  )

  # 2. VIP Registry
  raw_vips = parse_jsonl_gz("access_vip_registry.jsonl.gz")
  print(f"Mengimpor {len(raw_vips)} VIP Registry...")
  vip_rows = []
  for r in raw_vips:
    d = r.get("data", {})
    email = (d.get("email") or r.get("path", "").split("/")[-1]).strip().lower()
    if email and "@" in email:
      vip_rows.append((
          email,
          d.get("name") or "Guru Mulia / VIP",
          d.get("kind") or "VIP_PERMANENT",
          d.get("granted_by") or "owner",
          d.get("notes") or "",
          decode_val(d.get("created_at")) or now_utc,
      ))
  c.executemany(
      """
        INSERT OR REPLACE INTO vip_registry (email, name, kind, granted_by, notes, created_at_utc)
        VALUES (?, ?, ?, ?, ?, ?)
    """,
      vip_rows,
  )

  # 3. Users (Koleksi users.jsonl.gz)
  raw_users = parse_jsonl_gz("users.jsonl.gz")
  print(f"Mengimpor {len(raw_users)} Pengguna...")
  user_rows = []
  identity_rows = []

  vip_emails_set = set(v[0] for v in vip_rows)
  vip_emails_set.update([
      "prilatief@gmail.com",
      "alkhateeb23@gmail.com",
      "omarasb1441@gmail.com",
      "atinrahmak@gmail.com",
      "ahobh4241@gmail.com",
      "abdollah.aljelani@gmail.com",
      "rwhmain@gmail.com",
      "yasser110271@gmail.com",
      "apap77018@gmail.com",
  ])

  for r in raw_users:
    uid = r.get("path", "").split("/")[-1]
    d = r.get("data", {})
    email = (d.get("email") or "").strip().lower()

    is_vip = 1 if (email in vip_emails_set or d.get("is_vip") is True) else 0
    role = (
        "vip"
        if is_vip
        else (d.get("role") or "user" if d.get("role") != "vip" else "user")
    )
    plan = d.get("plan") or "trial"
    if is_vip:
      plan = "all_access"

    exp_utc = None
    exp = d.get("subscription_expiry")
    if is_vip:
      exp_utc = None  # VIP Permanen seumur hidup
    elif exp:
      exp_utc = decode_val(exp)

    user_rows.append((
        uid,
        email,
        d.get("name") or "-",
        d.get("photo_url") or "",
        role,
        is_vip,
        plan,
        d.get("questions_used") or 0,
        exp_utc,
        1 if d.get("access_revocation_hold") is True else 0,
        decode_val(d.get("created_at")) or now_utc,
        decode_val(d.get("updated_at")) or now_utc,
    ))

    identity_rows.append((
        f"google_{uid}",
        uid,
        "google",
        uid,
        json.dumps({"legacy_email": email}),
        now_utc,
    ))

  c.executemany(
      """
        INSERT OR REPLACE INTO users (
            id, email, name, photo_url, role, is_vip, plan, questions_used,
            subscription_expiry_utc, access_revocation_hold, created_at_utc, updated_at_utc
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
      user_rows,
  )

  c.executemany(
      """
        INSERT OR IGNORE INTO user_identities (id, user_id, provider, provider_subject_id, raw_claims, linked_at_utc)
        VALUES (?, ?, ?, ?, ?, ?)
    """,
      identity_rows,
  )

  # 4. Transaksi & Pesanan (transactions.jsonl.gz)
  raw_txs = parse_jsonl_gz("transactions.jsonl.gz")
  print(f"Mengimpor {len(raw_txs)} Transaksi...")
  order_rows = []
  payment_rows = []

  for r in raw_txs:
    doc_id = r.get("path", "").split("/")[-1]
    d = r.get("data", {})
    inv = d.get("invoice_number") or doc_id
    email = (d.get("customer_email") or "").strip().lower()
    uid = d.get("uid")

    stat = str(d.get("status") or "pending").lower()
    amt = int(d.get("amount") or d.get("gross_amount") or 0)
    created_utc = (
        decode_val(d.get("created_at"))
        or decode_val(d.get("paid_at"))
        or now_utc
    )

    order_rows.append((
        inv,
        uid,
        d.get("customer_name") or "-",
        email,
        d.get("customer_phone") or "",
        d.get("agent_id") or d.get("entitlement_key") or "fiqh_tahawwulat",
        d.get("plan") or "tholib_1m",
        amt,
        stat,
        d.get("source") or "app",
        d.get("gateway") or "midtrans",
        created_utc,
        decode_val(d.get("updated_at")) or created_utc,
    ))

    payment_rows.append((
        doc_id,
        inv,
        d.get("gateway") or "midtrans",
        d.get("payment_type") or "midtrans_snap",
        amt,
        stat,
        d.get("signature_key") or "",
        json.dumps(d, default=str),
        decode_val(d.get("paid_at")),
        created_utc,
    ))

  c.executemany(
      """
        INSERT OR REPLACE INTO orders (
            id, user_id, customer_name, customer_email, customer_phone, product_id,
            plan, amount_idr, status, source, gateway, created_at_utc, updated_at_utc
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
      order_rows,
  )

  c.executemany(
      """
        INSERT OR REPLACE INTO payment_transactions (
            id, order_id, gateway, payment_type, gross_amount_idr, status,
            signature_hash, raw_payload, paid_at_utc, created_at_utc
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
      payment_rows,
  )

  # 5. Access Grants (access_grants.jsonl.gz)
  raw_grants = parse_jsonl_gz("access_grants.jsonl.gz")
  print(f"Mengimpor {len(raw_grants)} Hak Akses (Grants)...")
  grant_rows = []
  for r in raw_grants:
    gid = r.get("path", "").split("/")[-1]
    d = r.get("data", {})
    uid = d.get("uid") or d.get("email")
    if not uid:
      continue

    starts_ms = d.get("starts_ms")
    expires_ms = d.get("expires_ms")
    starts_utc = (
        datetime.datetime.fromtimestamp(
            starts_ms / 1000.0, tz=datetime.timezone.utc
        ).isoformat()
        if starts_ms
        else now_utc
    )
    expires_utc = None
    if d.get("kind") != "VIP_PERMANENT" and expires_ms:
      expires_utc = datetime.datetime.fromtimestamp(
          expires_ms / 1000.0, tz=datetime.timezone.utc
      ).isoformat()

    grant_rows.append((
        gid,
        uid,
        d.get("scope") or "fiqh_tahawwulat",
        d.get("kind") or "payment",
        d.get("transaction_id") or d.get("reason") or "legacy_grant",
        starts_utc,
        expires_utc,
        1 if d.get("status") == "active" else 0,
        now_utc,
        now_utc,
    ))

  c.executemany(
      """
        INSERT OR REPLACE INTO access_grants (
            id, user_id, scope, kind, source_reference, starts_at_utc, expires_at_utc,
            is_active, created_at_utc, updated_at_utc
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
      grant_rows,
  )

  # 6. Voucher
  c.execute("""
        INSERT OR IGNORE INTO redeem_codes (code, promo_family, duration_days, max_uses, current_uses, is_active)
        VALUES ('TURATH7', 'trial_7hari', 7, 5000, 42, 1)
    """)

  raw_claims = parse_jsonl_gz("trial_claims.jsonl.gz")
  print(f"Mengimpor {len(raw_claims)} Klaim Voucher...")
  claim_rows = []
  for r in raw_claims:
    cid = r.get("path", "").split("/")[-1]
    d = r.get("data", {})
    uid = d.get("uid")
    if uid:
      claimed_utc = decode_val(d.get("redeemed_at")) or now_utc
      claim_rows.append(
          (cid, d.get("code") or "TURATH7", uid, d.get("device_id"), claimed_utc)
      )

  c.executemany(
      """
        INSERT OR IGNORE INTO voucher_claims (id, code, user_id, device_id, claimed_at_utc)
        VALUES (?, ?, ?, ?, ?)
    """,
      claim_rows,
  )

  # 7. Notebook Catalog
  raw_nbs = parse_jsonl_gz("access_notebooks.jsonl.gz")
  print(f"Mengimpor {len(raw_nbs)} Katalog Notebook...")
  nb_rows = []
  for r in raw_nbs:
    nid = r.get("path", "").split("/")[-1]
    d = r.get("data", {})
    nb_rows.append((
        nid,
        d.get("title") or d.get("name") or nid,
        d.get("entity") or "01_FIKIH_SYAFII",
        d.get("scope") or "fiqh_syafii",
        1 if d.get("legacy") is False else 0,
        d.get("capacity") or 1000,
        d.get("occupied") or 0,
        1 if d.get("status") in ["active", "ready"] else 0,
    ))
  c.executemany(
      """
        INSERT OR REPLACE INTO notebook_catalog (
            id, title, entity, scope, is_master, max_capacity, current_viewers, is_active
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    """,
      nb_rows,
  )

  conn.commit()
  conn.close()
  print("🎉 IMPOR PRODUKSI KE openturath_prod.db SELESAI & TERTUTUP AMAN!")


if __name__ == "__main__":
  import os
  if os.environ.get("OT_ALLOW_DESTRUCTIVE_REIMPORT", "").strip() != "1":
    raise SystemExit(
        "Refusing to run destructive one-shot importer without OT_ALLOW_DESTRUCTIVE_REIMPORT=1."
    )
  run_prod_importer()
