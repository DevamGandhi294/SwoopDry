import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import 'otp_screen.dart';

/// 02 · WhatsApp number.
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  final _ctrl = TextEditingController();
  bool _updates = true;

  static final _valid = RegExp(r'^[6-9]\d{9}$');

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final phone = _ctrl.text;
    final api = context.read<Session>().api;
    final r = await api.requestOtp(phone);
    if (!mounted) return;
    if (!r.sent) {
      showError(context, r.message ?? 'Could not send the code');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => OtpScreen(phone: phone, whatsappUpdates: _updates)));
  }

  @override
  Widget build(BuildContext context) {
    final ok = _valid.hasMatch(_ctrl.text);
    final startsWrong = _ctrl.text.isNotEmpty && !RegExp(r'^[6-9]').hasMatch(_ctrl.text);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          children: [
            const Row(children: [
              SdLogo(size: 40),
              SizedBox(width: 10),
              Text('swoopdry',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      color: SdColors.teal)),
            ]),
            const SizedBox(height: 40),
            const ScreenIntro('Enter your WhatsApp number',
                subtitle: "We'll send a one-time code on WhatsApp. No password needed."),
            const FieldLabel('WhatsApp number'),
            TextField(
              controller: _ctrl,
              keyboardType: TextInputType.phone,
              autofocus: true,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: 1),
              decoration: InputDecoration(
                hintText: '98200 12345',
                errorText: startsWrong ? 'Indian mobile numbers start with 6, 7, 8 or 9' : null,
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 16, right: 8),
                  child: Text(AppConfig.countryCode,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
              ),
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: () => setState(() => _updates = !_updates),
              child: Row(children: [
                Checkbox(
                  value: _updates,
                  activeColor: SdColors.teal,
                  onChanged: (v) => setState(() => _updates = v ?? true),
                ),
                const Expanded(child: Text('Send my order updates on WhatsApp too')),
              ]),
            ),
            const SizedBox(height: 24),
            BusyButton(label: 'Send code on WhatsApp', onPressed: ok ? _send : null),
            const SizedBox(height: 16),
            const Text.rich(
              TextSpan(
                text: 'By continuing you agree to the ',
                children: [
                  TextSpan(text: 'Terms', style: TextStyle(color: SdColors.teal, fontWeight: FontWeight.w700)),
                  TextSpan(text: ' and '),
                  TextSpan(text: 'Privacy Policy', style: TextStyle(color: SdColors.teal, fontWeight: FontWeight.w700)),
                ],
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: SdColors.muted, fontSize: 12.5),
            ),
            if (AppConfig.useMockApi) ...[
              const SizedBox(height: 28),
              SdCard(
                color: SdColors.violetSoft,
                borderColor: null,
                child: const Text(
                  'Demo mode (no backend). Try 98200 12345 for a customer with orders, '
                  '99300 55210 for an approved laundry, or any other number to sign up. '
                  'The code is 123456.',
                  style: TextStyle(color: SdColors.violet, fontSize: 13, height: 1.4),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
