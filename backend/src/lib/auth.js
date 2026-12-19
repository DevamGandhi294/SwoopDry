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

/// sha256 of the current .env admin login; stored on each admin session.
export function adminLoginHash() {
  return sha256(`${config.admin.username}\n${config.admin.password}`);
}

/// /v1/admin/*: a session from POST /v1/admin/auth/login.
export async function requireAdmin(req, _res, next) {
  const token = bearer(req);
  if (!token || !config.admin.password) throw unauthorized('Admin sign-in required');
  const s = await one('SELECT token_hash FROM admin_sessions WHERE token_hash = $1 AND login_hash = $2 AND expires_at > now()', [
    sha256(token),
    adminLoginHash(),
  ]);
  if (!s) throw unauthorized('Admin sign-in required');
  req.admin = { username: config.admin.username };
  req.adminTokenHash = s.token_hash;
  next();
}
