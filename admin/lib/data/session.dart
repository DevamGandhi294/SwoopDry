import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api.dart';

/// Who is signed in. Normally a username + password login (admin_users on the
/// server); the backend's ADMIN_TOKEN still works as a backup.
class AdminSession extends ChangeNotifier {
  AdminSession(this.api);

  final AdminApi api;
  static const _key = 'sd_admin_token';
  static const _userKey = 'sd_admin_user';

  bool ready = false;
  String? username;
  bool get signedIn => api.token != null;
  bool get usingToken => username == null || username == 'token';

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

  /// Backup: sign in with the ADMIN_TOKEN from the server's .env.
  Future<void> signInWithToken(String token, {bool remember = true}) async {
    api.token = token.trim();
    try {
      await api.stats();
    } catch (e) {
      api.token = null;
      if (e is ApiException && e.unauthorized) throw ApiException('That admin token is not right.');
      rethrow;
    }
    username = 'token';
    await _keep(remember);
  }

  /// [server] = also end the session on the server (normal sign-out).
  Future<void> signOut({bool server = false}) async {
    if (server && !usingToken) {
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

  static AdminSession of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// Without listening (for callbacks).
  static AdminSession read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

extension SessionX on BuildContext {
  AdminApi get api => SessionScope.read(this).api;
}
