import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/address.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import 'address_screen.dart';

/// Saved addresses: add, edit, delete.
class SavedAddressesScreen extends StatelessWidget {
  const SavedAddressesScreen({super.key});

  Future<void> _delete(BuildContext context, Address a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this address?'),
        content: Text('${a.labelText} · ${a.full}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: SdColors.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await context.read<Session>().deleteAddress(a.id);
      if (context.mounted) toast(context, 'Address deleted');
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  void _open(BuildContext context, [Address? a]) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => AddressScreen(existing: a)));

  @override
  Widget build(BuildContext context) {
    final list = context.watch<Session>().addresses;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('No saved addresses yet', style: TextStyle(color: SdColors.muted))),
          ),
        for (final a in list)
          SdCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  switch (a.label) {
                    AddressLabel.home => Icons.home_outlined,
                    AddressLabel.work => Icons.work_outline,
                    AddressLabel.other => Icons.place_outlined,
                  },
                  color: SdColors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.labelText, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(a.full, style: const TextStyle(color: SdColors.muted, fontSize: 13)),
                  if (a.landmark != null)
                    Text('Near ${a.landmark}', style: const TextStyle(color: SdColors.muted, fontSize: 13)),
                ]),
              ),
              IconButton(
                tooltip: 'Edit',
                onPressed: () => _open(context, a),
                icon: const Icon(Icons.edit_outlined, color: SdColors.teal),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () => _delete(context, a),
                icon: const Icon(Icons.delete_outline, color: SdColors.danger),
              ),
            ]),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () => _open(context),
          icon: const Icon(Icons.add),
          label: const Text('Add address'),
        ),
      ]),
    );
  }
}
