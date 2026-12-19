import 'package:material_ui/material_ui.dart';

import '../models/order.dart';
import '../theme/colors.dart';
import 'common.dart';
import 'format.dart';

Badge2 orderStatusBadge(Order o) {
  if (o.hasIssue && o.status == OrderStatus.delivered) {
    return Badge2.warn('Issue resolved');
  }
  if (o.countMismatch && o.status.isActive) return Badge2.warn('Checking count');
  return switch (o.status) {
    OrderStatus.delivered => Badge2.muted('Delivered'),
    OrderStatus.cancelled => Badge2.danger('Cancelled'),
    OrderStatus.awaitingLaundry => Badge2.warn('Finding laundry'),
    _ => Badge2(o.status.label),
  };
}

/// Bill lines + total, used on Pay and Order detail.
class BillView extends StatelessWidget {
  const BillView({super.key, required this.bill, this.totalLabel, this.extra});
  final Bill bill;
  final String? totalLabel;
  final List<Widget>? extra;

  @override
  Widget build(BuildContext context) {
    return SdCard(
      child: Column(children: [
        for (final l in bill.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(
                  child: Text(l.label,
                      style: const TextStyle(color: SdColors.text, fontSize: 14))),
              Text(
                l.note ?? (l.amount == null ? 'TBD' : rupees(l.amount!)),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: l.note != null && l.note!.startsWith('Free')
                      ? SdColors.leaf
                      : l.note == 'TBD'
                          ? SdColors.warn
                          : SdColors.text,
                ),
              ),
            ]),
          ),
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 8), child: Divider()),
        Row(children: [
          Expanded(
            child: Text(totalLabel ?? 'Total · ${bill.pieces} pieces',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          Text(rupees(bill.total),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        ]),
        ...?extra,
      ]),
    );
  }
}

/// Order card in history lists.
class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, required this.onTap});
  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return SdCard(
      onTap: onTap,
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(o.trackingId,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(width: 6),
          const Text('Tracking ID',
              style: TextStyle(color: SdColors.faint, fontSize: 11.5)),
          const Spacer(),
          orderStatusBadge(o),
        ]),
        const SizedBox(height: 6),
        Text(
            '${dayLabel(o.createdAt)} · ${o.speed == OrderSpeed.express ? 'Express' : 'Standard'}',
            style: const TextStyle(color: SdColors.muted, fontSize: 13)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: Text(o.summary, style: const TextStyle(fontSize: 13.5))),
          Text(rupees(o.total),
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      ]),
    );
  }
}
