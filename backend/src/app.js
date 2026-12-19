import express from 'express';
import { config } from './config.js';
import { pool } from './db.js';
import { requireAdmin, requireRole, requireUser } from './lib/auth.js';
import { errorHandler, notFound } from './lib/errors.js';
import { adminRoutes } from './routes/admin.js';
import { adminAuthRoutes } from './routes/adminAuth.js';
import { authRoutes } from './routes/auth.js';
import { catalogRoutes } from './routes/catalog.js';
import { meRoutes } from './routes/me.js';
import { orderRoutes } from './routes/orders.js';
import { uploadRoutes } from './routes/uploads.js';
import { vendorRoutes } from './routes/vendor.js';

export function createApp() {
  const app = express();
  app.disable('x-powered-by');
  if (config.trustProxy) app.set('trust proxy', ['loopback', 'uniquelocal']);

  app.use((req, res, next) => {
    res.set({
      'X-Content-Type-Options': 'nosniff',
      'X-Frame-Options': 'DENY',
      'Referrer-Policy': 'no-referrer',
    });
    next();
  });
  app.use(express.json({ limit: '1mb' }));

  // Short access log: method, path, status, time. No bodies (they hold phone numbers).
  app.use((req, res, next) => {
    const t = Date.now();
    const path = req.originalUrl.split('?')[0];
    res.on('finish', () => {
      if (path !== '/health') console.log(`${req.method} ${path} ${res.statusCode} ${Date.now() - t}ms`);
    });
    next();
  });

  app.get('/', (_req, res) => res.json({ name: 'Swoopdry API', version: 'v1' }));
  app.get('/health', async (_req, res) => {
    await pool.query('SELECT 1');
    res.json({ ok: true });
  });

  app.use('/uploads', express.static(config.uploadDir, { index: false, maxAge: '30d', immutable: true }));

  const v1 = express.Router();
  v1.use('/auth', authRoutes);
  v1.use('/', catalogRoutes);
  v1.use('/me', requireUser, meRoutes);
  v1.use('/uploads', requireUser, uploadRoutes);
  v1.use('/orders', requireUser, requireRole('customer'), orderRoutes);
  v1.use('/vendor', requireUser, requireRole('laundry'), vendorRoutes);
  v1.use('/admin/auth', adminAuthRoutes);
  v1.use('/admin', requireAdmin, adminRoutes);
  app.use('/v1', v1);

  app.use((_req, _res) => {
    throw notFound('No such endpoint');
  });
  app.use(errorHandler);
  return app;
}
