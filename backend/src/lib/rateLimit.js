import { tooMany } from './errors.js';

/// Small in-memory limiter per client IP (one API process, so this is enough).
export function ipLimit({ windowMs, max, message = 'Too many requests. Please wait a bit.' }) {
  const hits = new Map();
  setInterval(() => {
    const cutoff = Date.now() - windowMs;
    for (const [k, list] of hits) {
      const kept = list.filter((t) => t > cutoff);
      if (kept.length) hits.set(k, kept);
      else hits.delete(k);
    }
  }, windowMs).unref();
  return (req, _res, next) => {
    const now = Date.now();
    const list = (hits.get(req.ip) ?? []).filter((t) => t > now - windowMs);
    if (list.length >= max) throw tooMany(message);
    list.push(now);
    hits.set(req.ip, list);
    next();
  };
}
