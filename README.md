# SwoopDry

Laundry pickup and delivery aggregator for Mumbai. Express service (rider in ~10-15 min, done within 4 hours) and Standard service.

This is a monorepo for the whole platform.

| Folder | What | Stack | Status |
|---|---|---|---|
| `app/` | Android app for customers and laundry partners (one app, role chosen at login, WhatsApp OTP sign-in) | Flutter | v1 UI on a mock backend |
| `website/` | Company / marketing site at `swoopdry.in`, plus the web booking site for iOS users at `book.swoopdry.in` | JS | planned |
| `backend/` | REST API at `api.swoopdry.in` (orders, pricing, Porter/Borzo delivery, payments) on the Contabo VPS | Node.js + Postgres (Docker) | v1, test providers (fixed OTP, mock payments and riders) |
| `admin/` | Admin panel at `admin.swoopdry.in` (orders, partner verification, pricing) | Flutter Web | planned |

## App quick start

```bash
cd app
flutter pub get
flutter run                      # runs on the built-in mock backend
flutter build apk                # release APK (still debug-signed)
```

Demo logins (OTP `123456`): `9820012345` customer with orders, `9930055210` approved laundry, any other number = new user.

To use the real API: `flutter run --dart-define=USE_MOCK=false` (talks to `https://api.swoopdry.in`). The `/v1` contract is in `app/lib/data/api.dart`; the backend and its deploy steps are in [`backend/README.md`](backend/README.md).

See [`app/README.md`](app/README.md) for details.
