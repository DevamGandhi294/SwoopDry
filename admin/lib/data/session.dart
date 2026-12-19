import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_api.dart';

/// Holds the admin token. The token is the backend's ADMIN_TOKEN
/// (in /opt/swoopdry/backend/.env on the VPS).
class AdminSession extends ChangeNotifier {
  AdminSession(this.api);

  final AdminApi api;
  static const _key = 'sd_admin_token';

  bool ready = false;
  bool get signedIn => api.token != null;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    api.token = prefs.getString(_key);
    ready = true;
    notifyListeners();
  }

  /// Checks the token against the server before keeping it.
  Future<void> signIn(String token, {bool remember = true}) async {
    api.token = token.trim();
    try {
      await api.stats();
    } catch (e) {
      api.token = null;
      if (e is ApiException && e.unauthorized) throw ApiException('That admin token is not right.');
      rethrow;
    }
    final prefs = await SharedPreferences.getInstance();
    if (remember) {
      await prefs.setString(_key, api.token!);
    } else {
      await prefs.remove(_key);
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    api.token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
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
