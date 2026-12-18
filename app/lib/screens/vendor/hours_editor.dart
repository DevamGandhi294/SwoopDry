import 'package:material_ui/material_ui.dart';

import '../../models/vendor.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';

/// Weekly opening hours, one row per day (like Google Maps business hours).
/// Edits [hours] in place and calls [onChanged].
class HoursEditor extends StatelessWidget {
  const HoursEditor({super.key, required this.hours, required this.onChanged});
  final Map<int, DayHours?> hours;
  final VoidCallback onChanged;

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static TimeOfDay _tod(String s) {
    final p = s.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  Future<void> _pick(BuildContext context, int day, bool open) async {
    final h = hours[day]!;
    final t = await showTimePicker(
      context: context,
      initialTime: _tod(open ? h.open : h.close),
      helpText: '${weekdayShort[day - 1]} · ${open ? 'opens' : 'closes'}',
    );
    if (t == null) return;
    final next = open ? DayHours(_hhmm(t), h.close) : DayHours(h.open, _hhmm(t));
    if (next.closeMin <= next.openMin) {
      if (context.mounted) toast(context, 'Closing time must be after opening time');
      return;
    }
    hours[day] = next;
    onChanged();
  }

  void _copyToAll() {
    final first = hours[1] ?? hours.values.whereType<DayHours>().firstOrNull;
    if (first == null) return;
    for (var d = 1; d <= 7; d++) {
      if (hours[d] != null) hours[d] = first;
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    Widget timeBtn(int day, bool open) => TextButton(
          onPressed: () => _pick(context, day, open),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 36),
            backgroundColor: SdColors.bg,
            foregroundColor: SdColors.text,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(hhmmText(open ? hours[day]!.open : hours[day]!.close),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        );

    return SdCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Column(children: [
        for (var d = 1; d <= 7; d++)
          SizedBox(
            height: 48,
            child: Row(children: [
              SizedBox(
                width: 44,
                child: Text(weekdayShort[d - 1],
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: hours[d] == null
                    ? const Text('Closed', style: TextStyle(color: SdColors.muted))
                    : Row(children: [
                        timeBtn(d, true),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('to', style: TextStyle(color: SdColors.muted)),
                        ),
                        timeBtn(d, false),
                      ]),
              ),
              Switch(
                value: hours[d] != null,
                onChanged: (on) {
                  hours[d] = on ? (hours[1] ?? const DayHours('09:00', '21:00')) : null;
                  if (on && d == 1) hours[1] = const DayHours('09:00', '21:00');
                  onChanged();
                },
              ),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _copyToAll,
            icon: const Icon(Icons.copy_all_outlined, size: 18),
            label: const Text("Use Monday's hours for all open days"),
          ),
        ),
      ]),
    );
  }
}
