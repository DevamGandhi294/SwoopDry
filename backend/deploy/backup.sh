#!/usr/bin/env bash
# Dumps the Swoopdry database to /var/backups/swoopdry and keeps 14 days.
set -euo pipefail
APP_DIR="${APP_DIR:-/opt/swoopdry}"
OUT=/var/backups/swoopdry
mkdir -p "$OUT"
chmod 700 "$OUT"
cd "$APP_DIR/backend"
docker compose exec -T db pg_dump -U swoopdry -d swoopdry --format=custom > "$OUT/swoopdry-$(date +%F-%H%M).dump"
find "$OUT" -name 'swoopdry-*.dump' -mtime +14 -delete
echo "$(date -Is) backup ok"
