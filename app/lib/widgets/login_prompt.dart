import 'package:material_ui/material_ui.dart';

import '../screens/auth/phone_screen.dart';
import '../theme/colors.dart';
import 'common.dart';

/// Opens the WhatsApp login on top of the current screen (guest mode).
Future<bool> openLogin(BuildContext context, {String? subtitle}) async {
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => PhoneScreen(checkout: true, title: 'Log in', subtitle: subtitle)));
  return ok == true;
}

/// Shown in place of Orders / Account for a guest.
class LoginPrompt extends StatelessWidget {
  const LoginPrompt({super.key, required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IconTile(icon),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(body,
                textAlign: TextAlign.center,
                style: const TextStyle(color: SdColors.muted, height: 1.4)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => openLogin(context),
              child: const Text('Log in with WhatsApp'),
            ),
          ]),
        ),
      );
}
