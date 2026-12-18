#!/usr/bin/env bash
# Publish the company website (website/public) to nginx on the VPS. Run as root.
# Same server as the API, but its own clone (/opt/swoopdry-website), so it never
# switches the branch of the API's /opt/swoopdry checkout. Safe to run again: it
# is both the first-time setup and the update command.
#
#   curl -fsSL https://raw.githubusercontent.com/DevamGandhi294/SwoopDry/main/website/deploy/deploy-website.sh | bash
# or, after the first run:
#   bash /opt/swoopdry-website/website/deploy/deploy-website.sh
#
# Options (env vars): DOMAIN (swoopdry.in), WEB_ROOT (/var/www/swoopdry.in),
# REPO_URL, APP_DIR (/opt/swoopdry-website), BRANCH (main), LE_EMAIL.
set -euo pipefail

DOMAIN="${DOMAIN:-swoopdry.in}"
WEB_ROOT="${WEB_ROOT:-/var/www/$DOMAIN}"
REPO_URL="${REPO_URL:-https://github.com/DevamGandhi294/SwoopDry.git}"
APP_DIR="${APP_DIR:-/opt/swoopdry-website}"
BRANCH="${BRANCH:-main}"
LE_EMAIL="${LE_EMAIL:-}"

say() { printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo -i)"; exit 1; }

if ! command -v nginx >/dev/null 2>&1 || ! command -v certbot >/dev/null 2>&1 || ! command -v rsync >/dev/null 2>&1 || ! command -v dig >/dev/null 2>&1; then
  say "Packages"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y ca-certificates curl git nginx certbot python3-certbot-nginx rsync dnsutils
fi

say "Code in $APP_DIR"
if [ -d "$APP_DIR/.git" ]; then
  git -C "$APP_DIR" fetch origin "$BRANCH"
  git -C "$APP_DIR" checkout "$BRANCH"
  git -C "$APP_DIR" pull --ff-only origin "$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$APP_DIR"
fi

say "Publishing website to $WEB_ROOT"
mkdir -p "$WEB_ROOT"
rsync -a --delete "$APP_DIR/website/public/" "$WEB_ROOT/"
chown -R www-data:www-data "$WEB_ROOT" 2>/dev/null || true

SITE="/etc/nginx/sites-available/$DOMAIN"
if [ ! -f "$SITE" ]; then
  # First run only: afterwards certbot has added the HTTPS block to this file,
  # so we leave it alone. Delete it and re-run to reinstall from the repo.
  say "nginx site for $DOMAIN"
  sed -e "s/www\.swoopdry\.in/www.$DOMAIN/g" -e "s/ swoopdry\.in/ $DOMAIN/g" -e "s|//swoopdry\.in|//$DOMAIN|g" \
      -e "s|/var/www/swoopdry\.in|$WEB_ROOT|" "$APP_DIR/website/deploy/nginx/swoopdry.in.conf" > "$SITE"
  ln -sf "$SITE" "/etc/nginx/sites-enabled/$DOMAIN"
fi
# The stock "default" site would otherwise answer for the bare IP / unknown hosts only; leave it.
nginx -t
systemctl enable --now nginx
systemctl reload nginx

say "HTTPS certificate"
if [ -d "/etc/letsencrypt/live/$DOMAIN" ]; then
  echo "Certificate for $DOMAIN already exists (certbot renews it automatically)."
else
  MY_IP="$(curl -4 -fsS https://api.ipify.org || true)"
  ROOT_IP="$(dig +short A "$DOMAIN" @1.1.1.1 | tail -n1)"
  WWW_IP="$(dig +short A "www.$DOMAIN" @1.1.1.1 | tail -n1)"
  echo "This server: ${MY_IP:-unknown}   $DOMAIN -> ${ROOT_IP:-nothing}   www.$DOMAIN -> ${WWW_IP:-nothing}"
  if [ -n "$ROOT_IP" ] && [ "$ROOT_IP" = "$MY_IP" ]; then
    DOMAINS=(-d "$DOMAIN")
    [ "$WWW_IP" = "$MY_IP" ] && DOMAINS+=(-d "www.$DOMAIN")
    if [ -n "$LE_EMAIL" ]; then EMAIL_ARGS=(-m "$LE_EMAIL"); else EMAIL_ARGS=(--register-unsafely-without-email); fi
    certbot --nginx "${DOMAINS[@]}" --non-interactive --agree-tos --redirect "${EMAIL_ARGS[@]}"
    systemctl reload nginx
  else
    echo "DNS for $DOMAIN doesn't point here yet. Add A records for @ and www -> ${MY_IP:-this server},"
    echo "then run this script again to get the certificate."
  fi
fi

say "Done"
echo "Website: https://$DOMAIN  (deployed $(git -C "$APP_DIR" rev-parse --short HEAD))"
