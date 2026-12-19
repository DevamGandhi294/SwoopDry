/// Central place for values that are still being decided by the founders.
///
/// Change a value here and the whole app follows. Nothing in this file is a
/// secret: real keys (Razorpay, Porter, Borzo, Google Maps) belong on the
/// backend, never in the app.
library;

/// How pickup & delivery is charged for a customer's first few orders.
///
/// Still an open business question (Dec 2026), so both options are built in.
enum DeliveryFeeMode {
  /// The first [AppConfig.introOrderCount] orders have free pickup & delivery,
  /// after that the normal [AppConfig.deliveryFee] applies.
  freeForFirstOrders,

  /// The first [AppConfig.introOrderCount] orders pay [AppConfig.deliveryFee],
  /// after that pickup & delivery is free (loyalty reward).
  paidFirstThenFree,

  /// Always charge [AppConfig.deliveryFee].
  alwaysPaid,

  /// Never charge for pickup & delivery.
  alwaysFree,
}

class AppConfig {
  AppConfig._();

  // ---------------------------------------------------------------- backend
  /// Base URL of the Node backend on the Contabo VPS.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.swoopdry.in',
  );

  /// true: the app runs on the in-memory mock backend (no network).
  /// Flip to false (or build with --dart-define=USE_MOCK=false) once the
  /// backend exists.
  static const bool useMockApi = bool.fromEnvironment(
    'USE_MOCK',
    defaultValue: true,
  );

  /// OneSignal App ID for push notifications (public, not a secret). Empty =
  /// push is off. Set at build time: --dart-define=ONESIGNAL_APP_ID=...
  static const String oneSignalAppId = String.fromEnvironment('ONESIGNAL_APP_ID');

  /// Pretend network delay for the mock backend, so loaders are visible.
  static const Duration mockLatency = Duration(milliseconds: 450);

  // ------------------------------------------------------------- delivery fee
  static const DeliveryFeeMode deliveryFeeMode =
      DeliveryFeeMode.freeForFirstOrders;

  /// How many orders the intro rule above covers.
  static const int introOrderCount = 3;

  /// Normal pickup & delivery fee in rupees. PLACEHOLDER, not decided yet.
  static const int deliveryFee = 49;

  /// Extra fee for Express (rider in ~15 min, back in ~4 h).
  static const int expressFee = 149;

  /// Swoopdry's own service fee per order in rupees.
  /// null = not decided yet: shown as "TBD" on the bill and counted as ₹0.
  static const int? serviceFee = null;

  // -------------------------------------------------------------- sign-in
  static const String countryCode = '+91';
  static const int otpLength = 6;
  static const Duration otpResendAfter = Duration(seconds: 30);

  /// After this many resends the "Get code by SMS" option appears.
  static const int otpTriesBeforeSms = 3;

  // ---------------------------------------------------------------- support
  /// WhatsApp number for "Talk to Swoopdry". PLACEHOLDER.
  static const String supportWhatsApp = '+91 00000 00000';
  static const String termsUrl = 'https://swoopdry.in/terms';
  static const String privacyUrl = 'https://swoopdry.in/privacy';

  /// Customers can report a problem up to this long after delivery.
  static const Duration reportWindow = Duration(hours: 48);
}
