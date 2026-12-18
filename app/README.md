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
as a guest) and a **"Run a laundry? Partner sign-in"** link, 03 six-box OTP. There is no role
question: normal sign-in makes a customer, the partner link makes a laundry; a number that
already has a role keeps it.

**Guest mode:** after Skip, Home shows prices and the booking buttons. A guest counts clothes
and takes the 2 photos; at "Next" the app asks for WhatsApp login, name and pickup address
(with the zone check), then the pickup time and payment. The counts and photos are kept.

**Customer:** 05 your details, 06 pickup address with zone check, 06b not serviceable + waitlist,
07 home (highlighted ongoing order with Track button, "Book Express" / "Book Standard" buttons, per-piece rates),
08 count clothes with live total, 09 two photos, 10 pickup time (Express now / Standard slots),
11 pay (bill, UPI/card/wallet, price locked), 12 live tracking with rider + bag ID + pickup code + cancel,
13 at the laundry (your count vs laundry count, photos, flags, timeline),
14 delivered (packing photo, confirm items, rating), 15 report a problem,
16 order history with filters + book again, 17 order detail & invoice, 18 account.
Plans/business screens are left out, as decided, until the pricing model is set.

**Laundry:** one-page sign-up (laundry name, owner, GPS location of the shop, address,
optional services; no documents needed), V3 pending approval with optional "Documents & bank", V4 shop settings (auto-saves; auto-accept on by default),
V5 orders inbox (Incoming / In process / Ready, Accept/Decline when auto-accept is off),
V6 receive & verify (count per type vs customer, opened-box photo, mismatch report),
V7 process & pack (stages, countdown, flag item with photo, packed count must match),
V8 earnings (weekly, per item type), V9 profile (stats, staff numbers).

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
- Laundry: `GET /vendor/me`, `POST /vendor/application`, `PATCH /vendor/settings`, `GET /vendor/orders`,
  `POST /vendor/orders/:id/accept|decline|receive|stage|flags|pack`, `GET /vendor/earnings?week=`, `POST /vendor/staff`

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
