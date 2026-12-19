import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/session.dart';
import '../theme/colors.dart';
import 'common.dart';

/// Play Store rule: an app with login must let people delete their account.
/// Asks twice (dialog, then typing DELETE) because it can't be undone.
Future<void> confirmDeleteAccount(BuildContext context) async {
  final s = context.read<Session>();
  final ctrl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Delete your account?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
            'Your name, addresses and login are removed and you are signed out. '
            'Past orders and invoices are kept without your details, as the law needs. '
            'This cannot be undone.',
          ),
          const SizedBox(height: 14),
          const Text('Type DELETE to confirm', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => set(() {}),
            decoration: const InputDecoration(hintText: 'DELETE'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep account')),
          TextButton(
            onPressed: ctrl.text.trim().toUpperCase() == 'DELETE' ? () => Navigator.pop(c, true) : null,
            style: TextButton.styleFrom(foregroundColor: SdColors.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await s.deleteAccount();
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
