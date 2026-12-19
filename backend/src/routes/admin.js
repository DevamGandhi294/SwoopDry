import { Router } from 'express';
import { many, one, query, tx } from '../db.js';
import { badRequest, notFound } from '../lib/errors.js';
import { orderJson, vendorJson } from '../lib/serialize.js';
import * as v from '../lib/validate.js';
import {
  HIDDEN_STATUSES,
  STATUSES,
  advanceOrder,
  assertStatus,
  bookRide,
  lockOrder,
  saveOrder,
  setStatus,
  vendorPayoutFor,
} from '../services/orders.js';
import { DEFAULT_SETTINGS, getAdminCatalog, getAllSettings, patchSetting } from '../settings.js';

/// Admin API (Bearer token from POST /v1/admin/auth/login), used by the admin panel at admin.swoopdry.in.
export const adminRoutes = Router();

// ------------------------------------------------------------------ laundries
// GET /v1/admin/vendors?status=pending
adminRoutes.get('/vendors', async (req, res) => {
  const status = req.query.status ? String(req.query.status) : null;
  const rows = await many(
    `SELECT v.*, u.phone FROM vendors v JOIN users u ON u.id = v.user_id
     ${status ? 'WHERE v.status = $1' : ''} ORDER BY v.submitted_at DESC NULLS LAST`,
    status ? [status] : [],
  );
  res.json(rows.map((r) => ({ ...vendorJson(r), phone: r.phone, docs: r.profile.docs ?? {} })));
});

adminRoutes.post('/vendors/:id/approve', async (req, res) => {
  const r = await one(
    `UPDATE vendors SET status = 'approved', approved_at = now(), reject_reason = NULL,
       lat = COALESCE($2, lat), lng = COALESCE($3, lng), updated_at = now()
     WHERE id = $1 RETURNING *`,
    [
      req.params.id,
      v.num(req.body?.lat, 'lat', { required: false, min: -90, max: 90 }),
      v.num(req.body?.lng, 'lng', { required: false, min: -180, max: 180 }),
    ],
  );
  if (!r) throw notFound('Laundry not found');
  if (r.lat == null) console.warn(`[admin] laundry ${r.id} approved without a location; pass lat/lng`);
  res.json(vendorJson(r));
});

adminRoutes.post('/vendors/:id/reject', async (req, res) => {
  const reason = v.str(req.body?.reason, 'reason', { max: 300 });
  const r = await one(
    `UPDATE vendors SET status = 'rejected', reject_reason = $2, updated_at = now() WHERE id = $1 RETURNING *`,
    [req.params.id, reason],
  );
  if (!r) throw notFound('Laundry not found');
  res.json(vendorJson(r));
});

// --------------------------------------------------------------------- orders
// GET /v1/admin/orders?status=&attention=1
adminRoutes.get('/orders', async (req, res) => {
  const where = ['status <> ALL($1::text[])'];
  const params = [HIDDEN_STATUSES];
  if (req.query.status) {
    params.push(String(req.query.status));
    where.push(`status = $${params.length}`);
  }
  if (req.query.attention) where.push(`(data->>'needsAttention') IS NOT NULL OR (data->>'countMismatch')::boolean OR (data->>'hasIssue')::boolean`);
  const rows = await many(`SELECT * FROM orders WHERE ${where.join(' AND ')} ORDER BY created_at DESC LIMIT 200`, params);
  res.json(rows.map((o) => orderJson(o, 'admin')));
});

adminRoutes.get('/orders/:id', async (req, res) => {
  const o = await one('SELECT * FROM orders WHERE id = $1', [req.params.id]);
  if (!o) throw notFound('Order not found');
  const payments = await many('SELECT * FROM payments WHERE order_id = $1 ORDER BY created_at', [o.id]);
  const deliveries = await many('SELECT * FROM deliveries WHERE order_id = $1 ORDER BY created_at', [o.id]);
  const tickets = await many('SELECT * FROM tickets WHERE order_id = $1 ORDER BY created_at', [o.id]);
  res.json({ order: orderJson(o, 'admin'), rawStatus: o.status, payments, deliveries, tickets });
});

// POST /v1/admin/orders/:id/advance — next rider/laundry step (for the mock delivery provider and testing).
adminRoutes.post('/orders/:id/advance', async (req, res) => {
  const o = await tx(async (c) => {
    const o = await lockOrder(c, req.params.id);
    if (!o || HIDDEN_STATUSES.includes(o.status)) throw notFound('Order not found');
    await advanceOrder(c, o);
    return saveOrder(c, o);
  });
  res.json(orderJson(o, 'admin'));
});

// POST /v1/admin/orders/:id/status { status } — rider events: pickedUp, outForDelivery, delivered.
adminRoutes.post('/orders/:id/status', async (req, res) => {
  const status = v.oneOf(req.body?.status, 'status', ['pickedUp', 'outForDelivery', 'delivered']);
  const o = await tx(async (c) => {
    const o = await lockOrder(c, req.params.id);
    if (!o || HIDDEN_STATUSES.includes(o.status)) throw notFound('Order not found');
    const from = { pickedUp: ['riderToPickup'], outForDelivery: ['packed'], delivered: ['outForDelivery', 'packed'] };
    assertStatus(o, from[status]);
    await setStatus(c, o, status);
    return saveOrder(c, o);
  });
  res.json(orderJson(o, 'admin'));
});

// POST /v1/admin/orders/:id/assign { vendorId } — after a decline or when no laundry was free.
adminRoutes.post('/orders/:id/assign', async (req, res) => {
  const vendorId = v.str(req.body?.vendorId, 'vendorId', { max: 60 });
  const o = await tx(async (c) => {
    const ven = (await c.query(`SELECT * FROM vendors WHERE id = $1 AND status = 'approved'`, [vendorId])).rows[0];
    if (!ven) throw notFound('Approved laundry not found');
    const o = await lockOrder(c, req.params.id);
    if (!o) throw notFound('Order not found');
    assertStatus(o, ['awaitingLaundry']);
    o.vendor_id = ven.id;
    o.data.laundry = { name: ven.profile.shopName, area: ven.profile.area ?? null, distanceKm: null };
    o.data.vendorPayout = await vendorPayoutFor(c, ven.id, o.data.lines);
    o.data.needsAttention = null;
    if (ven.settings?.autoAccept !== false) {
      await setStatus(c, o, 'riderToPickup', 'accepted');
      await bookRide(c, o, 'pickup');
    }
    return saveOrder(c, o);
  });
  res.json(orderJson(o, 'admin'));
});

// POST /v1/admin/orders/:id/rebook { leg: pickup|return } — retry a failed ride booking.
adminRoutes.post('/orders/:id/rebook', async (req, res) => {
  const leg = v.oneOf(req.body?.leg, 'leg', ['pickup', 'return']);
  const o = await tx(async (c) => {
    const o = await lockOrder(c, req.params.id);
    if (!o || !o.vendor_id) throw notFound('Order not found');
    await bookRide(c, o, leg);
    return saveOrder(c, o);
  });
  res.json(orderJson(o, 'admin'));
});

// ----------------------------------------------------------- settings, prices
adminRoutes.get('/settings', async (_req, res) => {
  res.json(await getAllSettings());
});

// PATCH /v1/admin/settings { pricing: {...}, service: {...}, zones: {...}, serviceRates: [...] }
adminRoutes.patch('/settings', async (req, res) => {
  const out = {};
  for (const [key, val] of Object.entries(req.body ?? {})) {
    if (!(key in DEFAULT_SETTINGS)) throw badRequest(`Unknown setting ${key}`);
    if (Array.isArray(DEFAULT_SETTINGS[key]) !== Array.isArray(val)) throw badRequest(`${key} has the wrong shape`);
    out[key] = await patchSetting(key, val);
  }
  res.json(out);
});

// GET /v1/admin/catalog -> items with base rate, margin, laundry rates and customer price
adminRoutes.get('/catalog', async (_req, res) => {
  res.json(await getAdminCatalog());
});

// PUT /v1/admin/catalog/:id { name, group, rate (base laundry rate), unit, sort, active,
//                            marginType: pct|flat|null, marginValue, fixedPrice }
// null margin = use the default from settings.pricing; null fixedPrice = work it out.
adminRoutes.put('/catalog/:id', async (req, res) => {
  const b = req.body ?? {};
  if (!/^[a-z0-9_-]{1,30}$/.test(req.params.id)) throw badRequest('id is not valid');
  const marginType = b.marginType == null ? null : v.oneOf(b.marginType, 'marginType', ['pct', 'flat']);
  const marginValue = marginType == null ? null : v.num(b.marginValue, 'marginValue', { min: 0, max: 100000 });
  const fixedPrice = b.fixedPrice == null ? null : v.int(b.fixedPrice, 'fixedPrice', { min: 0, max: 100000 });
  await query(
    `INSERT INTO catalog_items (id, name, grp, rate, unit, sort, active, margin_type, margin_value, fixed_price)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)
     ON CONFLICT (id) DO UPDATE SET name = $2, grp = $3, rate = $4, unit = $5, sort = $6, active = $7,
       margin_type = $8, margin_value = $9, fixed_price = $10`,
    [
      req.params.id,
      v.str(b.name, 'name', { max: 80 }),
      v.str(b.group, 'group', { max: 60 }),
      v.int(b.rate, 'rate', { min: 0, max: 100000 }),
      v.str(b.unit, 'unit', { required: false, max: 20 }) ?? 'piece',
      v.int(b.sort ?? 0, 'sort', { min: 0, max: 1000 }),
      b.active !== false,
      marginType,
      marginValue,
      fixedPrice,
    ],
  );
  res.json(await getAdminCatalog());
});

// ---------------------------------------------------------------- the rest
adminRoutes.get('/waitlist', async (_req, res) => {
  res.json(await many('SELECT * FROM waitlist ORDER BY created_at DESC LIMIT 500'));
});

adminRoutes.get('/tickets', async (_req, res) => {
  res.json(await many(`SELECT * FROM tickets ORDER BY created_at DESC LIMIT 200`));
});

// POST /v1/admin/tickets/:id/status { status: open|resolved }
adminRoutes.post('/tickets/:id/status', async (req, res) => {
  const status = v.oneOf(req.body?.status, 'status', ['open', 'resolved']);
  if (!/^\d{1,12}$/.test(req.params.id)) throw notFound('Ticket not found');
  const t = await one('UPDATE tickets SET status = $2 WHERE id = $1 RETURNING *', [req.params.id, status]);
  if (!t) throw notFound('Ticket not found');
  res.json(t);
});

adminRoutes.get('/stats', async (_req, res) => {
  const byStatus = await many(`SELECT status, count(*)::int AS n FROM orders GROUP BY status ORDER BY status`);
  const users = await many(`SELECT COALESCE(role, 'none') AS role, count(*)::int AS n FROM users GROUP BY 1`);
  res.json({ ordersByStatus: byStatus, usersByRole: users, statuses: STATUSES });
});
