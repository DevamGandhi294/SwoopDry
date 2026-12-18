import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import 'vendor_order_card.dart';
import 'vendor_order_detail_screen.dart';

/// V5 · Orders: active orders by stage, plus the order history.
class VendorOrdersTab extends StatefulWidget {
  const VendorOrdersTab({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<VendorOrdersTab> createState() => _VendorOrdersTabState();
}

class _VendorOrdersTabState extends State<VendorOrdersTab> {
  late final Session _s = context.read<Session>();
  List<Order>? _orders;
  List<Order>? _history;
  Object? _error;
  late int _tab = widget.initialTab;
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
      final h = await _s.api.getVendorOrderHistory();
      if (mounted) {
        setState(() {
          _orders = o;
          _history = h;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    final history = _history;
    if (orders == null || history == null) {
      return Center(
          child: _error != null ? Text('$_error') : const CircularProgressIndicator(color: SdColors.teal));
    }
    final lists = [
      orders.where(vendorIncoming).toList(),
      orders.where(vendorInProcess).toList(),
      orders.where(vendorReady).toList(),
      history,
    ];
    final shown = lists[_tab];

    return RefreshIndicator(
      color: SdColors.teal,
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
        const Text('Orders', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        PillChoice<int>(
          options: const [0, 1, 2, 3],
          isSelected: (i) => i == _tab,
          onTap: (i) => setState(() => _tab = i),
          label: (i) => i == 3 ? 'History' : '${['Incoming', 'In process', 'Ready'][i]} ${lists[i].length}',
        ),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 50),
            child: Center(child: Text('Nothing here right now', style: TextStyle(color: SdColors.muted))),
          ),
        if (_tab < 3)
          for (final o in shown) VendorOrderCard(order: o, onChanged: _load)
        else
          for (final o in shown) _historyRow(o),
      ]),
    );
  }

  Widget _historyRow(Order o) {
    final at = o.timestamps['delivered'] ?? o.timestamps['cancelled'] ?? o.createdAt;
    final cancelled = o.status == OrderStatus.cancelled;
    return SdCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: () async {
        await Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => VendorOrderDetailScreen(order: o)));
        _load();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(o.trackingId, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(width: 8),
          if (o.speed == OrderSpeed.express) Badge2.lime('EXPRESS'),
          const Spacer(),
          cancelled ? Badge2.muted('Cancelled') : Badge2('Delivered'),
        ]),
        const SizedBox(height: 6),
        Text('${dayLabel(at)}, ${timeOfDay(at)} · ${o.customerName ?? 'Customer'}',
            style: const TextStyle(color: SdColors.muted, fontSize: 13)),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text(o.summary, style: const TextStyle(fontWeight: FontWeight.w600))),
          if (o.vendorPayout != null && !cancelled)
            Text(rupees(o.vendorPayout!), style: const TextStyle(fontWeight: FontWeight.w700, color: SdColors.teal)),
        ]),
        if (o.vendorIssue != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Badge2.warn('Reported: ${o.vendorIssue}'),
          ),
      ]),
    );
  }
}
