import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/user.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';

/// 03 · Code (OTP). One hidden field drives 6 boxes, so typing auto-advances
/// and pasting fills all of them. Auto-submits on the 6th digit.
class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.phone,
    required this.whatsappUpdates,
    this.asRole = UserRole.customer,
    this.popOnSuccess = false,
  });
  final String phone;
  final bool whatsappUpdates;

  /// Role for a new number (from the login screen's partner link).
  final UserRole asRole;

  /// Booking flow: pop `true` instead of leaving the sign-in stack.
  final bool popOnSuccess;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  int _secondsLeft = AppConfig.otpResendAfter.inSeconds;
  int _sends = 1;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startTimer();
    _ctrl.addListener(_onChanged);
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = AppConfig.otpResendAfter.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) t.cancel();
      if (mounted) setState(() => _secondsLeft--);
    });
  }

  void _onChanged() {
    setState(() => _error = null);
    if (_ctrl.text.length == AppConfig.otpLength && !_busy) _verify();
  }

  Future<void> _verify() async {
    final session = context.read<Session>();
    setState(() => _busy = true);
    try {
      final r = await session.api.verifyOtp(widget.phone, _ctrl.text,
          whatsappUpdates: widget.whatsappUpdates);
      if (!mounted) return;
      if (widget.popOnSuccess) {
        await session.signedIn(r, asRole: widget.asRole, showSplash: false);
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      // Leave the sign-in stack; the root switches to the user's home.
      Navigator.of(context).popUntil((r) => r.isFirst);
      await session.signedIn(r, asRole: widget.asRole);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _ctrl.clear();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend({bool sms = false}) async {
    final api = context.read<Session>().api;
    final r = await api.requestOtp(widget.phone, viaSms: sms);
    if (!mounted) return;
    if (!r.sent) {
      showError(context, r.message ?? 'Could not send the code');
      return;
    }
    setState(() => _sends++);
    _startTimer();
    toast(context, sms ? 'Code sent by SMS' : 'New code sent on WhatsApp');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _ctrl.text;
    final demo = context.read<Session>().demo;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            const ScreenIntro('Enter the 6-digit code'),
            Wrap(children: [
              Text('Sent on WhatsApp to +91 ${prettyPhone(widget.phone)}. ',
                  style: const TextStyle(color: SdColors.muted)),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Text('Change number',
                    style: TextStyle(color: SdColors.teal, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 26),
            GestureDetector(
              onTap: () => _focus.requestFocus(),
              child: Stack(children: [
                // Invisible field that receives typing and paste.
                Opacity(
                  opacity: 0,
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(AppConfig.otpLength),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < AppConfig.otpLength; i++)
                      _Box(
                        digit: i < code.length ? code[i] : '',
                        active: i == code.length,
                        error: _error != null,
                      ),
                  ],
                ),
              ]),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: const TextStyle(color: SdColors.danger)),
              ),
            const SizedBox(height: 20),
            Center(
              child: _secondsLeft > 0
                  ? Text('Resend code in 0:${_secondsLeft.toString().padLeft(2, '0')}',
                      style: const TextStyle(color: SdColors.muted))
                  : TextButton(onPressed: _resend, child: const Text('Resend code')),
            ),
            if (_sends >= AppConfig.otpTriesBeforeSms && _secondsLeft <= 0)
              Center(
                child: TextButton(
                    onPressed: () => _resend(sms: true),
                    child: const Text('Get code by SMS')),
              ),
            const SizedBox(height: 10),
            const Text(
              "Didn't get it? Check WhatsApp is installed on this number. "
              'After 3 tries you can get the code by SMS instead.',
              textAlign: TextAlign.center,
              style: TextStyle(color: SdColors.muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 28),
            BusyButton(
              label: 'Verify',
              onPressed: code.length == AppConfig.otpLength && !_busy ? _verify : null,
            ),
            if (demo != null)
              DemoButton(
                label: 'fill code ${demo.demoOtp}',
                onTap: () => _ctrl.text = demo.demoOtp,
              ),
          ],
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.digit, required this.active, required this.error});
  final String digit;
  final bool active;
  final bool error;

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: error
                ? SdColors.danger
                : active
                    ? SdColors.teal
                    : SdColors.border,
            width: active ? 1.8 : 1.2,
          ),
        ),
        child: Text(digit,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      );
}
