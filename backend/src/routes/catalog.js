import { Router } from 'express';
import { one, query } from '../db.js';
import { requireUser } from '../lib/auth.js';
import { notFound } from '../lib/errors.js';
import { checkZone } from '../lib/geo.js';
import { reverseGeocode, searchPlaces } from '../providers/geocode.js';
import { buildSlots, expressOpenNow, hourLabel } from '../lib/slots.js';
import * as v from '../lib/validate.js';
import { candidateVendors } from '../services/orders.js';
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

// GET /v1/places/search?q=powai -> [Place {name, city, state, pincode, lat, lng}] (OpenStreetMap)
catalogRoutes.get('/places/search', requireUser, async (req, res) => {
  const q = String(req.query.q ?? '').trim().slice(0, 100);
  if (q.length < 2) return res.json([]);
  res.json(await searchPlaces(q));
});

// GET /v1/places/reverse?lat=&lng= -> Place for the phone's GPS pin (OpenStreetMap)
catalogRoutes.get('/places/reverse', requireUser, async (req, res) => {
  const lat = v.num(req.query.lat, 'lat', { min: -90, max: 90 });
  const lng = v.num(req.query.lng, 'lng', { min: -180, max: 180 });
  res.json(await reverseGeocode(lat, lng));
});

// GET /v1/zones/check?lat=&lng= -> ServiceCheck
catalogRoutes.get('/zones/check', async (req, res) => {
  const lat = v.num(req.query.lat, 'lat', { min: -90, max: 90 });
  const lng = v.num(req.query.lng, 'lng', { min: -180, max: 180 });
  const zones = await getSetting('zones');
  const z = checkZone(lat, lng, zones);
  const place = await reverseGeocode(lat, lng);
  const areaName = place.name !== 'Pinned location' ? place.name : place.city || 'this area';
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
  // Express is open if some laundry is punched in, open and under its Express
  // limit (with no address, e.g. the guest home screen, any laundry counts).
  const p = address ?? { lat: 0, lng: 0 };
  const expressAvailable =
    expressOpenNow(now, service) && (await candidateVendors(p.lat, p.lng, { express: true })).length > 0;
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
