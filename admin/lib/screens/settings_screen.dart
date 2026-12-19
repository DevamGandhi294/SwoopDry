import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'shell.dart';

const _feeModes = {
  'freeForFirstOrders': 'Free for the first orders, then paid',
  'paidFirstThenFree': 'Paid for the first orders, then free',
  'alwaysPaid': 'Always paid',
  'alwaysFree': 'Always free',
};

const _cancelSteps = {
  'awaitingLaundry': 'Until a laundry accepts',
  'riderToPickup': 'Until the rider is on the way',
  'pickedUp': 'Until pickup',
};

class _SettingsData {
  _SettingsData(this.settings, this.waitlist);
  final Json settings;
  final List<WaitlistEntry> waitlist;
}

/// Fees, Express hours, pickup slots and service zones (settings table,
/// PATCH /v1/admin/settings). Changes apply at once, no app update needed.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AsyncView<_SettingsData>(
      load: () async {
        final r = await Future.wait([context.api.settings(), context.api.waitlist()]);
        return _SettingsData(r[0] as Json, r[1] as List<WaitlistEntry>);
      },
      builder: (context, d, reload) => _SettingsForm(key: ObjectKey(d), data: d, reload: reload),
    );
  }
}

Json _deepCopy(Object? v) => v is Map ? (jsonDecode(jsonEncode(v)) as Map).cast<String, dynamic>() : <String, dynamic>{};

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({super.key, required this.data, required this.reload});
  final _SettingsData data;
  final Future<void> Function() reload;

  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  late final Json _pricing = _deepCopy(widget.data.settings['pricing']);
  late final Json _service = _deepCopy(widget.data.settings['service']);
  late final Json _zones = _deepCopy(widget.data.settings['zones']);
  bool _saving = false;

  List<Json> get _areas => (_zones['areas'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();

  Map<String, Json> get _changed {
    final out = <String, Json>{};
    for (final (k, v) in [('pricing', _pricing), ('service', _service), ('zones', _zones)]) {
      if (jsonEncode(v) != jsonEncode(widget.data.settings[k])) out[k] = v;
    }
    return out;
  }

  Future<void> _save() async {
    final ch = _changed;
    if (ch.isEmpty) return;
    final slots = (_service['slotHours'] as List? ?? []);
    if (slots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add at least one pickup slot.')));
      return;
    }
    final ok = await confirm(
      context,
      title: 'Save ${ch.keys.map((k) => {'pricing': 'fees', 'service': 'hours & slots', 'zones': 'zones'}[k]).join(', ')}?',
      body: 'Changes apply to new orders straight away.',
      ok: 'Save changes',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final r = await runAction(context, () => context.api.patchSettings(ch), success: 'Settings saved');
    if (!mounted) return;
    setState(() => _saving = false);
    if (r != null) await widget.reload();
  }

  void _set(Json m, String k, Object? v) => setState(() => m[k] = v);

  @override
  Widget build(BuildContext context) {
    final changed = _changed.isNotEmpty;
    final wide = MediaQuery.sizeOf(context).width >= 1280;
    final fees = Panel(
      title: 'Fees',
      child: Column(
        children: [
          FieldRow(
            label: 'Delivery fee rule',
            child: DropdownButton<String>(
              value: _feeModes.containsKey(_pricing['deliveryFeeMode']) ? _pricing['deliveryFeeMode'] as String : 'freeForFirstOrders',
              items: [for (final e in _feeModes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => _set(_pricing, 'deliveryFeeMode', v),
            ),
          ),
          FieldRow(
            label: 'Intro orders',
            help: 'How many first orders the rule above counts',
            child: NumBox(value: _pricing['introOrderCount'] as num?, width: 90, onChanged: (v) => _set(_pricing, 'introOrderCount', v)),
          ),
          FieldRow(
            label: 'Delivery fee',
            help: 'Pickup + drop, per order',
            child: NumBox(value: _pricing['deliveryFee'] as num?, prefix: '₹ ', onChanged: (v) => _set(_pricing, 'deliveryFee', v)),
          ),
          FieldRow(
            label: 'Express fee',
            child: NumBox(value: _pricing['expressFee'] as num?, prefix: '₹ ', onChanged: (v) => _set(_pricing, 'expressFee', v)),
          ),
          FieldRow(
            label: 'Swoopdry service fee',
            help: 'Leave empty while it is still TBD (counts as ₹0)',
            child: NumBox(
              value: _pricing['serviceFee'] as num?,
              prefix: '₹ ',
              allowEmpty: true,
              hint: 'TBD',
              onChanged: (v) => _set(_pricing, 'serviceFee', v),
            ),
          ),
        ],
      ),
    );

    final slots = ((_service['slotHours'] as List?) ?? []).map((e) => (e as num).toInt()).toList()..sort();
    final service = Panel(
      title: 'Express hours & pickup slots',
      child: Column(
        children: [
          FieldRow(
            label: 'Express opens',
            help: hourLabel(((_service['expressOpenHour'] as num?) ?? 8).toInt()),
            child: NumBox(
              value: _service['expressOpenHour'] as num?,
              suffix: 'h',
              width: 90,
              onChanged: (v) => _set(_service, 'expressOpenHour', v),
            ),
          ),
          FieldRow(
            label: 'Express closes',
            help: hourLabel(((_service['expressCloseHour'] as num?) ?? 19).toInt()),
            child: NumBox(
              value: _service['expressCloseHour'] as num?,
              suffix: 'h',
              width: 90,
              onChanged: (v) => _set(_service, 'expressCloseHour', v),
            ),
          ),
          FieldRow(
            label: 'Express pickup promise',
            child: NumBox(
              value: _service['expressPickupMinutes'] as num?,
              suffix: 'min',
              width: 110,
              onChanged: (v) => _set(_service, 'expressPickupMinutes', v),
            ),
          ),
          FieldRow(
            label: 'Express return',
            help: 'Hours from booking',
            child: NumBox(
              value: _service['expressReturnHours'] as num?,
              suffix: 'h',
              width: 90,
              onChanged: (v) => _set(_service, 'expressReturnHours', v),
            ),
          ),
          FieldRow(
            label: 'Standard return',
            help: 'Hours after the pickup slot ends',
            child: NumBox(
              value: _service['standardReturnHours'] as num?,
              suffix: 'h',
              width: 90,
              onChanged: (v) => _set(_service, 'standardReturnHours', v),
            ),
          ),
          FieldRow(
            label: 'Slot length',
            child: NumBox(
              value: _service['slotLengthHours'] as num?,
              suffix: 'h',
              width: 90,
              onChanged: (v) => _set(_service, 'slotLengthHours', v),
            ),
          ),
          FieldRow(
            label: 'Free cancel',
            child: DropdownButton<String>(
              value: _cancelSteps.containsKey(_service['cancelFreeUntil']) ? _service['cancelFreeUntil'] as String : 'riderToPickup',
              items: [for (final e in _cancelSteps.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => _set(_service, 'cancelFreeUntil', v),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Standard pickup slots (start times)', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var h = 6; h <= 21; h++)
                  FilterChip(
                    label: Text(hourLabel(h)),
                    selected: slots.contains(h),
                    showCheckmark: false,
                    selectedColor: SdColors.teal,
                    labelStyle: TextStyle(
                      color: slots.contains(h) ? Colors.white : SdColors.text,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    shape: const StadiumBorder(side: BorderSide(color: SdColors.border)),
                    onSelected: (on) => _set(_service, 'slotHours', on ? ([...slots, h]..sort()) : slots.where((x) => x != h).toList()),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    final areas = _areas;
    final zones = Panel(
      title: 'Service zones',
      trailing: TextButton.icon(
        onPressed: () => _set(_zones, 'areas', [
          ...areas,
          {'name': 'New area', 'lat': 19.07, 'lng': 72.87},
        ]),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add zone'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldRow(
            label: 'Radius around each zone centre',
            help: 'Addresses outside every zone are not served (and can join the waitlist)',
            child: NumBox(
              value: _zones['radiusKm'] as num?,
              suffix: 'km',
              decimal: true,
              width: 100,
              onChanged: (v) => _set(_zones, 'radiusKm', v),
            ),
          ),
          const SizedBox(height: 6),
          for (final (i, a) in areas.indexed)
            Padding(
              key: ValueKey('zone-$i-${areas.length}'),
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextBox(value: '${a['name'] ?? ''}', width: 180, hint: 'Area name', onChanged: (v) => _editArea(i, 'name', v)),
                  NumBox(
                    value: a['lat'] as num?,
                    decimal: true,
                    width: 160,
                    prefix: 'lat ',
                    onChanged: (v) => v == null ? null : _editArea(i, 'lat', v),
                  ),
                  NumBox(
                    value: a['lng'] as num?,
                    decimal: true,
                    width: 160,
                    prefix: 'lng ',
                    onChanged: (v) => v == null ? null : _editArea(i, 'lng', v),
                  ),
                  IconButton(
                    tooltip: 'Remove zone',
                    onPressed: () => _set(_zones, 'areas', [...areas]..removeAt(i)),
                    icon: const Icon(Icons.delete_outline, color: SdColors.muted),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            'Tip: in Google Maps, right-click a point to copy its lat, lng.',
            style: TextStyle(color: SdColors.muted, fontSize: 12.5),
          ),
        ],
      ),
    );

    final wl = widget.data.waitlist;
    final waitlist = Panel(
      title: 'Waitlist (${wl.length})',
      child: wl.isEmpty
          ? const EmptyNote('Nobody outside the zones has asked yet.')
          : Column(
              children: [
                for (final w in wl.take(30))
                  KV(w.name, '${w.lat.toStringAsFixed(4)}, ${w.lng.toStringAsFixed(4)} · ${ago(w.createdAt)}', labelWidth: 160),
              ],
            ),
    );

    return PageScroll(
      children: [
        PageHeader(
          'Fees, hours & zones',
          subtitle: 'Applies to new orders as soon as you save',
          actions: [FilledButton(onPressed: !changed || _saving ? null : _save, child: Text(changed ? 'Save changes' : 'No changes'))],
        ),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Column(children: [fees, const SizedBox(height: 18), zones])),
              const SizedBox(width: 18),
              Expanded(child: Column(children: [service, const SizedBox(height: 18), waitlist])),
            ],
          )
        else ...[
          fees,
          const SizedBox(height: 18),
          service,
          const SizedBox(height: 18),
          zones,
          const SizedBox(height: 18),
          waitlist,
        ],
      ],
    );
  }

  void _editArea(int i, String k, Object v) {
    final list = _areas;
    list[i] = {...list[i], k: v};
    setState(() => _zones['areas'] = list);
  }
}
