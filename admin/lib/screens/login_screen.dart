import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';

/// Username + password sign-in. "Use admin token" is the backup for setup.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _passFocus = FocusNode();
  bool _remember = true;
  bool _busy = false;
  bool _hide = true;
  bool _tokenMode = false;
  String? _error;

  Future<void> _submit() async {
    final session = SessionScope.read(context);
    final u = _user.text.trim();
    final p = _pass.text;
    if (_tokenMode ? p.trim().isEmpty : (u.isEmpty || p.isEmpty)) {
      setState(() => _error = _tokenMode ? 'Paste the admin token' : 'Enter your username and password');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_tokenMode) {
        await session.signInWithToken(p, remember: _remember);
      } else {
        await session.signIn(u, p, remember: _remember);
      }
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
              child: AutofillGroup(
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
                        ? 'Demo mode: any username and password work.'
                        : _tokenMode
                            ? 'Paste the ADMIN_TOKEN from the backend .env on the server.'
                            : 'Use the admin login created on the server.',
                    style: const TextStyle(color: SdColors.muted),
                  ),
                  const SizedBox(height: 18),
                  if (!_tokenMode) ...[
                    TextField(
                      controller: _user,
                      autofocus: true,
                      autofillHints: const [AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _passFocus.requestFocus(),
                      decoration: const InputDecoration(labelText: 'Username'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _pass,
                    focusNode: _passFocus,
                    autofocus: _tokenMode,
                    obscureText: _hide,
                    autofillHints: _tokenMode ? null : const [AutofillHints.password],
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: _tokenMode ? 'Admin token' : 'Password',
                      errorText: _error,
                      errorMaxLines: 3,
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
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => setState(() {
                      _tokenMode = !_tokenMode;
                      _pass.clear();
                      _error = null;
                    }),
                    child: Text(_tokenMode ? 'Sign in with username and password' : 'Use admin token instead',
                        style: const TextStyle(fontSize: 13, color: SdColors.muted)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
