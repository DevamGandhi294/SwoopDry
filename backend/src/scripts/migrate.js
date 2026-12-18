import { migrate, pool } from '../db.js';
import { ensureDefaults } from '../settings.js';

await migrate();
await ensureDefaults();
await pool.end();
console.log('[db] up to date');
