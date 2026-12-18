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

  group('vendor round 3', () {
    setUp(() async {
      await api.verifyOtp('9930055210', api.demoOtp);
      // Open all day so the tests don't depend on the clock.
      final st = api.vendors['9930055210']!.settings
        ..hours = {for (var d = 1; d <= 7; d++) d: const DayHours('00:00', '23:59')};
      await api.updateVendorSettings(st);
    });

    test('punch in / out and today capacity show in stats', () async {
      await api.setPunchedIn(false);
      expect((await api.getVendorStats()).punchedIn, isFalse);
      await api.setPunchedIn(true);
      await api.setTodayCapacity(120);
      final st = await api.getVendorStats();
      expect(st.punchedIn, isTrue);
      expect(st.todayCapacity, 120);
      expect(st.openNow, isTrue);
      expect(st.completedWeek, greaterThanOrEqualTo(2));
    });

    test('cannot punch in on a closed day', () async {
      final st = api.vendors['9930055210']!.settings;
      st.hours[DateTime.now().weekday] = null;
      await expectLater(api.setPunchedIn(true), throwsA(isA<ApiException>()));
    });

    test('vendor rates are saved and must be above zero', () async {
      final rates = await api.getVendorRates();
      rates.firstWhere((r) => r.itemId == 'shirt').rate = 33;
      final saved = await api.saveVendorRates(rates);
      expect(saved.firstWhere((r) => r.itemId == 'shirt').rate, 33);
      rates.first.rate = 0;
      await expectLater(api.saveVendorRates(rates), throwsA(isA<ApiException>()));
    });

    test('manual accept stores the ready-by time', () async {
      final readyBy = DateTime.now().add(const Duration(hours: 6));
      final o = await api.acceptOrder('SD-24825', readyBy: readyBy);
      expect(o.status, OrderStatus.riderToPickup);
      expect(o.readyBy, readyBy);
      await expectLater(
          api.acceptOrder('SD-24822', readyBy: DateTime.now().subtract(const Duration(hours: 1))),
          throwsA(isA<ApiException>()));
    });

    test('history has only finished orders and takes reports', () async {
      final h = await api.getVendorOrderHistory();
      expect(h, isNotEmpty);
      expect(h.every((o) => !o.status.isActive), isTrue);
      await api.reportVendorIssue(h.first.id,
          type: 'Clothes missing', description: 'One shirt short in the bag', photos: []);
      expect(api.orders[h.first.id]!.vendorIssue, 'Clothes missing');
      await expectLater(
          api.reportVendorIssue(h.first.id, type: 'Nope', description: 'xxxxxx', photos: []),
          throwsA(isA<ApiException>()));
    });
  });

  test('auto punch-out after closing time', () {
    final s = VendorSettings(
      hours: {for (var d = 1; d <= 7; d++) d: const DayHours('09:00', '21:00')},
      punchedIn: true,
      punchedInAt: DateTime(2026, 12, 18, 10),
    );
    expect(s.closedSincePunchIn(DateTime(2026, 12, 18, 20, 59)), isFalse);
    expect(s.closedSincePunchIn(DateTime(2026, 12, 18, 21, 0)), isTrue);
    expect(s.capacityOn(DateTime(2026, 12, 18)), 300);
    s.todayCapacity = const TodayCapacity('2026-12-18', 90);
    expect(s.capacityOn(DateTime(2026, 12, 18, 12)), 90);
    expect(s.capacityOn(DateTime(2026, 12, 19, 12)), 300);
  });

  test('address needs a 6-digit pin code', () async {
    await api.verifyOtp('9820012345', api.demoOtp);
    Address a(String pin) => Address(
        id: '', label: AddressLabel.other, building: 'A-1', area: 'Powai',
        city: 'Mumbai', pincode: pin, lat: 19.1, lng: 72.9);
    await expectLater(api.saveAddress(a('4000')), throwsA(isA<ApiException>()));
    expect((await api.saveAddress(a('400076'))).pincode, '400076');
  });

  test('addresses can be edited and deleted', () async {
    await api.verifyOtp('9820012345', api.demoOtp);
    final home = (await api.getAddresses()).first;
    final edited = await api.updateAddress(Address(
        id: home.id, label: home.label, building: 'C-5, New Tower', area: home.area,
        city: home.city, pincode: home.pincode, lat: home.lat, lng: home.lng));
    expect(edited.building, 'C-5, New Tower');
    expect((await api.getAddresses()).where((a) => a.id == home.id).single.building, 'C-5, New Tower');
    await api.deleteAddress(home.id);
    expect((await api.getAddresses()).any((a) => a.id == home.id), isFalse);
  });

  test('delete account is refused with active orders, works without', () async {
    await api.verifyOtp('9820012345', api.demoOtp);
    await expectLater(api.deleteAccount(), throwsA(isA<ApiException>()));
    await api.verifyOtp('9811133333', api.demoOtp);
    await api.deleteAccount();
    expect(api.users.containsKey('9811133333'), isFalse);
  });

  test('approved vendor edits details and stays approved', () async {
    await api.verifyOtp('9930055210', api.demoOtp);
    final v = (await api.getVendorProfile())!;
    final saved = await api.saveVendorDetails(VendorProfile(
      shopName: 'Clean Wave Laundry & Dry Clean', ownerName: v.ownerName, address: v.address,
      lat: v.lat, lng: v.lng, services: v.services, status: v.status, settings: v.settings,
      upiId: 'cleanwave@okhdfc'));
    expect(saved.status, VendorStatus.approved);
    expect(saved.upiId, 'cleanwave@okhdfc');
    expect((await api.getVendorOrders()), isNotEmpty); // orders follow the new name
  });
}
