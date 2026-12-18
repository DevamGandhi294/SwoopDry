import '../config/app_config.dart';
import 'catalog.dart';
import 'order.dart';

/// Works out the bill on the phone so the customer sees the total while
/// counting. The backend recalculates it and its number wins.
class Pricing {
  Pricing._();

  /// Delivery fee for the customer's next order.
  ///
  /// [ordersPlaced] is how many paid orders the customer already has, so the
  /// order being booked is number ordersPlaced + 1.
  static BillLine deliveryLine(
    int ordersPlaced, {
    DeliveryFeeMode mode = AppConfig.deliveryFeeMode,
    int introCount = AppConfig.introOrderCount,
    int fee = AppConfig.deliveryFee,
  }) {
    final n = ordersPlaced + 1;
    final inIntro = n <= introCount;
    const label = 'Pickup & delivery';
    switch (mode) {
      case DeliveryFeeMode.alwaysFree:
        return BillLine(label, 0, note: 'Free');
      case DeliveryFeeMode.alwaysPaid:
        return BillLine(label, fee);
      case DeliveryFeeMode.freeForFirstOrders:
        return inIntro
            ? BillLine(label, 0, note: 'Free · order $n of $introCount')
            : BillLine(label, fee);
      case DeliveryFeeMode.paidFirstThenFree:
        return inIntro
            ? BillLine(label, fee)
            : BillLine(label, 0, note: 'Free');
    }
  }

  /// Free deliveries left, for the account screen. null = rule has no count.
  static int? freeDeliveriesLeft(int ordersPlaced,
      {DeliveryFeeMode mode = AppConfig.deliveryFeeMode,
      int introCount = AppConfig.introOrderCount}) {
    if (mode != DeliveryFeeMode.freeForFirstOrders) return null;
    final left = introCount - ordersPlaced;
    return left < 0 ? 0 : left;
  }

  static Bill compute({
    required List<ItemType> catalog,
    required Map<String, int> counts,
    required OrderSpeed speed,
    required int ordersPlaced,
    DeliveryFeeMode mode = AppConfig.deliveryFeeMode,
    int introCount = AppConfig.introOrderCount,
    int deliveryFee = AppConfig.deliveryFee,
    int expressFee = AppConfig.expressFee,
    int? serviceFee = AppConfig.serviceFee,
  }) {
    final lines = <BillLine>[];
    var total = 0;
    var pieces = 0;

    // One bill line per group, e.g. "Wash + Iron · 13 pieces".
    final groups = <String, (int, int)>{};
    for (final it in catalog) {
      final c = counts[it.id] ?? 0;
      if (c <= 0) continue;
      final prev = groups[it.group] ?? (0, 0);
      groups[it.group] = (prev.$1 + c, prev.$2 + c * it.rate);
      pieces += c;
    }
    groups.forEach((g, v) {
      final label = g == 'Other' ? 'Other items' : g;
      lines.add(BillLine('$label · ${v.$1} ${v.$1 == 1 ? 'piece' : 'pieces'}',
          v.$2));
      total += v.$2;
    });

    lines.add(BillLine('Swoopdry service fee', serviceFee,
        note: serviceFee == null ? 'TBD' : null));
    total += serviceFee ?? 0;

    if (speed == OrderSpeed.express) {
      lines.add(BillLine('Express', expressFee));
      total += expressFee;
    }

    final d = deliveryLine(ordersPlaced,
        mode: mode, introCount: introCount, fee: deliveryFee);
    lines.add(d);
    total += d.amount ?? 0;

    return Bill(lines: lines, total: total, pieces: pieces);
  }

  /// Total of item lines only (for the running total on the count screen).
  static (int pieces, int amount) itemsTotal(
      List<ItemType> catalog, Map<String, int> counts) {
    var p = 0, a = 0;
    for (final it in catalog) {
      final c = counts[it.id] ?? 0;
      p += c;
      a += c * it.rate;
    }
    return (p, a);
  }
}
