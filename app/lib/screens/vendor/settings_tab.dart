import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import 'settings_form.dart';

/// V4 · Shop settings. Saves automatically a moment after each change.
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  Timer? _save;
  bool _saving = false;

  void _changed() {
    setState(() {});
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 700), () async {
      final s = context.read<Session>();
      setState(() => _saving = true);
      try {
        await s.api.updateVendorSettings(s.vendor!.settings);
        s.setVendor(s.vendor!);
      } catch (e) {
        if (mounted) showError(context, e);
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    });
  }

  @override
  void dispose() {
    _save?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Session>().vendor!;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
      Row(children: [
        const Text('Shop settings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (_saving)
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        else
          const Text('Saved', style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
      ]),
      const SizedBox(height: 14),
      VendorSettingsForm(s: v.settings, onChanged: _changed),
      const SectionTitle('Your rates (per piece)'),
      SdCard(
        child: Column(children: [
          for (final e in v.rateCard.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(child: Text(e.key)),
                Text(rupees(e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          const SizedBox(height: 6),
          const Text('Agreed with the Swoopdry team. Ask your manager to change them.',
              style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
        ]),
      ),
    ]);
  }
}
