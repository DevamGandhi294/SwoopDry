import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:swoopdry/data/api.dart';
import 'package:swoopdry/data/mock/mock_api.dart';
import 'package:swoopdry/models/address.dart';
import 'package:swoopdry/models/order.dart';
import 'package:swoopdry/models/photo.dart';
import 'package:swoopdry/models/user.dart';
import 'package:swoopdry/models/vendor.dart';

void main() {
  late MockSwoopdryApi api;
  setUp(() => api = MockSwoopdryApi());

  test('wrong OTP is refused, right one signs in', () async {
    await api.requestOtp('9123456789');
    await expectLater(api.verifyOtp('9123456789', '000000'), throwsA(isA<ApiException>()));
    final r = await api.verifyOtp('9123456789', api.demoOtp);
    expect(r.isNewUser, isTrue);
  });

  test('max 3 codes per number in 10 minutes', () async {
    for (var i = 0; i < 3; i++) {
      expect((await api.requestOtp('9000011111')).sent, isTrue);
    }
    expect((await api.requestOtp('9000011111')).sent, isFalse);
  });

  test('Thane West is outside the service area, Powai is inside', () async {
    final places = await api.searchPlaces('thane');
    expect((await api.checkServiceArea(places.first)).serviceable, isFalse);
    final powai = await api.searchPlaces('powai');
    expect((await api.checkServiceArea(powai.first)).serviceable, isTrue);
  });

  test('new customer books, laundry receives and packs, order is delivered', () async {
    await api.verifyOtp('9811112222', api.demoOtp);
    await api.setRole(UserRole.customer);
    await api.updateProfile(name: 'Test User');
    final place = (await api.searchPlaces('powai')).first;
    final addr = await api.saveAddress(Address(
        id: '', label: AddressLabel.home, building: 'A-1', area: place.name,
        city: place.city, pincode: place.pincode, lat: place.lat, lng: place.lng));
    final photo = PhotoRef(bytes: Uint8List(4));
    final intent = await api.createOrder(OrderRequest(
      speed: OrderSpeed.standard,
      addressId: addr.id,
      counts: {'shirt': 2, 'under': 3},
      photos: [photo, photo],
      slotId: null,
    ));
    expect(intent.amount, 2 * 40 + 3 * 12); // first order: delivery free
    final order = await api.confirmPayment(
        intent, PaymentResult(success: true, method: 'upi', paymentId: 'x'));
    expect(order.status, OrderStatus.riderToPickup);
    expect((await api.me())!.ordersPlaced, 1);

    // Laundry side.
    await api.verifyOtp('9930055210', api.demoOtp);
    final inbox = await api.getVendorOrders();
    expect(inbox.any((o) => o.id == order.id), isTrue);
    await api.advanceOrder(order.id); // rider picked up
    final received = await api.receiveOrder(order.id,
        counts: {'shirt': 2, 'under': 3}, openedPhoto: photo);
    expect(received.countMismatch, isFalse);
    for (final s in [OrderStatus.washing, OrderStatus.drying, OrderStatus.ironing]) {
      await api.setOrderStage(order.id, s);
    }
    await expectLater(api.packOrder(order.id, packedCount: 4, packingPhoto: photo),
        throwsA(isA<ApiException>()));
    final packed = await api.packOrder(order.id, packedCount: 5, packingPhoto: photo);
    expect(packed.status, OrderStatus.packed);
    await api.advanceOrder(order.id);
    final done = await api.advanceOrder(order.id);
    expect(done.status, OrderStatus.delivered);
  });

  test('count mismatch flags the order but keeps the price', () async {
    await api.verifyOtp('9930055210', api.demoOtp);
    final before = await api.getOrder('SD-24817');
    final r = await api.receiveOrder('SD-24817',
        counts: {'shirt': 5, 'tshirt': 4, 'pant': 3, 'under': 8, 'sheet': 1},
        openedPhoto: const PhotoRef(url: 'mock://x'),
        mismatchNote: 'one shirt short');
    expect(r.countMismatch, isTrue);
    expect(r.total, before.total);
  });

  test('laundry signs up with only name, address and location', () async {
    await api.verifyOtp('9822233344', api.demoOtp);
    await api.setRole(UserRole.laundry);
    final base = VendorProfile(
      shopName: 'Fresh Fold',
      ownerName: 'Asha P.',
      address: 'Shop 2, Lake Road, Powai 400076',
      services: {},
      status: VendorStatus.draft,
      settings: VendorSettings(),
    );
    await expectLater(api.submitVendorApplication(base), throwsA(isA<ApiException>()));
    base
      ..lat = 19.12
      ..lng = 72.90;
    final v = await api.submitVendorApplication(base);
    expect(v.status, VendorStatus.pending);
    expect(v.services, isNotEmpty);
  });
}
