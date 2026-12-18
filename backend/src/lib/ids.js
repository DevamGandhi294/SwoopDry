import crypto from 'node:crypto';

export const newId = (prefix) => `${prefix}_${crypto.randomBytes(9).toString('base64url')}`;
export const randomToken = () => crypto.randomBytes(32).toString('base64url');
export const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');

const ALPHA = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
/// Readable random code, no 0/O/1/I.
export const shortCode = (n) => Array.from({ length: n }, () => ALPHA[crypto.randomInt(ALPHA.length)]).join('');
