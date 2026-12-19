import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import 'process_screen.dart';
import 'receive_screen.dart';
import 'vendor_order_detail_screen.dart';

bool vendorIncoming(Order o) => o.status.isActive && o.status.index <= OrderStatus.pickedUp.index;
bool vendorInProcess(Order o) =>
    o.status.index >= OrderStatus.receivedAtLaundry.index && o.status.index <= OrderStatus.ironing.index;
bool vendorReady(Order o) => o.status == OrderStatus.packed || o.status == OrderStatus.outForDelivery;

/// Opens the right screen for a vendor's order.
Future<void> openVendorOrder(BuildContext context, Order o) {
  final Widget page = !o.status.isActive
      ? VendorOrderDetailScreen(order: o)
      : vendorIncoming(o)
          ? ReceiveScreen(order: o)
          : ProcessScreen(orderId: o.id);
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

/// Asks for a ready-by time (Standard). Express has the fixed 4 h promise.
Future<DateTime?> pickReadyBy(BuildContext context, Order o) async {
  final now = DateTime.now();
  DateTime at(int dayOffset, int hour) => DateTime(now.year, now.month, now.day + dayOffset, hour);
  final options = <DateTime>[
    for (final h in [14, 18, 21])
      if (at(0, h).difference(now).inMinutes >= 180) at(0, h),
    at(1, 12),
    at(1, 18),
    at(2, 12),
  ].take(4).toList();
  return showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Ready by when?', style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${o.trackingId} · ${o.summary}. The customer sees this time.',
              style: const TextStyle(color: SdColors.muted)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in options)
              ActionChip(
                label: Text('${dayLabel(t)} ${timeOfDay(t)}'),
                onPressed: () => Navigator.pop(c, t),
              ),
            ActionChip(
              avatar: const Icon(Icons.schedule, size: 18),
              label: const Text('Other time'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: c, firstDate: now, lastDate: now.add(const Duration(days: 3)), initialDate: now);
                if (d == null || !c.mounted) return;
                final t = await showTimePicker(context: c, initialTime: const TimeOfDay(hour: 18, minute: 0));
                if (t == null || !c.mounted) return;
                Navigator.pop(c, DateTime(d.year, d.month, d.day, t.hour, t.minute));
              },
            ),
          ]),
        ]),
      ),
    ),
  );
}

/// One order in the vendor's lists (Home, Orders).
class VendorOrderCard extends StatelessWidget {
  const VendorOrderCard({super.key, required this.order, required this.onChanged});
  final Order order;
  final Future<void> Function() onChanged;

  Future<void> _accept(BuildContext context) async {
    final api = context.read<Session>().api;
    DateTime? readyBy;
    if (order.speed == OrderSpeed.standard) {
      readyBy = await pickReadyBy(context, order);
      if (readyBy == null) return;
    }
    await api.acceptOrder(order.id, readyBy: readyBy);
    if (context.mounted) {
      toast(
          context,
          readyBy == null
              ? 'Accepted. Ready by ${timeOfDay(order.promisedBy)} (Express).'
              : 'Accepted. Ready by ${dayLabel(readyBy)} ${timeOfDay(readyBy)}.');
    }
    await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    final express = o.speed == OrderSpeed.express;
    final needsOk = o.status == OrderStatus.awaitingLaundry;
    final area = o.address.area.split(',').last.trim();
    final line = switch (o.status) {
      OrderStatus.awaitingLaundry => '${express ? 'Express' : 'Standard'} · $area',
      OrderStatus.riderToPickup =>
        'Rider at customer${o.rider == null ? '' : ' · ${o.rider!.etaMinutes} min away'} · $area',
      OrderStatus.pickedUp => 'Rider arriving soon · $area',
      OrderStatus.packed => 'Packed · return ride booked',
      _ => o.status.activity,
    };
    final muted = express ? const Color(0xFFB9D6D3) : SdColors.muted;
    final due = express ? o.promisedBy : o.readyBy;
    return SdCard(
      margin: const EdgeInsets.only(bottom: 10),
      color: express ? SdColors.teal : Colors.white,
      borderColor: needsOk ? SdColors.warn : (express ? null : SdColors.border),
      onTap: needsOk ? null : () async {
        await openVendorOrder(context, o);
        await onChanged();
      },
      child: DefaultTextStyle.merge(
        style: TextStyle(color: express ? Colors.white : SdColors.text),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(o.trackingId, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            const SizedBox(width: 8),
            if (express) Badge2.lime('EXPRESS'),
            if (needsOk) Badge2.warn('Needs your OK'),
            if (o.countMismatch) Badge2.warn('Count issue'),
            const Spacer(),
            if (o.vendorPayout != null)
              Text('${rupees(o.vendorPayout!)} to you',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: express ? SdColors.lime : SdColors.teal, fontSize: 13)),
          ]),
          const SizedBox(height: 6),
          Text(line, style: TextStyle(color: muted, fontSize: 13)),
          const SizedBox(height: 4),
          Text(o.summary, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (due != null && o.status.index < OrderStatus.packed.index)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Ready by ${dayLabel(due) == 'Today' ? '' : '${dayLabel(due)} '}${timeOfDay(due)}',
                  style: TextStyle(color: express ? SdColors.lime : SdColors.teal, fontWeight: FontWeight.w700)),
            ),
          if (needsOk) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: BusyButton(label: 'Accept', onPressed: () => _accept(context))),
              const SizedBox(width: 10),
              Expanded(
                child: BusyButton(
                  label: 'Decline',
                  outlined: true,
                  onPressed: () async {
                    await context.read<Session>().api.declineOrder(o.id);
                    await onChanged();
                  },
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
