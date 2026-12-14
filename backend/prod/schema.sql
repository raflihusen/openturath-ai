-- ============================================================================
-- OpenTurath Self-Hosted Database Schema (SQLite 3 WAL Mode)
-- Berdasarkan Dokumen Rencana Induk Migrasi (Bab 6 & 8)
-- ============================================================================

PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

-- 1. IDENTITAS & PENGGUNA
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,                       -- Internal User ID (atau legacy Firebase UID)
    email TEXT NOT NULL UNIQUE,                -- Email pengguna (case-insensitive indexed)
    name TEXT,                                 -- Nama tampilan
    photo_url TEXT,                            -- Avatar URL
    role TEXT NOT NULL DEFAULT 'user',         -- 'user', 'vip', 'admin'
    is_vip INTEGER NOT NULL DEFAULT 0,         -- 1 jika VIP Sejati, 0 jika bukan
    plan TEXT NOT NULL DEFAULT 'trial',        -- 'trial', 'tholib_1m', 'tholib_6m', 'bahits_1y', 'all_access'
    questions_used INTEGER NOT NULL DEFAULT 0, -- Counter pemakaian pertanyaan
    subscription_expiry_utc TEXT,              -- Tanggal kedaluwarsa ISO8601 UTC (atau NULL jika trial/expired)
    access_revocation_hold INTEGER NOT NULL DEFAULT 0, -- 1 jika hold gembok aktif
    created_at_utc TEXT NOT NULL,
    updated_at_utc TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
CREATE INDEX IF NOT EXISTS idx_users_email_lower ON users(lower(email));
CREATE INDEX IF NOT EXISTS idx_users_role ON users(role);

-- Pemetaan Provider OAuth & Legacy Firebase UID
CREATE TABLE IF NOT EXISTS user_identities (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    provider TEXT NOT NULL,                    -- 'google', 'legacy_firebase', 'goakal'
    provider_subject_id TEXT NOT NULL,         -- Google 'sub' claim / legacy UID
    raw_claims JSON,
    linked_at_utc TEXT NOT NULL,
    UNIQUE(provider, provider_subject_id)
);

-- 2. PRODUK, HARGA & SCOPE
CREATE TABLE IF NOT EXISTS products (
    id TEXT PRIMARY KEY,                       -- 'fiqh_tahawwulat', 'fiqh_syafii'
    name TEXT NOT NULL,
    scope TEXT NOT NULL,                       -- 'fiqh_tahawwulat', 'fiqh_syafii'
    is_active INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS price_versions (
    id TEXT PRIMARY KEY,                       -- e.g. 'harga-v92-2026-10-14'
    product_id TEXT NOT NULL REFERENCES products(id),
    plan TEXT NOT NULL,                        -- 'tholib_1m', 'tholib_6m', 'bahits_1y'
    amount_idr INTEGER NOT NULL,               -- Nominal dalam Rupiah (Satuan Integer terkecil)
    duration_months INTEGER NOT NULL,
    is_active INTEGER NOT NULL DEFAULT 1
);

-- 3. KEUANGAN & TRANSAKSI
CREATE TABLE IF NOT EXISTS orders (
    id TEXT PRIMARY KEY,                       -- 'OT-xxxx' (Invoice Number)
    user_id TEXT REFERENCES users(id),
    customer_name TEXT NOT NULL,
    customer_email TEXT NOT NULL,
    customer_phone TEXT,
    product_id TEXT NOT NULL,
    plan TEXT NOT NULL,
    amount_idr INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending',    -- 'pending', 'paid', 'expired', 'cancelled', 'refunded'
    source TEXT NOT NULL DEFAULT 'app',        -- 'app', 'website', 'admin'
    gateway TEXT NOT NULL DEFAULT 'midtrans',
    referral_code TEXT COLLATE NOCASE,
    device_id TEXT,
    use_referral_credit INTEGER NOT NULL DEFAULT 0,
    created_at_utc TEXT NOT NULL,
    updated_at_utc TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_orders_email ON orders(customer_email);
CREATE INDEX IF NOT EXISTS idx_orders_email_lower ON orders(lower(customer_email));
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);

CREATE TABLE IF NOT EXISTS payment_transactions (
    id TEXT PRIMARY KEY,                       -- Transaction ID dari Gateway
    order_id TEXT NOT NULL REFERENCES orders(id),
    gateway TEXT NOT NULL,                     -- 'midtrans'
    payment_type TEXT,                         -- 'qris', 'bank_transfer', etc.
    gross_amount_idr INTEGER NOT NULL,
    status TEXT NOT NULL,                      -- 'settlement', 'capture', 'pending', 'deny', 'expire', 'cancel'
    signature_hash TEXT,
    raw_payload JSON,
    paid_at_utc TEXT,
    created_at_utc TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_transactions_order ON payment_transactions(order_id);

-- 4. HAK AKSES & GRANT (ISOLASI PER-MODUL)
CREATE TABLE IF NOT EXISTS access_grants (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    scope TEXT NOT NULL,                       -- 'fiqh_tahawwulat', 'fiqh_syafii'
    kind TEXT NOT NULL,                        -- 'payment', 'vip', 'voucher', 'trial', 'legacy'
    source_reference TEXT,                     -- order_id / legacy_grant_id / admin_note
    starts_at_utc TEXT NOT NULL,
    expires_at_utc TEXT,                       -- NULL jika VIP Permanen
    is_active INTEGER NOT NULL DEFAULT 1,
    created_at_utc TEXT NOT NULL,
    updated_at_utc TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_grants_user_scope ON access_grants(user_id, scope);
CREATE INDEX IF NOT EXISTS idx_grants_user_active ON access_grants(user_id, is_active);

-- 5. REGISTRY VIP PERMANEN (HUKUM SAKRAL)
CREATE TABLE IF NOT EXISTS vip_registry (
    email TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    kind TEXT NOT NULL DEFAULT 'VIP_PERMANENT',
    granted_by TEXT NOT NULL DEFAULT 'owner',
    notes TEXT,
    created_at_utc TEXT NOT NULL
);

-- 6. PROMOSI & VOUCHER
CREATE TABLE IF NOT EXISTS redeem_codes (
    code TEXT PRIMARY KEY,                     -- 'TURATH7'
    promo_family TEXT NOT NULL DEFAULT 'trial_7hari',
    duration_days INTEGER NOT NULL DEFAULT 7,
    duration_minutes INTEGER NOT NULL DEFAULT 0,
    entitlement_scope TEXT,
    max_uses INTEGER NOT NULL DEFAULT 1000,
    current_uses INTEGER NOT NULL DEFAULT 0,
    is_active INTEGER NOT NULL DEFAULT 1,
    expires_at_utc TEXT,
    bypass_device_limit INTEGER NOT NULL DEFAULT 0,
    permanent_grant INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS voucher_claims (
    id TEXT PRIMARY KEY,
    code TEXT NOT NULL REFERENCES redeem_codes(code),
    user_id TEXT NOT NULL REFERENCES users(id),
    device_id TEXT,
    claimed_at_utc TEXT NOT NULL,
    UNIQUE(code, user_id)                      -- 1 Pengguna hanya boleh klaim 1 kali per kode
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_voucher_claims_code_device
    ON voucher_claims(code, device_id)
    WHERE device_id IS NOT NULL AND device_id != '';

-- 7. NOTEBOOK LM REGISTRY & PROVISIONING
CREATE TABLE IF NOT EXISTS notebook_catalog (
    id TEXT PRIMARY KEY,                       -- UUID NotebookLM
    title TEXT NOT NULL,
    entity TEXT NOT NULL,                      -- '01_FIKIH_SYAFII', '06.1_AL_MUHAQQIQ', etc.
    scope TEXT NOT NULL,                       -- 'fiqh_syafii', 'fiqh_tahawwulat'
    is_master INTEGER NOT NULL DEFAULT 0,
    max_capacity INTEGER NOT NULL DEFAULT 1000,
    current_viewers INTEGER NOT NULL DEFAULT 0,
    is_active INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS access_memberships (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    notebook_id TEXT NOT NULL REFERENCES notebook_catalog(id),
    entity TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'reader',
    present_on_google INTEGER NOT NULL DEFAULT 0, -- 1 jika verified di Google via RPC
    synced_at_utc TEXT
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_membership_nb_email ON access_memberships(notebook_id, email);

-- 8. WORKER OUTBOX & WEBHOOK INBOX (KEANDALAN & IDEMPOTENSI)
CREATE TABLE IF NOT EXISTS webhook_inbox (
    event_key TEXT PRIMARY KEY,                -- sha256(gateway_orderId_status_code)
    gateway TEXT NOT NULL,
    order_id TEXT NOT NULL,
    status TEXT NOT NULL,
    payload JSON NOT NULL,
    processed INTEGER NOT NULL DEFAULT 0,
    created_at_utc TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS provisioning_outbox (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id),
    email TEXT NOT NULL,
    notebook_id TEXT NOT NULL REFERENCES notebook_catalog(id),
    entity TEXT NOT NULL,
    desired INTEGER NOT NULL DEFAULT 1,         -- 1 = add, 0 = remove
    attempts INTEGER NOT NULL DEFAULT 0,
    status TEXT NOT NULL DEFAULT 'pending',    -- 'pending', 'retry', 'processing', 'completed', 'failed', 'review_required', 'superseded'
    last_error TEXT,
    next_retry_at_utc TEXT,
    claimed_by TEXT,
    claimed_at_utc TEXT,
    created_at_utc TEXT NOT NULL,
    updated_at_utc TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_outbox_status ON provisioning_outbox(status);
CREATE INDEX IF NOT EXISTS idx_outbox_pending_priority
    ON provisioning_outbox(status, desired, next_retry_at_utc, created_at_utc);

-- 8b. PERSISTENT VPS SESSIONS & DIAGNOSTICS
CREATE TABLE IF NOT EXISTS user_sessions (
    token_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    email TEXT NOT NULL,
    expires_at_utc TEXT NOT NULL,
    created_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_user_sessions_user ON user_sessions(user_id);

CREATE TABLE IF NOT EXISTS diagnostic_reports (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ref TEXT NOT NULL,
    kind TEXT NOT NULL,
    platform TEXT,
    stage TEXT,
    code TEXT,
    category TEXT,
    app_version TEXT,
    build_number TEXT,
    page TEXT,
    payload_json TEXT,
    created_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_diag_kind_created ON diagnostic_reports(kind, created_at_utc);

-- 9. SISTEM REFERRAL V1 (COLLATE NOCASE + ON UPDATE CASCADE)
CREATE TABLE IF NOT EXISTS referral_codes (
    code TEXT PRIMARY KEY COLLATE NOCASE,
    owner_user_id TEXT NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    owner_email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    first_name TEXT NOT NULL,
    custom_renamed INTEGER NOT NULL DEFAULT 0,
    is_active INTEGER NOT NULL DEFAULT 1,
    max_rolling_365d INTEGER NOT NULL DEFAULT 12,
    created_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_ref_codes_owner_email ON referral_codes(owner_email COLLATE NOCASE);

CREATE TABLE IF NOT EXISTS referral_credits (
    id TEXT PRIMARY KEY,
    owner_email TEXT NOT NULL COLLATE NOCASE,
    redemption_id TEXT NOT NULL UNIQUE,
    amount_idr INTEGER NOT NULL,
    remaining_idr INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending',    -- 'pending', 'available', 'consumed', 'expired', 'revoked'
    available_at_utc TEXT NOT NULL,
    expires_at_utc TEXT NOT NULL,
    created_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_ref_credits_owner ON referral_credits(owner_email COLLATE NOCASE, status, expires_at_utc);

CREATE TABLE IF NOT EXISTS referral_redemptions (
    id TEXT PRIMARY KEY,
    code TEXT NOT NULL COLLATE NOCASE REFERENCES referral_codes(code) ON UPDATE CASCADE,
    referrer_email TEXT NOT NULL COLLATE NOCASE,
    referee_email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    referee_user_id TEXT NOT NULL,
    order_id TEXT NOT NULL UNIQUE REFERENCES orders(id),
    gateway TEXT NOT NULL,
    referee_device_id TEXT,
    referee_product_id TEXT NOT NULL,
    referee_plan TEXT NOT NULL,
    referee_amount_idr INTEGER NOT NULL,
    referee_bonus_days INTEGER NOT NULL,
    referrer_grant_id TEXT,
    referrer_scope TEXT,
    referrer_bonus_days INTEGER NOT NULL DEFAULT 0,
    referrer_credit_idr INTEGER NOT NULL DEFAULT 0,
    referrer_reward_mode TEXT NOT NULL,        -- 'direct_extend', 'credit_idr', 'capped', 'vip_noop'
    status TEXT NOT NULL DEFAULT 'pending_settlement', -- 'pending_settlement', 'credited', 'revoked'
    release_at_utc TEXT NOT NULL,
    credited_at_utc TEXT,
    created_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_ref_redemptions_referrer ON referral_redemptions(referrer_email COLLATE NOCASE, status, created_at_utc);
CREATE INDEX IF NOT EXISTS idx_ref_redemptions_release ON referral_redemptions(status, release_at_utc);
CREATE INDEX IF NOT EXISTS idx_ref_redemptions_device ON referral_redemptions(referee_device_id, created_at_utc);

CREATE TABLE IF NOT EXISTS referral_events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    code TEXT NOT NULL COLLATE NOCASE,
    event_type TEXT NOT NULL,
    created_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_ref_events_code_type ON referral_events(code COLLATE NOCASE, event_type);

CREATE TABLE IF NOT EXISTS install_referral_claims (
    id TEXT PRIMARY KEY,
    code TEXT NOT NULL COLLATE NOCASE REFERENCES referral_codes(code) ON UPDATE CASCADE,
    referrer_email TEXT NOT NULL COLLATE NOCASE,
    referee_email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    referee_user_id TEXT NOT NULL,
    referee_device_id TEXT,
    referee_bonus_days INTEGER NOT NULL DEFAULT 3,
    referrer_bonus_days INTEGER NOT NULL DEFAULT 3,
    referrer_reward_mode TEXT NOT NULL,        -- 'extended_active', 'granted_trial', 'vip_noop', 'capped'
    created_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_inst_ref_referrer ON install_referral_claims(referrer_email COLLATE NOCASE, created_at_utc);
CREATE INDEX IF NOT EXISTS idx_inst_ref_device ON install_referral_claims(referee_device_id);
CREATE UNIQUE INDEX IF NOT EXISTS uq_inst_ref_device ON install_referral_claims(referee_device_id) WHERE referee_device_id IS NOT NULL AND referee_device_id != '';

-- 10. AUDIT & LOG HISTORIS
CREATE TABLE IF NOT EXISTS audit_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    actor TEXT NOT NULL,                       -- 'system', 'midtrans_webhook', 'admin'
    action TEXT NOT NULL,
    target_id TEXT,
    details JSON,
    created_at_utc TEXT NOT NULL
);
