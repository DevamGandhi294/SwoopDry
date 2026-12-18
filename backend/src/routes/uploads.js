import fs from 'node:fs';
import path from 'node:path';
import { Router } from 'express';
import multer from 'multer';
import { config } from '../config.js';
import { query } from '../db.js';
import { badRequest } from '../lib/errors.js';
import { newId } from '../lib/ids.js';

export const uploadRoutes = Router();

const PURPOSES = /^[a-z0-9_-]{1,40}$/i;
const TYPES = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/heic': 'heic' };

fs.mkdirSync(config.uploadDir, { recursive: true });

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: config.maxUploadMb * 1024 * 1024, files: 1 },
});

function sniff(buf) {
  if (buf.length > 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg';
  if (buf.length > 8 && buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])))
    return 'image/png';
  if (buf.length > 12 && buf.toString('ascii', 0, 4) === 'RIFF' && buf.toString('ascii', 8, 12) === 'WEBP')
    return 'image/webp';
  if (buf.length > 12 && buf.toString('ascii', 4, 8) === 'ftyp') return 'image/heic';
  return null;
}

// POST /v1/uploads  multipart: file, purpose -> { url }
// File names are long random ids, so links can't be guessed.
uploadRoutes.post('/', upload.single('file'), async (req, res) => {
  if (!req.file) throw badRequest('file is required');
  const purpose = String(req.body.purpose ?? 'photo');
  if (!PURPOSES.test(purpose)) throw badRequest('purpose is not valid');
  const mime = sniff(req.file.buffer);
  if (!mime) throw badRequest('Only photos (JPEG, PNG, WebP, HEIC) can be uploaded', 'bad_file');
  const id = newId('ph');
  const fileName = `${id}.${TYPES[mime]}`;
  await fs.promises.writeFile(path.join(config.uploadDir, fileName), req.file.buffer);
  await query('INSERT INTO uploads (id, user_id, purpose, file_name, mime, bytes) VALUES ($1,$2,$3,$4,$5,$6)', [
    id,
    req.user.id,
    purpose,
    fileName,
    mime,
    req.file.size,
  ]);
  res.json({ url: `${config.publicBaseUrl}/uploads/${fileName}` });
});
