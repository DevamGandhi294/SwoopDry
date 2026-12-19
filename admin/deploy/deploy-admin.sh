#!/usr/bin/env bash
# Build the admin panel (Flutter Web) on the VPS and publish it at
# https://admin.swoopdry.in. Run as root. Same server as the API; the panel
# reaches the API through nginx (/v1/admin/ -> 127.0.0.1:API_PORT).
# Safe to run again: it is both the first-time setup and the update command.
#
#   curl -fsSL https://raw.githubusercontent.com/DevamGandhi294/SwoopDry/main/admin/deploy/deploy-admin.sh | bash
# or, after the first run:
#   bash /opt/swoopdry-admin/admin/deploy/deploy-admin.sh
#
# Sign in with the API's admin token:
#   grep ADMIN_TOKEN /opt/swoopdry/backend/.env
#
# Options (env vars): DOMAIN (admin.swoopdry.in), WEB_ROOT (/var/www/$DOMAIN),
# REPO_URL, APP_DIR (/opt/swoopdry-admin), BRANCH (main), API_PORT (3080),
# FLUTTER_DIR (/opt/flutter), FLUTTER_VERSION (3.50.3), LE_EMAIL.
set -euo pipefail

DOMAIN="${DOMAIN:-admin.swoopdry.in}"
WEB_ROOT="${WEB_ROOT:-/var/www/$DOMAIN}"
REPO_URL="${REPO_URL:-https://github.com/DevamGandhi294/SwoopDry.git}"
APP_DIR="${APP_DIR:-/opt/swoopdry-admin}"
BRANCH="${BRANCH:-main}"
API_PORT="${API_PORT:-3080}"
FLUTTER_DIR="${FLUTTER_DIR:-/opt/flutter}"
FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.3}"
LE_EMAIL="${LE_EMAIL:-}"

say() { printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo -i)"; exit 1; }

if ! command -v nginx >/dev/null 2>&1 || ! command -v certbot >/dev/null 2>&1 || ! command -v rsync >/dev/null 2>&1 \
   || ! command -v dig >/dev/null 2>&1 || ! command -v unzip >/dev/null 2>&1; then
  say "Packages"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y ca-certificates curl git unzip xz-utils nginx certbot python3-certbot-nginx rsync dnsutils
fi

say "Flutter $FLUTTER_VERSION in $FLUTTER_DIR"
if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_DIR"
elif [ "$(git -C "$FLUTTER_DIR" describe --tags 2>/dev/null || true)" != "$FLUTTER_VERSION" ]; then
  git -C "$FLUTTER_DIR" fetch --depth 1 origin tag "$FLUTTER_VERSION"
  git -C "$FLUTTER_DIR" checkout -q "$FLUTTER_VERSION"
fi
# Flutter refuses to run as root without this; we only use it to build.
git config --global --add safe.directory "$FLUTTER_DIR" 2>/dev/null || true
export PATH="$FLUTTER_DIR/bin:$PATH"
export CI=true FLUTTER_SUPPRESS_ANALYTICS=true
flutter config --no-analytics --no-cli-animations >/dev/null 2>&1 || true
flutter --version

say "Code in $APP_DIR"
if [ -d "$APP_DIR/.git" ]; then
  git -C "$APP_DIR" fetch origin "$BRANCH"
  git -C "$APP_DIR" checkout "$BRANCH"
  git -C "$APP_DIR" pull --ff-only origin "$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$APP_DIR"
fi

say "Building the admin panel"
cd "$APP_DIR/admin"
flutter pub get
flutter build web --release --no-web-resources-cdn --pwa-strategy=none

say "Publishing to $WEB_ROOT"
mkdir -p "$WEB_ROOT"
rsync -a --delete "$APP_DIR/admin/build/web/" "$WEB_ROOT/"
chown -R www-data:www-data "$WEB_ROOT" 2>/dev/null || true

SITE="/etc/nginx/sites-available/$DOMAIN"
if [ ! -f "$SITE" ]; then
  # First run only: afterwards certbot has added the HTTPS block to this file,
  # so we leave it alone. Delete it and re-run to reinstall from the repo.
  say "nginx site for $DOMAIN"
  sed -e "s/admin\.swoopdry\.in/$DOMAIN/g" -e "s|127\.0\.0\.1:3080|127.0.0.1:$API_PORT|g" \
      -e "s|/var/www/$DOMAIN|$WEB_ROOT|" "$APP_DIR/admin/deploy/nginx/admin.swoopdry.in.conf" > "$SITE"
  ln -sf "$SITE" "/etc/nginx/sites-enabled/$DOMAIN"
fi
nginx -t
systemctl enable --now nginx
systemctl reload nginx

say "HTTPS certificate"
if [ -d "/etc/letsencrypt/live/$DOMAIN" ]; then
  echo "Certificate for $DOMAIN already exists (certbot renews it automatically)."
else
  MY_IP="$(curl -4 -fsS https://api.ipify.org || true)"
  DNS_IP="$(dig +short A "$DOMAIN" @1.1.1.1 | tail -n1)"
  echo "This server: ${MY_IP:-unknown}   $DOMAIN -> ${DNS_IP:-nothing}"
  if [ -n "$DNS_IP" ] && [ "$DNS_IP" = "$MY_IP" ]; then
    if [ -n "$LE_EMAIL" ]; then EMAIL_ARGS=(-m "$LE_EMAIL"); else EMAIL_ARGS=(--register-unsafely-without-email); fi
    certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos --redirect "${EMAIL_ARGS[@]}"
    systemctl reload nginx
  else
    echo "DNS for $DOMAIN doesn't point here yet. Add an A record: admin -> ${MY_IP:-this server},"
    echo "then run this script again to get the certificate."
  fi
fi

say "API check"
if curl -fsS -o /dev/null "http://127.0.0.1:$API_PORT/health"; then
  echo "API is up on port $API_PORT."
else
  echo "WARNING: the API is not answering on 127.0.0.1:$API_PORT. Deploy the backend first (backend/deploy/setup-vps.sh)."
fi

say "Done"
echo "Admin panel: https://$DOMAIN  (built from $(git -C "$APP_DIR" rev-parse --short HEAD))"
echo "Sign-in token: grep ADMIN_TOKEN /opt/swoopdry/backend/.env"
