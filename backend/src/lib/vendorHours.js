// Laundry opening hours, punch-in and daily capacity. India time (TZ is set in config.js).

export const DAY_KEYS = ['1', '2', '3', '4', '5', '6', '7']; // 1 = Monday ... 7 = Sunday
export const DEFAULT_HOURS = Object.fromEntries(DAY_KEYS.map((d) => [d, { open: '09:00', close: '21:00' }]));

export const DEFAULT_VENDOR_SETTINGS = {
  autoAccept: true,
  express: true,
  expressSlots: 6, // Express orders per day
  capacityPieces: 300, // default pieces per day
  radiusKm: 5,
  hours: DEFAULT_HOURS,
  punchedIn: false,
  todayCapacity: null, // { date: 'YYYY-MM-DD', pieces } overrides capacityPieces for that day
};

export const ymd = (d) =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

export const dayKey = (d) => String(((d.getDay() + 6) % 7) + 1);

const minutes = (hhmm) => {
  const [h, m] = hhmm.split(':').map(Number);
  return h * 60 + m;
};

/// Fills in defaults and drops old fields (opens/closes/days/accepting).
export function normalizeSettings(s = {}) {
  const out = { ...DEFAULT_VENDOR_SETTINGS };
  for (const k of Object.keys(DEFAULT_VENDOR_SETTINGS)) if (s[k] !== undefined) out[k] = s[k];
  out.hours = { ...DEFAULT_HOURS, ...(s.hours ?? {}) };
  return out;
}

export function todayHours(settings, now = new Date()) {
  return settings.hours?.[dayKey(now)] ?? null;
}

export function openNow(settings, now = new Date()) {
  const h = todayHours(settings, now);
  if (!h) return false;
  const m = now.getHours() * 60 + now.getMinutes();
  return m >= minutes(h.open) && m < minutes(h.close);
}

/// True once today's closing time has passed (or the shop is closed today).
export function closedForToday(settings, now = new Date()) {
  const h = todayHours(settings, now);
  if (!h) return true;
  return now.getHours() * 60 + now.getMinutes() >= minutes(h.close);
}

export function capacityToday(settings, now = new Date()) {
  const t = settings.todayCapacity;
  return t && t.date === ymd(now) ? t.pieces : settings.capacityPieces;
}

export function isHHMM(s) {
  return typeof s === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(s);
}

export function validHours(hours) {
  if (!hours || typeof hours !== 'object' || Array.isArray(hours)) return false;
  for (const [k, v] of Object.entries(hours)) {
    if (!DAY_KEYS.includes(k)) return false;
    if (v === null) continue;
    if (!v || !isHHMM(v.open) || !isHHMM(v.close) || minutes(v.open) >= minutes(v.close)) return false;
  }
  return true;
}
