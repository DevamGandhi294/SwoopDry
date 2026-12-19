import crypto from 'node:crypto';
import { many, pool } from '../db.js';
import { badRequest, conflict } from '../lib/errors.js';
import { distanceKm, round1 } from '../lib/geo.js';
import { newId } from '../lib/ids.js';
import { areaOf } from '../lib/serialize.js';
import { financialYear } from '../lib/slots.js';
import { capacityToday, closedForToday, normalizeSettings, openNow } from '../lib/vendorHours.js';
import { providers } from '../providers/index.js';
import { notify } from '../providers/notify.js';

/// Same order as the app's OrderStatus enum.
export const STATUSES = [
  'awaitingLaundry',
  'riderToPickup',
  'pickedUp',
  'receivedAtLaundry',
  'washing',
  'drying',
  'ironing',
  'packed',
  'outForDelivery',
  'delivered',
  'cancelled',
];
/// Backend-only states, never returned to the app.
export const HIDDEN_STATUSES = ['awaitingPayment', 'paymentFailed'];
export const ACTIVE_STATUSES = STATUSES.filter((s) => s !== 'delivered' && s !== 'cancelled');
export const idx = (s) => STATUSES.indexOf(s);

/// Paid orders so far (drives the intro delivery-fee rule).
export async function ordersPlaced(userId, db = pool) {
  const r = await db.query(
    `SELECT count(*)::int AS n FROM orders
     WHERE customer_id = $1 AND status <> ALL($2::text[])`,
    [userId, [...HIDDEN_STATUSES, 'cancelled']],
  );
  return r.rows[0].n;
}

export async function lockOrder(client, id) {
  const r = await client.query('SELECT * FROM orders WHERE id = $1 FOR UPDATE', [id]);
  return r.rows[0] ?? null;
}

export async function saveOrder(client, o) {
  await client.query(
    `UPDATE orders SET status = $2, vendor_id = $3, data = $4, updated_at = now() WHERE id = $1`,
    [o.id, o.status, o.vendor_id, JSON.stringify(o.data)],
  );
  return o;
}

/// Moves the order to [status] and stamps the time. Delivered orders get an invoice number.
export async function setStatus(client, o, status, ...extraStamps) {
  o.status = status;
  const now = new Date().toISOString();
  o.data.timestamps = { ...(o.data.timestamps ?? {}), [status]: now };
  for (const k of extraStamps) o.data.timestamps[k] = now;
  if (status === 'delivered' && !o.data.invoiceNo) {
    const { rows } = await client.query("SELECT nextval('invoice_seq')::int AS n");
    o.data.invoiceNo = `SWD/${financialYear(new Date())}/${String(rows[0].n).padStart(5, '0')}`;
  }
  return o;
}

export function newPickupCode() {
  return String(1000 + crypto.randomInt(9000));
}

/// Pieces and Express orders a laundry has taken today (paid, not cancelled).
export async function usageToday(vendorId, db = pool) {
  const r = await db.query(
    `SELECT COALESCE(sum((data->'bill'->>'pieces')::int), 0)::int AS pieces,
            count(*) FILTER (WHERE speed = 'express')::int AS express
     FROM orders WHERE vendor_id = $1 AND status <> ALL($2::text[])
       AND (created_at AT TIME ZONE 'Asia/Kolkata')::date = (now() AT TIME ZONE 'Asia/Kolkata')::date`,
    [vendorId, [...HIDDEN_STATUSES, 'cancelled']],
  );
  return r.rows[0];
}

/// Laundries that can take an order right now, nearest first: approved,
/// punched in, inside today's hours, under today's piece capacity and (for
/// Express) under the daily Express limit. Capacity is never shown to customers.
export async function candidateVendors(lat, lng, { express = false, pieces = 0 } = {}) {
  const rows = await many(`SELECT v.*, u.phone FROM vendors v JOIN users u ON u.id = v.user_id
                           WHERE v.status = 'approved'`);
  const now = new Date();
  const out = [];
  for (const row of rows) {
    const s = normalizeSettings(row.settings);
    if (!s.punchedIn || !openNow(s, now)) continue;
    if (express && !s.express) continue;
    const use = await usageToday(row.id);
    if (use.pieces + pieces > capacityToday(s, now)) continue;
    if (express && use.express >= s.expressSlots) continue;
    out.push({ ...row, settings: s, distanceKm: row.lat != null ? distanceKm(lat, lng, row.lat, row.lng) : 999 });
  }
  return out.sort((a, b) => a.distanceKm - b.distanceKm);
}

/// Punches out every laundry whose closing time has passed. Runs every minute.
export async function autoPunchOut() {
  const rows = await many(`SELECT id, settings FROM vendors WHERE (settings->>'punchedIn')::boolean`);
  for (const r of rows) {
    if (closedForToday(normalizeSettings(r.settings))) {
      await pool.query(
        `UPDATE vendors SET settings = settings || '{"punchedIn": false}'::jsonb, updated_at = now() WHERE id = $1`,
        [r.id],
      );
      console.log(`[vendor] ${r.id} punched out at closing time`);
    }
  }
}

/// The laundry's own per-item rates (vendor_rates). Missing items use the base rate.
export async function vendorRateMap(vendorId, db = pool) {
  const r = await db.query('SELECT item_id, rate FROM vendor_rates WHERE vendor_id = $1', [vendorId]);
  return Object.fromEntries(r.rows.map((x) => [x.item_id, x.rate]));
}

export async function vendorPayoutFor(db, vendorId, lines) {
  const rates = await vendorRateMap(vendorId, db);
  const base = Object.fromEntries((await db.query('SELECT id, rate FROM catalog_items')).rows.map((r) => [r.id, r.rate]));
  return lines.reduce((s, l) => s + (rates[l.itemId] ?? base[l.itemId] ?? l.rate) * l.count, 0);
}

function vendorPlace(v) {
  return { name: v.profile.shopName, address: v.profile.address, lat: v.lat, lng: v.lng, phone: v.phone };
}

function customerPlace(o) {
  const a = o.data.address;
  return {
    name: o.data.customerName ?? 'Customer',
    address: [a.building, a.area, a.city, a.pincode].filter(Boolean).join(', '),
    lat: a.lat,
    lng: a.lng,
    phone: o.data.customerPhone,
  };
}

/// Books a Porter/Borzo ride. A failed booking never fails the request: the
/// order is flagged for the admin instead.
export async function bookRide(client, o, leg) {
  const vendor = (
    await client.query('SELECT v.*, u.phone FROM vendors v JOIN users u ON u.id = v.user_id WHERE v.id = $1', [
      o.vendor_id,
    ])
  ).rows[0];
  const from = leg === 'pickup' ? customerPlace(o) : vendorPlace(vendor);
  const to = leg === 'pickup' ? vendorPlace(vendor) : customerPlace(o);
  try {
    const b = await providers.delivery.book({ orderId: o.id, leg, from, to, speed: o.speed });
    await client.query(
      `INSERT INTO deliveries (id, order_id, leg, provider, booking_id, status, data)
       VALUES ($1,$2,$3,$4,$5,'booked',$6)`,
      [newId('dl'), o.id, leg, b.provider, b.bookingId, JSON.stringify(b)],
    );
    o.data.rider = b.rider;
    if (o.data.needsAttention?.startsWith('ride')) o.data.needsAttention = null;
  } catch (e) {
    console.error(`[delivery] ${leg} booking failed for ${o.id}:`, e.message);
    o.data.rider = null;
    o.data.needsAttention = `ride_booking_failed (${leg}): ${e.message}`;
  }
  return o;
}

/// After payment: pick the laundry, then either book the pickup ride
/// (auto-accept on) or wait for the laundry to accept.
export async function assignAndDispatch(client, o) {
  const a = o.data.address;
  const vendors = await candidateVendors(a.lat, a.lng, { express: o.speed === 'express', pieces: o.data.bill.pieces });
  const v = vendors[0];
  if (!v) {
    o.vendor_id = null;
    o.data.laundry = null;
    // No auto-cancel: alert every approved laundry and flag it for the admin to call them.
    o.data.needsAttention = 'no_laundry_available: call laundries';
    const all = (
      await client.query(`SELECT v.id, v.profile, u.phone FROM vendors v JOIN users u ON u.id = v.user_id WHERE v.status = 'approved'`)
    ).rows;
    await notify.noLaundryForOrder(o, all).catch((e) => console.error('[notify]', e.message));
    o.data.alertedLaundriesAt = new Date().toISOString();
    return setStatus(client, o, 'awaitingLaundry');
  }
  o.vendor_id = v.id;
  o.data.laundry = {
    name: v.profile.shopName,
    area: v.profile.area ?? areaOf(v.profile.address),
    distanceKm: round1(v.distanceKm),
  };
  o.data.vendorPayout = await vendorPayoutFor(client, v.id, o.data.lines);
  if (v.settings.autoAccept === false) return setStatus(client, o, 'awaitingLaundry');
  await setStatus(client, o, 'riderToPickup', 'accepted');
  return bookRide(client, o, 'pickup');
}

/// Simulates the next rider / laundry event (mock delivery and testing).
export async function advanceOrder(client, o) {
  switch (o.status) {
    case 'awaitingLaundry':
      // Acts as the laundry accepting (or the admin assigning, if none yet).
      if (!o.vendor_id) await assignAndDispatch(client, o);
      if (o.status === 'awaitingLaundry' && o.vendor_id) {
        await setStatus(client, o, 'riderToPickup', 'accepted');
        await bookRide(client, o, 'pickup');
      }
      break;
    case 'riderToPickup':
      await setStatus(client, o, 'pickedUp');
      break;
    case 'pickedUp':
      for (const l of o.data.lines) l.laundryCount ??= l.count;
      await setStatus(client, o, 'receivedAtLaundry');
      break;
    case 'receivedAtLaundry':
      await setStatus(client, o, 'washing');
      break;
    case 'washing':
      await setStatus(client, o, 'drying');
      break;
    case 'drying':
      await setStatus(client, o, 'ironing');
      break;
    case 'ironing':
      o.data.packedCount ??= o.data.lines.reduce((s, l) => s + (l.laundryCount ?? l.count), 0);
      await setStatus(client, o, 'packed');
      await bookRide(client, o, 'return');
      break;
    case 'packed':
      await setStatus(client, o, 'outForDelivery');
      break;
    case 'outForDelivery':
      await setStatus(client, o, 'delivered');
      break;
    default:
      throw conflict(`Order is ${o.status}; nothing to advance`);
  }
  return o;
}

export function assertStatus(o, allowed, message) {
  if (!allowed.includes(o.status)) throw conflict(message ?? `Not possible while the order is ${o.status}`, 'wrong_status');
}

export function validateCounts(counts, catalog) {
  if (!counts || typeof counts !== 'object' || Array.isArray(counts)) throw badRequest('counts is required');
  const ids = new Set(catalog.map((c) => c.id));
  const out = {};
  for (const [k, v] of Object.entries(counts)) {
    if (!ids.has(k)) throw badRequest(`Unknown item ${k}`);
    const n = Number(v);
    if (!Number.isInteger(n) || n < 0 || n > 500) throw badRequest(`Count for ${k} is not valid`);
    if (n > 0) out[k] = n;
  }
  return out;
}
