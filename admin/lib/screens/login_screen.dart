import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';

/// Sign in with the backend's ADMIN_TOKEN.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _ctrl = TextEditingController();
  bool _remember = true;
  bool _busy = false;
  bool _hide = true;
  String? _error;

  Future<void> _submit() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) {
      setState(() => _error = 'Paste the admin token');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SessionScope.read(context).signIn(t, remember: _remember);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Panel(
              padding: const EdgeInsets.all(28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const SdLogo(size: 48),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                    Text('swoopdry', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: SdColors.night)),
                    Text('admin', style: TextStyle(fontSize: 14, color: SdColors.muted, fontWeight: FontWeight.w600)),
                  ]),
                ]),
                const SizedBox(height: 28),
                const Text('Sign in', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: SdColors.night)),
                const SizedBox(height: 6),
                Text(
                  AdminConfig.useMock
                      ? 'Demo mode: any token works.'
                      : 'Paste the admin token (ADMIN_TOKEN in the backend .env on the server).',
                  style: const TextStyle(color: SdColors.muted),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _ctrl,
                  obscureText: _hide,
                  autofocus: true,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Admin token',
                    errorText: _error,
                    suffixIcon: IconButton(
                      tooltip: _hide ? 'Show' : 'Hide',
                      icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v ?? true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Keep me signed in on this computer', style: TextStyle(fontSize: 14)),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: _busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Sign in'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
