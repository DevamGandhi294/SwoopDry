import 'package:flutter_test/flutter_test.dart';
import 'package:swoopdry/config/app_config.dart';
import 'package:swoopdry/data/mock/mock_seed.dart';
import 'package:swoopdry/models/order.dart';
import 'package:swoopdry/models/pricing.dart';
import 'package:swoopdry/widgets/format.dart';

void main() {
  group('delivery fee rule', () {
    test('free for first 3 orders, then charged', () {
      for (var placed = 0; placed < 3; placed++) {
        final l = Pricing.deliveryLine(placed,
            mode: DeliveryFeeMode.freeForFirstOrders, introCount: 3, fee: 49);
        expect(l.amount, 0);
        expect(l.note, 'Free · order ${placed + 1} of 3');
      }
      expect(
          Pricing.deliveryLine(3, mode: DeliveryFeeMode.freeForFirstOrders, introCount: 3, fee: 49)
              .amount,
          49);
    });

    test('paid for first 3 orders, then free', () {
      expect(
          Pricing.deliveryLine(0, mode: DeliveryFeeMode.paidFirstThenFree, introCount: 3, fee: 49)
              .amount,
          49);
      expect(
          Pricing.deliveryLine(3, mode: DeliveryFeeMode.paidFirstThenFree, introCount: 3, fee: 49)
              .amount,
          0);
    });

    test('free deliveries left never goes negative', () {
      expect(Pricing.freeDeliveriesLeft(1, mode: DeliveryFeeMode.freeForFirstOrders, introCount: 3), 2);
      expect(Pricing.freeDeliveriesLeft(9, mode: DeliveryFeeMode.freeForFirstOrders, introCount: 3), 0);
      expect(Pricing.freeDeliveriesLeft(0, mode: DeliveryFeeMode.paidFirstThenFree), isNull);
    });
  });

  test('bill matches the design example (22 pieces, express, first order)', () {
    final bill = Pricing.compute(
      catalog: mockCatalog,
      counts: {'shirt': 6, 'tshirt': 4, 'pant': 3, 'under': 8, 'sheet': 1},
      speed: OrderSpeed.express,
      ordersPlaced: 0,
      mode: DeliveryFeeMode.freeForFirstOrders,
      introCount: 3,
      expressFee: 149,
      serviceFee: null,
    );
    // Wash + Iron: 6×40 + 4×35 + 3×45 = 515; Wash & fold: 8×12 + 50 = 146.
    expect(bill.pieces, 22);
    expect(bill.total, 515 + 146 + 149);
    expect(bill.lines.first.label, 'Wash + Iron · 13 pieces');
    expect(bill.lines.firstWhere((l) => l.label.startsWith('Swoopdry')).note, 'TBD');
  });

  test('rupee formatting uses Indian grouping', () {
    expect(rupees(820), '₹820');
    expect(rupees(23028), '₹23,028');
    expect(rupees(1234567), '₹12,34,567');
    expect(rupees(-200), '−₹200');
  });
}
