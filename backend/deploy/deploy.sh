#!/usr/bin/env bash
# Pull the latest code and restart the API. Run on the VPS as root.
set -euo pipefail
APP_DIR="${APP_DIR:-/opt/swoopdry}"
BRANCH="${BRANCH:-main}"

git -C "$APP_DIR" pull --ff-only origin "$BRANCH"
cd "$APP_DIR/backend"
HOST_PORT="$(grep -E '^API_HOST_PORT=' .env | cut -d= -f2 || true)"
HOST_PORT="${HOST_PORT:-3080}"
docker compose up -d --build
for i in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:$HOST_PORT/health" >/dev/null 2>&1; then
    echo "Deployed $(git -C "$APP_DIR" rev-parse --short HEAD), API healthy"
    docker image prune -f >/dev/null
    exit 0
  fi
  sleep 2
done
docker compose logs --tail 80 api
echo "API is not healthy" >&2
exit 1
