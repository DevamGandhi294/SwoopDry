#!/usr/bin/env bash
# One-time setup of the Swoopdry API on a fresh Ubuntu/Debian VPS. Run as root:
#   curl -fsSL https://raw.githubusercontent.com/DevamGandhi294/SwoopDry/main/backend/deploy/setup-vps.sh | bash
# or, after cloning: bash /opt/swoopdry/backend/deploy/setup-vps.sh
#
# Safe to run again: it never overwrites .env and only adds what's missing.
# Options (env vars): DOMAIN (api.swoopdry.in), LE_EMAIL (Let's Encrypt
# expiry mails), REPO_URL, APP_DIR (/opt/swoopdry), BRANCH (main).
set -euo pipefail

DOMAIN="${DOMAIN:-api.swoopdry.in}"
REPO_URL="${REPO_URL:-https://github.com/DevamGandhi294/SwoopDry.git}"
APP_DIR="${APP_DIR:-/opt/swoopdry}"
BRANCH="${BRANCH:-main}"
LE_EMAIL="${LE_EMAIL:-}"

say() { printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo -i)"; exit 1; }

say "Packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y ca-certificates curl git nginx certbot python3-certbot-nginx openssl cron dnsutils

if ! command -v docker >/dev/null 2>&1; then
  say "Docker"
  curl -fsSL https://get.docker.com | sh
fi
systemctl enable --now docker
docker compose version >/dev/null

say "Code in $APP_DIR"
if [ -d "$APP_DIR/.git" ]; then
  git -C "$APP_DIR" fetch origin "$BRANCH"
  git -C "$APP_DIR" checkout "$BRANCH"
  git -C "$APP_DIR" pull --ff-only origin "$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$APP_DIR"
fi
cd "$APP_DIR/backend"

if [ ! -f .env ]; then
  say "Creating backend/.env with fresh secrets"
  cp .env.example .env
  sed -i "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(openssl rand -hex 24)|" .env
  sed -i "s|^ADMIN_PASSWORD=.*|ADMIN_PASSWORD=$(openssl rand -base64 18 | tr -d '/+=')|" .env
  sed -i "s|^PUBLIC_BASE_URL=.*|PUBLIC_BASE_URL=https://$DOMAIN|" .env
  chmod 600 .env
fi

HOST_PORT="$(grep -E '^API_HOST_PORT=' .env | cut -d= -f2 || true)"
HOST_PORT="${HOST_PORT:-3080}"

say "Starting API + Postgres on 127.0.0.1:$HOST_PORT"
docker compose up -d --build
for i in $(seq 1 40); do
  if curl -fsS "http://127.0.0.1:$HOST_PORT/health" >/dev/null 2>&1; then echo "API healthy"; break; fi
  sleep 3
  [ "$i" -eq 40 ] && { docker compose logs --tail 80 api; echo "API did not become healthy"; exit 1; }
done

say "nginx site for $DOMAIN"
sed -e "s/api\.swoopdry\.in/$DOMAIN/g" -e "s/127\.0\.0\.1:3080/127.0.0.1:$HOST_PORT/" deploy/nginx/api.swoopdry.in.conf > "/etc/nginx/sites-available/$DOMAIN"
ln -sf "/etc/nginx/sites-available/$DOMAIN" "/etc/nginx/sites-enabled/$DOMAIN"
nginx -t
systemctl enable --now nginx
systemctl reload nginx

say "HTTPS certificate"
MY_IP="$(curl -4 -fsS https://api.ipify.org || true)"
DNS_IP="$(dig +short A "$DOMAIN" @1.1.1.1 | tail -n1)"
echo "This server: ${MY_IP:-unknown}   $DOMAIN resolves to: ${DNS_IP:-nothing yet}"
if [ -n "$DNS_IP" ] && [ "$DNS_IP" = "$MY_IP" ]; then
  if [ -n "$LE_EMAIL" ]; then EMAIL_ARGS=(-m "$LE_EMAIL"); else EMAIL_ARGS=(--register-unsafely-without-email); fi
  certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos --redirect "${EMAIL_ARGS[@]}"
  systemctl reload nginx
else
  echo "DNS for $DOMAIN doesn't point here yet. When it does, run:"
  echo "  certbot --nginx -d $DOMAIN --agree-tos --redirect --register-unsafely-without-email"
fi

say "Daily database backup (03:30, keeps 14 days)"
install -m 755 deploy/backup.sh /usr/local/bin/swoopdry-backup
echo "30 3 * * * root APP_DIR=$APP_DIR /usr/local/bin/swoopdry-backup >> /var/log/swoopdry-backup.log 2>&1" > /etc/cron.d/swoopdry-backup

say "Done"
echo "API:        https://$DOMAIN/health"
echo "Admin login: grep ^ADMIN_ $APP_DIR/backend/.env   (keep it secret)"
echo "Update:      bash $APP_DIR/backend/deploy/deploy.sh"
