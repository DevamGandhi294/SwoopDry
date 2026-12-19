-- One admin login from .env (ADMIN_USERNAME / ADMIN_PASSWORD) instead of a users table.
DROP TABLE IF EXISTS admin_sessions;
DROP TABLE IF EXISTS admin_users;

CREATE TABLE admin_sessions (
  token_hash  TEXT PRIMARY KEY,
  -- sha256 of username + password at sign-in; changing either in .env signs everyone out.
  login_hash  TEXT NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at  TIMESTAMPTZ NOT NULL
);
