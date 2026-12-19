import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import 'settings_form.dart';

/// V4 · Shop settings (opened from Profile). Saves a moment after each change.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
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
    return Scaffold(
      appBar: AppBar(title: const Text('Shop settings'), actions: [
        Padding(
          padding: const EdgeInsets.only(right: 18),
          child: Center(
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Saved', style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
          ),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        VendorSettingsForm(s: v.settings, onChanged: _changed),
      ]),
    );
  }
}
