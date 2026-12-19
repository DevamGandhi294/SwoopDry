import { config } from '../config.js';
import { distanceKm } from '../lib/geo.js';
import { PLACES } from '../lib/places.js';

// Place search and reverse geocoding.
//   nominatim = OpenStreetMap Nominatim (public server: max 1 request/second,
//               a real User-Agent, results cached). Point NOMINATIM_URL at our
//               own Nominatim later; a Photon server needs a small adapter.
//   builtin   = the small Mumbai list in lib/places.js (tests, offline dev).
// Every result: { name, city, state, pincode, lat, lng }.

const UA = 'Swoopdry/1.0 (in.swoopdry.app)';
const TTL_MS = 24 * 3600_000;
const MAX_CACHE = 5000;
const cache = new Map();

function cached(key) {
  const hit = cache.get(key);
  if (!hit) return undefined;
  if (Date.now() - hit.at > TTL_MS) {
    cache.delete(key);
    return undefined;
  }
  return hit.value;
}

function remember(key, value) {
  if (cache.size >= MAX_CACHE) cache.delete(cache.keys().next().value);
  cache.set(key, { at: Date.now(), value });
  return value;
}

// One request at a time, at least 1.1 s apart (Nominatim usage policy).
let chain = Promise.resolve();
let last = 0;
function throttled(fn) {
  const run = chain.then(async () => {
    const wait = last + 1100 - Date.now();
    if (wait > 0) await new Promise((r) => setTimeout(r, wait));
    last = Date.now();
    return fn();
  });
  chain = run.catch(() => {});
  return run;
}

async function nominatim(path, params) {
  const url = new URL(path, config.geocode.nominatimUrl.replace(/\/?$/, '/'));
  for (const [k, v] of Object.entries({ format: 'jsonv2', addressdetails: 1, 'accept-language': 'en', ...params })) {
    url.searchParams.set(k, String(v));
  }
  return throttled(async () => {
    const res = await fetch(url, { headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(6000) });
    if (!res.ok) throw new Error(`Nominatim ${res.status}`);
    return res.json();
  });
}

function toPlace(r, lat, lng) {
  const a = r.address ?? {};
  const name =
    a.suburb || a.neighbourhood || a.quarter || a.city_district || a.village || a.town || a.hamlet ||
    a.city || r.name || (r.display_name ?? '').split(',')[0] || 'Pinned location';
  return {
    name,
    city: a.city || a.town || a.village || a.municipality || a.county || a.state_district || '',
    state: a.state || '',
    pincode: (a.postcode || '').replace(/\s/g, ''),
    lat: lat ?? Number(r.lat),
    lng: lng ?? Number(r.lon),
  };
}

function builtinReverse(lat, lng) {
  let best = null;
  let bestD = Infinity;
  for (const p of PLACES) {
    const d = distanceKm(lat, lng, p.lat, p.lng);
    if (d < bestD) [best, bestD] = [p, d];
  }
  // Far from every known place: don't pretend it's in Mumbai.
  if (!best || bestD > 5) return { name: 'Pinned location', city: '', state: '', pincode: '', lat, lng };
  return { ...best, state: 'Maharashtra', lat, lng };
}

function builtinSearch(q) {
  const s = q.toLowerCase();
  return PLACES.filter((p) => p.name.toLowerCase().includes(s) || p.pincode.startsWith(s))
    .slice(0, 10)
    .map((p) => ({ ...p, state: 'Maharashtra' }));
}

const useNominatim = () => config.geocode.provider === 'nominatim';

export async function reverseGeocode(lat, lng) {
  if (!useNominatim()) return builtinReverse(lat, lng);
  const key = `r:${lat.toFixed(4)},${lng.toFixed(4)}`; // ~11 m grid
  const hit = cached(key);
  if (hit) return { ...hit, lat, lng };
  try {
    const r = await nominatim('reverse', { lat, lon: lng, zoom: 16 });
    if (r?.error) return remember(key, { name: 'Pinned location', city: '', state: '', pincode: '', lat, lng });
    return { ...remember(key, toPlace(r, lat, lng)), lat, lng };
  } catch (e) {
    console.error('[geocode] reverse failed:', e.message);
    return builtinReverse(lat, lng);
  }
}

export async function searchPlaces(q) {
  if (!useNominatim()) return builtinSearch(q);
  const key = `s:${q.toLowerCase()}`;
  const hit = cached(key);
  if (hit) return hit;
  try {
    const rows = await nominatim('search', { q, countrycodes: 'in', limit: 8 });
    return remember(key, (Array.isArray(rows) ? rows : []).map((r) => toPlace(r)));
  } catch (e) {
    console.error('[geocode] search failed:', e.message);
    return builtinSearch(q);
  }
}
