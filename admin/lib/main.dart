import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/admin_api.dart';
import 'data/mock_admin_api.dart';
import 'data/session.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'theme/colors.dart';
import 'theme/theme.dart';
import 'widgets/common.dart';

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
      child: MaterialApp(title: 'Swoopdry Admin', debugShowCheckedModeBanner: false, theme: buildAdminTheme(), home: const _Root()),
    );
  }
}

/// Shows the splash while the saved sign-in is read, and for a moment after
/// signing in while the first data loads.
class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool? _wasSignedIn;
  bool _splash = true;
  Timer? _timer;

  void _showSplash() {
    _splash = true;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _splash = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    if (!s.ready) return const SplashScreen();
    if (_wasSignedIn != s.signedIn) {
      // First frame after restore, or the moment of signing in.
      if (s.signedIn) {
        _showSplash();
      } else {
        _splash = false;
      }
      _wasSignedIn = s.signedIn;
    }
    if (!s.signedIn) return const LoginScreen();
    return Stack(
      children: [
        const AdminShell(),
        IgnorePointer(
          ignoring: !_splash,
          child: AnimatedOpacity(opacity: _splash ? 1 : 0, duration: const Duration(milliseconds: 350), child: const SplashScreen()),
        ),
      ],
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Material(
      color: SdColors.bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SdLogo(size: 84),
            SizedBox(height: 18),
            Text(
              'swoopdry',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: SdColors.night),
            ),
            Text(
              'admin',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: SdColors.muted),
            ),
            SizedBox(height: 26),
            SizedBox(
              width: 120,
              child: LinearProgressIndicator(minHeight: 3, color: SdColors.aqua, backgroundColor: SdColors.border),
            ),
          ],
        ),
      ),
    );
  }
}
