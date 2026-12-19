import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/admin_api.dart';
import 'data/mock_admin_api.dart';
import 'data/session.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'theme/theme.dart';

void main() {
  final api = AdminConfig.useMock ? MockAdminApi() : HttpAdminApi();
  final session = AdminSession(api)..restore();
  runApp(AdminApp(session: session));
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.session});
  final AdminSession session;

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: session,
      child: MaterialApp(
        title: 'Swoopdry Admin',
        debugShowCheckedModeBanner: false,
        theme: buildAdminTheme(),
        home: const _Root(),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    if (!s.ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return s.signedIn ? const AdminShell() : const LoginScreen();
  }
}
