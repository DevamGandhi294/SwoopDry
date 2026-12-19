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

/// /v1/admin/*: an admin session (username + password login) or the
/// ADMIN_TOKEN from .env (backup, for scripts and first setup).
export async function requireAdmin(req, _res, next) {
  const token = bearer(req);
  if (!token) throw unauthorized('Admin sign-in required');
  const want = config.adminToken;
  if (want) {
    const a = Buffer.from(sha256(token));
    const b = Buffer.from(sha256(want));
    if (crypto.timingSafeEqual(a, b)) {
      req.admin = { id: null, username: 'token' };
      return next();
    }
  }
  const s = await one(
    `SELECT a.id, a.username FROM admin_sessions s JOIN admin_users a ON a.id = s.admin_id
     WHERE s.token_hash = $1 AND s.expires_at > now()`,
    [sha256(token)],
  );
  if (!s) throw unauthorized('Admin sign-in required');
  req.admin = s;
  req.adminTokenHash = sha256(token);
  next();
}
