import { badRequest } from './errors.js';

/// 10-digit Indian mobile starting 6-9, without +91.
export function phone(v, field = 'phone') {
  const s = String(v ?? '').replace(/\D/g, '').replace(/^91(?=\d{10}$)/, '');
  if (!/^[6-9]\d{9}$/.test(s)) throw badRequest('Enter a valid 10-digit mobile number', 'bad_phone');
  return s;
}

export function str(v, field, { required = true, max = 500 } = {}) {
  if (v === undefined || v === null || (typeof v === 'string' && v.trim() === '')) {
    if (required) throw badRequest(`${field} is required`);
    return null;
  }
  if (typeof v !== 'string') throw badRequest(`${field} must be text`);
  const t = v.trim();
  if (t.length > max) throw badRequest(`${field} is too long`);
  return t;
}

export function num(v, field, { required = true, min = -Infinity, max = Infinity } = {}) {
  if (v === undefined || v === null) {
    if (required) throw badRequest(`${field} is required`);
    return null;
  }
  const n = Number(v);
  if (!Number.isFinite(n) || n < min || n > max) throw badRequest(`${field} is not valid`);
  return n;
}

export function int(v, field, opts) {
  const n = num(v, field, opts);
  if (n !== null && !Number.isInteger(n)) throw badRequest(`${field} must be a whole number`);
  return n;
}

export function oneOf(v, field, list) {
  if (!list.includes(v)) throw badRequest(`${field} must be one of: ${list.join(', ')}`);
  return v;
}

export function strList(v, field, { max = 20 } = {}) {
  if (v == null) return [];
  if (!Array.isArray(v) || v.length > max || v.some((x) => typeof x !== 'string')) {
    throw badRequest(`${field} must be a list of text`);
  }
  return v;
}
