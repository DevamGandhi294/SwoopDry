/// Build-time settings (--dart-define).
class AdminConfig {
  AdminConfig._();

  /// Empty = same origin. In production nginx on admin.swoopdry.in proxies
  /// /v1/admin/ and /uploads/ to the API, so the browser never needs CORS.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// true = built-in demo data, no server (for local runs and screenshots).
  static const useMock = bool.fromEnvironment('USE_MOCK');

  /// How often the dashboard and orders list refresh themselves.
  static const refreshEvery = Duration(seconds: 30);
}
