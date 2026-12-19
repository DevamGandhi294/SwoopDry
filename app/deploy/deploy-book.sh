#!/usr/bin/env bash
# Build the customer/vendor app as Flutter Web on the VPS and publish it at
# https://book.swoopdry.in (the iPhone booking site). Same code as the Android
# app in app/. Run as root. Safe to run again: it is both the first-time setup
# and the update command.
#
#   curl -fsSL https://raw.githubusercontent.com/DevamGandhi294/SwoopDry/main/app/deploy/deploy-book.sh | bash
# or, after the first run:
#   bash /opt/swoopdry-book/app/deploy/deploy-book.sh
#
# Options (env vars): DOMAIN (book.swoopdry.in), WEB_ROOT (/var/www/$DOMAIN),
# REPO_URL, APP_DIR (/opt/swoopdry-book), BRANCH (main), API_PORT (3080),
# USE_MOCK (false; true = demo data, no backend), ONESIGNAL_APP_ID (empty =
# push off; kept in $APP_DIR.env after the first run), FLUTTER_DIR
# (/opt/flutter), FLUTTER_VERSION (3.50.3), LE_EMAIL.
set -euo pipefail

DOMAIN="${DOMAIN:-book.swoopdry.in}"
WEB_ROOT="${WEB_ROOT:-/var/www/$DOMAIN}"
REPO_URL="${REPO_URL:-https://github.com/DevamGandhi294/SwoopDry.git}"
APP_DIR="${APP_DIR:-/opt/swoopdry-book}"
BRANCH="${BRANCH:-main}"
API_PORT="${API_PORT:-3080}"
USE_MOCK="${USE_MOCK:-false}"
FLUTTER_DIR="${FLUTTER_DIR:-/opt/flutter}"
FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.3}"
LE_EMAIL="${LE_EMAIL:-}"

# Remember the OneSignal App ID between runs (it is public, not a secret).
SETTINGS="$APP_DIR.env"
if [ -n "${ONESIGNAL_APP_ID:-}" ]; then
  echo "ONESIGNAL_APP_ID=$ONESIGNAL_APP_ID" > "$SETTINGS"
elif [ -f "$SETTINGS" ]; then
  # shellcheck disable=SC1090
  . "$SETTINGS"
fi
ONESIGNAL_APP_ID="${ONESIGNAL_APP_ID:-}"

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
git config --global --add safe.directory "$FLUTTER_DIR" 2>/dev/null || true
export PATH="$FLUTTER_DIR/bin:$PATH"
export CI=true FLUTTER_SUPPRESS_ANALYTICS=true
flutter config --no-analytics --no-cli-animations >/dev/null 2>&1 || true
flutter --version

say "Code in $APP_DIR"
if [ -d "$APP_DIR/.git" ]; then
  git -C "$APP_DIR" fetch origin "$BRANCH"
  git -C "$APP_DIR" checkout "$BRANCH"
  git -C "$APP_DIR" reset --hard "origin/$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$APP_DIR"
fi

PUSH_STATE=off; [ -n "$ONESIGNAL_APP_ID" ] && PUSH_STATE=on
say "Building the web app (USE_MOCK=$USE_MOCK, push $PUSH_STATE)"
cd "$APP_DIR/app"
flutter pub get
# API_BASE_URL is this site itself: nginx proxies /v1/ to the API, so no CORS.
flutter build web --release --no-web-resources-cdn --pwa-strategy=none \
  --dart-define=USE_MOCK="$USE_MOCK" \
  --dart-define=API_BASE_URL="https://$DOMAIN" \
  --dart-define=ONESIGNAL_APP_ID="$ONESIGNAL_APP_ID"

say "Publishing to $WEB_ROOT"
mkdir -p "$WEB_ROOT"
rsync -a --delete "$APP_DIR/app/build/web/" "$WEB_ROOT/"
chown -R www-data:www-data "$WEB_ROOT" 2>/dev/null || true

SITE="/etc/nginx/sites-available/$DOMAIN"
if [ ! -f "$SITE" ]; then
  # First run only: afterwards certbot has added the HTTPS block to this file,
  # so we leave it alone. Delete it and re-run to reinstall from the repo.
  say "nginx site for $DOMAIN"
  sed -e "s/book\.swoopdry\.in/$DOMAIN/g" -e "s|127\.0\.0\.1:3080|127.0.0.1:$API_PORT|g" \
      -e "s|/var/www/$DOMAIN|$WEB_ROOT|" "$APP_DIR/app/deploy/nginx/book.swoopdry.in.conf" > "$SITE"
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
    echo "DNS for $DOMAIN doesn't point here yet. Add an A record: book -> ${MY_IP:-this server},"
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
echo "Web app: https://$DOMAIN  (built from $(git -C "$APP_DIR" rev-parse --short HEAD))"
