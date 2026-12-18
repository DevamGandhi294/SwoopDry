-- Swoopdry schema v1. Order details that only the app reads (lines, bill,
-- photos, timeline...) live in orders.data (JSONB) so the app contract can
-- grow without a migration; anything we filter or sort on is a real column.

CREATE TABLE users (
  id               TEXT PRIMARY KEY,
  phone            TEXT NOT NULL UNIQUE,
  role             TEXT CHECK (role IN ('customer', 'laundry')),
  name             TEXT,
  email            TEXT,
  referral_code    TEXT,
  my_referral_code TEXT UNIQUE,
  wallet_balance   INTEGER NOT NULL DEFAULT 0,
  whatsapp_updates BOOLEAN NOT NULL DEFAULT TRUE,
  push_updates     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE sessions (
  token_hash  TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at  TIMESTAMPTZ NOT NULL
);
CREATE INDEX sessions_user_idx ON sessions(user_id);

-- One row per code sent. Rate limit: 3 per phone per 10 minutes.
CREATE TABLE otp_codes (
  id          BIGSERIAL PRIMARY KEY,
  phone       TEXT NOT NULL,
  code_hash   TEXT NOT NULL,
  channel     TEXT NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at  TIMESTAMPTZ NOT NULL,
  used_at     TIMESTAMPTZ
);
CREATE INDEX otp_codes_phone_idx ON otp_codes(phone, created_at DESC);

-- 5 wrong codes locks the number for 15 minutes.
CREATE TABLE otp_state (
  phone        TEXT PRIMARY KEY,
  wrong_tries  INTEGER NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ
);

CREATE TABLE addresses (
  id          TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  data        JSONB NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX addresses_user_idx ON addresses(user_id, updated_at DESC);

CREATE TABLE vendors (
  id            TEXT PRIMARY KEY,
  user_id       TEXT NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  status        TEXT NOT NULL CHECK (status IN ('draft', 'pending', 'approved', 'rejected')),
  profile       JSONB NOT NULL,
  settings      JSONB NOT NULL,
  lat           DOUBLE PRECISION,
  lng           DOUBLE PRECISION,
  submitted_at  TIMESTAMPTZ,
  approved_at   TIMESTAMPTZ,
  reject_reason TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Per-piece price list shown to customers.
CREATE TABLE catalog_items (
  id      TEXT PRIMARY KEY,
  name    TEXT NOT NULL,
  grp     TEXT NOT NULL,
  rate    INTEGER NOT NULL CHECK (rate >= 0),
  unit    TEXT NOT NULL DEFAULT 'piece',
  sort    INTEGER NOT NULL DEFAULT 0,
  active  BOOLEAN NOT NULL DEFAULT TRUE
);

-- Business values the founders still change (fees, zones, hours). key -> JSON.
CREATE TABLE settings (
  key         TEXT PRIMARY KEY,
  value       JSONB NOT NULL,
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE SEQUENCE order_seq START 24831;
CREATE SEQUENCE invoice_seq START 1;

CREATE TABLE orders (
  id            TEXT PRIMARY KEY,
  customer_id   TEXT NOT NULL REFERENCES users(id),
  vendor_id     TEXT REFERENCES vendors(id),
  -- awaitingPayment and paymentFailed are backend-only; the app never sees them.
  status        TEXT NOT NULL,
  speed         TEXT NOT NULL CHECK (speed IN ('express', 'standard')),
  total         INTEGER NOT NULL,
  promised_by   TIMESTAMPTZ NOT NULL,
  data          JSONB NOT NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX orders_customer_idx ON orders(customer_id, created_at DESC);
CREATE INDEX orders_vendor_idx ON orders(vendor_id, status);
CREATE INDEX orders_status_idx ON orders(status);

CREATE TABLE payments (
  id                TEXT PRIMARY KEY,
  order_id          TEXT NOT NULL REFERENCES orders(id),
  provider          TEXT NOT NULL,
  gateway_order_id  TEXT NOT NULL,
  gateway_payment_id TEXT,
  amount            INTEGER NOT NULL,
  method            TEXT,
  status            TEXT NOT NULL,
  error             TEXT,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX payments_order_idx ON payments(order_id);

-- Porter / Borzo rides, two per order (pickup and return).
CREATE TABLE deliveries (
  id           TEXT PRIMARY KEY,
  order_id     TEXT NOT NULL REFERENCES orders(id),
  leg          TEXT NOT NULL CHECK (leg IN ('pickup', 'return')),
  provider     TEXT NOT NULL,
  booking_id   TEXT,
  status       TEXT NOT NULL,
  data         JSONB NOT NULL DEFAULT '{}',
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX deliveries_order_idx ON deliveries(order_id);

CREATE TABLE tickets (
  id           BIGSERIAL PRIMARY KEY,
  order_id     TEXT NOT NULL REFERENCES orders(id),
  user_id      TEXT NOT NULL REFERENCES users(id),
  type         TEXT NOT NULL,
  items        JSONB NOT NULL DEFAULT '[]',
  photos       JSONB NOT NULL DEFAULT '[]',
  description  TEXT,
  status       TEXT NOT NULL DEFAULT 'open',
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE waitlist (
  id          BIGSERIAL PRIMARY KEY,
  user_id     TEXT REFERENCES users(id) ON DELETE SET NULL,
  name        TEXT NOT NULL,
  lat         DOUBLE PRECISION NOT NULL,
  lng         DOUBLE PRECISION NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE uploads (
  id          TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id),
  purpose     TEXT NOT NULL,
  file_name   TEXT NOT NULL,
  mime        TEXT NOT NULL,
  bytes       INTEGER NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
