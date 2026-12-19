import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/login_prompt.dart';
import '../../widgets/order_widgets.dart';
import '../booking/booking_flow.dart';
import 'order_detail_screen.dart';
import 'track_screen.dart';

/// 16 · Order history.
class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key});

  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  static const _filters = ['All', 'Active', 'Completed', 'Issues'];
  String _filter = 'All';

  bool _match(Order o) => switch (_filter) {
        'Active' => o.status.isActive,
        'Completed' => o.status == OrderStatus.delivered,
        'Issues' => o.hasIssue || o.countMismatch,
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final api = s.api;
    if (s.user == null) {
      return const LoginPrompt(
        icon: Icons.receipt_long_outlined,
        title: 'Your orders show here',
        body: 'Log in with your WhatsApp number to see and track your orders.',
      );
    }
    return FutureView<List<Order>>(
      key: ValueKey(s.user!.id),
      load: api.getMyOrders,
      builder: (context, orders, reload) {
        final list = orders.where(_match).toList();
        final lastDone = orders.where((o) => o.status == OrderStatus.delivered).firstOrNull;
        return Column(children: [
          Expanded(
            child: RefreshIndicator(
              color: SdColors.teal,
              onRefresh: () async => reload(),
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), children: [
                const Text('Orders', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                PillChoice<String>(
                  options: _filters,
                  isSelected: (f) => f == _filter,
                  onTap: (f) => setState(() => _filter = f),
                  label: (f) => f,
                ),
                const SizedBox(height: 14),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Center(
                        child: Text('No orders here yet', style: TextStyle(color: SdColors.muted))),
                  ),
                for (final o in list)
                  OrderCard(
                    order: o,
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => o.status.isActive
                              ? TrackScreen(orderId: o.id)
                              : OrderDetailScreen(orderId: o.id)));
                      reload();
                    },
                  ),
              ]),
            ),
          ),
          if (lastDone != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: FilledButton(
                onPressed: () => startBooking(context, OrderSpeed.standard, copyFrom: lastDone),
                child: Text('Book again: same as ${lastDone.id}'),
              ),
            ),
        ]);
      },
    );
  }
}
