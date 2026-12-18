import 'package:material_ui/material_ui.dart';

import '../../models/vendor.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';

const _times = [
  '6:00 AM', '7:00 AM', '8:00 AM', '9:00 AM', '10:00 AM', '11:00 AM',
  '5:00 PM', '6:00 PM', '7:00 PM', '8:00 PM', '9:00 PM', '10:00 PM', '11:00 PM',
];
const _days = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

/// V4 fields; also step 3 of partner sign-up.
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

    Widget slider(String t, String val, double v, double min, double max, int div,
            ValueChanged<double> f) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(children: [
            Row(children: [
              Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(val, style: const TextStyle(fontWeight: FontWeight.w800, color: SdColors.teal)),
            ]),
            Slider(
              value: v,
              min: min,
              max: max,
              divisions: div,
              activeColor: SdColors.teal,
              onChanged: (x) => _set(() => f(x)),
            ),
          ]),
        );

    Widget timePick(String label, String value, ValueChanged<String> f) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
            DropdownButton<String>(
              value: _times.contains(value) ? value : null,
              hint: Text(value),
              isExpanded: true,
              underline: const SizedBox(),
              style: const TextStyle(
                  fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: SdColors.text, fontSize: 15),
              items: [for (final t in _times) DropdownMenuItem(value: t, child: Text(t))],
              onChanged: (x) => x == null ? null : _set(() => f(x)),
            ),
          ]),
        );

    return Column(children: [
      ListCard(children: [
        toggle('Accepting orders', 'Turn off for holidays or rush', s.accepting, (v) => s.accepting = v),
        toggle('Auto-accept new orders', 'Off: you accept or decline each one', s.autoAccept,
            (v) => s.autoAccept = v),
        toggle('Express orders', 'You return in 2–3 hours', s.express, (v) => s.express = v),
      ]),
      const SizedBox(height: 12),
      SdCard(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(children: [
          slider('Daily capacity', '${s.capacityPieces} pieces', s.capacityPieces.toDouble(), 50, 1000,
              19, (v) => s.capacityPieces = v.round()),
          if (s.express)
            slider('Express slots per day', '${s.expressSlots} orders', s.expressSlots.toDouble(), 0, 20,
                20, (v) => s.expressSlots = v.round()),
          slider('Service radius', '${s.radiusKm.toStringAsFixed(0)} km', s.radiusKm, 1, 10, 9,
              (v) => s.radiusKm = v.roundToDouble()),
        ]),
      ),
      const SizedBox(height: 12),
      SdCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Working hours', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Row(children: [
            timePick('Opens', s.opens, (v) => s.opens = v),
            const SizedBox(width: 16),
            timePick('Closes', s.closes, (v) => s.closes = v),
          ]),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var i = 0; i < 7; i++)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _set(() =>
                    s.days.contains(i + 1) ? s.days.remove(i + 1) : s.days.add(i + 1)),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: s.days.contains(i + 1) ? SdColors.teal : SdColors.bg,
                  child: Text(_days[i],
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: s.days.contains(i + 1) ? Colors.white : SdColors.muted)),
                ),
              ),
          ]),
        ]),
      ),
    ]);
  }
}
