# Swoopdry admin panel

Flutter Web panel for the team at **https://admin.swoopdry.in**. Same colours,
font and logo as the Android app.

| Page | What you can do |
| --- | --- |
| Dashboard | Today's orders and revenue, alerts (no laundry free, rider booking failed, count mismatch, late orders, open tickets, laundries waiting), orders by stage, laundries online and their load |
| Orders | Search and filter, full order detail (customer, address, items with customer vs laundry count, bill, proof photos, timeline, payments, rides, tickets). Actions: assign a laundry, rebook a failed ride, mark picked up / out for delivery / delivered, next step (testing) |
| Laundries | Waiting / live / rejected lists, shop details, hours, capacity, payout, documents. Approve & go live (asks for the shop location if missing), reject with a reason |
| Support tickets | Issues from customers and laundries; open the order, mark solved or reopen |
| Prices | Swoopdry price list (customer price per piece, unit, active) with a confirm step that lists every change; add items; edit the guest price cards |
| Fees, hours & zones | Delivery fee rule, intro orders, delivery / Express / service fee, Express hours and promises, pickup slots, free-cancel point, zones (centre + radius), waitlist |

## How it talks to the API

The panel calls `/v1/admin/*` on **its own origin**. nginx on admin.swoopdry.in
proxies `/v1/admin/` and `/uploads/` to the API container (127.0.0.1:3080), so
no CORS setup is needed.

## Login

One admin login, set in the API's `.env` on the VPS:

```bash
nano /opt/swoopdry/backend/.env        # ADMIN_USERNAME=...  ADMIN_PASSWORD=...
cd /opt/swoopdry/backend && docker compose up -d   # apply; everyone is signed out
```

Sign-ins last 30 days ("Keep me signed in" on that computer).

## Deploy (VPS)

DNS: an A record `admin` → 94.136.187.14. Then, as root on the VPS:

```bash
curl -fsSL https://raw.githubusercontent.com/DevamGandhi294/SwoopDry/main/admin/deploy/deploy-admin.sh | bash
# later updates:
bash /opt/swoopdry-admin/admin/deploy/deploy-admin.sh
```

The script installs Flutter 3.50.3 into `/opt/flutter` (first run only, about
2 GB), builds the panel, copies it to `/var/www/admin.swoopdry.in`, installs the
nginx site and gets the HTTPS certificate. The API must already be running
(`backend/deploy/setup-vps.sh`).

## Run locally

```bash
cd admin
flutter run -d chrome --dart-define=USE_MOCK=true          # demo data, any login
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000   # local API*
```

\* A local API on another port needs CORS or a proxy; the demo mode is the
easy way to try the screens.

Screenshots of every page (real fonts, demo data):

```bash
flutter test tool/screenshots/screens_test.dart --update-goldens   # -> tool/screenshots/out/
```
