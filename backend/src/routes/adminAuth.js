import { Router } from 'express';
import { one, query } from '../db.js';
import { requireAdmin } from '../lib/auth.js';
import { badRequest, unauthorized } from '../lib/errors.js';
import { randomToken, sha256 } from '../lib/ids.js';
import { checkPassword, hashPassword, normalizeUsername, passwordProblem } from '../lib/passwords.js';
import { ipLimit } from '../lib/rateLimit.js';

/// Admin panel sign-in. Create the first login on the server with:
///   docker compose exec api node src/scripts/admin-user.js <username>
export const adminAuthRoutes = Router();

const SESSION_DAYS = 30;
// Spend the same time on unknown usernames as on real ones.
const DUMMY_HASH = await hashPassword('not-a-real-password');

// POST /v1/admin/auth/login { username, password } -> { token, username }
adminAuthRoutes.post('/login', ipLimit({ windowMs: 15 * 60_000, max: 10, message: 'Too many tries. Wait 15 minutes.' }), async (req, res) => {
  const username = normalizeUsername(req.body?.username);
  const password = typeof req.body?.password === 'string' ? req.body.password : '';
  const user = username ? await one('SELECT * FROM admin_users WHERE username = $1', [username]) : null;
  const ok = await checkPassword(password, user?.password_hash ?? DUMMY_HASH);
  if (!user || !ok) throw unauthorized('Wrong username or password');
  const token = randomToken();
  await query(`INSERT INTO admin_sessions (token_hash, admin_id, expires_at) VALUES ($1, $2, now() + $3::interval)`, [
    sha256(token),
    user.id,
    `${SESSION_DAYS} days`,
  ]);
  await query('UPDATE admin_users SET last_login_at = now() WHERE id = $1', [user.id]);
  await query('DELETE FROM admin_sessions WHERE expires_at < now()');
  res.json({ token, username: user.username });
});

// GET /v1/admin/auth/me -> { username }
adminAuthRoutes.get('/me', requireAdmin, (req, res) => {
  res.json({ username: req.admin.username });
});

// POST /v1/admin/auth/logout
adminAuthRoutes.post('/logout', requireAdmin, async (req, res) => {
  if (req.adminTokenHash) await query('DELETE FROM admin_sessions WHERE token_hash = $1', [req.adminTokenHash]);
  res.json({ ok: true });
});

// POST /v1/admin/auth/password { current, next } -> signs out other sessions
adminAuthRoutes.post('/password', requireAdmin, async (req, res) => {
  if (!req.admin.id) throw badRequest('Sign in with your username to change your password');
  const user = await one('SELECT * FROM admin_users WHERE id = $1', [req.admin.id]);
  if (!(await checkPassword(String(req.body?.current ?? ''), user.password_hash))) {
    throw badRequest('Current password is wrong', 'bad_password');
  }
  const problem = passwordProblem(req.body?.next);
  if (problem) throw badRequest(problem, 'weak_password');
  await query('UPDATE admin_users SET password_hash = $2 WHERE id = $1', [user.id, await hashPassword(req.body.next)]);
  await query('DELETE FROM admin_sessions WHERE admin_id = $1 AND token_hash <> $2', [user.id, req.adminTokenHash]);
  res.json({ ok: true });
});
