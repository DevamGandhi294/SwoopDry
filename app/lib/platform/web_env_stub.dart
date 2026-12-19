/// Non-web build: nothing to do.
class WebEnv {
  WebEnv._();

  static bool get isIos => false;
  static bool get isStandalone => true;
  static bool get pushSupported => false;
  static String get pushPermission => 'unsupported';

  static void initPush(String appId) {}
  static Future<void> loginPush(String userId, String? role) async {}
  static Future<void> logoutPush() async {}
  static Future<bool> optInPush() async => false;

  /// Photo URLs are used as they are.
  static String mediaUrl(String url) => url;
}
