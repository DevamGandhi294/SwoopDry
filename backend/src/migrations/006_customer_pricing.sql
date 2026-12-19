-- Customer price = laundry rate (highest or average of approved laundries) + Swoopdry margin.
-- catalog_items.rate is now the BASE laundry rate (used when a laundry hasn't set its own).
ALTER TABLE catalog_items ADD COLUMN margin_type TEXT CHECK (margin_type IN ('pct', 'flat'));
ALTER TABLE catalog_items ADD COLUMN margin_value NUMERIC(10, 2);
-- Admin override: this exact customer price, ignoring laundry rates and margin.
ALTER TABLE catalog_items ADD COLUMN fixed_price INTEGER CHECK (fixed_price >= 0);
