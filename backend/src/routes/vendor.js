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
  usageToday,
  vendorRateMap,
} from '../services/orders.js';
import { getBaseCatalog, getCatalog } from '../settings.js';
import {
  capacityToday,
  closedForToday,
  normalizeSettings,
  openNow,
  todayHours,
  validHours,
  ymd,
} from '../lib/vendorHours.js';

export const vendorRoutes = Router();

const SERVICES = ['Wash & iron', 'Wash & fold', 'Iron only', 'Shoes', 'Dry clean'];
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

/// Settings the laundry edits. punchedIn and todayCapacity have their own endpoints and are kept as they are.
function parseSettings(s = {}, base = {}) {
  const out = normalizeSettings(base);
  for (const k of ['autoAccept', 'express']) if (typeof s[k] === 'boolean') out[k] = s[k];
  if (s.expressSlots != null) out.expressSlots = v.int(s.expressSlots, 'expressSlots', { min: 0, max: 500 });
  if (s.capacityPieces != null) out.capacityPieces = v.int(s.capacityPieces, 'capacityPieces', { min: 0, max: 100000 });
  if (s.radiusKm != null) out.radiusKm = v.num(s.radiusKm, 'radiusKm', { min: 0.5, max: 50 });
  if (s.hours != null) {
    if (!validHours(s.hours)) throw badRequest('Opening hours are not valid (use HH:MM, open before close)', 'bad_hours');
    out.hours = { ...out.hours, ...s.hours };
  }
  return out;
}

// GET /v1/vendor/me -> VendorProfile | null
vendorRoutes.get('/me', async (req, res) => {
  const ven = await myVendor(req.user.id);
  res.json(ven ? vendorJson(ven) : null);
});

/// Validates the shop details sent at sign-up or edit. Short sign-up: name,
/// owner, address and the shop's GPS pin are required; services default to
/// all; documents and payout details are optional and only checked when sent.
function parseProfile(b, existing) {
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
  return { profile, lat, lng };
}

// POST /v1/vendor/application  VendorProfile -> VendorProfile (status pending)
vendorRoutes.post('/application', async (req, res) => {
  const b = req.body;
  const existing = await myVendor(req.user.id);
  if (existing?.status === 'approved') throw conflict('Your laundry is already live. Contact support to change details.');
  const { profile, lat, lng } = parseProfile(b, existing);
  const settings = parseSettings({ ...(b.settings ?? {}), hours: b.hours ?? b.settings?.hours }, existing?.settings);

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

// PATCH /v1/vendor/me  any of: shopName, ownerName, address, lat, lng, services, docs,
// accountHolder, accountNumber, ifsc, upiId -> VendorProfile. The phone number never changes
// (it's the account) and an approved laundry stays approved.
vendorRoutes.patch('/me', async (req, res) => {
  const ven = await myVendor(req.user.id);
  if (!ven || ven.status === 'deleted') throw notFound('Laundry not found');
  const p = ven.profile;
  const current = {
    shopName: p.shopName, ownerName: p.ownerName, address: p.address, services: p.services,
    lat: ven.lat, lng: ven.lng, accountHolder: p.accountHolder, accountNumber: p.accountNumber,
    ifsc: p.ifsc, upiId: p.upiId,
  };
  const body = { ...(req.body ?? {}) };
  delete body.phone;
  const { profile, lat, lng } = parseProfile({ ...current, ...body }, ven);
  const r = await one(
    `UPDATE vendors SET profile = $2, lat = $3, lng = $4, updated_at = now() WHERE id = $1 RETURNING *`,
    [ven.id, JSON.stringify(profile), lat, lng],
  );
  res.json(vendorJson(r));
});

// PATCH /v1/vendor/settings  VendorSettings -> VendorSettings
vendorRoutes.patch('/settings', async (req, res) => {
  const ven = await myVendor(req.user.id);
  if (!ven) throw notFound('Laundry not found');
  const settings = parseSettings(req.body ?? {}, ven.settings);
  await query('UPDATE vendors SET settings = $2, updated_at = now() WHERE id = $1', [ven.id, JSON.stringify(settings)]);
  res.json(settings);
});

// GET /v1/vendor/orders -> [Order] active orders, express first, then by promise time
// GET /v1/vendor/orders?scope=history -> delivered and cancelled orders, newest first
vendorRoutes.get('/orders', async (req, res) => {
  const ven = await liveVendor(req);
  if (req.query.scope === 'history') {
    const rows = await many(
      `SELECT * FROM orders WHERE vendor_id = $1 AND status IN ('delivered', 'cancelled')
       ORDER BY updated_at DESC LIMIT 200`,
      [ven.id],
    );
    return res.json(rows.map((o) => orderJson(o, 'vendor')));
  }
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

// POST /v1/vendor/orders/:id/accept { readyBy? } -> Order
// readyBy (ISO time, Standard only) becomes the order's promised time. Express keeps its fixed promise.
vendorRoutes.post('/orders/:id/accept', async (req, res) => {
  const readyBy = req.body?.readyBy ? new Date(req.body.readyBy) : null;
  if (readyBy && (Number.isNaN(readyBy.getTime()) || readyBy <= new Date())) {
    throw badRequest('Ready-by time must be in the future', 'bad_ready_by');
  }
  const o = await withVendorOrder(req, async (c, o) => {
    assertStatus(o, ['awaitingLaundry'], 'This order is already accepted');
    if (readyBy && o.speed === 'standard') {
      o.data.readyBy = readyBy.toISOString();
      o.promised_by = readyBy;
      await c.query('UPDATE orders SET promised_by = $2 WHERE id = $1', [o.id, readyBy]);
    }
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

// --------------------------------------------------------------- round 3

const VENDOR_TICKET_TYPES = ['Clothes missing', 'Customer issue', 'Delivery problem', 'Other'];

// POST /v1/vendor/orders/:id/tickets { type, description, photos }
vendorRoutes.post('/orders/:id/tickets', async (req, res) => {
  const type = v.oneOf(req.body?.type, 'type', VENDOR_TICKET_TYPES);
  const description = v.str(req.body?.description, 'description', { required: false, max: 2000 });
  const photos = v.strList(req.body?.photos, 'photos', { max: 6 });
  await withVendorOrder(req, async (c, o) => {
    await c.query(
      `INSERT INTO tickets (order_id, user_id, type, items, photos, description, source)
       VALUES ($1, $2, $3, '[]', $4, $5, 'vendor')`,
      [o.id, req.user.id, type, JSON.stringify(photos), description],
    );
    o.data.vendorIssue = true;
    o.data.needsAttention = `laundry reported: ${type}`;
  });
  res.json({ ok: true });
});

/// Saves settings and returns them.
async function saveSettings(ven, settings) {
  await query('UPDATE vendors SET settings = $2, updated_at = now() WHERE id = $1', [ven.id, JSON.stringify(settings)]);
  return settings;
}

// PUT /v1/vendor/punch { punchedIn } -> VendorSettings. Auto punch-out happens at closing time.
vendorRoutes.put('/punch', async (req, res) => {
  const ven = await liveVendor(req);
  if (typeof req.body?.punchedIn !== 'boolean') throw badRequest('punchedIn must be true or false');
  const s = normalizeSettings(ven.settings);
  if (req.body.punchedIn && closedForToday(s)) {
    throw conflict('Your shop is closed for today. Check your opening hours.', 'closed_today');
  }
  res.json(await saveSettings(ven, { ...s, punchedIn: req.body.punchedIn }));
});

// PUT /v1/vendor/capacity/today { pieces } -> VendorSettings
vendorRoutes.put('/capacity/today', async (req, res) => {
  const ven = await liveVendor(req);
  const pieces = v.int(req.body?.pieces, 'pieces', { min: 0, max: 100000 });
  const s = normalizeSettings(ven.settings);
  res.json(await saveSettings(ven, { ...s, todayCapacity: { date: ymd(new Date()), pieces } }));
});

// GET /v1/vendor/rates -> [{ itemId, name, group, unit, rate }]  The laundry's own rates (payouts). Never shown to customers.
async function ratesFor(vendorId) {
  const [catalog, mine] = await Promise.all([getBaseCatalog(), vendorRateMap(vendorId)]);
  return catalog.map((it) => ({ itemId: it.id, name: it.name, group: it.group, unit: it.unit, rate: mine[it.id] ?? it.rate }));
}

vendorRoutes.get('/rates', async (req, res) => {
  const ven = await myVendor(req.user.id);
  if (!ven) throw notFound('Laundry not found');
  res.json(await ratesFor(ven.id));
});

// PUT /v1/vendor/rates [{ itemId, rate }] -> [{ itemId, name, rate }]
vendorRoutes.put('/rates', async (req, res) => {
  const ven = await myVendor(req.user.id);
  if (!ven) throw notFound('Laundry not found');
  if (!Array.isArray(req.body)) throw badRequest('Send a list of { itemId, rate }');
  const ids = new Set((await getCatalog()).map((c) => c.id));
  const rows = req.body.map((r) => {
    if (!ids.has(r?.itemId)) throw badRequest(`Unknown item ${r?.itemId}`);
    return [r.itemId, v.int(r.rate, `rate for ${r.itemId}`, { min: 0, max: 100000 })];
  });
  await tx(async (c) => {
    for (const [itemId, rate] of rows) {
      await c.query(
        `INSERT INTO vendor_rates (vendor_id, item_id, rate) VALUES ($1, $2, $3)
         ON CONFLICT (vendor_id, item_id) DO UPDATE SET rate = $3, updated_at = now()`,
        [ven.id, itemId, rate],
      );
    }
  });
  res.json(await ratesFor(ven.id));
});

// GET /v1/vendor/stats
// "Completed" = packed and handed back (packed, out for delivery or delivered).
vendorRoutes.get('/stats', async (req, res) => {
  const ven = await liveVendor(req);
  const s = normalizeSettings(ven.settings);
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const monday = new Date(today.getTime() - ((today.getDay() + 6) % 7) * 86_400_000);
  const done = await one(
    `SELECT count(*) FILTER (WHERE packed >= $2)::int AS today,
            count(*) FILTER (WHERE packed >= $3)::int AS week,
            count(*)::int AS total
     FROM (SELECT (data->'timestamps'->>'packed')::timestamptz AS packed FROM orders
           WHERE vendor_id = $1 AND status IN ('packed', 'outForDelivery', 'delivered')) x`,
    [ven.id, today, monday],
  );
  const use = await usageToday(ven.id);
  const h = todayHours(s, now);
  res.json({
    completedToday: done.today,
    completedWeek: done.week,
    completedTotal: done.total,
    piecesToday: use.pieces,
    todayCapacity: capacityToday(s, now),
    expressToday: use.express,
    expressLimit: s.expressSlots,
    punchedIn: s.punchedIn && !closedForToday(s, now),
    openNow: openNow(s, now),
    opensAt: h?.open ?? null,
    closesAt: h?.close ?? null,
  });
});
