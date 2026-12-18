import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/order_widgets.dart';
import '../../widgets/photos.dart';
import '../booking/booking_flow.dart';
import 'report_screen.dart';

/// 17 · Order detail & invoice.
class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return Scaffold(
      appBar: AppBar(title: Text('Tracking ID · $orderId')),
      body: FutureView<Order>(
        load: () => api.getOrder(orderId),
        builder: (context, o, reload) {
          final ts = o.timestamps;
          Widget row(String k, String v) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(child: Text(k, style: const TextStyle(color: SdColors.muted))),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(v,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ]),
              );
          // Active orders (e.g. delivery problem) or up to 48 h after delivery.
          final canReport = o.status.isActive ||
              (o.status == OrderStatus.delivered &&
                  ts['delivered'] != null &&
                  DateTime.now().difference(ts['delivered']!) < const Duration(hours: 48));
          return ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
            Row(children: [
              orderStatusBadge(o),
              const SizedBox(width: 8),
              o.speed == OrderSpeed.express ? Badge2.lime('Express') : Badge2('Standard', bg: SdColors.aquaSoft),
            ]),
            const SizedBox(height: 12),
            SdCard(
              child: Column(children: [
                row('Booked', dateTime(o.createdAt)),
                if (ts['pickedUp'] != null) row('Picked up', dateTime(ts['pickedUp']!)),
                if (ts['delivered'] != null) row('Delivered', dateTime(ts['delivered']!)),
                row('Laundry', '${o.laundryName ?? 'Assigning'}${o.laundryArea == null ? '' : ', ${o.laundryArea}'}'),
                row('Pieces',
                    '${o.laundryPieces ?? o.pieces} counted${o.packedCount == null ? '' : ' · ${o.packedCount} returned'}'),
                row('Address', o.address.building),
              ]),
            ),
            SectionTitle(o.invoiceNo == null ? 'Bill' : 'Tax invoice ${o.invoiceNo}'),
            SdCard(
              child: Column(children: [
                for (final l in o.lines)
                  row('${l.name} · ${l.count} × ${rupees(l.rate)}', rupees(l.amount)),
                const Divider(),
                for (final b in o.bill.lines.where((b) => !b.label.contains('·')))
                  row(b.label, b.note ?? (b.amount == null ? 'TBD' : rupees(b.amount!))),
                const Divider(),
                row('Paid by ${(o.paymentMethod ?? 'upi').toUpperCase()}', rupees(o.total)),
              ]),
            ),
            if (o.receivePhoto != null || o.packingPhoto != null) ...[
              const SectionTitle('Proof photos'),
              Row(children: [
                Expanded(child: PhotoThumb(o.receivePhoto, height: 100, label: "Laundry's receive photo")),
                const SizedBox(width: 10),
                Expanded(child: PhotoThumb(o.packingPhoto, height: 100, label: 'Packing photo')),
              ]),
            ],
            const SizedBox(height: 20),
            if (o.invoiceNo != null)
              OutlinedButton.icon(
                // TODO(backend): GET /v1/orders/:id/invoice.pdf, open with url_launcher.
                onPressed: () => toast(context, 'Invoice PDF comes from the backend (not built yet)'),
                icon: const Icon(Icons.download),
                label: const Text('Download invoice PDF'),
              ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => startBooking(context, o.speed, copyFrom: o),
              child: const Text('Book again'),
            ),
            if (o.hasIssue)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Issue reported. Our team will reply on WhatsApp.',
                    textAlign: TextAlign.center, style: TextStyle(color: SdColors.warn)),
              )
            else if (canReport)
              TextButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => ReportScreen(order: o)))
                    .then((_) => reload()),
                child: const Text('Report a problem'),
              ),
          ]);
        },
      ),
    );
  }
}
