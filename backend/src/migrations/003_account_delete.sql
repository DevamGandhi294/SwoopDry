-- Account deletion (Play Store rule): users are anonymised, orders kept for accounts/tax.
ALTER TABLE users ADD COLUMN deleted_at TIMESTAMPTZ;
ALTER TABLE vendors DROP CONSTRAINT vendors_status_check;
ALTER TABLE vendors ADD CONSTRAINT vendors_status_check
  CHECK (status IN ('draft', 'pending', 'approved', 'rejected', 'deleted'));
