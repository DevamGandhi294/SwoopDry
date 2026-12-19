import { config, isProd } from './config.js';
import { migrate, pool } from './db.js';
import { createApp } from './app.js';
import { providers } from './providers/index.js';
import { autoPunchOut } from './services/orders.js';
import { ensureDefaults } from './settings.js';

await migrate();
await ensureDefaults();

if (isProd && providers.otp.name === 'dev') {
  console.warn('[warn] OTP_PROVIDER=dev: every number signs in with the fixed test code. Testing only.');
}
if (!config.admin.username || !config.admin.password) console.warn('[warn] ADMIN_USERNAME / ADMIN_PASSWORD not set, so the admin panel is locked.');

const server = createApp().listen(config.port, () => {
  console.log(
    `Swoopdry API on :${config.port} (${config.env}) otp=${providers.otp.name} payments=${providers.payments.name} delivery=${providers.delivery.name}`,
  );
});

for (const sig of ['SIGINT', 'SIGTERM']) {
  process.on(sig, () => {
    server.close(() => pool.end().then(() => process.exit(0)));
    setTimeout(() => process.exit(1), 10_000).unref();
  });
}

// Auto punch-out at each laundry's closing time.
setInterval(() => autoPunchOut().catch((e) => console.error('[punch-out]', e.message)), 60_000).unref();
autoPunchOut().catch(() => {});
