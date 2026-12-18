import { Router } from 'express';
import { many, one, pool, query, tx } from '../db.js';
import { badRequest, conflict, forbidden, notFound } from '../lib/errors.js';
import { newId } from '../lib/ids.js';
import { orderJson, payoutText, vendorJson } from '../lib/serialize.js';
import * as v from '../lib/validate.js';
import {
  ACTIVE_STATUSES,
  assertStatus,
  bookRide,
  idx,
  lockOrder,
  saveOrder,
  setStatus,
} from '../services/orders.js';

export const vendorRoutes = Router();

const SERVICES = ['Wash & iron', 'Wash & fold', 'Iron only', 'Shoes', 'Dry clean'];
const DEFAULT_SETTINGS = {
  accepting: true,
  autoAccept: true,
  express: true,
  expressSlots: 6,
  capacityPieces: 300,
  radiusKm: 5,
  opens: '8:00 AM',
  closes: '9:00 PM',
  days: [1, 2, 3, 4, 5, 6, 7],
};
const DEFAULT_RATE_CARD = {
  'Shirt / T-shirt / pant': 40,
  Undergarment: 12,
  'Bedsheet / towel': 45,
  'Iron only': 12,
  'Shoes (pair)': 250,
};

const myVendor = (userId, db = pool) =>
  db.query('SELECT * FROM vendors WHERE user_id = $1', [userId]).then((r) => r.rows[0] ?? null);

async function liveVendor(req) {
  const ven = await myVendor(req.user.id);
  if (!ven || ven.status !== 'approved') throw forbidden('Your laundry is not live yet', 'not_approved');
  return ven;
}

function parseSettings(s = {}, base = DEFAULT_SETTINGS) {
  const out = { ...base };
  for (const k of ['accepting', 'autoAccept', 'express']) if (typeof s[k] === 'boolean') out[k] = s[k];
  if (s.expressSlots != null) out.expressSlots = v.int(s.expressSlots, 'expressSlots', { min: 0, max: 100 });
  if (s.capacityPieces != null) out.capacityPieces = v.int(s.capacityPieces, 'capacityPieces', { min: 0, max: 100000 });
  if (s.radiusKm != null) out.radiusKm = v.num(s.radiusKm, 'radiusKm', { min: 0.5, max: 50 });
  if (s.opens != null) out.opens = v.str(s.opens, 'opens', { max: 20 });
  if (s.closes != null) out.closes = v.str(s.closes, 'closes', { max: 20 });
  if (s.days != null) {
    if (!Array.isArray(s.days) || s.days.some((d) => !Number.isInteger(d) || d < 1 || d > 7)) {
      throw badRequest('days must be 1-7');
    }
    out.days = [...new Set(s.days)].sort();
  }
  return out;
}

// GET /v1/vendor/me -> VendorProfile | null
vendorRoutes.get('/me', async (req, res) => {
  const ven = await myVendor(req.user.id);
  res.json(ven ? vendorJson(ven) : null);
});

// POST /v1/vendor/application  VendorProfile -> VendorProfile (status pending)
vendorRoutes.post('/application', async (req, res) => {
  const b = req.body;
  const existing = await myVendor(req.user.id);
  if (existing?.status === 'approved') throw conflict('Your laundry is already live. Contact support to change details.');
  // Short sign-up: name, owner, address and the shop's GPS pin are required.
  // Services default to all; documents and payout details can come later.
  let services = v.strList(b.services, 'services').filter((s) => SERVICES.includes(s));
  if (services.length === 0) services = [...SERVICES];
  const docs = b.docs && typeof b.docs === 'object' ? b.docs : {};
  const doc = (k) => (typeof docs[k] === 'string' && docs[k] ? docs[k] : existing?.profile?.docs?.[k] ?? null);
  // The app gets the account number masked; keep the stored one if it comes back masked.
  let accountNumber = v.str(b.accountNumber, 'accountNumber', { required: false, max: 30 });
  if (accountNumber?.startsWith('XXXXXX')) accountNumber = existing?.profile?.accountNumber ?? null;
  if (accountNumber && !/^\d{6,20}$/.test(accountNumber)) throw badRequest('Account number is not valid');
  const ifsc = v.str(b.ifsc, 'ifsc', { required: false, max: 11 })?.toUpperCase() ?? null;
  if (ifsc && !/^[A-Z]{4}0[A-Z0-9]{6}$/.test(ifsc)) throw badRequest('IFSC is not valid');
  const upiId = v.str(b.upiId, 'upiId', { required: false, max: 60 });

  const profile = {
    ...(existing?.profile ?? {}),
    shopName: v.str(b.shopName, 'shopName', { max: 120 }),
    ownerName: v.str(b.ownerName, 'ownerName', { max: 80 }),
    address: v.str(b.address, 'address', { max: 300 }),
    services,
    docs: {
      shopPhoto: doc('shopPhoto'),
      machinesPhoto: doc('machinesPhoto'),
      ownerId: doc('ownerId'),
      licence: doc('licence'),
      gst: doc('gst'),
    },
    accountHolder: v.str(b.accountHolder, 'accountHolder', { required: false, max: 120 }),
    accountNumber,
    ifsc,
    upiId,
    rateCard: existing?.profile?.rateCard ?? DEFAULT_RATE_CARD,
    staffPhones: existing?.profile?.staffPhones ?? [],
  };
  if (b.lat == null || b.lng == null) throw badRequest("Set the shop's location on the map", 'location_needed');
  const lat = v.num(b.lat, 'lat', { min: -90, max: 90 });
  const lng = v.num(b.lng, 'lng', { min: -180, max: 180 });
  const settings = parseSettings(b.settings, existing?.settings ?? DEFAULT_SETTINGS);

  const ven = await tx(async (c) => {
    if (!req.user.name) await c.query('UPDATE users SET name = $2 WHERE id = $1', [req.user.id, profile.ownerName]);
    if (existing) {
      return (
        await c.query(
          `UPDATE vendors SET status = 'pending', profile = $2, settings = $3, lat = $4, lng = $5,
             submitted_at = now(), reject_reason = NULL, updated_at = now() WHERE id = $1 RETURNING *`,
          [existing.id, JSON.stringify(profile), JSON.stringify(settings), lat, lng],
        )
      ).rows[0];
    }
    return (
      await c.query(
        `INSERT INTO vendors (id, user_id, status, profile, settings, lat, lng, submitted_at)
         VALUES ($1, $2, 'pending', $3, $4, $5, $6, now()) RETURNING *`,
        [newId('v'), req.user.id, JSON.stringify(profile), JSON.stringify(settings), lat, lng],
      )
    ).rows[0];
  });
  res.json(vendorJson(ven));
});

// PATCH /v1/vendor/settings  VendorSettings -> VendorSettings
vendorRoutes.patch('/settings', async (req, res) => {
  const ven = await myVendor(req.user.id);
  if (!ven) throw notFound('Laundry not found');
  const settings = parseSettings(req.body, ven.settings);
  await query('UPDATE vendors SET settings = $2, updated_at = now() WHERE id = $1', [ven.id, JSON.stringify(settings)]);
  res.json(settings);
});

// GET /v1/vendor/orders -> [Order] active orders, express first, then by promise time
vendorRoutes.get('/orders', async (req, res) => {
  const ven = await liveVendor(req);
  const rows = await many(
    `SELECT * FROM orders WHERE vendor_id = $1 AND status = ANY($2::text[])
     ORDER BY (speed = 'express') DESC, promised_by ASC`,
    [ven.id, ACTIVE_STATUSES],
  );
  res.json(rows.map((o) => orderJson(o, 'vendor')));
});

/// Runs fn(client, order) on one of this laundry's orders, inside a transaction.
async function withVendorOrder(req, fn) {
  const ven = await liveVendor(req);
  return tx(async (c) => {
    const o = await lockOrder(c, req.params.id);
    if (!o || o.vendor_id !== ven.id) throw notFound('Order not found');
    await fn(c, o, ven);
    return saveOrder(c, o);
  });
}

// POST /v1/vendor/orders/:id/accept -> Order
vendorRoutes.post('/orders/:id/accept', async (req, res) => {
  const o = await withVendorOrder(req, async (c, o) => {
    assertStatus(o, ['awaitingLaundry'], 'This order is already accepted');
    await setStatus(c, o, 'riderToPickup', 'accepted');
    await bookRide(c, o, 'pickup');
  });
  res.json(orderJson(o, 'vendor'));
});

// POST /v1/vendor/orders/:id/decline { reason } — admin re-assigns it.
vendorRoutes.post('/orders/:id/decline', async (req, res) => {
  const reason = v.str(req.body.reason, 'reason', { required: false, max: 300 });
  await withVendorOrder(req, async (_c, o, ven) => {
    assertStatus(o, ['awaitingLaundry'], 'Only new orders can be declined');
    o.vendor_id = null;
    o.data.laundry = null;
    o.data.declinedBy = [...(o.data.declinedBy ?? []), { vendorId: ven.id, reason, at: new Date().toISOString() }];
    o.data.needsAttention = `declined by laundry${reason ? `: ${reason}` : ''}`;
  });
  res.json({ ok: true });
});

// POST /v1/vendor/orders/:id/receive { counts, openedPhoto, mismatchNote } -> Order
vendorRoutes.post('/orders/:id/receive', async (req, res) => {
  const counts = req.body.counts ?? {};
  const openedPhoto = v.str(req.body.openedPhoto, 'openedPhoto', { max: 500 });
  const note = v.str(req.body.mismatchNote, 'mismatchNote', { required: false, max: 1000 });
  const o = await withVendorOrder(req, async (c, o) => {
    assertStatus(o, ['riderToPickup', 'pickedUp'], 'This order is already received');
    for (const l of o.data.lines) {
      l.laundryCount = v.int(counts[l.itemId] ?? 0, `count for ${l.name}`, { min: 0, max: 1000 });
    }
    o.data.receivePhoto = openedPhoto;
    // A different count flags the order for admin; the price never changes.
    o.data.countMismatch = o.data.lines.some((l) => l.laundryCount !== l.count);
    if (note) o.data.mismatchNote = note;
    if (!o.data.timestamps.pickedUp) o.data.timestamps.pickedUp = new Date().toISOString();
    await c.query(`UPDATE deliveries SET status = 'completed', updated_at = now() WHERE order_id = $1 AND leg = 'pickup' AND status = 'booked'`, [o.id]);
    o.data.rider = null;
    await setStatus(c, o, 'receivedAtLaundry');
  });
  res.json(orderJson(o, 'vendor'));
});

// POST /v1/vendor/orders/:id/stage { stage: washing|drying|ironing } -> Order (forward only)
vendorRoutes.post('/orders/:id/stage', async (req, res) => {
  const stage = v.oneOf(req.body.stage, 'stage', ['washing', 'drying', 'ironing']);
  const o = await withVendorOrder(req, async (c, o) => {
    assertStatus(o, ['receivedAtLaundry', 'washing', 'drying', 'ironing']);
    if (idx(stage) <= idx(o.status)) throw conflict('That step is already done', 'wrong_status');
    await setStatus(c, o, stage);
  });
  res.json(orderJson(o, 'vendor'));
});

// POST /v1/vendor/orders/:id/flags { type, item, photo } -> Order
vendorRoutes.post('/orders/:id/flags', async (req, res) => {
  const flag = {
    type: v.str(req.body.type, 'type', { max: 60 }),
    item: v.str(req.body.item, 'item', { max: 120 }),
    photo: v.str(req.body.photo, 'photo', { required: false, max: 500 }),
    at: new Date().toISOString(),
  };
  const o = await withVendorOrder(req, async (_c, o) => {
    assertStatus(o, ['receivedAtLaundry', 'washing', 'drying', 'ironing', 'packed']);
    o.data.flags = [...(o.data.flags ?? []), flag];
  });
  res.json(orderJson(o, 'vendor'));
});

// POST /v1/vendor/orders/:id/pack { packedCount, packingPhoto } -> Order; books the return ride
vendorRoutes.post('/orders/:id/pack', async (req, res) => {
  const packedCount = v.int(req.body.packedCount, 'packedCount', { min: 0, max: 100000 });
  const packingPhoto = v.str(req.body.packingPhoto, 'packingPhoto', { max: 500 });
  const o = await withVendorOrder(req, async (c, o) => {
    assertStatus(o, ['receivedAtLaundry', 'washing', 'drying', 'ironing'], 'This order is already packed');
    const received = o.data.lines.reduce((s, l) => s + (l.laundryCount ?? l.count), 0);
    if (packedCount !== received) throw badRequest(`Packed count must equal the ${received} received.`, 'count_mismatch');
    o.data.packedCount = packedCount;
    o.data.packingPhoto = packingPhoto;
    await setStatus(c, o, 'packed');
    await bookRide(c, o, 'return');
  });
  res.json(orderJson(o, 'vendor'));
});

const DAY = 86_400_000;
const MONTHS = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
const titleCase = (m) => m[0] + m.slice(1).toLowerCase();

// GET /v1/vendor/earnings?week=0 -> WeeklyEarnings (Mon–Sun, by delivery time)
vendorRoutes.get('/earnings', async (req, res) => {
  const ven = await liveVendor(req);
  const offset = v.int(Number(req.query.week ?? 0), 'week', { min: -104, max: 0 });
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const monday = new Date(today.getTime() - ((today.getDay() + 6) % 7) * DAY + offset * 7 * DAY);
  const nextMonday = new Date(monday.getTime() + 7 * DAY);
  const sunday = new Date(nextMonday.getTime() - DAY);

  const rows = await many(
    `SELECT data FROM orders WHERE vendor_id = $1 AND status = 'delivered'
     AND (data->'timestamps'->>'delivered')::timestamptz >= $2
     AND (data->'timestamps'->>'delivered')::timestamptz < $3`,
    [ven.id, monday, nextMonday],
  );

  const daily = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'].map((day) => ({ day, amount: 0 }));
  const perItem = new Map();
  let total = 0;
  let pieces = 0;
  for (const { data } of rows) {
    const amt = data.vendorPayout ?? 0;
    total += amt;
    const d = new Date(data.timestamps.delivered);
    daily[(d.getDay() + 6) % 7].amount += amt;
    for (const l of data.lines) {
      pieces += l.count;
      const cur = perItem.get(l.name) ?? { n: 0, amount: 0, unit: l.itemId === 'shoes' ? ' pairs' : '' };
      cur.n += l.count;
      cur.amount += l.rate * l.count;
      perItem.set(l.name, cur);
    }
  }

  const range =
    monday.getMonth() === sunday.getMonth()
      ? `${monday.getDate()}–${sunday.getDate()} ${MONTHS[sunday.getMonth()]}`
      : `${monday.getDate()} ${MONTHS[monday.getMonth()]}–${sunday.getDate()} ${MONTHS[sunday.getMonth()]}`;
  const weekLabel = offset === 0 ? `THIS WEEK · ${range}` : offset === -1 ? `LAST WEEK · ${range}` : `WEEK OF ${range}`;
  const payDay = offset === 0 ? nextMonday : null;

  res.json({
    weekLabel,
    total,
    orders: rows.length,
    pieces,
    nextPayout: payDay
      ? `Mon ${payDay.getDate()} ${titleCase(MONTHS[payDay.getMonth()])}`
      : 'Paid',
    daily,
    lines: [...perItem].map(([name, x]) => ({ label: `${name} · ${x.n}${x.unit}`, amount: x.amount })),
    payoutTo: payoutText(ven.profile),
  });
});

// POST /v1/vendor/staff { phone } -> [phones]
vendorRoutes.post('/staff', async (req, res) => {
  const ven = await liveVendor(req);
  const phone = v.phone(req.body.phone);
  const staff = [...new Set([...(ven.profile.staffPhones ?? []), phone])].slice(0, 20);
  await query(
    `UPDATE vendors SET profile = jsonb_set(profile, '{staffPhones}', $2::jsonb), updated_at = now() WHERE id = $1`,
    [ven.id, JSON.stringify(staff)],
  );
  res.json(staff);
});
