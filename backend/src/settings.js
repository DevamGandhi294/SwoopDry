import { many, one, query } from './db.js';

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

/// Laundry's own sample rates (Dec 2026). No Swoopdry margin yet.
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

export async function getCatalog({ includeInactive = false } = {}) {
  const rows = await many(
    `SELECT id, name, grp, rate, unit, sort, active FROM catalog_items
     ${includeInactive ? '' : 'WHERE active'} ORDER BY sort, id`,
  );
  return rows.map((r) => ({
    id: r.id,
    name: r.name,
    group: r.grp,
    rate: r.rate,
    unit: r.unit,
    ...(includeInactive ? { sort: r.sort, active: r.active } : {}),
  }));
}
