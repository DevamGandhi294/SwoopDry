import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/user.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';

/// 04 · Choose role (new users only, once per number).
class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});

  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  UserRole? _role;

  @override
  Widget build(BuildContext context) {
    Widget option(UserRole r, IconData icon, String title, String body) {
      final sel = _role == r;
      return SdCard(
        onTap: () => setState(() => _role = r),
        margin: const EdgeInsets.only(bottom: 12),
        borderColor: sel ? SdColors.teal : SdColors.border,
        color: sel ? SdColors.aquaSoft.withValues(alpha: 0.6) : Colors.white,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconTile(icon, bg: sel ? Colors.white : SdColors.aquaSoft),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 4),
              Text(body, style: const TextStyle(color: SdColors.muted, height: 1.4, fontSize: 13.5)),
            ]),
          ),
          Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off,
              color: sel ? SdColors.teal : SdColors.faint),
        ]),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          children: [
            const ScreenIntro('How will you use Swoopdry?',
                subtitle: "You can't change this later without contacting support."),
            option(UserRole.customer, Icons.local_laundry_service_outlined,
                'I want my laundry done',
                'Book pickups, track orders, pay online. For homes, hostels, PGs and businesses.'),
            option(UserRole.laundry, Icons.storefront_outlined, 'I run a laundry',
                'Get orders near you, receive, wash and return. Your shop is checked by our team before you go live.'),
          ],
        ),
      ),
      bottomNavigationBar: BottomActions(children: [
        BusyButton(
          label: 'Continue',
          onPressed: _role == null
              ? null
              : () => context.read<Session>().chooseRole(_role!),
        ),
        TextButton(
            onPressed: () => context.read<Session>().logout(),
            child: const Text('Use a different number')),
      ]),
    );
  }
}
