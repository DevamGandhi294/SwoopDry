import { Router } from 'express';
import { many, one, query, tx } from '../db.js';
import { requireRole } from '../lib/auth.js';
import { badRequest, conflict, notFound } from '../lib/errors.js';
import { newId } from '../lib/ids.js';
import { userJson } from '../lib/serialize.js';
import * as v from '../lib/validate.js';
import { ACTIVE_STATUSES, ordersPlaced } from '../services/orders.js';

export const meRoutes = Router();

const meJson = async (u) => userJson(u, await ordersPlaced(u.id));

// GET /v1/me
meRoutes.get('/', async (req, res) => {
  res.json(await meJson(req.user));
});

// PATCH /v1/me { name, email?, referralCode?, whatsappUpdates?, pushUpdates? }
meRoutes.patch('/', async (req, res) => {
  const b = req.body;
  const name = v.str(b.name, 'name', { max: 80 });
  const email = v.str(b.email, 'email', { required: false, max: 120 });
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw badRequest('Enter a valid email');
  let referral = v.str(b.referralCode, 'referralCode', { required: false, max: 30 });
  if (referral) {
    referral = referral.toUpperCase();
    const owner = await one('SELECT id FROM users WHERE my_referral_code = $1', [referral]);
    if (!owner) throw badRequest('Referral code not found', 'bad_referral');
    if (owner.id === req.user.id) throw badRequest('You cannot use your own code', 'bad_referral');
    if (req.user.referral_code && req.user.referral_code !== referral) referral = req.user.referral_code;
  } else {
    referral = req.user.referral_code;
  }
  const u = await one(
    `UPDATE users SET name = $2, email = $3, referral_code = $4,
       whatsapp_updates = COALESCE($5, whatsapp_updates),
       push_updates = COALESCE($6, push_updates), updated_at = now()
     WHERE id = $1 RETURNING *`,
    [
      req.user.id,
      name,
      email,
      referral,
      typeof b.whatsappUpdates === 'boolean' ? b.whatsappUpdates : null,
      typeof b.pushUpdates === 'boolean' ? b.pushUpdates : null,
    ],
  );
  res.json(await meJson(u));
});

// POST /v1/me/role { role: customer|laundry } — once per number in phase 1.
meRoutes.post('/role', async (req, res) => {
  const role = v.oneOf(req.body.role, 'role', ['customer', 'laundry']);
  if (req.user.role && req.user.role !== role) {
    throw conflict('This number is already registered. Contact support to change.', 'role_taken');
  }
  const u = await one('UPDATE users SET role = $2, updated_at = now() WHERE id = $1 RETURNING *', [
    req.user.id,
    role,
  ]);
  res.json(await meJson(u));
});

// GET /v1/me/addresses
meRoutes.get('/addresses', requireRole('customer'), async (req, res) => {
  const rows = await many('SELECT id, data FROM addresses WHERE user_id = $1 ORDER BY updated_at DESC', [
    req.user.id,
  ]);
  res.json(rows.map((r) => ({ ...r.data, id: r.id })));
});

function parseAddress(b) {
  const data = {
    label: ['home', 'work', 'other'].includes(b.label) ? b.label : 'home',
    building: v.str(b.building, 'building', { max: 200 }),
    area: v.str(b.area, 'area', { max: 200 }),
    city: v.str(b.city, 'city', { max: 60 }),
    pincode: v.str(b.pincode, 'pincode', { max: 6 }),
    landmark: v.str(b.landmark, 'landmark', { required: false, max: 200 }),
    lat: v.num(b.lat, 'lat', { min: -90, max: 90 }),
    lng: v.num(b.lng, 'lng', { min: -180, max: 180 }),
  };
  if (!/^[1-9]\d{5}$/.test(data.pincode)) throw badRequest('Enter a 6-digit pincode', 'bad_pincode');
  return data;
}

async function updateAddress(req, id, data) {
  const own = await one('SELECT id FROM addresses WHERE id = $1 AND user_id = $2', [id, req.user.id]);
  if (!own) throw notFound('Address not found');
  // Orders keep their own copy of the address, so editing never changes old orders.
  await query('UPDATE addresses SET data = $2, updated_at = now() WHERE id = $1', [id, JSON.stringify(data)]);
  return { id, ...data };
}

// POST /v1/me/addresses  Address (id '' = new). Returns the saved address.
meRoutes.post('/addresses', requireRole('customer'), async (req, res) => {
  const data = parseAddress(req.body);
  const id = typeof req.body.id === 'string' && req.body.id ? req.body.id : null;
  if (id) return res.json(await updateAddress(req, id, data));
  const newIdA = newId('a');
  await query('INSERT INTO addresses (id, user_id, data) VALUES ($1, $2, $3)', [newIdA, req.user.id, JSON.stringify(data)]);
  res.json({ id: newIdA, ...data });
});

// PATCH /v1/me/addresses/:id  Address -> Address
meRoutes.patch('/addresses/:id', requireRole('customer'), async (req, res) => {
  res.json(await updateAddress(req, req.params.id, parseAddress(req.body)));
});

// DELETE /v1/me/addresses/:id
meRoutes.delete('/addresses/:id', requireRole('customer'), async (req, res) => {
  const r = await query('DELETE FROM addresses WHERE id = $1 AND user_id = $2', [req.params.id, req.user.id]);
  if (r.rowCount === 0) throw notFound('Address not found');
  res.json({ ok: true });
});

// DELETE /v1/me — delete the account (Play Store rule).
// Refused while orders are active. Personal details and addresses are removed,
// the phone number is freed for a new sign-up, and every session ends. Orders
// and invoices stay for accounts and tax. A laundry's shop is unlisted.
meRoutes.delete('/', async (req, res) => {
  const u = req.user;
  await tx(async (c) => {
    const ven = (await c.query('SELECT * FROM vendors WHERE user_id = $1 FOR UPDATE', [u.id])).rows[0];
    const active = (
      await c.query(
        `SELECT count(*)::int AS n FROM orders WHERE (customer_id = $1 OR vendor_id = $2) AND status = ANY($3::text[])`,
        [u.id, ven?.id ?? null, ACTIVE_STATUSES],
      )
    ).rows[0].n;
    if (active > 0) {
      throw conflict('You have orders in progress. You can delete your account once they are done.', 'active_orders');
    }
    if (ven) {
      const { shopName } = ven.profile;
      await c.query(
        `UPDATE vendors SET status = 'deleted', profile = $2,
           settings = settings || '{"punchedIn": false}'::jsonb, updated_at = now() WHERE id = $1`,
        [ven.id, JSON.stringify({ shopName, ownerName: 'Deleted', address: '', services: [], docs: {}, staffPhones: [] })],
      );
      await c.query('DELETE FROM vendor_rates WHERE vendor_id = $1', [ven.id]);
    }
    await c.query('DELETE FROM addresses WHERE user_id = $1', [u.id]);
    await c.query('DELETE FROM sessions WHERE user_id = $1', [u.id]);
    await c.query(
      `UPDATE users SET phone = $2, name = NULL, email = NULL, referral_code = NULL, my_referral_code = NULL,
         whatsapp_updates = FALSE, push_updates = FALSE, deleted_at = now(), updated_at = now() WHERE id = $1`,
      [u.id, `deleted:${u.id}`],
    );
  });
  res.json({ ok: true });
});
