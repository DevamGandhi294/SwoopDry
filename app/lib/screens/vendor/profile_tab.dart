import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import 'docs_screen.dart';
import 'rates_screen.dart';
import 'settings_screen.dart';
import 'signup_screen.dart';

/// V9 · Vendor profile, with settings and rates inside.
class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  Future<void> _addStaff(BuildContext context, Session s) async {
    final ctrl = TextEditingController();
    final phone = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Add staff number'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Staff sign in with a WhatsApp code and see only Orders.'),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            decoration: const InputDecoration(prefixText: '+91 ', hintText: '98765 00000'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Add')),
        ],
      ),
    );
    if (phone == null || !RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) return;
    try {
      final list = await s.api.addStaffPhone(phone);
      s.vendor!.staffPhones = list;
      s.setVendor(s.vendor!);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  static Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  static String _hoursSummary(VendorSettings s) {
    final open = s.hours.entries.where((e) => e.value != null).toList();
    if (open.isEmpty) return 'Closed all week';
    final same = open.every((e) => e.value!.open == open.first.value!.open && e.value!.close == open.first.value!.close);
    final days = open.length == 7 ? 'Every day' : open.map((e) => weekdayShort[e.key - 1]).join(', ');
    return same ? '$days · ${open.first.value!.text}' : '$days · hours vary';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final v = s.vendor!;
    Widget stat(String value, String label) => Expanded(
          child: SdCard(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            child: Column(children: [
              Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(color: SdColors.muted, fontSize: 12)),
            ]),
          ),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
      Row(children: [
        const SdLogo(size: 56),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.shopName, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text('${v.ownerName} · +91 ${prettyPhone(s.user!.phone)}',
                style: const TextStyle(color: SdColors.muted, fontSize: 13)),
            const SizedBox(height: 6),
            Row(children: [
              Badge2('Verified vendor'),
              const SizedBox(width: 8),
              const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF2B01E)),
              Text(' ${v.rating.toStringAsFixed(1)} · ${v.ratingCount} ratings',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        stat('${v.onTimePct.toStringAsFixed(0)}%', 'On time'),
        const SizedBox(width: 10),
        stat('${v.countIssuePct}%', 'Count issues'),
        const SizedBox(width: 10),
        stat('${v.reworkPct}%', 'Rework'),
      ]),
      const SectionTitle('Settings'),
      ListCard(children: [
        ListRow(
          icon: Icons.tune,
          title: 'Shop settings',
          subtitle:
              'Auto-accept ${v.settings.autoAccept ? 'on' : 'off'} · ${v.settings.capacityPieces} pcs/day · Express ${v.settings.express ? '${v.settings.expressSlots}/day' : 'off'}',
          onTap: () => _push(context, const SettingsScreen()),
        ),
        ListRow(
          icon: Icons.schedule,
          title: 'Opening hours',
          subtitle: _hoursSummary(v.settings),
          onTap: () => _push(context, const SettingsScreen()),
        ),
        ListRow(
          icon: Icons.currency_rupee,
          title: 'My rates',
          subtitle: 'Your per-piece rates. Customers never see them.',
          onTap: () => _push(context, const RatesScreen()),
        ),
      ]),
      const SectionTitle('Shop'),
      ListCard(children: [
        ListRow(
          icon: Icons.storefront_outlined,
          title: 'Shop details',
          subtitle: v.address,
          onTap: () => v.status == VendorStatus.approved
              ? toast(context, 'To change shop details, WhatsApp your manager at ${AppConfig.supportWhatsApp}')
              : _push(context, VendorSignupScreen(existing: v)),
        ),
        ListRow(
          icon: Icons.description_outlined,
          title: 'Documents & bank',
          subtitle: 'Payout: ${v.payoutText}',
          onTap: () => v.status == VendorStatus.approved
              ? toast(context, 'To change documents or bank, WhatsApp your manager at ${AppConfig.supportWhatsApp}')
              : _push(context, VendorDocsScreen(vendor: v)),
        ),
        ListRow(
          icon: Icons.group_outlined,
          title: 'Staff logins',
          subtitle: '${v.staffPhones.length} staff numbers can receive orders',
          trailing: const Icon(Icons.add, color: SdColors.teal),
          onTap: () => _addStaff(context, s),
        ),
        ListRow(
          icon: Icons.support_agent,
          title: 'Help & support',
          subtitle: 'Talk to your Swoopdry manager',
          onTap: () => toast(context, 'WhatsApp ${AppConfig.supportWhatsApp}'),
        ),
      ]),
      const SizedBox(height: 16),
      OutlinedButton(
        onPressed: s.logout,
        style: OutlinedButton.styleFrom(
            foregroundColor: SdColors.danger, side: const BorderSide(color: SdColors.danger)),
        child: const Text('Log out'),
      ),
    ]);
  }
}
