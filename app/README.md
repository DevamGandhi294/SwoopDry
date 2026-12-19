# Swoopdry Android app (Flutter)

One app for **customers** and **partner laundries**. The role is picked once after
WhatsApp OTP sign-in. Built from the design canvas *Swoopdry app wireframes and UI*
(per-piece version, 18 Dec 2026).

The backend doesn't exist yet, so the app runs on a **mock backend** inside the app.
Every screen talks only to `SwoopdryApi` (`lib/data/api.dart`), so switching to the
real Node API is one flag.

## Run it

```bash
flutter pub get
flutter run                      # Android phone/emulator, mock backend
flutter build apk --release      # APK in build/app/outputs/flutter-apk/
```

Needs Flutter 3.50+ (Dart 3.14). Uses `package:material_ui` (the new home of
Material widgets since Flutter 3.47).

### Demo logins (mock backend, code is always `123456`)

| Number | What you get |
|---|---|
| 98200 12345 | Customer *Rohan Kulkarni* with 4 orders (1 active) |
| 99300 55210 | Approved laundry *Clean Wave Laundry* with orders in every stage |
| any other 10-digit number | New user: pick a role and sign up |

Purple **"Demo: …"** buttons only show on the mock backend. They fill the OTP,
approve a laundry as if you were admin, and move an order to its next step
(rider pickup, laundry stages, delivery) so you can click through the whole flow alone.

## Web version for iPhone: book.swoopdry.in

The same code builds for the browser, so **make and test every change on the
web first**, then the Android APK gets it for free (no separate iPhone code).

- Try it on your PC: `flutter run -d chrome` (demo data). For a phone-sized
  window, open Chrome DevTools (F12) and turn on the device toolbar.
- Against the live API: `flutter run -d chrome --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=https://api.swoopdry.in`
  (needs CORS on the API; the deployed site avoids that by proxying /v1/).
- Deploy / update on the VPS (as root): `bash /opt/swoopdry-book/app/deploy/deploy-book.sh`
  (first time: see the header of `deploy/deploy-book.sh`). Needs an A record `book` -> VPS.
- Web-only code lives in `lib/platform/` (conditional import, no-op on
  Android), `lib/widgets/web_app_banner.dart` and `web/`.
- iPhone: "Add to Home Screen" makes it a full-screen app. The bottom bar tells
  iPhone users how to do it.
- Push (OneSignal web push): build with `--dart-define=ONESIGNAL_APP_ID=...`
  (deploy script: `ONESIGNAL_APP_ID=... bash deploy-book.sh`, remembered after
  that). Signed-in users get a "Turn on" bar; the browser is linked to the
  user id (OneSignal external id) with a `role` tag, so the backend can send
  to a user. iPhone only receives pushes from the Home Screen app (iOS 16.4+).
- Not yet on the web: Razorpay (still the mock gateway on both platforms).

## Settings still being decided: `lib/config/app_config.dart`

| Value | Now | Notes |
|---|---|---|
| `deliveryFeeMode` | `freeForFirstOrders` | Open question. Other options: `paidFirstThenFree`, `alwaysPaid`, `alwaysFree` |
| `introOrderCount` | 3 | How many orders the rule above covers |
| `deliveryFee` | ₹49 | **Placeholder** |
| `expressFee` | ₹149 | From the design |
| `serviceFee` | `null` | Swoopdry's own charge. `null` shows "TBD" and counts ₹0 |
| `apiBaseUrl` | `https://api.swoopdry.in` | Or `--dart-define=API_BASE_URL=...` |
| `useMockApi` | `true` | Or `--dart-define=USE_MOCK=false` |

Per-piece rates come from the backend price list (mock: `lib/data/mock/mock_seed.dart`,
using the laundry's sample rates: shirt ₹40, T-shirt ₹35, pants ₹45, undergarments ₹12,
bedsheets ₹50, iron only ₹12, shoes ₹250/pair).

## Screens built

**Sign in:** 01 splash (restores saved login), 02 WhatsApp number with **Skip** (customers browse
as a guest) and a **"Run a laundry? Vendor sign-in"** link, 03 six-box OTP. There is no role
question: normal sign-in makes a customer, the vendor link makes a vendor; a number that
already has a role keeps it.

**Guest mode:** after Skip, Home shows prices and the booking buttons. A guest counts clothes
and takes the 2 photos; at "Next" the app asks for WhatsApp login, name and pickup address
(with the zone check), then the pickup time and payment. The counts and photos are kept.

**Customer:** 05 your details, 06 pickup address with zone check (address line, area, city, 6-digit pin code required; landmark optional), 06b not serviceable + waitlist,
07 home (highlighted ongoing order with Track button, "Book Express" / "Book Standard" buttons, per-piece rates),
08 count clothes with live total, 09 two photos, 10 pickup time (Express now / Standard slots),
11 pay (bill, UPI/card/wallet, price locked), 12 live tracking with rider + Tracking ID (written on the bag, no QR) + pickup code + cancel,
13 at the laundry (your count vs laundry count, photos, flags, timeline),
14 delivered (packing photo, confirm items, rating), 15 report a problem (clothes missing, damaged, vendor problem, delivery problem…; on active orders and up to 48 h after delivery),
16 order history with filters + book again, 17 order detail & invoice, 18 account.
Plans/business screens are left out, as decided, until the pricing model is set.

**Vendor** (laundries are called "Vendor" in the app). Bottom bar: Home, Orders, Income, Profile.
- Sign-up: one page (shop name, owner, GPS location of the shop, address, weekly opening hours,
  optional services; no documents needed). V3 pending approval with optional "Documents & bank".
- Home: big **Punch in / Punch out** button (= online / offline; only punched-in vendors get orders,
  the backend punches out at closing time, Home nudges when the shop is open but offline),
  done today / this week / all time, today's load vs capacity with "Change today",
  Express used / limit, new orders.
- Orders: Incoming / In process / Ready / History. Every order shows its Tracking ID. When auto-accept
  is off the vendor accepts and picks a ready-by time (Standard; Express is always 4 h).
  History opens the full order with "Report an issue" (clothes missing, customer issue, delivery problem, other).
- V6 receive & verify (check Tracking ID on the bag, count per type, opened-box photo, mismatch report),
  V7 process & pack. Income = weekly earnings.
- Profile: stats, Shop settings (auto-accept like a KOT, default daily capacity, Express limit,
  radius, weekly hours), My rates (vendor's own per-piece rates, separate from Swoopdry prices,
  never shown to customers), shop details, documents & bank, staff numbers.

Screenshots of every screen: `tool/screenshots/out/`. Regenerate with
`flutter test tool/screenshots/screens_test.dart --update-goldens`.

## Code layout

```
lib/
  config/app_config.dart     business values still being decided
  data/api.dart              the interface every screen uses (+ request/response types)
  data/mock/                 in-memory backend + seed data
  data/remote/               real HTTP client for the Node backend (proposed REST contract)
  data/payment.dart          payment sheet interface (mock now, Razorpay later)
  models/                    user, address, catalog, order, vendor, pricing (bill maths)
  state/session.dart         who is signed in; decides which flow the app shows
  state/booking_draft.dart   what the customer picked across the 4 booking steps
  screens/auth|customer|booking|vendor/
  widgets/                   shared cards, pills, counters, photos, timeline, map placeholder
  theme/                     teal/lime palette, Manrope font
test/                        pricing, mock backend flow, widget smoke tests
```

## Backend contract (what `RemoteSwoopdryApi` calls)

All under `/v1`, JSON, `Authorization: Bearer <token>`, errors as `{ "error": { "code", "message" } }`.

- Auth: `POST /auth/otp`, `POST /auth/verify`, `POST /auth/logout`, `GET /me`, `PATCH /me`, `POST /me/role`
- Places & zones: `GET /places/search?q=`, `GET /places/reverse?lat=&lng=`, `GET /zones/check?lat=&lng=`, `POST /waitlist`
- Customer: `GET|POST /me/addresses`, `GET /catalog/items`, `GET /catalog/services`, `GET /availability?addressId=`,
  `POST /uploads` (multipart), `POST /orders` → payment intent, `POST /orders/:id/payment`,
  `GET /orders`, `GET /orders/:id`, `POST /orders/:id/cancel`, `/confirm-items`, `/rating`, `/tickets`
- Vendor: `GET /vendor/me`, `POST /vendor/application`, `PATCH /vendor/settings`, `PUT /vendor/punch`,
  `PUT /vendor/capacity/today`, `GET /vendor/stats`, `GET|PUT /vendor/rates`, `GET /vendor/orders[?scope=history]`,
  `POST /vendor/orders/:id/accept {readyBy}|decline|receive|stage|flags|pack|tickets`, `GET /vendor/earnings?week=`, `POST /vendor/staff`

The backend must re-calculate every price (the app's bill is only for display) and
reject an order whose `expectedTotal` differs.

## Placeholders / next steps

- **Logo:** a plain "S" tile (`SdLogo` in `lib/widgets/common.dart`, launcher icons in
  `android/app/src/main/res/mipmap-*`). Swap in the real logo when it's ready.
- **Map:** `MapPlaceholder` (no Maps key yet). GPS is real (`geolocator`) for "Use current
  location" and the laundry's shop pin. Search goes through the backend.
- **Payments:** `MockPaymentGateway`. Implement `PaymentGateway` with `razorpay_flutter`;
  the secret key stays on the backend.
- **Bag label scan:** typed order ID for now; add `mobile_scanner` for QR.
- **Live updates:** tracking polls every 10 s; switch to FCM push / websocket later.
- **Invoice PDF, payout history, support chat:** backend features, buttons are in place.
- **Release signing:** `android/app/build.gradle.kts` still signs release with the debug key.
  Create an upload keystore before publishing to Play Store. Package id: `in.swoopdry.app`.
