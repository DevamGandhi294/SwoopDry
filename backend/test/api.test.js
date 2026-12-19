// End-to-end test of the /v1 contract against a real Postgres.
//   TEST_DATABASE_URL=postgres://swoopdry:swoopdry@localhost:5432/swoopdry_test npm test
// The test database is wiped at the start.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { after, before, test } from 'node:test';

process.env.DATABASE_URL =
  process.env.TEST_DATABASE_URL || 'postgres://swoopdry:swoopdry@localhost:5432/swoopdry_test';
process.env.ADMIN_USERNAME = 'admin';
process.env.ADMIN_PASSWORD = 'test-pass-123';
process.env.OTP_PROVIDER = 'dev';
process.env.PAYMENT_PROVIDER = 'mock';
process.env.DELIVERY_PROVIDER = 'mock';
process.env.GEOCODER = 'builtin';
process.env.UPLOAD_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'sd-up-'));
process.env.PUBLIC_BASE_URL = 'http://test.local';

const { pool, migrate } = await import('../src/db.js');
const { ensureDefaults } = await import('../src/settings.js');
const { createApp } = await import('../src/app.js');

let server;
let base;

before(async () => {
  await pool.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
  await migrate({ log: false });
  await ensureDefaults();
  server = createApp().listen(0);
  base = `http://127.0.0.1:${server.address().port}`;
  admin = (await call('POST', '/v1/admin/auth/login', { body: { username: 'admin', password: 'test-pass-123' } })).token;
});

after(async () => {
  server?.close();
  await pool.end();
});

async function call(method, p, { token, body, expect = 200 } = {}) {
  const res = await fetch(base + p, {
    method,
    headers: {
      ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  const data = text ? JSON.parse(text) : null;
  assert.equal(res.status, expect, `${method} ${p} -> ${res.status} ${text}`);
  return data;
}
let admin; // admin session token, set in before()

async function login(phone) {
  const s = await call('POST', '/v1/auth/otp', { body: { phone, channel: 'whatsapp' } });
  assert.equal(s.sent, true);
  const r = await call('POST', '/v1/auth/verify', { body: { phone, code: '123456', whatsappUpdates: true } });
  assert.ok(r.token);
  return r;
}

async function uploadPhoto(token, purpose) {
  const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 16, 0x4a, 0x46, 0x49, 0x46, 0, 1, 0xff, 0xd9]);
  const form = new FormData();
  form.append('purpose', purpose);
  form.append('file', new Blob([jpeg], { type: 'image/jpeg' }), `${purpose}.jpg`);
  const res = await fetch(`${base}/v1/uploads`, { method: 'POST', headers: { Authorization: `Bearer ${token}` }, body: form });
  assert.equal(res.status, 200, await res.clone().text());
  const { url } = await res.json();
  assert.match(url, /^http:\/\/test\.local\/uploads\/ph_.+\.jpg$/);
  // The file is served back.
  const get = await fetch(`${base}/uploads/${url.split('/').pop()}`);
  assert.equal(get.status, 200);
  return url;
}

const ctx = {};
const ALL_DAY = Object.fromEntries(['1', '2', '3', '4', '5', '6', '7'].map((d) => [d, { open: '00:00', close: '23:59' }]));

test('health and unknown routes', async () => {
  assert.deepEqual(await call('GET', '/health'), { ok: true });
  const e = await call('GET', '/v1/nope', { expect: 404 });
  assert.equal(e.error.code, 'not_found');
  const u = await call('GET', '/v1/me', { expect: 401 });
  assert.equal(u.error.code, 'unauthorized');
});

test('OTP rules: bad phone, wrong code, rate limit', async () => {
  await call('POST', '/v1/auth/otp', { body: { phone: '12345' }, expect: 400 });
  await call('POST', '/v1/auth/otp', { body: { phone: '9811111111' } });
  const w = await call('POST', '/v1/auth/verify', { body: { phone: '9811111111', code: '000000' }, expect: 400 });
  assert.equal(w.error.code, 'wrong_code');
  assert.match(w.error.message, /4 tries left/);
  await call('POST', '/v1/auth/otp', { body: { phone: '9811111111' } });
  await call('POST', '/v1/auth/otp', { body: { phone: '9811111111' } });
  const limited = await call('POST', '/v1/auth/otp', { body: { phone: '9811111111' } });
  assert.equal(limited.sent, false);
  assert.ok(limited.retryAfterSec > 0);
  // Code can't be reused.
  const r = await call('POST', '/v1/auth/verify', { body: { phone: '9811111111', code: '123456' } });
  assert.equal(r.user.role, null);
});

test('customer sign-up, zones, address', async () => {
  const r = await login('+91 98200 11111');
  assert.equal(r.user.phone, '9820011111');
  assert.equal(r.user.role, null);
  ctx.cust = r.token;
  const me = await call('POST', '/v1/me/role', { token: ctx.cust, body: { role: 'customer' } });
  assert.equal(me.role, 'customer');
  await call('POST', '/v1/me/role', { token: ctx.cust, body: { role: 'laundry' }, expect: 409 });
  const p = await call('PATCH', '/v1/me', { token: ctx.cust, body: { name: 'Rohan Kulkarni', email: 'r@example.com' } });
  assert.equal(p.name, 'Rohan Kulkarni');
  assert.equal(p.ordersPlaced, 0);

  const places = await call('GET', '/v1/places/search?q=powai', { token: ctx.cust });
  assert.ok(places.length >= 2);
  const z = await call('GET', `/v1/zones/check?lat=${places[0].lat}&lng=${places[0].lng}`);
  assert.equal(z.serviceable, true);
  const colaba = await call('GET', '/v1/zones/check?lat=18.9067&lng=72.8147');
  assert.equal(colaba.serviceable, false);
  assert.deepEqual(colaba.liveAreas, ['Powai', 'Andheri E', 'Bandra W', 'Ghatkopar']);
  await call('POST', '/v1/waitlist', { token: ctx.cust, body: { name: 'Colaba', lat: 18.9067, lng: 72.8147 } });

  const a = await call('POST', '/v1/me/addresses', {
    token: ctx.cust,
    body: { id: '', label: 'home', building: 'B-1204, Eden Tower', area: 'Hiranandani Gardens, Powai', city: 'Mumbai', pincode: '400076', lat: 19.1176, lng: 72.906 },
  });
  assert.match(a.id, /^a_/);
  ctx.addressId = a.id;
  const far = await call('POST', '/v1/me/addresses', {
    token: ctx.cust,
    body: { id: '', label: 'other', building: 'Flat 1', area: 'Colaba', city: 'Mumbai', pincode: '400005', lat: 18.9067, lng: 72.8147 },
  });
  ctx.farAddressId = far.id;
  const badPin = await call('POST', '/v1/me/addresses', {
    token: ctx.cust,
    body: { id: '', label: 'home', building: 'X', area: 'Powai', city: 'Mumbai', pincode: '4000', lat: 19.1, lng: 72.9 },
    expect: 400,
  });
  assert.equal(badPin.error.code, 'bad_pincode');
  assert.equal((await call('GET', '/v1/me/addresses', { token: ctx.cust })).length, 2);

  const items = await call('GET', '/v1/catalog/items');
  assert.equal(items.find((i) => i.id === 'shirt').rate, 40);
  assert.equal((await call('GET', '/v1/catalog/services')).length, 4);
});

test('laundry signs up and admin approves', async () => {
  const r = await login('9930000001');
  ctx.ven = r.token;
  await call('POST', '/v1/me/role', { token: ctx.ven, body: { role: 'laundry' } });
  assert.equal(await call('GET', '/v1/vendor/me', { token: ctx.ven }), null);
  const doc = await uploadPhoto(ctx.ven, 'shop');
  const v = await call('POST', '/v1/vendor/application', {
    token: ctx.ven,
    body: {
      shopName: 'Clean Wave Laundry', ownerName: 'Imran Shaikh',
      address: 'Shop 4, Powai Plaza, Hiranandani Gardens, Powai 400076',
      lat: 19.1197, lng: 72.905, services: ['Wash & iron', 'Wash & fold'],
      settings: { autoAccept: true, express: true, expressSlots: 6, capacityPieces: 300, radiusKm: 5 },
      hours: ALL_DAY,
      docs: { shopPhoto: doc, machinesPhoto: doc, ownerId: doc, licence: doc, gst: null },
      accountHolder: 'Clean Wave', accountNumber: '50100234414412', ifsc: 'HDFC0000123', upiId: null,
    },
  });
  assert.equal(v.status, 'pending');
  assert.equal(v.accountNumber, 'XXXXXX4412');
  await call('GET', '/v1/vendor/orders', { token: ctx.ven, expect: 403 });
  // Customers can't use laundry endpoints and the other way round.
  await call('GET', '/v1/vendor/orders', { token: ctx.cust, expect: 403 });
  await call('GET', '/v1/orders', { token: ctx.ven, expect: 403 });

  await call('GET', '/v1/admin/vendors', { expect: 401 });
  await call('GET', '/v1/admin/vendors', { token: 'wrong', expect: 401 });
  const pending = await call('GET', '/v1/admin/vendors?status=pending', { token: admin });
  assert.equal(pending.length, 1);
  const ok = await call('POST', `/v1/admin/vendors/${pending[0].id}/approve`, { token: admin, body: {} });
  assert.equal(ok.status, 'approved');
  ctx.vendorId = ok.id;
  assert.deepEqual(await call('GET', '/v1/vendor/orders', { token: ctx.ven }), []);
  assert.equal(ok.settings.punchedIn, false);
  assert.equal(ok.settings.hours['3'].open, '00:00');
  const s = await call('PUT', '/v1/vendor/punch', { token: ctx.ven, body: { punchedIn: true } });
  assert.equal(s.punchedIn, true);
});

test('standard order: book, pay, laundry flow, delivery, rating, earnings', async () => {
  const st = await call('GET', `/v1/availability?addressId=${ctx.addressId}`, { token: ctx.cust });
  const slot = st.slots.find((s) => !s.full);
  assert.ok(slot, 'a free slot');
  const photos = [await uploadPhoto(ctx.cust, 'clothes'), await uploadPhoto(ctx.cust, 'box')];

  // Outside the service area is refused.
  const far = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'standard', addressId: ctx.farAddressId, counts: { shirt: 1 }, photos, slotId: slot.id },
    expect: 400,
  });
  assert.equal(far.error.code, 'not_serviceable');
  // Wrong expected total is refused.
  const pc = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'standard', addressId: ctx.addressId, counts: { shirt: 3, under: 4 }, photos, slotId: slot.id, expectedTotal: 1 },
    expect: 409,
  });
  assert.equal(pc.error.code, 'price_changed');

  const intent = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'standard', addressId: ctx.addressId, counts: { shirt: 3, under: 4, pant: 0 }, photos, slotId: slot.id, riderNote: 'Ring twice', expectedTotal: 168 },
  });
  assert.equal(intent.amount, 168);
  assert.match(intent.orderId, /^SD-\d+$/);
  // Not visible until paid.
  assert.equal((await call('GET', '/v1/orders', { token: ctx.cust })).length, 0);

  const o = await call('POST', `/v1/orders/${intent.orderId}/payment`, {
    token: ctx.cust,
    body: { success: true, method: 'upi', gatewayOrderId: intent.gatewayOrderId, paymentId: 'pay_1', signature: 'mock' },
  });
  assert.equal(o.status, 'riderToPickup');
  assert.equal(o.laundryName, 'Clean Wave Laundry');
  assert.equal(o.laundryArea, 'Powai');
  assert.ok(o.rider?.name);
  assert.equal(o.bill.lines.at(-1).note, 'Free · order 1 of 3');
  assert.equal(o.bill.lines.find((l) => l.label === 'Swoopdry service fee').note, 'TBD');
  assert.match(o.pickupCode, /^\d{4}$/);
  assert.ok(o.timestamps.paid);
  ctx.orderId = o.id;

  // Paying twice returns the same order.
  const again = await call('POST', `/v1/orders/${o.id}/payment`, {
    token: ctx.cust,
    body: { success: true, method: 'upi', gatewayOrderId: intent.gatewayOrderId, paymentId: 'pay_1', signature: 'mock' },
  });
  assert.equal(again.status, 'riderToPickup');

  const vo = await call('GET', '/v1/vendor/orders', { token: ctx.ven });
  assert.equal(vo.length, 1);
  assert.equal(vo[0].pickupCode, '');
  assert.equal(vo[0].customerName, 'Rohan K.');
  assert.equal(vo[0].vendorPayout, 168);

  const recv = await call('POST', `/v1/vendor/orders/${o.id}/receive`, {
    token: ctx.ven,
    body: { counts: { shirt: 3, under: 3 }, openedPhoto: photos[0], mismatchNote: 'One sock missing' },
  });
  assert.equal(recv.status, 'receivedAtLaundry');
  assert.equal(recv.countMismatch, true);
  assert.equal(recv.lines.find((l) => l.itemId === 'under').laundryCount, 3);

  await call('POST', `/v1/vendor/orders/${o.id}/stage`, { token: ctx.ven, body: { stage: 'washing' } });
  await call('POST', `/v1/vendor/orders/${o.id}/stage`, { token: ctx.ven, body: { stage: 'ironing' } });
  await call('POST', `/v1/vendor/orders/${o.id}/stage`, { token: ctx.ven, body: { stage: 'drying' }, expect: 409 });
  const f = await call('POST', `/v1/vendor/orders/${o.id}/flags`, { token: ctx.ven, body: { type: 'Stain', item: 'Shirts', photo: photos[1] } });
  assert.equal(f.flags.length, 1);
  assert.equal(f.flags[0].photo, photos[1]);
  const bad = await call('POST', `/v1/vendor/orders/${o.id}/pack`, { token: ctx.ven, body: { packedCount: 7, packingPhoto: photos[0] }, expect: 400 });
  assert.match(bad.error.message, /must equal the 6/);
  const packed = await call('POST', `/v1/vendor/orders/${o.id}/pack`, { token: ctx.ven, body: { packedCount: 6, packingPhoto: photos[0] } });
  assert.equal(packed.status, 'packed');
  assert.equal(packed.rider.etaMinutes, 25);

  // Customer can't cancel after pickup.
  await call('POST', `/v1/orders/${o.id}/cancel`, { token: ctx.cust, expect: 409 });

  const out = await call('POST', `/v1/admin/orders/${o.id}/advance`, { token: admin });
  assert.equal(out.status, 'outForDelivery');
  const done = await call('POST', `/v1/admin/orders/${o.id}/status`, { token: admin, body: { status: 'delivered' } });
  assert.equal(done.status, 'delivered');
  assert.match(done.invoiceNo, /^SWD\/\d\d-\d\d\/00001$/);

  await call('POST', `/v1/orders/${o.id}/confirm-items`, { token: ctx.cust });
  await call('POST', `/v1/orders/${o.id}/rating`, { token: ctx.cust, body: { stars: 4, tags: ['On time'], comment: 'Good' } });
  await call('POST', `/v1/orders/${o.id}/tickets`, { token: ctx.cust, body: { type: 'Missing item', items: ['Undergarments'], photos: [], description: 'One sock' } });
  const mine = await call('GET', `/v1/orders/${o.id}`, { token: ctx.cust });
  assert.equal(mine.rating, 4);
  assert.equal(mine.hasIssue, true);
  assert.equal(mine.customerName, undefined);

  const prof = await call('GET', '/v1/vendor/me', { token: ctx.ven });
  assert.equal(prof.rating, 4);
  assert.equal(prof.ratingCount, 1);

  const earn = await call('GET', '/v1/vendor/earnings?week=0', { token: ctx.ven });
  assert.equal(earn.total, 168);
  assert.equal(earn.orders, 1);
  assert.equal(earn.pieces, 7);
  assert.equal(earn.daily.length, 7);
  assert.match(earn.weekLabel, /^THIS WEEK · /);
  assert.equal(earn.payoutTo, 'A/c ••4412');
  assert.deepEqual(await call('GET', '/v1/vendor/orders', { token: ctx.ven }), []);

  const staff = await call('POST', '/v1/vendor/staff', { token: ctx.ven, body: { phone: '9876500001' } });
  assert.deepEqual(staff, ['9876500001']);

  const me = await call('GET', '/v1/me', { token: ctx.cust });
  assert.equal(me.ordersPlaced, 1);
});

test('cancel refunds to wallet; failed payment leaves no order', async () => {
  const st = await call('GET', `/v1/availability?addressId=${ctx.addressId}`, { token: ctx.cust });
  const slot = st.slots.find((s) => !s.full);
  const photos = ['http://test.local/uploads/a.jpg', 'http://test.local/uploads/b.jpg'];
  const i = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'standard', addressId: ctx.addressId, counts: { tshirt: 2 }, photos, slotId: slot.id },
  });
  assert.equal(i.amount, 70);
  const o = await call('POST', `/v1/orders/${i.orderId}/payment`, {
    token: ctx.cust,
    body: { success: true, method: 'card', gatewayOrderId: i.gatewayOrderId, paymentId: 'p2', signature: 'mock' },
  });
  assert.equal(o.bill.lines.at(-1).note, 'Free · order 2 of 3');
  const c = await call('POST', `/v1/orders/${o.id}/cancel`, { token: ctx.cust });
  assert.equal(c.status, 'cancelled');
  const me = await call('GET', '/v1/me', { token: ctx.cust });
  assert.equal(me.walletBalance, 70);
  assert.equal(me.ordersPlaced, 1);

  const j = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'standard', addressId: ctx.addressId, counts: { shirt: 1 }, photos, slotId: slot.id },
  });
  const fail = await call('POST', `/v1/orders/${j.orderId}/payment`, {
    token: ctx.cust,
    body: { success: false, method: 'upi', gatewayOrderId: j.gatewayOrderId, error: 'cancelled' },
    expect: 402,
  });
  assert.equal(fail.error.code, 'payment_failed');
  const badSig = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'standard', addressId: ctx.addressId, counts: { shirt: 1 }, photos, slotId: slot.id },
  });
  await call('POST', `/v1/orders/${badSig.orderId}/payment`, {
    token: ctx.cust,
    body: { success: true, method: 'upi', gatewayOrderId: badSig.gatewayOrderId, paymentId: 'x', signature: 'forged' },
    expect: 402,
  });
  await call('GET', `/v1/orders/${j.orderId}`, { token: ctx.cust, expect: 404 });
  assert.equal((await call('GET', '/v1/orders', { token: ctx.cust })).length, 2);
});

test('express with manual accept, settings from admin', async () => {
  await call('PATCH', '/v1/admin/settings', { token: admin, body: { service: { expressOpenHour: 0, expressCloseHour: 24 } } });
  const s = await call('PATCH', '/v1/vendor/settings', { token: ctx.ven, body: { accepting: true, autoAccept: false, express: true, expressSlots: 6, capacityPieces: 300, radiusKm: 5, opens: '8:00 AM', closes: '9:00 PM', days: [1, 2, 3] } });
  assert.equal(s.autoAccept, false);
  const st = await call('GET', `/v1/availability?addressId=${ctx.addressId}`, { token: ctx.cust });
  assert.equal(st.expressAvailable, true);

  const i = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'express', addressId: ctx.addressId, counts: { shirt: 2 }, photos: ['u1', 'u2'] },
  });
  // 80 items + 149 express + free delivery (order 2 of 3)
  assert.equal(i.amount, 229);
  const o = await call('POST', `/v1/orders/${i.orderId}/payment`, {
    token: ctx.cust,
    body: { success: true, method: 'upi', gatewayOrderId: i.gatewayOrderId, paymentId: 'p3', signature: 'mock' },
  });
  assert.equal(o.status, 'awaitingLaundry');
  assert.equal(o.rider, null);
  const acc = await call('POST', `/v1/vendor/orders/${o.id}/accept`, { token: ctx.ven });
  assert.equal(acc.status, 'riderToPickup');
  assert.ok(acc.rider);

  const st2 = await call('GET', '/v1/admin/stats', { token: admin });
  assert.ok(st2.ordersByStatus.length > 0);
});

test('decline sends the order back to admin', async () => {
  const i = await call('POST', '/v1/orders', {
    token: ctx.cust,
    body: { speed: 'express', addressId: ctx.addressId, counts: { under: 5 }, photos: ['u1', 'u2'] },
  });
  const o = await call('POST', `/v1/orders/${i.orderId}/payment`, {
    token: ctx.cust,
    body: { success: true, method: 'upi', gatewayOrderId: i.gatewayOrderId, paymentId: 'p4', signature: 'mock' },
  });
  await call('POST', `/v1/vendor/orders/${o.id}/decline`, { token: ctx.ven, body: { reason: 'Too busy' } });
  const att = await call('GET', '/v1/admin/orders?attention=1', { token: admin });
  const row = att.find((x) => x.id === o.id);
  assert.match(row.needsAttention, /Too busy/);
  const re = await call('POST', `/v1/admin/orders/${o.id}/assign`, { token: admin, body: { vendorId: ctx.vendorId } });
  assert.equal(re.status, 'awaitingLaundry');
  const adv = await call('POST', `/v1/admin/orders/${o.id}/advance`, { token: admin });
  assert.equal(adv.status, 'riderToPickup');
});

test('short laundry sign-up: location required, docs and bank optional', async () => {
  const r = await login('9930000002');
  await call('POST', '/v1/me/role', { token: r.token, body: { role: 'laundry' } });
  const base = { shopName: 'Fresh Fold', ownerName: 'Asha', address: 'Shop 2, Marol, Andheri E' };
  const noLoc = await call('POST', '/v1/vendor/application', { token: r.token, body: base, expect: 400 });
  assert.equal(noLoc.error.code, 'location_needed');
  const v = await call('POST', '/v1/vendor/application', { token: r.token, body: { ...base, lat: 19.1197, lng: 72.879, services: [] } });
  assert.equal(v.status, 'pending');
  assert.equal(v.services.length, 5);
  assert.equal(v.accountNumber, null);
  await call('POST', '/v1/vendor/application', { token: r.token, body: { ...base, lat: 19.1, lng: 72.8, ifsc: 'bad' }, expect: 400 });
});

test('round 3: rates, punch, capacity, readyBy, history, tickets, stats', async () => {
  // Private rates drive the payout; customers still pay the catalog rate.
  const rates = await call('GET', '/v1/vendor/rates', { token: ctx.ven });
  assert.equal(rates.find((r) => r.itemId === 'shirt').rate, 40);
  const upd = await call('PUT', '/v1/vendor/rates', { token: ctx.ven, body: [{ itemId: 'shirt', rate: 30 }] });
  assert.equal(upd.find((r) => r.itemId === 'shirt').rate, 30);
  await call('PUT', '/v1/vendor/rates', { token: ctx.ven, body: [{ itemId: 'nope', rate: 1 }], expect: 400 });
  await call('GET', '/v1/vendor/rates', { token: ctx.cust2, expect: 401 });

  const cust = (await login('9820022222')).token;
  await call('POST', '/v1/me/role', { token: cust, body: { role: 'customer' } });
  await call('PATCH', '/v1/me', { token: cust, body: { name: 'Neha Shah' } });
  const a = await call('POST', '/v1/me/addresses', {
    token: cust,
    body: { id: '', label: 'home', building: 'A-1', area: 'Powai', city: 'Mumbai', pincode: '400076', lat: 19.1176, lng: 72.906 },
  });
  const slot = (await call('GET', `/v1/availability?addressId=${a.id}`, { token: cust })).slots.find((s) => !s.full);
  const book = async (counts) => {
    const i = await call('POST', '/v1/orders', { token: cust, body: { speed: 'standard', addressId: a.id, counts, photos: ['u1', 'u2'], slotId: slot.id } });
    return call('POST', `/v1/orders/${i.orderId}/payment`, {
      token: cust,
      body: { success: true, method: 'upi', gatewayOrderId: i.gatewayOrderId, paymentId: 'p', signature: 'mock' },
    });
  };

  // Manual accept with a ready-by time (autoAccept was turned off earlier).
  const o1 = await book({ shirt: 2 });
  assert.equal(o1.status, 'awaitingLaundry');
  const readyBy = new Date(Date.now() + 26 * 3600_000).toISOString();
  const acc = await call('POST', `/v1/vendor/orders/${o1.id}/accept`, { token: ctx.ven, body: { readyBy } });
  assert.equal(new Date(acc.promisedBy).toISOString(), readyBy);
  assert.equal(acc.vendorPayout, 60);
  await call('POST', `/v1/vendor/orders/${o1.id}/tickets`, { token: ctx.ven, body: { type: 'Clothes missing', description: '1 shirt short', photos: [] } });
  await call('POST', `/v1/vendor/orders/${o1.id}/tickets`, { token: ctx.ven, body: { type: 'Bad', description: 'x' }, expect: 400 });

  // Admin sees the ticket and the customer's phone, and can close the ticket.
  const tks = await call('GET', '/v1/admin/tickets', { token: admin });
  const tk = tks.find((t) => t.order_id === o1.id && t.source === 'vendor');
  assert.equal(tk.status, 'open');
  const closed = await call('POST', `/v1/admin/tickets/${tk.id}/status`, { token: admin, body: { status: 'resolved' } });
  assert.equal(closed.status, 'resolved');
  await call('POST', `/v1/admin/tickets/${tk.id}/status`, { token: admin, body: { status: 'nope' }, expect: 400 });
  await call('POST', '/v1/admin/tickets/999999/status', { token: admin, body: { status: 'open' }, expect: 404 });
  assert.match((await call('GET', `/v1/admin/orders/${o1.id}`, { token: admin })).order.customerPhone, /\d{10}/);

  // Capacity: today's override below what's already taken blocks new orders.
  const stats = await call('GET', '/v1/vendor/stats', { token: ctx.ven });
  assert.equal(stats.punchedIn, true);
  assert.equal(stats.openNow, true);
  assert.equal(stats.todayCapacity, 300);
  assert.ok(stats.piecesToday >= 2);
  assert.ok(stats.completedTotal >= 1);
  assert.equal(stats.expressLimit, 6);
  await call('PUT', '/v1/vendor/capacity/today', { token: ctx.ven, body: { pieces: stats.piecesToday } });
  const o2 = await book({ under: 1 });
  assert.equal(o2.laundryName, null);
  assert.equal((await call('GET', '/v1/vendor/stats', { token: ctx.ven })).todayCapacity, stats.piecesToday);
  await call('PUT', '/v1/vendor/capacity/today', { token: ctx.ven, body: { pieces: 1000 } });

  // Punched out: no new orders, Express shows closed.
  await call('PUT', '/v1/vendor/punch', { token: ctx.ven, body: { punchedIn: false } });
  const o3 = await book({ under: 1 });
  assert.equal(o3.laundryName, null);
  assert.equal((await call('GET', '/v1/availability')).expressAvailable, false);
  await call('PUT', '/v1/vendor/punch', { token: ctx.ven, body: { punchedIn: true } });
  assert.equal((await call('GET', '/v1/availability')).expressAvailable, true);

  const hist = await call('GET', '/v1/vendor/orders?scope=history', { token: ctx.ven });
  assert.ok(hist.length >= 1);
  assert.ok(hist.every((o) => ['delivered', 'cancelled'].includes(o.status)));

  const bad = await call('PATCH', '/v1/vendor/settings', { token: ctx.ven, body: { hours: { '1': { open: '22:00', close: '09:00' } } }, expect: 400 });
  assert.equal(bad.error.code, 'bad_hours');
  const closedSun = await call('PATCH', '/v1/vendor/settings', { token: ctx.ven, body: { hours: { '7': null } } });
  assert.equal(closedSun.hours['7'], null);
  assert.equal(closedSun.punchedIn, true);
});

test('round 4: address CRUD, vendor edit, rate groups, no-laundry alert, delete account', async () => {
  const cust = (await login('9820033333')).token;
  await call('POST', '/v1/me/role', { token: cust, body: { role: 'customer' } });
  await call('PATCH', '/v1/me', { token: cust, body: { name: 'Temp User', email: 't@example.com' } });
  const addr = { id: '', label: 'home', building: 'C-5', area: 'Powai', city: 'Mumbai', pincode: '400076', lat: 19.1176, lng: 72.906 };
  const a = await call('POST', '/v1/me/addresses', { token: cust, body: addr });
  const ed = await call('PATCH', `/v1/me/addresses/${a.id}`, { token: cust, body: { ...addr, building: 'C-6', landmark: 'Near gate' } });
  assert.equal(ed.building, 'C-6');
  await call('PATCH', `/v1/me/addresses/${a.id}`, { token: cust, body: { ...addr, pincode: '12' }, expect: 400 });
  await call('PATCH', `/v1/me/addresses/a_nope`, { token: cust, body: addr, expect: 404 });

  // Vendor edits details; stays approved; phone is ignored.
  const ve = await call('PATCH', '/v1/vendor/me', { token: ctx.ven, body: { shopName: 'Clean Wave Laundry & Co', phone: '9000000000' } });
  assert.equal(ve.shopName, 'Clean Wave Laundry & Co');
  assert.equal(ve.status, 'approved');
  assert.equal(ve.accountNumber, 'XXXXXX4412');
  await call('PATCH', '/v1/vendor/me', { token: ctx.ven, body: { ifsc: 'bad' }, expect: 400 });
  await call('PATCH', '/v1/vendor/me', { token: ctx.ven, body: { shopName: 'Clean Wave Laundry' } });

  const rates = await call('GET', '/v1/vendor/rates', { token: ctx.ven });
  assert.equal(rates.find((r) => r.itemId === 'under').group, 'Wash & fold');
  assert.equal(rates.find((r) => r.itemId === 'shoes').unit, 'pair');

  // No laundry online: order waits, flagged for the admin.
  await call('PUT', '/v1/vendor/punch', { token: ctx.ven, body: { punchedIn: false } });
  const slot = (await call('GET', `/v1/availability?addressId=${a.id}`, { token: cust })).slots.find((s) => !s.full);
  const i = await call('POST', '/v1/orders', { token: cust, body: { speed: 'standard', addressId: a.id, counts: { shirt: 1 }, photos: ['u1', 'u2'], slotId: slot.id } });
  const o = await call('POST', `/v1/orders/${i.orderId}/payment`, {
    token: cust,
    body: { success: true, method: 'upi', gatewayOrderId: i.gatewayOrderId, paymentId: 'p', signature: 'mock' },
  });
  assert.equal(o.status, 'awaitingLaundry');
  const adm = await call('GET', `/v1/admin/orders/${o.id}`, { token: admin });
  assert.match(adm.order.needsAttention, /no_laundry_available/);
  await call('PUT', '/v1/vendor/punch', { token: ctx.ven, body: { punchedIn: true } });

  // Can't delete with an active order.
  const busy = await call('DELETE', '/v1/me', { token: cust, expect: 409 });
  assert.equal(busy.error.code, 'active_orders');
  await call('POST', `/v1/orders/${o.id}/cancel`, { token: cust });
  await call('DELETE', `/v1/me/addresses/${a.id}`, { token: cust });
  assert.equal((await call('GET', '/v1/me/addresses', { token: cust })).length, 0);
  await call('DELETE', '/v1/me', { token: cust });
  await call('GET', '/v1/me', { token: cust, expect: 401 });
  // Order kept for the books; the number can sign up again as a new user.
  assert.equal((await call('GET', `/v1/admin/orders/${o.id}`, { token: admin })).order.status, 'cancelled');
  const again = await login('9820033333');
  assert.equal(again.user.role, null);
  assert.equal(again.user.name, null);

  // A laundry deleting itself is unlisted.
  const l = (await login('9930000003')).token;
  await call('POST', '/v1/me/role', { token: l, body: { role: 'laundry' } });
  await call('POST', '/v1/vendor/application', { token: l, body: { shopName: 'Gone', ownerName: 'X', address: 'Y', lat: 19.1, lng: 72.9 } });
  await call('DELETE', '/v1/me', { token: l });
  const vs = await call('GET', '/v1/admin/vendors?status=deleted', { token: admin });
  assert.equal(vs.length, 1);
  assert.equal(vs[0].accountNumber, null);
});

test('logout ends the session', async () => {
  await call('POST', '/v1/auth/logout', { token: ctx.cust, body: {} });
  await call('GET', '/v1/me', { token: ctx.cust, expect: 401 });
});

test('guest availability needs no sign-in', async () => {
  const st = await call('GET', '/v1/availability');
  assert.equal(typeof st.expressAvailable, 'boolean');
  assert.ok(Array.isArray(st.slots));
  assert.ok(st.expressOpenTill);
  // With an address it still needs a token.
  await call('GET', '/v1/availability?addressId=a_x', { expect: 401 });
});

test('reverse geocode far from Mumbai is not named after a Mumbai place', async () => {
  const t = (await login('9820044444')).token;
  const p = await call('GET', '/v1/places/reverse?lat=25.6&lng=85.1', { token: t });
  assert.equal(p.name, 'Pinned location');
  assert.equal(p.lat, 25.6);
  const z = await call('GET', '/v1/zones/check?lat=25.6&lng=85.1');
  assert.equal(z.serviceable, false);
  assert.equal(z.areaName, 'this area');
});

test('admin login from .env', async () => {
  await call('POST', '/v1/admin/auth/login', { body: { username: 'admin', password: 'wrong-pass' }, expect: 401 });
  await call('POST', '/v1/admin/auth/login', { body: { username: 'nobody', password: 'test-pass-123' }, expect: 401 });
  const s = await call('POST', '/v1/admin/auth/login', { body: { username: ' Admin ', password: 'test-pass-123' } });
  assert.equal(s.username, 'admin');
  assert.equal((await call('GET', '/v1/admin/auth/me', { token: s.token })).username, 'admin');
  await call('GET', '/v1/admin/stats', { token: s.token });
  await call('POST', '/v1/admin/auth/logout', { token: s.token });
  await call('GET', '/v1/admin/stats', { token: s.token, expect: 401 });
  // A random bearer value is not accepted.
  await call('GET', '/v1/admin/stats', { token: 'test-pass-123', expect: 401 });
});

test('customer price = laundry rate + Swoopdry margin', async () => {
  const { customerPrice, roundUp } = await import('../src/lib/customerPrice.js');
  const P = { priceBasis: 'highest', marginType: 'pct', marginValue: 10, roundTo: 5 };
  assert.equal(customerPrice({ rate: 40 }, [40, 50], P).price, 55); // 50 + 10% = 55
  assert.equal(customerPrice({ rate: 40 }, [40, 50], { ...P, priceBasis: 'average' }).price, 50); // 45 + 4.5 -> 50
  assert.equal(customerPrice({ rate: 40, marginType: 'flat', marginValue: 7 }, [40], P).price, 50); // 47 -> 50
  assert.equal(customerPrice({ rate: 40, fixedPrice: 33 }, [40, 50], P).price, 33);
  assert.equal(customerPrice({ rate: 12 }, [], { ...P, marginValue: 0, roundTo: 1 }).price, 12);
  assert.equal(roundUp(44.000001, 1), 44);

  const v = await pool.query(`SELECT id FROM vendors WHERE status = 'approved' LIMIT 1`);
  assert.ok(v.rows[0], 'an approved laundry');
  await pool.query(`INSERT INTO vendor_rates (vendor_id, item_id, rate) VALUES ($1, 'shirt', 1000)
                    ON CONFLICT (vendor_id, item_id) DO UPDATE SET rate = 1000`, [v.rows[0].id]);
  await call('PATCH', '/v1/admin/settings', { token: admin, body: { pricing: { marginType: 'pct', marginValue: 10, roundTo: 5 } } });
  const shirt = () => call('GET', '/v1/catalog/items').then((l) => l.find((i) => i.id === 'shirt'));
  assert.equal((await shirt()).rate, 1100);
  const adm = (await call('GET', '/v1/admin/catalog', { token: admin })).find((i) => i.id === 'shirt');
  assert.equal(adm.rate, 40); // base laundry rate unchanged
  assert.equal(adm.maxLaundryRate, 1000);
  assert.equal(adm.customerPrice, 1100);
  // Per-item flat margin, then a fixed price override.
  const body = { name: 'Shirts', group: 'Wash + Iron', rate: 40, unit: 'piece', sort: 0, active: true, marginType: 'flat', marginValue: 20 };
  let list = await call('PUT', '/v1/admin/catalog/shirt', { token: admin, body });
  assert.equal(list.find((i) => i.id === 'shirt').customerPrice, 1020);
  list = await call('PUT', '/v1/admin/catalog/shirt', { token: admin, body: { ...body, fixedPrice: 45 } });
  assert.equal(list.find((i) => i.id === 'shirt').customerPrice, 45);
  assert.equal((await shirt()).rate, 45);
  await call('PUT', '/v1/admin/catalog/shirt', { token: admin, body: { ...body, marginType: 'bogus' }, expect: 400 });
  // Reset.
  await call('PUT', '/v1/admin/catalog/shirt', { token: admin, body: { ...body, marginType: null } });
  await call('PATCH', '/v1/admin/settings', { token: admin, body: { pricing: { marginValue: 0, roundTo: 1 } } });
  await pool.query(`DELETE FROM vendor_rates WHERE item_id = 'shirt' AND rate = 1000`);
  assert.equal((await shirt()).rate, 40);
});
