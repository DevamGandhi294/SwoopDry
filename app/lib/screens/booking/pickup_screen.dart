import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/address.dart';
import '../../models/order.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../customer/address_screen.dart';
import 'booking_flow.dart';
import 'pay_screen.dart';

/// 10 · Pickup time. Laundry and ride are assigned after payment.
class PickupScreen extends StatefulWidget {
  const PickupScreen({super.key});

  @override
  State<PickupScreen> createState() => _PickupScreenState();
}

class _PickupScreenState extends State<PickupScreen> {
  late final _note = TextEditingController(text: context.read<BookingDraft>().riderNote);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _changeAddress(BookingDraft d) async {
    final s = context.read<Session>();
    final picked = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final a in s.addresses)
            ListTile(
              leading: Icon(a.id == d.address?.id ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: SdColors.teal),
              title: Text('${a.labelText} · ${a.building}'),
              subtitle: Text(a.area),
              onTap: () => Navigator.pop(c, a),
            ),
          ListTile(
            leading: const Icon(Icons.add, color: SdColors.teal),
            title: const Text('Add new address'),
            onTap: () => Navigator.pop(c, 'new'),
          ),
        ]),
      ),
    );
    if (!mounted) return;
    if (picked == 'new') {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddressScreen()));
      if (s.selectedAddress != null) d.setAddress(s.selectedAddress!);
    } else if (picked != null) {
      d.setAddress(picked as Address);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = context.watch<BookingDraft>();
    final st = d.status;
    final express = d.speed == OrderSpeed.express;
    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          const StepHeader(step: 3, title: 'Pickup time'),
          if (express)
            SdCard(
              borderColor: SdColors.teal,
              color: SdColors.aquaSoft.withValues(alpha: 0.5),
              child: Row(children: [
                const IconTile(Icons.bolt, bg: SdColors.lime, fg: SdColors.night),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Now · rider in ~${st.expressPickupMinutes} min',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                    Text('Express is open till ${st.expressOpenTill} today',
                        style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
                  ]),
                ),
              ]),
            )
          else ...[
            const Overline('Standard: choose a slot'),
            const SizedBox(height: 10),
            PillChoice(
              options: st.slots,
              isSelected: (s) => s.id == d.slot?.id,
              isDisabled: (s) => s.full,
              onTap: d.setSlot,
              label: (s) => s.label,
            ),
          ],
          const SectionTitle('Pickup & drop'),
          SdCard(
            child: Row(children: [
              const IconTile(Icons.home_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${d.address!.labelText} · ${d.address!.building}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(d.address!.area, style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
                ]),
              ),
              TextButton(onPressed: () => _changeAddress(d), child: const Text('Change')),
            ]),
          ),
          const FieldLabel('Note for the rider (optional)'),
          TextField(
            controller: _note,
            maxLength: 140,
            onChanged: (v) => d.riderNote = v,
            decoration: const InputDecoration(hintText: 'e.g. Call when you reach the gate'),
          ),
          const SizedBox(height: 6),
          SdCard(
            child: Column(children: [
              _kv('Return by',
                  '${dayLabel(d.promisedReturn)}, ~${timeOfDay(d.promisedReturn)}'),
              const SizedBox(height: 8),
              _kv('Laundry', 'Assigned after payment'),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(children: [
        FilledButton(
          onPressed: d.pickupChosen
              ? () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ChangeNotifierProvider.value(value: d, child: const PayScreen())))
              : null,
          child: const Text('Next: pay'),
        ),
      ]),
    );
  }

  Widget _kv(String k, String v) => Row(children: [
        Text(k, style: const TextStyle(color: SdColors.muted)),
        const Spacer(),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
      ]);
}
