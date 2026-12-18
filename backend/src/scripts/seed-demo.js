// Adds a demo approved laundry so the app can be tried end to end:
//   laundry login 9930055210 (Clean Wave Laundry, Powai)
// Safe to run twice. Don't run it once real laundries are live.
import { pool, migrate } from '../db.js';
import { ensureDefaults } from '../settings.js';

await migrate({ log: false });
await ensureDefaults();

const phone = process.argv[2] || '9930055210';
const userId = `u_demo_${phone}`;
await pool.query(
  `INSERT INTO users (id, phone, role, name, my_referral_code) VALUES ($1, $2, 'laundry', 'Imran Shaikh', $3)
   ON CONFLICT (phone) DO NOTHING`,
  [userId, phone, `SWOOP-DEMO${phone.slice(-2)}`],
);
const { rows } = await pool.query('SELECT id FROM users WHERE phone = $1', [phone]);
const profile = {
  shopName: 'Clean Wave Laundry',
  ownerName: 'Imran Shaikh',
  address: 'Shop 4, Powai Plaza, Hiranandani Gardens, Powai 400076',
  area: 'Powai',
  services: ['Wash & iron', 'Wash & fold', 'Iron only', 'Shoes'],
  docs: {},
  accountHolder: 'Clean Wave Laundry',
  accountNumber: '50100234414412',
  ifsc: 'HDFC0000123',
  rateCard: { 'Shirt / T-shirt / pant': 40, Undergarment: 12, 'Bedsheet / towel': 45, 'Iron only': 12, 'Shoes (pair)': 250 },
  staffPhones: [],
};
const settings = {
  autoAccept: true, express: true, expressSlots: 6, capacityPieces: 300, radiusKm: 5,
  hours: Object.fromEntries(['1', '2', '3', '4', '5', '6', '7'].map((d) => [d, { open: '09:00', close: '21:00' }])),
  punchedIn: true, todayCapacity: null,
};
await pool.query(
  `INSERT INTO vendors (id, user_id, status, profile, settings, lat, lng, submitted_at, approved_at)
   VALUES ('v_demo', $1, 'approved', $2, $3, 19.1197, 72.905, now(), now())
   ON CONFLICT (user_id) DO NOTHING`,
  [rows[0].id, JSON.stringify(profile), JSON.stringify(settings)],
);
console.log(`Demo laundry ready: sign in as ${phone} (already an approved laundry).`);
await pool.end();
