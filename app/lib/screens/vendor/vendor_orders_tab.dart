import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import 'process_screen.dart';
import 'receive_screen.dart';

/// V5 · Orders inbox. Polls every 20 s.
class VendorOrdersTab extends StatefulWidget {
  const VendorOrdersTab({super.key});

  @override
  State<VendorOrdersTab> createState() => _VendorOrdersTabState();
}

class _VendorOrdersTabState extends State<VendorOrdersTab> {
  late final Session _s = context.read<Session>();
  List<Order>? _orders;
  Object? _error;
  int _tab = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await _s.api.getVendorOrders();
      if (mounted) setState(() => _orders = o);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  static bool _incoming(Order o) => o.status.index <= OrderStatus.pickedUp.index;
  static bool _inProcess(Order o) =>
      o.status.index >= OrderStatus.receivedAtLaundry.index && o.status.index <= OrderStatus.ironing.index;
  static bool _ready(Order o) => o.status == OrderStatus.packed;

  Future<void> _open(Order o) async {
    final Widget page = _incoming(o) ? ReceiveScreen(order: o) : ProcessScreen(orderId: o.id);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Session>().vendor!;
    final orders = _orders;
    if (orders == null) {
      return Center(
          child: _error != null ? Text('$_error') : const CircularProgressIndicator(color: SdColors.teal));
    }
    final usedToday = orders.where((o) => !_incoming(o)).fold<int>(0, (s, o) => s + o.pieces);
    final left = (v.settings.capacityPieces - usedToday).clamp(0, 99999);
    final lists = [orders.where(_incoming).toList(), orders.where(_inProcess).toList(), orders.where(_ready).toList()];
    final shown = lists[_tab];

    return RefreshIndicator(
      color: SdColors.teal,
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
        Overline(v.shopName),
        const SizedBox(height: 4),
        Row(children: [
          const Text('Orders', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const Spacer(),
          v.settings.accepting ? Badge2('Open · $left pcs left') : Badge2.warn('Paused'),
        ]),
        const SizedBox(height: 14),
        PillChoice<int>(
          options: const [0, 1, 2],
          isSelected: (i) => i == _tab,
          onTap: (i) => setState(() => _tab = i),
          label: (i) => '${['Incoming', 'In process', 'Ready'][i]} ${lists[i].length}',
        ),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 50),
            child: Center(child: Text('Nothing here right now', style: TextStyle(color: SdColors.muted))),
          ),
        for (final o in shown) _card(o),
        const SizedBox(height: 6),
        Text(
          v.settings.autoAccept
              ? 'Auto-accept is on, so new orders land here directly. Turn it off in Settings to accept or decline each one.'
              : 'Auto-accept is off: accept or decline each new order within 10 minutes.',
          style: const TextStyle(color: SdColors.muted, fontSize: 12.5, height: 1.4),
        ),
      ]),
    );
  }

  Widget _card(Order o) {
    final express = o.speed == OrderSpeed.express;
    final needsOk = o.status == OrderStatus.awaitingLaundry;
    final line = switch (o.status) {
      OrderStatus.awaitingLaundry => 'Standard · ${o.address.area.split(',').last.trim()}',
      OrderStatus.riderToPickup =>
        'Rider at customer${o.rider == null ? '' : ' · ${o.rider!.etaMinutes} min away'} · ${o.address.area.split(',').last.trim()}',
      OrderStatus.pickedUp => 'Rider arriving soon · ${o.address.area.split(',').last.trim()}',
      OrderStatus.packed => 'Packed · return ride booked',
      _ => o.status.activity,
    };
    return SdCard(
      margin: const EdgeInsets.only(bottom: 10),
      color: express ? SdColors.teal : Colors.white,
      borderColor: needsOk ? SdColors.warn : (express ? null : SdColors.border),
      onTap: needsOk ? null : () => _open(o),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: express ? Colors.white : SdColors.text),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(o.id, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            const SizedBox(width: 8),
            if (express) Badge2.lime('EXPRESS'),
            if (needsOk) Badge2.warn('Needs your OK'),
            if (o.countMismatch) Badge2.warn('Count issue'),
            const Spacer(),
            if (o.vendorPayout != null)
              Text('${rupees(o.vendorPayout!)} to you',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: express ? SdColors.lime : SdColors.teal,
                      fontSize: 13)),
          ]),
          const SizedBox(height: 6),
          Text(line, style: TextStyle(color: express ? const Color(0xFFB9D6D3) : SdColors.muted, fontSize: 13)),
          const SizedBox(height: 4),
          Text(o.summary, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (express && o.status != OrderStatus.packed)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Return by ${timeOfDay(o.promisedBy)}',
                  style: const TextStyle(color: SdColors.lime, fontWeight: FontWeight.w700)),
            ),
          if (needsOk) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: BusyButton(
                  label: 'Accept',
                  onPressed: () async {
                    await _s.api.acceptOrder(o.id);
                    await _load();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BusyButton(
                  label: 'Decline',
                  outlined: true,
                  onPressed: () async {
                    await _s.api.declineOrder(o.id);
                    await _load();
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
