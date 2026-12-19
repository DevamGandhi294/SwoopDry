import 'dart:js_interop';

@JS('swoopdryWeb')
external _SwoopdryWeb? get _web;

extension type _SwoopdryWeb._(JSObject _) implements JSObject {
  external bool isIos();
  external bool isStandalone();
  external bool pushSupported();
  external String pushPermission();
  external void initPush(String appId);
  external JSPromise<JSAny?> loginPush(String userId, String? role);
  external JSPromise<JSAny?> logoutPush();
  external JSPromise<JSBoolean> optInPush();
}

@JS('location.origin')
external String get _origin;

/// Web build (book.swoopdry.in). Talks to web/swoopdry_web.js.
class WebEnv {
  WebEnv._();

  static bool get isIos => _web?.isIos() ?? false;
  static bool get isStandalone => _web?.isStandalone() ?? false;
  static bool get pushSupported => _web?.pushSupported() ?? false;
  static String get pushPermission => _web?.pushPermission() ?? 'unsupported';

  static void initPush(String appId) => _web?.initPush(appId);

  static Future<void> loginPush(String userId, String? role) async {
    await _web?.loginPush(userId, role).toDart;
  }

  static Future<void> logoutPush() async {
    await _web?.logoutPush().toDart;
  }

  static Future<bool> optInPush() async {
    final w = _web;
    if (w == null) return false;
    return (await w.optInPush().toDart).toDart;
  }

  /// The API returns photo URLs on api.swoopdry.in. A browser may only draw
  /// them if that host sends CORS headers, so on the web we load them through
  /// this site instead (nginx proxies /uploads/ to the API).
  static String mediaUrl(String url) {
    final u = Uri.tryParse(url);
    if (u == null || !u.hasScheme || !u.path.startsWith('/uploads/')) return url;
    return '$_origin${u.path}';
  }
}
