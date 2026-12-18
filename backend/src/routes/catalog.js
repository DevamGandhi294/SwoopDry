import { Router } from 'express';
import { one, query } from '../db.js';
import { requireUser } from '../lib/auth.js';
import { notFound } from '../lib/errors.js';
import { checkZone, distanceKm } from '../lib/geo.js';
import { PLACES } from '../lib/places.js';
import { buildSlots, expressOpenNow, hourLabel } from '../lib/slots.js';
import * as v from '../lib/validate.js';
import { candidateVendors, expressCapacityLeft } from '../services/orders.js';
import { getCatalog, getSetting } from '../settings.js';

export const catalogRoutes = Router();

// GET /v1/catalog/items -> [ItemType]
catalogRoutes.get('/catalog/items', async (_req, res) => {
  res.json(await getCatalog());
});

// GET /v1/catalog/services -> [ServiceRate]
catalogRoutes.get('/catalog/services', async (_req, res) => {
  res.json(await getSetting('serviceRates'));
});

// GET /v1/places/search?q=powai -> [Place]
catalogRoutes.get('/places/search', requireUser, async (req, res) => {
  const q = String(req.query.q ?? '').trim().toLowerCase();
  if (!q) return res.json([]);
  res.json(PLACES.filter((p) => p.name.toLowerCase().includes(q) || p.pincode.startsWith(q)).slice(0, 10));
});

// GET /v1/places/reverse?lat=&lng= -> Place (nearest known locality)
catalogRoutes.get('/places/reverse', requireUser, async (req, res) => {
  const lat = v.num(req.query.lat, 'lat', { min: -90, max: 90 });
  const lng = v.num(req.query.lng, 'lng', { min: -180, max: 180 });
  let best = PLACES[0];
  let bestD = Infinity;
  for (const p of PLACES) {
    const d = distanceKm(lat, lng, p.lat, p.lng);
    if (d < bestD) [best, bestD] = [p, d];
  }
  // Keep the phone's exact pin, name it after the nearest locality.
  res.json({ ...best, lat, lng });
});

// GET /v1/zones/check?lat=&lng= -> ServiceCheck
catalogRoutes.get('/zones/check', async (req, res) => {
  const lat = v.num(req.query.lat, 'lat', { min: -90, max: 90 });
  const lng = v.num(req.query.lng, 'lng', { min: -180, max: 180 });
  const zones = await getSetting('zones');
  const z = checkZone(lat, lng, zones);
  let areaName = z.nearestArea ?? 'this area';
  let nearest = Infinity;
  for (const p of PLACES) {
    const d = distanceKm(lat, lng, p.lat, p.lng);
    if (d < nearest) [nearest, areaName] = [d, p.name.split(',').at(-1).trim()];
  }
  res.json({
    serviceable: z.serviceable,
    areaName,
    nearestLaundryKm: z.nearestKm,
    radiusKm: zones.radiusKm,
    liveAreas: zones.areas.map((a) => a.name),
  });
});

// POST /v1/waitlist { name, lat, lng }
catalogRoutes.post('/waitlist', requireUser, async (req, res) => {
  await query('INSERT INTO waitlist (user_id, name, lat, lng) VALUES ($1, $2, $3, $4)', [
    req.user.id,
    v.str(req.body.name, 'name', { max: 200 }),
    v.num(req.body.lat, 'lat', { min: -90, max: 90 }),
    v.num(req.body.lng, 'lng', { min: -180, max: 180 }),
  ]);
  res.json({ ok: true });
});

/// What can be booked right now for an address.
export async function serviceStatus(address) {
  const service = await getSetting('service');
  const now = new Date();
  // No address (guest home screen): Express is open if any laundry can take it.
  const vendors = address
    ? (await candidateVendors(address.lat, address.lng, { express: true })).slice(0, 1)
    : await candidateVendors(0, 0, { express: true });
  let expressAvailable = false;
  if (expressOpenNow(now, service)) {
    for (const ven of vendors) {
      if ((await expressCapacityLeft(ven)) > 0) {
        expressAvailable = true;
        break;
      }
    }
  }
  return {
    expressAvailable,
    expressOpenTill: hourLabel(service.expressCloseHour),
    nextExpressAt: hourLabel(service.expressOpenHour),
    expressPickupMinutes: service.expressPickupMinutes,
    expressReturnHours: service.expressReturnHours,
    slots: buildSlots(now, service),
  };
}

// GET /v1/availability?addressId= -> ServiceStatus
// Without addressId (guests, no token needed): general status for the service area.
catalogRoutes.get('/availability', async (req, res, next) => {
  if (!req.query.addressId) return res.json(await serviceStatus(null));
  return requireUser(req, res, next);
}, async (req, res) => {
  const a = await one('SELECT data FROM addresses WHERE id = $1 AND user_id = $2', [
    String(req.query.addressId ?? ''),
    req.user.id,
  ]);
  if (!a) throw notFound('Address not found');
  res.json(await serviceStatus(a.data));
});
