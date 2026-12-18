import crypto from 'node:crypto';
import { many, one, pool } from '../db.js';
import { badRequest, conflict } from '../lib/errors.js';
import { distanceKm, round1 } from '../lib/geo.js';
import { newId } from '../lib/ids.js';
import { areaOf } from '../lib/serialize.js';
import { financialYear } from '../lib/slots.js';
import { providers } from '../providers/index.js';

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

/// Approved, accepting laundries, nearest first.
export async function candidateVendors(lat, lng, { express = false } = {}) {
  const rows = await many(`SELECT v.*, u.phone FROM vendors v JOIN users u ON u.id = v.user_id
                           WHERE v.status = 'approved'`);
  return rows
    .filter((v) => v.settings?.accepting !== false)
    .filter((v) => !express || v.settings?.express !== false)
    .map((v) => ({ ...v, distanceKm: v.lat != null ? distanceKm(lat, lng, v.lat, v.lng) : 999 }))
    .sort((a, b) => a.distanceKm - b.distanceKm);
}

/// Express is open when a laundry takes express orders and has a free express slot.
export async function expressCapacityLeft(vendor) {
  const { n } = await one(
    `SELECT count(*)::int AS n FROM orders WHERE vendor_id = $1 AND speed = 'express'
     AND status = ANY($2::text[])`,
    [vendor.id, ACTIVE_STATUSES],
  );
  return (vendor.settings?.expressSlots ?? 6) - n;
}

function vendorPayout(lines) {
  return lines.reduce((s, l) => s + l.rate * l.count, 0);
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
  const vendors = await candidateVendors(a.lat, a.lng, { express: o.speed === 'express' });
  const v = vendors[0];
  if (!v) {
    o.vendor_id = null;
    o.data.laundry = null;
    o.data.needsAttention = 'no_laundry_available';
    return setStatus(client, o, 'awaitingLaundry');
  }
  o.vendor_id = v.id;
  o.data.laundry = {
    name: v.profile.shopName,
    area: v.profile.area ?? areaOf(v.profile.address),
    distanceKm: round1(v.distanceKm),
  };
  o.data.vendorPayout = vendorPayout(o.data.lines);
  if (v.settings?.autoAccept === false) return setStatus(client, o, 'awaitingLaundry');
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
