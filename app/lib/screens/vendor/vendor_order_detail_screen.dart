import 'package:material_ui/material_ui.dart';

import '../../models/order.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/photos.dart';
import '../customer/report_screen.dart';

/// V · Past order in full, with "Report an issue".
class VendorOrderDetailScreen extends StatefulWidget {
  const VendorOrderDetailScreen({super.key, required this.order});
  final Order order;

  @override
  State<VendorOrderDetailScreen> createState() => _VendorOrderDetailScreenState();
}

class _VendorOrderDetailScreenState extends State<VendorOrderDetailScreen> {
  Order get o => widget.order;

  @override
  Widget build(BuildContext context) {
    final ts = o.timestamps;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(k, style: const TextStyle(color: SdColors.muted))),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 210),
              child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ]),
        );
    final cancelled = o.status == OrderStatus.cancelled;
    return Scaffold(
      appBar: AppBar(title: Text('Tracking ID · ${o.trackingId}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          cancelled ? Badge2.muted('Cancelled') : Badge2('Completed'),
          o.speed == OrderSpeed.express ? Badge2.lime('Express') : Badge2('Standard', bg: SdColors.aquaSoft),
          if (o.vendorIssue != null) Badge2.warn('Reported: ${o.vendorIssue}'),
          if (o.countMismatch) Badge2.warn('Count issue'),
        ]),
        const SizedBox(height: 12),
        SdCard(
          child: Column(children: [
            row('Customer', o.customerName ?? 'Customer'),
            row('Area', o.address.area),
            row('Booked', dateTime(o.createdAt)),
            if (ts['receivedAtLaundry'] != null) row('Received', dateTime(ts['receivedAtLaundry']!)),
            if (ts['packed'] != null) row('Packed', dateTime(ts['packed']!)),
            if (ts['delivered'] != null) row('Delivered', dateTime(ts['delivered']!)),
            row('Promised by', dateTime(o.readyBy ?? o.promisedBy)),
            if (o.rating != null) row('Customer rating', '${o.rating} / 5'),
          ]),
        ),
        const SectionTitle('Pieces'),
        SdCard(
          child: Column(children: [
            for (final l in o.lines)
              row(l.name, '${l.count} booked${l.laundryCount == null ? '' : ' · ${l.laundryCount} received'}'),
            const Divider(),
            row('Total', '${o.laundryPieces ?? o.pieces} received · ${o.packedCount ?? '–'} packed'),
            for (final f in o.flags) row('Flag: ${f.type}', f.item),
          ]),
        ),
        if (o.vendorPayout != null) ...[
          const SectionTitle('Your earning'),
          SdCard(child: row('Paid at your rates', rupees(o.vendorPayout!))),
        ],
        if (o.receivePhoto != null || o.packingPhoto != null) ...[
          const SectionTitle('Proof photos'),
          Row(children: [
            Expanded(child: PhotoThumb(o.receivePhoto, height: 100, label: 'Received')),
            const SizedBox(width: 10),
            Expanded(child: PhotoThumb(o.packingPhoto, height: 100, label: 'Packed')),
          ]),
        ],
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () async {
            await Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => ReportScreen(order: o, vendor: true)));
            if (mounted) setState(() {});
          },
          icon: const Icon(Icons.flag_outlined),
          label: Text(o.vendorIssue == null ? 'Report an issue' : 'Report another issue'),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Clothes missing, a customer issue or a delivery problem.',
              textAlign: TextAlign.center, style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
        ),
      ]),
    );
  }
}
