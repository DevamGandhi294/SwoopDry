import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api.dart';

/// Who is signed in. One admin login: ADMIN_USERNAME / ADMIN_PASSWORD in the
/// backend's .env on the server.
class AdminSession extends ChangeNotifier {
  AdminSession(this.api);

  final AdminApi api;
  static const _key = 'sd_admin_token';
  static const _userKey = 'sd_admin_user';

  bool ready = false;
  String? username;
  bool get signedIn => api.token != null;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    api.token = prefs.getString(_key);
    username = prefs.getString(_userKey);
    ready = true;
    notifyListeners();
  }

  Future<void> _keep(bool remember) async {
    final prefs = await SharedPreferences.getInstance();
    if (remember) {
      await prefs.setString(_key, api.token!);
      if (username != null) await prefs.setString(_userKey, username!);
    } else {
      await prefs.remove(_key);
      await prefs.remove(_userKey);
    }
    notifyListeners();
  }

  Future<void> signIn(String user, String password, {bool remember = true}) async {
    final r = await api.login(user.trim(), password);
    api.token = r.token;
    username = r.username;
    await _keep(remember);
  }

  /// [server] = also end the session on the server (normal sign-out).
  Future<void> signOut({bool server = false}) async {
    if (server) {
      try {
        await api.logout();
      } catch (_) {}
    }
    api.token = null;
    username = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    await prefs.remove(_userKey);
    notifyListeners();
  }
}

class SessionScope extends InheritedNotifier<AdminSession> {
  const SessionScope({super.key, required AdminSession session, required super.child}) : super(notifier: session);

  static AdminSession of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// Without listening (for callbacks).
  static AdminSession read(BuildContext context) => context.getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

extension SessionX on BuildContext {
  AdminApi get api => SessionScope.read(this).api;
}
