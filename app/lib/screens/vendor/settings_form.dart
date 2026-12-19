import 'package:material_ui/material_ui.dart';

import '../../models/vendor.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import 'hours_editor.dart';

/// Vendor settings, inside Profile > Shop settings.
class VendorSettingsForm extends StatelessWidget {
  const VendorSettingsForm({super.key, required this.s, required this.onChanged});
  final VendorSettings s;
  final VoidCallback onChanged;

  void _set(void Function() f) {
    f();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    Widget toggle(String t, String sub, bool v, ValueChanged<bool> f) => SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(sub, style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
          value: v,
          onChanged: (x) => _set(() => f(x)),
        );

    Widget slider(String t, String val, String help, double v, double min, double max, int div,
            ValueChanged<double> f) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(val, style: const TextStyle(fontWeight: FontWeight.w800, color: SdColors.teal)),
            ]),
            Text(help, style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
            Slider(
              value: v.clamp(min, max),
              min: min,
              max: max,
              divisions: div,
              activeColor: SdColors.teal,
              onChanged: (x) => _set(() => f(x)),
            ),
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListCard(children: [
        toggle(
            'Auto-accept new orders',
            s.autoAccept
                ? 'On: orders land directly, like a KOT'
                : 'Off: you accept each order and give a ready-by time',
            s.autoAccept,
            (v) => s.autoAccept = v),
        toggle('Express orders', 'Done within 4 hours of pickup', s.express, (v) => s.express = v),
      ]),
      const SizedBox(height: 12),
      SdCard(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(children: [
          slider('Daily capacity', '${s.capacityPieces} pieces',
              'Default for every day. Change just today on Home.',
              s.capacityPieces.toDouble(), 50, 1000, 19, (v) => s.capacityPieces = v.round()),
          if (s.express)
            slider('Express limit per day', '${s.expressSlots} orders',
                'Most Express orders you take in a day.',
                s.expressSlots.toDouble(), 0, 20, 20, (v) => s.expressSlots = v.round()),
          slider('Service radius', '${s.radiusKm.toStringAsFixed(0)} km', 'How far customers can be.',
              s.radiusKm, 1, 10, 9, (v) => s.radiusKm = v.roundToDouble()),
        ]),
      ),
      const SectionTitle('Opening hours'),
      HoursEditor(hours: s.hours, onChanged: onChanged),
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'We remind you to punch in at opening time and punch you out at closing time.',
          style: TextStyle(color: SdColors.muted, fontSize: 12.5),
        ),
      ),
    ]);
  }
}
