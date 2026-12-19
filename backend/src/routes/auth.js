import { Router } from 'express';
import { config } from '../config.js';
import { one, query, tx } from '../db.js';
import { requireUser } from '../lib/auth.js';
import { ApiError, badRequest } from '../lib/errors.js';
import { newId, randomToken, sha256, shortCode } from '../lib/ids.js';
import { ipLimit } from '../lib/rateLimit.js';
import { userJson } from '../lib/serialize.js';
import * as v from '../lib/validate.js';
import { providers } from '../providers/index.js';
import { ordersPlaced } from '../services/orders.js';

export const authRoutes = Router();

const OTP_TTL_MIN = 5;
const MAX_CODES = 3; // per 10 minutes
const MAX_WRONG = 5;
const LOCK_MIN = 15;

const otpHash = (phone, code) => sha256(`${phone}:${code}`);

authRoutes.use(ipLimit({ windowMs: 10 * 60_000, max: 40 }));

// POST /v1/auth/otp { phone, channel: whatsapp|sms } -> { sent, retryAfterSec?, message? }
authRoutes.post('/otp', async (req, res) => {
  const phone = v.phone(req.body.phone);
  const channel = req.body.channel === 'sms' ? 'sms' : 'whatsapp';

  const recent = await query(
    `SELECT created_at FROM otp_codes WHERE phone = $1 AND created_at > now() - interval '10 minutes'
     ORDER BY created_at ASC`,
    [phone],
  );
  if (recent.rows.length >= MAX_CODES) {
    const first = new Date(recent.rows[0].created_at).getTime();
    const waitSec = Math.max(1, Math.ceil((first + 10 * 60_000 - Date.now()) / 1000));
    return res.json({
      sent: false,
      retryAfterSec: waitSec,
      message: `Too many codes. Try again in ${Math.ceil(waitSec / 60)} min.`,
    });
  }

  const code = providers.otp.generateCode();
  await query(
    `INSERT INTO otp_codes (phone, code_hash, channel, expires_at)
     VALUES ($1, $2, $3, now() + make_interval(mins => $4))`,
    [phone, otpHash(phone, code), channel, OTP_TTL_MIN],
  );
  try {
    await providers.otp.send(phone, code, channel);
  } catch (e) {
    console.error('[otp] send failed:', e.message);
    throw new ApiError(502, 'otp_send_failed', 'Could not send the code. Please try again.');
  }
  res.json({ sent: true });
});

// POST /v1/auth/verify { phone, code, whatsappUpdates } -> { token, user }
authRoutes.post('/verify', async (req, res) => {
  const phone = v.phone(req.body.phone);
  const code = String(req.body.code ?? '').trim();
  if (!/^\d{6}$/.test(code)) throw badRequest('Enter the 6-digit code', 'wrong_code');

  const state = await one('SELECT * FROM otp_state WHERE phone = $1', [phone]);
  if (state?.locked_until && new Date(state.locked_until) > new Date()) {
    throw new ApiError(429, 'locked', 'Too many wrong codes. Try again in 15 minutes.');
  }

  const match = await one(
    `SELECT id FROM otp_codes WHERE phone = $1 AND code_hash = $2 AND used_at IS NULL
     AND expires_at > now() ORDER BY created_at DESC LIMIT 1`,
    [phone, otpHash(phone, code)],
  );

  if (!match) {
    const anyLive = await one(
      `SELECT 1 AS x FROM otp_codes WHERE phone = $1 AND used_at IS NULL AND expires_at > now() LIMIT 1`,
      [phone],
    );
    const n = (state?.wrong_tries ?? 0) + 1;
    if (n >= MAX_WRONG) {
      await query(
        `INSERT INTO otp_state (phone, wrong_tries, locked_until)
         VALUES ($1, 0, now() + make_interval(mins => $2))
         ON CONFLICT (phone) DO UPDATE SET wrong_tries = 0, locked_until = EXCLUDED.locked_until`,
        [phone, LOCK_MIN],
      );
      throw new ApiError(429, 'locked', 'Too many wrong codes. Try again in 15 minutes.');
    }
    await query(
      `INSERT INTO otp_state (phone, wrong_tries) VALUES ($1, $2)
       ON CONFLICT (phone) DO UPDATE SET wrong_tries = $2`,
      [phone, n],
    );
    if (!anyLive) throw badRequest('That code has expired. Ask for a new one.', 'code_expired');
    throw badRequest(`That code is not right. ${MAX_WRONG - n} tries left.`, 'wrong_code');
  }

  const whatsappUpdates = req.body.whatsappUpdates !== false;
  const token = randomToken();
  const user = await tx(async (c) => {
    await c.query('UPDATE otp_codes SET used_at = now() WHERE id = $1', [match.id]);
    await c.query('DELETE FROM otp_state WHERE phone = $1', [phone]);
    let u = (await c.query('SELECT * FROM users WHERE phone = $1', [phone])).rows[0];
    if (!u) {
      u = (
        await c.query(
          `INSERT INTO users (id, phone, whatsapp_updates, my_referral_code)
           VALUES ($1, $2, $3, $4) RETURNING *`,
          [newId('u'), phone, whatsappUpdates, `SWOOP-${phone.slice(6)}${shortCode(2)}`],
        )
      ).rows[0];
    }
    await c.query(
      `INSERT INTO sessions (token_hash, user_id, expires_at)
       VALUES ($1, $2, now() + make_interval(days => $3))`,
      [sha256(token), u.id, config.sessionDays],
    );
    return u;
  });

  res.json({ token, user: userJson(user, await ordersPlaced(user.id)) });
});

authRoutes.post('/logout', requireUser, async (req, res) => {
  await query('DELETE FROM sessions WHERE token_hash = $1', [req.tokenHash]);
  res.json({ ok: true });
});
