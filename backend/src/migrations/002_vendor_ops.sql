-- Vendor round 3: private per-laundry rates (used for payouts, never shown to
-- customers) and tickets raised by laundries.

CREATE TABLE vendor_rates (
  vendor_id  TEXT NOT NULL REFERENCES vendors(id) ON DELETE CASCADE,
  item_id    TEXT NOT NULL,
  rate       INTEGER NOT NULL CHECK (rate >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (vendor_id, item_id)
);

ALTER TABLE tickets ADD COLUMN source TEXT NOT NULL DEFAULT 'customer'
  CHECK (source IN ('customer', 'vendor'));
