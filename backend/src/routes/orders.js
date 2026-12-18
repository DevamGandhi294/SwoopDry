import { Router } from 'express';
import { many, one, pool, query, tx } from '../db.js';
import { ApiError, badRequest, conflict, notFound } from '../lib/errors.js';
import { checkZone } from '../lib/geo.js';
import { newId } from '../lib/ids.js';
import { computeBill } from '../lib/pricing.js';
import { orderJson } from '../lib/serialize.js';
import * as v from '../lib/validate.js';
import { providers } from '../providers/index.js';
import {
  HIDDEN_STATUSES,
  assertStatus,
  assignAndDispatch,
  lockOrder,
  newPickupCode,
  ordersPlaced,
  saveOrder,
  setStatus,
  validateCounts,
} from '../services/orders.js';
import { getCatalog, getSetting } from '../settings.js';
import { serviceStatus } from './catalog.js';

export const orderRoutes = Router();

async function myOrder(client, req, id, { lock = false } = {}) {
  const o = lock
    ? await lockOrder(client, id)
    : (await client.query('SELECT * FROM orders WHERE id = $1', [id])).rows[0];
  if (!o || o.customer_id !== req.user.id || HIDDEN_STATUSES.includes(o.status)) throw notFound('Order not found');
  return o;
}

// POST /v1/orders  OrderRequest -> PaymentIntent { orderId, amount, gatewayOrderId, keyId }
orderRoutes.post('/', async (req, res) => {
  const b = req.body;
  const speed = v.oneOf(b.speed, 'speed', ['express', 'standard']);
  const addr = await one('SELECT data FROM addresses WHERE id = $1 AND user_id = $2', [
    String(b.addressId ?? ''),
    req.user.id,
  ]);
  if (!addr) throw notFound('Address not found');
  const address = { ...addr.data, id: String(b.addressId) };

  // Orders outside the service area are refused.
  const zones = await getSetting('zones');
  if (!checkZone(address.lat, address.lng, zones).serviceable) {
    throw badRequest("We don't pick up from this address yet", 'not_serviceable');
  }

  const catalog = await getCatalog();
  const counts = validateCounts(b.counts, catalog);
  if (Object.keys(counts).length === 0) throw badRequest('Add at least one item', 'no_items');
  const photos = v.strList(b.photos, 'photos', { max: 6 });
  if (photos.length < 2) throw badRequest('Two photos are needed', 'photos_needed');

  const status = await serviceStatus(address);
  const service = await getSetting('service');
  let slot = null;
  let promisedBy;
  if (speed === 'express') {
    if (!status.expressAvailable) throw conflict('Express is not available right now', 'express_closed');
    promisedBy = new Date(Date.now() + service.expressReturnHours * 3600_000);
  } else {
    slot = status.slots.find((s) => s.id === b.slotId);
    if (!slot) throw badRequest('Pick a pickup time', 'bad_slot');
    if (slot.full) throw conflict('That pickup time is full. Pick another.', 'slot_full');
    promisedBy = new Date(new Date(slot.end).getTime() + service.standardReturnHours * 3600_000);
  }

  const pricing = await getSetting('pricing');
  const placed = await ordersPlaced(req.user.id);
  const bill = computeBill({ catalog, counts, speed, ordersPlaced: placed, pricing });
  if (b.expectedTotal != null && Number(b.expectedTotal) !== bill.total) {
    throw conflict('Prices changed. Please check the new total.', 'price_changed');
  }

  const lines = catalog
    .filter((it) => counts[it.id])
    .map((it) => ({ itemId: it.id, name: it.name, group: it.group, rate: it.rate, count: counts[it.id], laundryCount: null }));

  const { rows } = await query("SELECT nextval('order_seq')::int AS n");
  const id = `SD-${rows[0].n}`;
  const data = {
    lines,
    address,
    bill: { lines: bill.lines, total: bill.total, pieces: bill.pieces },
    pickupCode: newPickupCode(),
    slotId: slot?.id ?? null,
    slotLabel: slot?.label ?? 'Now',
    riderNote: v.str(b.riderNote, 'riderNote', { required: false, max: 300 }),
    customerPhotos: photos,
    customerName: req.user.name,
    customerPhone: req.user.phone,
    flags: [],
    timestamps: {},
  };

  const intent = await providers.payments.createOrder({ orderId: id, amount: bill.total });
  await tx(async (c) => {
    await c.query(
      `INSERT INTO orders (id, customer_id, status, speed, total, promised_by, data)
       VALUES ($1, $2, 'awaitingPayment', $3, $4, $5, $6)`,
      [id, req.user.id, speed, bill.total, promisedBy, JSON.stringify(data)],
    );
    await c.query(
      `INSERT INTO payments (id, order_id, provider, gateway_order_id, amount, status)
       VALUES ($1, $2, $3, $4, $5, 'created')`,
      [newId('pay'), id, providers.payments.name, intent.gatewayOrderId, bill.total],
    );
  });

  res.json({ orderId: id, amount: bill.total, gatewayOrderId: intent.gatewayOrderId, keyId: intent.keyId });
});

// POST /v1/orders/:id/payment { success, method, gatewayOrderId, paymentId, signature } -> Order
orderRoutes.post('/:id/payment', async (req, res) => {
  const b = req.body;
  const method = ['upi', 'card', 'wallet'].includes(b.method) ? b.method : 'upi';
  const out = await tx(async (c) => {
    const o = await lockOrder(c, req.params.id);
    if (!o || o.customer_id !== req.user.id) throw notFound('Order not found');
    const pay = (
      await c.query('SELECT * FROM payments WHERE order_id = $1 AND gateway_order_id = $2', [
        o.id,
        String(b.gatewayOrderId ?? ''),
      ])
    ).rows[0];
    if (!pay) throw badRequest('Payment does not match this order', 'bad_payment');

    // Already confirmed (e.g. the app retried): return the order as it is.
    if (!HIDDEN_STATUSES.includes(o.status)) return o;
    if (o.status === 'paymentFailed') throw new ApiError(402, 'payment_failed', 'Payment failed. No order was created.');

    const fail = async (msg) => {
      await c.query(`UPDATE payments SET status = 'failed', error = $2, updated_at = now() WHERE id = $1`, [pay.id, msg]);
      o.status = 'paymentFailed';
      await saveOrder(c, o);
      return msg;
    };

    if (b.success !== true) {
      await fail(String(b.error ?? 'cancelled by customer').slice(0, 300));
      return { failed: 'Payment failed. No order was created.' };
    }
    const ok = await providers.payments.verify({
      gatewayOrderId: pay.gateway_order_id,
      paymentId: b.paymentId,
      signature: b.signature,
    });
    if (!ok) {
      await fail('signature check failed');
      return { failed: 'We could not verify the payment. If money was taken it will be refunded.' };
    }

    await c.query(
      `UPDATE payments SET status = 'captured', gateway_payment_id = $2, method = $3, updated_at = now() WHERE id = $1`,
      [pay.id, b.paymentId ?? null, method],
    );
    o.data.paymentMethod = method;
    o.data.timestamps = { ...o.data.timestamps, paid: new Date().toISOString() };
    await assignAndDispatch(c, o);
    return saveOrder(c, o);
  });
  if (out.failed) throw new ApiError(402, 'payment_failed', out.failed);
  res.json(orderJson(out));
});

// GET /v1/orders -> [Order], newest first
orderRoutes.get('/', async (req, res) => {
  const rows = await many(
    `SELECT * FROM orders WHERE customer_id = $1 AND status <> ALL($2::text[]) ORDER BY created_at DESC LIMIT 200`,
    [req.user.id, HIDDEN_STATUSES],
  );
  res.json(rows.map((o) => orderJson(o)));
});

// GET /v1/orders/:id -> Order
orderRoutes.get('/:id', async (req, res) => {
  res.json(orderJson(await myOrder(pool, req, req.params.id)));
});

// POST /v1/orders/:id/cancel -> Order. Free until the rider picks up.
// Refund goes to the Swoopdry wallet for now (gateway refunds come with Razorpay).
orderRoutes.post('/:id/cancel', async (req, res) => {
  const o = await tx(async (c) => {
    const o = await myOrder(c, req, req.params.id, { lock: true });
    assertStatus(o, ['awaitingLaundry', 'riderToPickup'], 'The rider has picked up already. Contact support.');
    const rides = (await c.query(`SELECT * FROM deliveries WHERE order_id = $1 AND status = 'booked'`, [o.id])).rows;
    for (const r of rides) {
      await providers.delivery.cancel(r.booking_id).catch((e) => console.error('[delivery] cancel failed', e.message));
      await c.query(`UPDATE deliveries SET status = 'cancelled', updated_at = now() WHERE id = $1`, [r.id]);
    }
    await setStatus(c, o, 'cancelled');
    o.data.refund = { to: 'wallet', amount: o.total, at: new Date().toISOString() };
    await c.query('UPDATE users SET wallet_balance = wallet_balance + $2 WHERE id = $1', [req.user.id, o.total]);
    return saveOrder(c, o);
  });
  res.json(orderJson(o));
});

// POST /v1/orders/:id/confirm-items
orderRoutes.post('/:id/confirm-items', async (req, res) => {
  await tx(async (c) => {
    const o = await myOrder(c, req, req.params.id, { lock: true });
    assertStatus(o, ['delivered'], 'You can confirm items after delivery');
    o.data.timestamps = { ...o.data.timestamps, itemsConfirmed: new Date().toISOString() };
    await saveOrder(c, o);
  });
  res.json({ ok: true });
});

// POST /v1/orders/:id/rating { stars, tags, comment }
orderRoutes.post('/:id/rating', async (req, res) => {
  const stars = v.int(req.body.stars, 'stars', { min: 1, max: 5 });
  const tags = v.strList(req.body.tags, 'tags');
  const comment = v.str(req.body.comment, 'comment', { required: false, max: 1000 });
  await tx(async (c) => {
    const o = await myOrder(c, req, req.params.id, { lock: true });
    assertStatus(o, ['delivered'], 'You can rate after delivery');
    const first = !o.data.rating;
    o.data.rating = { stars, tags, comment, at: new Date().toISOString() };
    await saveOrder(c, o);
    if (first && o.vendor_id) {
      // Running average on the laundry's profile.
      await c.query(
        `UPDATE vendors SET profile = profile || jsonb_build_object(
           'rating', round(((COALESCE((profile->>'rating')::numeric, 0) * COALESCE((profile->>'ratingCount')::int, 0)) + $2)
                     / (COALESCE((profile->>'ratingCount')::int, 0) + 1), 2),
           'ratingCount', COALESCE((profile->>'ratingCount')::int, 0) + 1), updated_at = now()
         WHERE id = $1`,
        [o.vendor_id, stars],
      );
    }
  });
  res.json({ ok: true });
});

// POST /v1/orders/:id/tickets { type, items, photos, description }
orderRoutes.post('/:id/tickets', async (req, res) => {
  const type = v.str(req.body.type, 'type', { max: 60 });
  const items = v.strList(req.body.items, 'items', { max: 50 });
  const photos = v.strList(req.body.photos, 'photos', { max: 6 });
  const description = v.str(req.body.description, 'description', { required: false, max: 2000 });
  await tx(async (c) => {
    const o = await myOrder(c, req, req.params.id, { lock: true });
    await c.query(
      'INSERT INTO tickets (order_id, user_id, type, items, photos, description) VALUES ($1,$2,$3,$4,$5,$6)',
      [o.id, req.user.id, type, JSON.stringify(items), JSON.stringify(photos), description],
    );
    o.data.hasIssue = true;
    await saveOrder(c, o);
  });
  res.json({ ok: true });
});
