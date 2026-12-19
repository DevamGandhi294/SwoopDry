// All settings come from environment variables (.env in dev, docker env_file on the VPS).
// Business values that the founders still change (fees, zones, hours) live in the
// database `settings` table instead, so they can be edited without a deploy.

const env = process.env;

function bool(v, d) {
  if (v === undefined || v === '') return d;
  return ['1', 'true', 'yes', 'on'].includes(String(v).toLowerCase());
}

function int(v, d) {
  const n = Number.parseInt(v ?? '', 10);
  return Number.isFinite(n) ? n : d;
}

// Every time and slot label is in India time.
process.env.TZ = env.TZ || 'Asia/Kolkata';

export const config = {
  env: env.NODE_ENV || 'development',
  port: int(env.PORT, 3000),
  databaseUrl: env.DATABASE_URL || 'postgres://swoopdry:swoopdry@localhost:5432/swoopdry',

  /// Public URL of this API, used to build photo links.
  publicBaseUrl: (env.PUBLIC_BASE_URL || 'http://localhost:3000').replace(/\/$/, ''),
  uploadDir: env.UPLOAD_DIR || './data/uploads',
  maxUploadMb: int(env.MAX_UPLOAD_MB, 8),

  /// The one admin panel login. Change either and restart: everyone is signed out.
  admin: {
    username: (env.ADMIN_USERNAME || '').trim(),
    password: env.ADMIN_PASSWORD || '',
  },

  sessionDays: int(env.SESSION_DAYS, 90),
  trustProxy: bool(env.TRUST_PROXY, true),

  otp: {
    /// dev = fixed code, nothing is sent. whatsapp = Meta WhatsApp Cloud API.
    provider: env.OTP_PROVIDER || 'dev',
    devCode: env.DEV_OTP_CODE || '123456',
    whatsapp: {
      token: env.WHATSAPP_TOKEN || '',
      phoneNumberId: env.WHATSAPP_PHONE_NUMBER_ID || '',
      template: env.WHATSAPP_OTP_TEMPLATE || 'swoopdry_otp',
      language: env.WHATSAPP_OTP_LANG || 'en',
    },
  },

  payments: {
    /// mock = every payment succeeds. razorpay = real gateway.
    provider: env.PAYMENT_PROVIDER || 'mock',
    razorpayKeyId: env.RAZORPAY_KEY_ID || '',
    razorpayKeySecret: env.RAZORPAY_KEY_SECRET || '',
  },

  geocode: {
    /// nominatim = OpenStreetMap (public server by default). builtin = small Mumbai list.
    provider: env.GEOCODER || 'nominatim',
    nominatimUrl: env.NOMINATIM_URL || 'https://nominatim.openstreetmap.org',
  },

  delivery: {
    /// mock = fake rider, moved along by the admin "advance" endpoint.
    provider: env.DELIVERY_PROVIDER || 'mock',
    porterApiKey: env.PORTER_API_KEY || '',
    borzoApiKey: env.BORZO_API_KEY || '',
  },
};

export const isProd = config.env === 'production';
