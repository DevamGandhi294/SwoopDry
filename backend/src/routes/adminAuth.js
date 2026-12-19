import crypto from 'node:crypto';
import { Router } from 'express';
import { config } from '../config.js';
import { query } from '../db.js';
import { adminLoginHash, requireAdmin } from '../lib/auth.js';
import { ApiError, unauthorized } from '../lib/errors.js';
import { randomToken, sha256 } from '../lib/ids.js';
import { ipLimit } from '../lib/rateLimit.js';

/// Admin panel sign-in: one login, ADMIN_USERNAME + ADMIN_PASSWORD in .env.
export const adminAuthRoutes = Router();

const SESSION_DAYS = 30;
const same = (a, b) => crypto.timingSafeEqual(Buffer.from(sha256(a)), Buffer.from(sha256(b)));

// POST /v1/admin/auth/login { username, password } -> { token, username }
adminAuthRoutes.post('/login', ipLimit({ windowMs: 15 * 60_000, max: 10, message: 'Too many tries. Wait 15 minutes.' }), async (req, res) => {
  const { username: wantUser, password: wantPass } = config.admin;
  if (!wantUser || !wantPass) throw new ApiError(503, 'admin_not_set', 'Admin login is not set up on the server (ADMIN_USERNAME / ADMIN_PASSWORD).');
  const username = String(req.body?.username ?? '').trim();
  const password = String(req.body?.password ?? '');
  const okUser = same(username.toLowerCase(), wantUser.toLowerCase());
  const okPass = same(password, wantPass);
  if (!okUser || !okPass) throw unauthorized('Wrong username or password');
  const token = randomToken();
  await query(`INSERT INTO admin_sessions (token_hash, login_hash, expires_at) VALUES ($1, $2, now() + $3::interval)`, [
    sha256(token),
    adminLoginHash(),
    `${SESSION_DAYS} days`,
  ]);
  await query('DELETE FROM admin_sessions WHERE expires_at < now() OR login_hash <> $1', [adminLoginHash()]);
  res.json({ token, username: wantUser });
});

// GET /v1/admin/auth/me -> { username }
adminAuthRoutes.get('/me', requireAdmin, (req, res) => {
  res.json({ username: req.admin.username });
});

// POST /v1/admin/auth/logout
adminAuthRoutes.post('/logout', requireAdmin, async (req, res) => {
  await query('DELETE FROM admin_sessions WHERE token_hash = $1', [req.adminTokenHash]);
  res.json({ ok: true });
});
