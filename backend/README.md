# Swoopdry backend

REST API at `https://api.swoopdry.in`, implementing the `/v1` contract the Flutter
app's `RemoteSwoopdryApi` uses (`app/lib/data/remote/remote_api.dart`).

Stack: Node.js 22, Express 5, Postgres 16. Runs in Docker on the Contabo VPS behind
nginx with a Let's Encrypt certificate.

## Test mode (no third-party keys yet)

Every outside service sits behind a small interface in `src/providers/` and is picked in `.env`:

| What | Now | Later |
|---|---|---|
| Sign-in codes | `OTP_PROVIDER=dev`: code is always `123456`, nothing is sent | `whatsapp` (Meta WhatsApp Cloud API, template `swoopdry_otp`) |
| Payments | `PAYMENT_PROVIDER=mock`: every payment succeeds (matches the app's mock gateway) | `razorpay` (orders API + signature check, already written) |
| Riders | `DELIVERY_PROVIDER=mock`: fake Porter/Borzo rider | `porter` / `borzo` (stubs; fill in when API keys arrive) |
| Places search | Built-in list of Mumbai localities (`src/lib/places.js`) | Google Places |

**While `OTP_PROVIDER=dev`, anyone can sign in as any number with `123456`.** Fine for
testing, but switch to WhatsApp before real customers use the app.

## Run locally

```bash
cd backend
npm install
# Postgres running locally with user/db swoopdry (see .env.example)
cp .env.example .env    # set DATABASE_URL, PUBLIC_BASE_URL=http://localhost:3000, ADMIN_USERNAME, ADMIN_PASSWORD
npm run dev             # migrates the database on start
npm run seed:demo       # optional: approved demo laundry, login 9930055210
npm test                # end-to-end test of the whole order flow (wipes swoopdry_test)
```

Point the app at it: `flutter run --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=http://<your-pc-ip>:3000`.

## How an order moves

1. `POST /v1/orders` checks the address is inside a live zone, the slot / Express
   capacity, recomputes the bill (per piece, same rules as the app) and returns a payment intent.
   The order is invisible to the app until paid.
2. `POST /v1/orders/:id/payment` verifies the payment, picks the nearest approved laundry
   that's accepting, and either books the pickup ride (auto-accept on) or waits for the laundry
   to accept (`awaitingLaundry`).
3. Laundry: `receive` (count per item + opened-box photo; a different count flags the order,
   price never changes) → `stage` washing/drying/ironing → `pack` (packed count must equal
   received) → return ride booked.
4. Rider events (picked up, out for delivery, delivered) will come from Porter/Borzo webhooks.
   On the mock, push them with the admin endpoints below. Delivered orders get an invoice number.

Laundries get orders only while they are **punched in** (`PUT /v1/vendor/punch`), inside
their opening `hours` for today, under today's piece capacity (`PUT /v1/vendor/capacity/today`,
else `capacityPieces`) and, for Express, under the daily Express limit (`expressSlots`). Everyone
is punched out automatically at closing time. Laundry payouts use the laundry's own rates
(`GET/PUT /v1/vendor/rates`, hidden from customers). A laundry with auto-accept off accepts with
an optional `readyBy` time (Standard only). Also: `GET /v1/vendor/orders?scope=history`,
`GET /v1/vendor/stats`, `POST /v1/vendor/orders/:id/tickets`.

If no laundry can take a paid order, it waits in `awaitingLaundry`: every approved laundry is
alerted (logged now, Firebase push later) and the admin sees it in `?attention=1` to call them.
No auto-cancel. `DELETE /v1/me` deletes an account (refused while orders are active): personal
details and addresses are removed, the number can sign up again, orders and invoices are kept,
and a laundry is unlisted. Addresses support `PATCH`/`DELETE /v1/me/addresses/:id`; laundries
edit their details with `PATCH /v1/vendor/me` (phone never changes).

Cancel is free until pickup; the refund goes to the customer's Swoopdry wallet for now.

Guests (not signed in) can read `/v1/catalog/items`, `/v1/catalog/services`, `/v1/zones/check` and `GET /v1/availability` without `addressId` (general Express status and slots). Everything else needs a sign-in.

## Admin API (used by the admin panel)

One admin login: `ADMIN_USERNAME` and `ADMIN_PASSWORD` in `/opt/swoopdry/backend/.env`. To change it, edit `.env` and run `docker compose up -d` (everyone is signed out). `POST /v1/admin/auth/login {username, password}` returns `{token}` (30 days); every other admin call needs `Authorization: Bearer <token>`.

| Endpoint | What |
|---|---|
| `GET /v1/admin/vendors?status=pending` | Laundry applications with document photos |
| `POST /v1/admin/vendors/:id/approve` `{lat, lng}` | Make a laundry live (pass its location if the app didn't send one) |
| `POST /v1/admin/vendors/:id/reject` `{reason}` | |
| `GET /v1/admin/orders?attention=1` | Orders with a count mismatch, problem report, decline or failed ride |
| `GET /v1/admin/orders/:id` | Order + payments + rides + tickets |
| `POST /v1/admin/orders/:id/advance` | Next rider/laundry step (testing on the mock rider) |
| `POST /v1/admin/orders/:id/status` `{status: pickedUp\|outForDelivery\|delivered}` | Rider events |
| `POST /v1/admin/orders/:id/assign` `{vendorId}` | Give an order to a laundry |
| `POST /v1/admin/orders/:id/rebook` `{leg: pickup\|return}` | Retry a failed ride booking |
| `GET/PATCH /v1/admin/settings` | Fees (`pricing`), Express hours and slots (`service`), `zones`, home-screen `serviceRates` |
| `GET /v1/admin/catalog`, `PUT /v1/admin/catalog/:id` | Per-piece price list |
| `GET /v1/admin/waitlist`, `/tickets`, `/stats` | |

Example, on the VPS:

```bash
U=$(grep ^ADMIN_USERNAME= /opt/swoopdry/backend/.env | cut -d= -f2-)
P=$(grep ^ADMIN_PASSWORD= /opt/swoopdry/backend/.env | cut -d= -f2-)
T=$(curl -s -H 'Content-Type: application/json' -d "{\"username\":\"$U\",\"password\":\"$P\"}" https://api.swoopdry.in/v1/admin/auth/login | jq -r .token)
curl -s -H "Authorization: Bearer $T" https://api.swoopdry.in/v1/admin/orders | jq
curl -s -X POST -H "Authorization: Bearer $T" https://api.swoopdry.in/v1/admin/orders/SD-24831/advance
curl -s -X PATCH -H "Authorization: Bearer $T" -H 'Content-Type: application/json' \
  -d '{"pricing":{"deliveryFee":39}}' https://api.swoopdry.in/v1/admin/settings
```

## Deploy (Contabo VPS)

First time, as root on the VPS (installs Docker, nginx, certbot; creates `.env` with random
secrets; starts the API and Postgres; gets the HTTPS certificate once DNS points at the VPS;
sets up a daily database backup):

```bash
curl -fsSL https://raw.githubusercontent.com/DevamGandhi294/SwoopDry/main/backend/deploy/setup-vps.sh | bash
```

Updates after a push: `bash /opt/swoopdry/backend/deploy/deploy.sh`

Useful: `cd /opt/swoopdry/backend && docker compose logs -f api`, `docker compose ps`.
Backups: `/var/backups/swoopdry/` (daily, 14 days). Photos are in the `uploads` Docker volume.

## Layout

```
src/index.js            start-up: migrate, defaults, listen
src/app.js              routes
src/routes/             auth, me, catalog (places, zones, availability), uploads, orders, vendor, admin
src/services/orders.js  order states, laundry assignment, ride booking
src/providers/          otp, payments, delivery (swap via .env)
src/settings.js         fees, zones, hours, price list (stored in the DB, editable via admin)
src/migrations/         SQL, applied in order on start
deploy/                 setup-vps.sh, deploy.sh, backup.sh, nginx site
```
