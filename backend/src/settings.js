import { many, one, query } from './db.js';
import { customerPrice } from './lib/customerPrice.js';

/// Defaults for values still being decided. Stored in the `settings` table on
/// first start; change them with PATCH /v1/admin/settings (no deploy needed).
export const DEFAULT_SETTINGS = {
  pricing: {
    // freeForFirstOrders | paidFirstThenFree | alwaysPaid | alwaysFree
    deliveryFeeMode: 'freeForFirstOrders',
    introOrderCount: 3,
    deliveryFee: 49, // PLACEHOLDER
    expressFee: 149,
    serviceFee: null, // null = TBD, counts as 0
    // Customer price per item = laundry rate (priceBasis of approved laundries) + margin.
    // See src/lib/customerPrice.js. Items can override the margin or set a fixed price.
    priceBasis: 'highest', // highest | average | lowest
    marginType: 'pct', // pct | flat
    marginValue: 0, // no Swoopdry margin yet (Dec 2026)
    roundTo: 1, // round customer prices up to ₹1 / ₹5 / ₹10
  },
  service: {
    expressOpenHour: 8, // 8 AM
    expressCloseHour: 19, // 7 PM
    expressPickupMinutes: 15,
    expressReturnHours: 4,
    standardReturnHours: 36, // after the end of the pickup slot
    slotHours: [8, 10, 12, 14, 18],
    slotLengthHours: 2,
    cancelFreeUntil: 'riderToPickup',
  },
  zones: {
    radiusKm: 5,
    areas: [
      { name: 'Powai', lat: 19.1176, lng: 72.906 },
      { name: 'Andheri E', lat: 19.1136, lng: 72.8697 },
      { name: 'Bandra W', lat: 19.0596, lng: 72.8295 },
      { name: 'Ghatkopar', lat: 19.079, lng: 72.908 },
    ],
  },
  serviceRates: [
    { title: 'Wash + Iron', subtitle: 'Shirts, T-shirts, pants', priceText: '₹30–50', kind: 'wash' },
    { title: 'Undergarments', subtitle: 'Wash & fold', priceText: '₹10–12', kind: 'fold' },
    { title: 'Iron only', subtitle: 'Per piece', priceText: '₹10–12', kind: 'iron' },
    { title: 'Shoe cleaning', subtitle: 'Per pair', priceText: '₹200–300', kind: 'shoe' },
  ],
};

/// Base laundry rates (Dec 2026). Customer prices are worked out from these + margin.
export const DEFAULT_CATALOG = [
  { id: 'shirt', name: 'Shirts', group: 'Wash + Iron', rate: 40 },
  { id: 'tshirt', name: 'T-shirts', group: 'Wash + Iron', rate: 35 },
  { id: 'pant', name: 'Pants & jeans', group: 'Wash + Iron', rate: 45 },
  { id: 'under', name: 'Undergarments', group: 'Wash & fold', rate: 12 },
  { id: 'sheet', name: 'Bedsheets & towels', group: 'Wash & fold', rate: 50 },
  { id: 'iron', name: 'Iron only', group: 'Other', rate: 12 },
  { id: 'shoes', name: 'Shoe cleaning (pair)', group: 'Other', rate: 250, unit: 'pair' },
];

/// Inserts default settings and catalog rows that don't exist yet. Never overwrites.
export async function ensureDefaults() {
  for (const [key, value] of Object.entries(DEFAULT_SETTINGS)) {
    await query('INSERT INTO settings (key, value) VALUES ($1, $2) ON CONFLICT (key) DO NOTHING', [
      key,
      JSON.stringify(value),
    ]);
  }
  const { n } = await one('SELECT count(*)::int AS n FROM catalog_items');
  if (n === 0) {
    let sort = 0;
    for (const it of DEFAULT_CATALOG) {
      await query(
        'INSERT INTO catalog_items (id, name, grp, rate, unit, sort) VALUES ($1,$2,$3,$4,$5,$6)',
        [it.id, it.name, it.group, it.rate, it.unit ?? 'piece', sort++],
      );
    }
  }
}

export async function getSetting(key) {
  const row = await one('SELECT value FROM settings WHERE key = $1', [key]);
  const def = DEFAULT_SETTINGS[key];
  if (!row) return def;
  if (Array.isArray(def) || typeof def !== 'object') return row.value;
  return { ...def, ...row.value };
}

export async function getAllSettings() {
  const out = {};
  for (const key of Object.keys(DEFAULT_SETTINGS)) out[key] = await getSetting(key);
  return out;
}

export async function patchSetting(key, patch) {
  const cur = await getSetting(key);
  const next = Array.isArray(cur) || Array.isArray(patch) ? patch : { ...cur, ...patch };
  await query(
    `INSERT INTO settings (key, value, updated_at) VALUES ($1, $2, now())
     ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now()`,
    [key, JSON.stringify(next)],
  );
  return next;
}

/// Items with their BASE laundry rate (what a laundry is paid if it hasn't set its own).
export async function getBaseCatalog({ includeInactive = false } = {}) {
  const rows = await many(
    `SELECT id, name, grp, rate, unit, sort, active, margin_type, margin_value, fixed_price FROM catalog_items
     ${includeInactive ? '' : 'WHERE active'} ORDER BY sort, id`,
  );
  return rows.map((r) => ({
    id: r.id,
    name: r.name,
    group: r.grp,
    rate: r.rate,
    unit: r.unit,
    sort: r.sort,
    active: r.active,
    marginType: r.margin_type,
    marginValue: r.margin_value == null ? null : Number(r.margin_value),
    fixedPrice: r.fixed_price,
  }));
}

/// Each approved laundry's rate per item (its own, else the base rate): { itemId: [rates] }
async function laundryRates(items) {
  const vendors = await many(`SELECT id FROM vendors WHERE status = 'approved'`);
  const own = await many(
    `SELECT r.vendor_id, r.item_id, r.rate FROM vendor_rates r JOIN vendors v ON v.id = r.vendor_id WHERE v.status = 'approved'`,
  );
  const byVendor = new Map(vendors.map((v) => [v.id, {}]));
  for (const r of own) byVendor.get(r.vendor_id)[r.item_id] = r.rate;
  const out = {};
  for (const it of items) out[it.id] = [...byVendor.values()].map((m) => m[it.id] ?? it.rate);
  return out;
}

/// Admin view: base rate, margin, laundry rates and the resulting customer price.
export async function getAdminCatalog() {
  const [items, pricing] = await Promise.all([getBaseCatalog({ includeInactive: true }), getSetting('pricing')]);
  const rates = await laundryRates(items);
  return items.map((it) => ({ ...it, ...pricingInfo(customerPrice(it, rates[it.id], pricing)) }));
}

function pricingInfo(p) {
  return {
    customerPrice: p.price,
    computedPrice: p.computed,
    laundryRate: p.laundryRate,
    minLaundryRate: p.minRate,
    maxLaundryRate: p.maxRate,
    laundries: p.laundries,
  };
}

/// What customers see and pay: { id, name, group, rate (customer price), unit }.
export async function getCatalog() {
  const [items, pricing] = await Promise.all([getBaseCatalog(), getSetting('pricing')]);
  const rates = await laundryRates(items);
  return items.map((it) => ({
    id: it.id,
    name: it.name,
    group: it.group,
    rate: customerPrice(it, rates[it.id], pricing).price,
    unit: it.unit,
  }));
}
