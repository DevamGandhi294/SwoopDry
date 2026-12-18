import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/pricing.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/login_prompt.dart';
import '../../widgets/delete_account.dart';
import 'saved_addresses_screen.dart';
import 'details_screen.dart';

/// 18 · Account.
class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user;
    if (u == null) {
      return Column(children: [
        const Expanded(
          child: LoginPrompt(
            icon: Icons.person_outline,
            title: 'Log in to Swoopdry',
            body: 'Save your addresses, track orders and get your free deliveries.',
          ),
        ),
        TextButton(
          onPressed: s.logout,
          child: const Text('Run a laundry? Vendor sign-in'),
        ),
        const SizedBox(height: 16),
      ]);
    }
    final free = Pricing.freeDeliveriesLeft(u.ordersPlaced);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
      Row(children: [
        Initials(u.initials, size: 56),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u.name ?? '', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text('+91 ${prettyPhone(u.phone)} · WhatsApp',
                style: const TextStyle(color: SdColors.muted)),
          ]),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DetailsScreen(editing: true))),
          child: const Text('Edit'),
        ),
      ]),
      const SizedBox(height: 18),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (free != null)
            Expanded(
              child: SdCard(
                color: SdColors.teal,
                borderColor: null,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Overline('Free deliveries', color: Color(0xFFB9D6D3)),
                  const SizedBox(height: 6),
                  Text('$free left',
                      style: const TextStyle(color: SdColors.lime, fontSize: 22, fontWeight: FontWeight.w800)),
                  Text('of your first ${AppConfig.introOrderCount} orders',
                      style: const TextStyle(color: Color(0xFFB9D6D3), fontSize: 12.5)),
                ]),
              ),
            ),
          if (free != null) const SizedBox(width: 12),
          Expanded(
            child: SdCard(
              onTap: () => toast(context, 'Your code: ${u.myReferralCode ?? '-'}'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Overline('Refer & earn'),
                const SizedBox(height: 6),
                Text(rupees(50), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const Text("per friend's first order",
                    style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
              ]),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      ListCard(children: [
        ListRow(
          icon: Icons.place_outlined,
          title: 'Saved addresses',
          subtitle: s.addresses.map((a) => a.labelText).toSet().join(', '),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const SavedAddressesScreen())),
        ),
        ListRow(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Wallet',
          subtitle: '${rupees(u.walletBalance)} · refunds land here',
        ),
        ListRow(
          icon: Icons.notifications_none,
          title: 'Notifications',
          subtitle: 'WhatsApp ${u.whatsappUpdates ? 'on' : 'off'} · push ${u.pushUpdates ? 'on' : 'off'}',
          onTap: () => _notifications(context, s),
        ),
        ListRow(
          icon: Icons.support_agent,
          title: 'Help & support',
          subtitle: 'Tickets, FAQs, chat',
          onTap: () => toast(context, 'Support on WhatsApp: ${AppConfig.supportWhatsApp}'),
        ),
      ]),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: () => toast(context, AppConfig.termsUrl), child: const Text('Terms')),
        TextButton(onPressed: () => toast(context, AppConfig.privacyUrl), child: const Text('Privacy')),
      ]),
      OutlinedButton(
        onPressed: s.logout,
        style: OutlinedButton.styleFrom(
            foregroundColor: SdColors.danger, side: const BorderSide(color: SdColors.danger)),
        child: const Text('Log out'),
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => confirmDeleteAccount(context),
        style: TextButton.styleFrom(foregroundColor: SdColors.danger),
        child: const Text('Delete account'),
      ),
    ]);
  }

  void _notifications(BuildContext context, Session s) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: s,
        child: Consumer<Session>(
          builder: (_, s, _) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SwitchListTile(
                title: const Text('Order updates on WhatsApp'),
                value: s.user!.whatsappUpdates,
                onChanged: (v) => s.setNotifications(whatsapp: v),
              ),
              SwitchListTile(
                title: const Text('Push notifications'),
                value: s.user!.pushUpdates,
                onChanged: (v) => s.setNotifications(push: v),
              ),
              const SizedBox(height: 12),
            ]),
          ),
        ),
      ),
    );
  }
}
