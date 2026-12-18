import crypto from 'node:crypto';
import { config } from '../config.js';
import { one } from '../db.js';
import { forbidden, unauthorized } from './errors.js';
import { sha256 } from './ids.js';

function bearer(req) {
  const h = req.get('authorization') || '';
  const m = /^Bearer\s+(.+)$/i.exec(h);
  return m ? m[1].trim() : null;
}

/// Sets req.user from the session token, or throws 401 { code: unauthorized }.
export async function requireUser(req, _res, next) {
  const token = bearer(req);
  if (!token) throw unauthorized();
  const user = await one(
    `SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id
     WHERE s.token_hash = $1 AND s.expires_at > now()`,
    [sha256(token)],
  );
  if (!user) throw unauthorized();
  req.user = user;
  req.tokenHash = sha256(token);
  next();
}

export function requireRole(role) {
  return (req, _res, next) => {
    if (req.user.role !== role) {
      throw forbidden(role === 'laundry' ? 'This is for laundry partners' : 'This is for customers', 'wrong_role');
    }
    next();
  };
}

/// /v1/admin/* until the admin panel has its own login.
export function requireAdmin(req, _res, next) {
  const token = bearer(req);
  const want = config.adminToken;
  if (!want || !token) throw unauthorized('Admin token required');
  const a = Buffer.from(sha256(token));
  const b = Buffer.from(sha256(want));
  if (!crypto.timingSafeEqual(a, b)) throw unauthorized('Admin token required');
  next();
}
