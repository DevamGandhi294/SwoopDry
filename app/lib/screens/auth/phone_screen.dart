import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/user.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import 'otp_screen.dart';

/// 02 · WhatsApp number.
///
/// Opens as the app's first screen with "Skip" (customers browse without an
/// account) and a "Partner sign-in" link for laundries. With [checkout] it is
/// pushed from the booking flow and pops `true` once signed in.
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key, this.checkout = false, this.title, this.subtitle});
  final bool checkout;

  /// Override the heading when pushed from somewhere other than booking.
  final String? title;
  final String? subtitle;

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  final _ctrl = TextEditingController();
  bool _updates = true;
  bool _partner = false;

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
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => OtpScreen(
              phone: phone,
              whatsappUpdates: _updates,
              asRole: _partner ? UserRole.laundry : UserRole.customer,
              popOnSuccess: widget.checkout,
            )));
    if (ok == true && widget.checkout && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final ok = _valid.hasMatch(_ctrl.text);
    final startsWrong = _ctrl.text.isNotEmpty && !RegExp(r'^[6-9]').hasMatch(_ctrl.text);
    final title = widget.title ?? (widget.checkout
        ? 'Log in to book'
        : _partner
            ? 'Laundry partner sign-in'
            : 'Enter your WhatsApp number');
    final subtitle = widget.subtitle ?? (widget.checkout
        ? "Your clothes and price are saved. We'll send a one-time code on WhatsApp."
        : _partner
            ? 'Sign in or register your laundry with your WhatsApp number.'
            : "We'll send a one-time code on WhatsApp. No password needed.");
    return Scaffold(
      appBar: widget.checkout ? AppBar() : null,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(24, widget.checkout ? 0 : 16, 24, 24),
          children: [
            if (!widget.checkout) ...[
              Row(children: [
                const SdLogo(size: 40),
                const SizedBox(width: 10),
                const Text('swoopdry',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                        color: SdColors.teal)),
                const Spacer(),
                if (!_partner)
                  TextButton(
                    onPressed: context.read<Session>().continueAsGuest,
                    child: const Text('Skip'),
                  ),
              ]),
              const SizedBox(height: 40),
            ],
            if (_partner) ...[
              const Align(
                alignment: Alignment.centerLeft,
                child: IconTile(Icons.storefront_outlined),
              ),
              const SizedBox(height: 14),
            ],
            ScreenIntro(title, subtitle: subtitle),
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
            if (!widget.checkout) ...[
              const SizedBox(height: 10),
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _partner = !_partner),
                  child: Text(_partner
                      ? 'Not a laundry? Customer sign-in'
                      : 'Run a laundry? Partner sign-in'),
                ),
              ),
            ],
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
            if (AppConfig.useMockApi && !widget.checkout) ...[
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
