import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/pricing.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';

/// 05 · Your details. Also used to edit the profile later ([editing]).
class DetailsScreen extends StatefulWidget {
  const DetailsScreen({super.key, this.editing = false, this.checkout = false});
  final bool editing;

  /// Asked during booking: only the name matters, show "Continue".
  final bool checkout;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  late final Session _s = context.read<Session>();
  late final _name = TextEditingController(text: _s.user?.name ?? '');
  late final _email = TextEditingController(text: _s.user?.email ?? '');
  final _ref = TextEditingController();
  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _email, _ref]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _ref.dispose();
    super.dispose();
  }

  bool get _emailOk => _email.text.trim().isEmpty || _emailRe.hasMatch(_email.text.trim());
  bool get _valid => _name.text.trim().length >= 2 && _emailOk;

  Future<void> _save() async {
    await _s.saveProfile(
      name: _name.text,
      email: _email.text,
      referralCode: _ref.text.trim().isEmpty ? null : _ref.text.trim().toUpperCase(),
    );
    if (widget.editing && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final free = Pricing.freeDeliveriesLeft(0);
    return Scaffold(
      appBar: AppBar(
        title: widget.checkout
            ? const Text('Your name')
            : widget.editing
                ? const Text('Edit profile')
                : null,
        actions: [
          if (!widget.editing)
            TextButton(onPressed: _s.logout, child: const Text('Log out')),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            if (!widget.editing)
              const ScreenIntro('Your details',
                  subtitle: 'Takes 20 seconds. We use this on your bills and to reach you.'),
            const FieldLabel('Full name'),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Rohan Kulkarni'),
            ),
            const FieldLabel('Email for invoices (optional)'),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                hintText: 'you@email.com',
                errorText: _emailOk ? null : 'Check the email address',
              ),
            ),
            if (!widget.editing || widget.checkout) ...[
              const FieldLabel('Referral code (optional)'),
              TextField(
                controller: _ref,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(hintText: 'SWOOP-XXXX'),
              ),
              if (free != null && free > 0) ...[
                const SizedBox(height: 18),
                SdCard(
                  color: SdColors.limeSoft,
                  borderColor: null,
                  child: Row(children: [
                    const Icon(Icons.local_shipping_outlined, color: SdColors.teal),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                          'Your first ${AppConfig.introOrderCount} orders have free pickup and delivery.',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ],
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomActions(children: [
        BusyButton(
            label: widget.checkout
                ? 'Continue'
                : widget.editing
                    ? 'Save'
                    : 'Next: pickup address',
            onPressed: _valid ? _save : null),
      ]),
    );
  }
}
