import 'dart:math';

import '../../config/app_config.dart';
import '../../models/address.dart';
import '../../models/catalog.dart';
import '../../models/order.dart';
import '../../models/photo.dart';
import '../../models/pricing.dart';
import '../../models/user.dart';
import '../../models/vendor.dart';
import '../api.dart';
import 'mock_seed.dart';

/// In-memory backend so the whole app works with no server.
///
/// Demo numbers (code is always 123456):
///   98200 12345  existing customer with orders
///   99300 55210  approved laundry (Clean Wave Laundry)
///   any other    new user, picks a role
class MockSwoopdryApi implements SwoopdryApi, DemoControls {
  MockSwoopdryApi() {
    seed(this);
  }

  final _rnd = Random();

  @override
  String? token;

  @override
  String get demoOtp => '123456';

  // --------------------------------------------------------------- storage
  final Map<String, AppUser> users = {}; // phone -> user
  final Map<String, List<Address>> addresses = {}; // phone -> addresses
  final Map<String, Order> orders = {}; // id -> order
  final Map<String, String> orderOwner = {}; // order id -> customer phone
  final Map<String, VendorProfile> vendors = {}; // phone -> profile
  final Map<String, List<VendorRate>> vendorRates = {}; // phone -> own rates
  final Map<String, List<DateTime>> _otpSent = {};
  final Map<String, int> _wrongTries = {};
  final Map<String, DateTime> _lockedUntil = {};
  final List<Place> waitlist = [];
  int _orderSeq = 24830;

  /// The one live laundry at launch; new orders go here.
  String defaultVendorPhone = '9930055210';

  Future<void> _lag([double f = 1]) => Future<void>.delayed(
      Duration(milliseconds: (AppConfig.mockLatency.inMilliseconds * f).round()));

  AppUser get _me {
    final t = token;
    if (t == null || !t.startsWith('mock-')) {
      throw ApiException('Please sign in again', code: 'unauthorized');
    }
    final u = users[t.substring(5)];
    if (u == null) throw ApiException('Please sign in again');
    return u;
  }

  // ------------------------------------------------------------------ auth
  @override
  Future<OtpRequestResult> requestOtp(String phone, {bool viaSms = false}) async {
    await _lag();
    final now = DateTime.now();
    final sent = (_otpSent[phone] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(minutes: 10));
    if (sent.length >= 3) {
      final wait = const Duration(minutes: 10) - now.difference(sent.first);
      return OtpRequestResult(
          sent: false,
          retryAfter: wait,
          message: 'Too many codes. Try again in ${wait.inMinutes + 1} min.');
    }
    sent.add(now);
    _otpSent[phone] = sent;
    return OtpRequestResult(sent: true);
  }

  @override
  Future<AuthResult> verifyOtp(String phone, String code,
      {bool whatsappUpdates = true}) async {
    await _lag();
    final lock = _lockedUntil[phone];
    if (lock != null && lock.isAfter(DateTime.now())) {
      throw ApiException('Too many wrong codes. Try again in 15 minutes.',
          code: 'locked');
    }
    if (code != demoOtp) {
      final n = (_wrongTries[phone] ?? 0) + 1;
      _wrongTries[phone] = n;
      if (n >= 5) {
        _lockedUntil[phone] = DateTime.now().add(const Duration(minutes: 15));
        _wrongTries[phone] = 0;
        throw ApiException('Too many wrong codes. Try again in 15 minutes.',
            code: 'locked');
      }
      throw ApiException('That code is not right. ${5 - n} tries left.',
          code: 'wrong_code');
    }
    _wrongTries.remove(phone);
    final user = users.putIfAbsent(
      phone,
      () => AppUser(
        id: 'u_$phone',
        phone: phone,
        whatsappUpdates: whatsappUpdates,
        myReferralCode: 'SWOOP-${phone.substring(6)}',
      ),
    );
    token = 'mock-$phone';
    return AuthResult(token: token!, user: user);
  }

  @override
  Future<AppUser?> me() async {
    await _lag(0.3);
    try {
      return _me;
    } on ApiException {
      return null;
    }
  }

  @override
  Future<AppUser> setRole(UserRole role) async {
    await _lag();
    final u = _me;
    if (u.role != null && u.role != role) {
      throw ApiException('This number is already registered. Contact support to change.');
    }
    u.role = role;
    return u;
  }

  @override
  Future<void> logout() async {
    token = null;
  }

  @override
  Future<void> deleteAccount() async {
    await _lag();
    final u = _me;
    final active = orders.values.where((o) =>
        o.status.isActive &&
        (orderOwner[o.id] == u.phone || o.laundryName == vendors[u.phone]?.shopName));
    if (active.isNotEmpty) {
      throw ApiException(
          'You have ${active.length} order(s) in progress. You can delete your account once they are done.',
          code: 'active_orders');
    }
    users.remove(u.phone);
    addresses.remove(u.phone);
    vendors.remove(u.phone);
    vendorRates.remove(u.phone);
    token = null;
  }

  // -------------------------------------------------------------- customer
  @override
  Future<AppUser> updateProfile({
    required String name,
    String? email,
    String? referralCode,
    bool? whatsappUpdates,
    bool? pushUpdates,
  }) async {
    await _lag();
    final u = _me;
    if (referralCode != null &&
        referralCode.isNotEmpty &&
        !users.values.any((o) => o.myReferralCode == referralCode.toUpperCase())) {
      throw ApiException('Referral code not found');
    }
    u
      ..name = name.trim()
      ..email = (email ?? '').trim().isEmpty ? null : email!.trim()
      ..referralCode = referralCode;
    if (whatsappUpdates != null) u.whatsappUpdates = whatsappUpdates;
    if (pushUpdates != null) u.pushUpdates = pushUpdates;
    return u;
  }

  @override
  Future<List<Place>> searchPlaces(String query) async {
    await _lag(0.5);
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    return mockPlaces
        .where((p) => p.name.toLowerCase().contains(q) || p.pincode.contains(q))
        .toList();
  }

  @override
  Future<Place> placeForLocation(double lat, double lng) async {
    await _lag();
    Place best = mockPlaces.first;
    var bestD = double.infinity;
    for (final p in mockPlaces) {
      final d = distanceKm(lat, lng, p.lat, p.lng);
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }

  @override
  Future<ServiceCheck> checkServiceArea(Place place) async {
    await _lag(0.5);
    var nearest = double.infinity;
    for (final z in liveZones) {
      nearest = min(nearest, distanceKm(place.lat, place.lng, z.$2, z.$3));
    }
    const radius = 5.0;
    final shortName = place.name.split(',').last.trim();
    return ServiceCheck(
      serviceable: nearest <= radius,
      areaName: shortName,
      nearestLaundryKm: double.parse(nearest.toStringAsFixed(1)),
      radiusKm: radius,
      liveAreas: liveZones.map((z) => z.$1).toList(),
    );
  }

  @override
  Future<void> joinWaitlist(Place place) async {
    await _lag();
    waitlist.add(place);
  }

  @override
  Future<List<Address>> getAddresses() async {
    await _lag(0.3);
    return List.of(addresses[_me.phone] ?? const <Address>[]);
  }

  @override
  Future<Address> saveAddress(Address a) async {
    await _lag();
    if ([a.building, a.area, a.city].any((x) => x.trim().isEmpty)) {
      throw ApiException('Address line, area and city are needed', code: 'bad_address');
    }
    if (!RegExp(r'^[1-9]\d{5}$').hasMatch(a.pincode)) {
      throw ApiException('Enter a 6-digit pin code', code: 'bad_pincode');
    }
    final list = addresses.putIfAbsent(_me.phone, () => []);
    final saved = Address(
      id: a.id.isEmpty ? 'a_${_rnd.nextInt(1 << 30)}' : a.id,
      label: a.label,
      building: a.building,
      area: a.area,
      city: a.city,
      pincode: a.pincode,
      landmark: a.landmark,
      lat: a.lat,
      lng: a.lng,
    );
    list.removeWhere((x) => x.id == saved.id);
    list.insert(0, saved);
    return saved;
  }

  @override
  Future<Address> updateAddress(Address a) async {
    final list = addresses[_me.phone] ?? [];
    if (!list.any((x) => x.id == a.id)) throw ApiException('Address not found');
    return saveAddress(a);
  }

  @override
  Future<void> deleteAddress(String id) async {
    await _lag(0.4);
    final list = addresses[_me.phone] ?? [];
    if (!list.any((x) => x.id == id)) throw ApiException('Address not found');
    list.removeWhere((x) => x.id == id);
  }

  @override
  Future<List<ItemType>> getPriceList() async {
    await _lag(0.3);
    return mockCatalog;
  }

  @override
  Future<List<ServiceRate>> getServiceRates() async {
    await _lag(0.3);
    return mockServiceRates;
  }

  @override
  Future<ServiceStatus> getServiceStatus(String? addressId) async {
    await _lag(0.3);
    final v = vendors[defaultVendorPhone];
    final now = DateTime.now();
    if (v != null) _autoPunchOut(v.settings, now);
    final expressOn = v != null &&
        v.settings.online &&
        v.settings.express &&
        now.hour >= 8 &&
        now.hour < 19;
    return ServiceStatus(
      expressAvailable: expressOn,
      expressOpenTill: '7 PM',
      nextExpressAt: '8 AM',
      expressPickupMinutes: 15,
      expressReturnHours: 4,
      slots: buildSlots(now),
    );
  }

  @override
  Future<PhotoRef> uploadPhoto(PhotoRef photo, {required String purpose}) async {
    await _lag(0.6);
    return PhotoRef(
        url: 'mock://$purpose/${_rnd.nextInt(1 << 30)}', bytes: photo.bytes);
  }

  final Map<String, (OrderRequest, Bill)> _pending = {};

  @override
  Future<PaymentIntent> createOrder(OrderRequest r) async {
    await _lag();
    final u = _me;
    if (r.counts.values.fold<int>(0, (a, b) => a + b) < 1) {
      throw ApiException('Add at least one item');
    }
    if (r.photos.length < 2) throw ApiException('Two photos are needed');
    final bill = Pricing.compute(
      catalog: mockCatalog,
      counts: r.counts,
      speed: r.speed,
      ordersPlaced: u.ordersPlaced,
    );
    if (r.expectedTotal != null && r.expectedTotal != bill.total) {
      throw ApiException('Prices changed. Please check the new total.',
          code: 'price_changed');
    }
    final id = 'SD-${_orderSeq++}';
    _pending[id] = (r, bill);
    return PaymentIntent(
        orderId: id, amount: bill.total, gatewayOrderId: 'order_mock_$id');
  }

  @override
  Future<Order> confirmPayment(PaymentIntent intent, PaymentResult result) async {
    await _lag();
    if (!result.success) {
      _pending.remove(intent.orderId);
      throw ApiException(result.error ?? 'Payment failed. No order was created.');
    }
    final u = _me;
    final p = _pending.remove(intent.orderId);
    if (p == null) throw ApiException('Order not found');
    final (r, bill) = p;
    final addr = (addresses[u.phone] ?? []).firstWhere((a) => a.id == r.addressId);
    final vendor = vendors[defaultVendorPhone];
    final now = DateTime.now();
    final slot = r.slotId == null
        ? null
        : buildSlots(now).where((s) => s.id == r.slotId).firstOrNull;
    final promised = r.speed == OrderSpeed.express
        ? now.add(const Duration(hours: 4))
        : (slot?.end ?? now).add(const Duration(hours: 36));
    final auto = vendor?.settings.autoAccept ?? true;
    final order = Order(
      id: intent.orderId,
      speed: r.speed,
      status: auto ? OrderStatus.riderToPickup : OrderStatus.awaitingLaundry,
      lines: [
        for (final it in mockCatalog)
          if ((r.counts[it.id] ?? 0) > 0)
            OrderLine(
                itemId: it.id,
                name: it.name,
                group: it.group,
                rate: it.rate,
                count: r.counts[it.id]!),
      ],
      address: addr,
      createdAt: now,
      promisedBy: promised,
      total: bill.total,
      bill: bill,
      pickupCode: (1000 + _rnd.nextInt(9000)).toString(),
      slotLabel: slot?.label ?? 'Now',
      riderNote: r.riderNote,
      laundryName: vendor?.shopName,
      laundryArea: 'Powai',
      laundryDistanceKm: 2.1,
      rider: auto && r.speed == OrderSpeed.express ? demoRider(12) : null,
      customerPhotos: r.photos,
      timestamps: {'paid': now},
      paymentMethod: result.method,
      customerName: u.name,
      vendorPayout: vendorPayoutFor(
          vendorRates[defaultVendorPhone] ?? defaultVendorRates(), r.counts),
    );
    orders[order.id] = order;
    orderOwner[order.id] = u.phone;
    u.ordersPlaced += 1;
    return order;
  }

  @override
  Future<List<Order>> getMyOrders() async {
    await _lag(0.4);
    final phone = _me.phone;
    final list = orders.values.where((o) => orderOwner[o.id] == phone).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<Order> getOrder(String id) async {
    await _lag(0.3);
    final o = orders[id];
    if (o == null) throw ApiException('Order not found');
    return o;
  }

  @override
  Future<Order> cancelOrder(String id) async {
    await _lag();
    final o = await getOrder(id);
    if (o.status.index > OrderStatus.riderToPickup.index) {
      throw ApiException('The rider has picked up already. Contact support.');
    }
    o.status = OrderStatus.cancelled;
    o.timestamps = {...o.timestamps, 'cancelled': DateTime.now()};
    _me.walletBalance += o.total; // full refund to wallet in the mock
    return o;
  }

  @override
  Future<void> confirmAllItems(String orderId) async => _lag();

  @override
  Future<void> rateOrder(String orderId,
      {required int stars, required List<String> tags, String? comment}) async {
    await _lag();
    (await getOrder(orderId)).rating = stars;
  }

  @override
  Future<void> reportProblem(String orderId,
      {required String type,
      required List<String> items,
      required List<PhotoRef> photos,
      required String description}) async {
    await _lag();
    (await getOrder(orderId)).hasIssue = true;
  }

  // ---------------------------------------------------------------- laundry
  @override
  Future<VendorProfile?> getVendorProfile() async {
    await _lag(0.3);
    return vendors[_me.phone];
  }

  @override
  Future<VendorProfile> submitVendorApplication(VendorProfile p) async {
    await _lag();
    if (p.lat == null || p.lng == null) {
      throw ApiException('Set the shop location first', code: 'location_needed');
    }
    if (vendors[_me.phone]?.status == VendorStatus.approved) {
      throw ApiException('Your laundry is already live. Contact support to change details.');
    }
    if (p.services.isEmpty) p.services = vendorServices.toSet();
    p
      ..status = VendorStatus.pending
      ..submittedAt = DateTime.now()
      ..rejectReason = null;
    vendorRates[_me.phone] ??= defaultVendorRates();
    vendors[_me.phone] = p;
    _me.name ??= p.ownerName;
    return p;
  }

  @override
  Future<VendorSettings> updateVendorSettings(VendorSettings s) async {
    await _lag(0.4);
    final v = vendors[_me.phone];
    if (v == null) throw ApiException('Vendor not found');
    // Punch state and today's capacity have their own calls.
    s
      ..punchedIn = v.settings.punchedIn
      ..punchedInAt = v.settings.punchedInAt
      ..todayCapacity = v.settings.todayCapacity;
    v.settings = s;
    return s;
  }

  /// Backend job in production: punch out once a closing time has passed.
  void _autoPunchOut(VendorSettings s, DateTime now) {
    if (s.closedSincePunchIn(now)) {
      s
        ..punchedIn = false
        ..punchedInAt = null;
    }
  }

  @override
  Future<VendorSettings> setPunchedIn(bool on) async {
    await _lag(0.4);
    final s = _myVendor.settings;
    final now = DateTime.now();
    final h = s.hoursOn(now);
    if (on && (h == null || now.hour * 60 + now.minute >= h.closeMin)) {
      throw ApiException(
          "You're closed for today. Change your hours in Profile > Shop settings.",
          code: 'closed_today');
    }
    s
      ..punchedIn = on
      ..punchedInAt = on ? DateTime.now() : null;
    return s;
  }

  @override
  Future<VendorSettings> setTodayCapacity(int pieces) async {
    await _lag(0.4);
    if (pieces < 0) throw ApiException('Capacity cannot be negative');
    final s = _myVendor.settings;
    s.todayCapacity = TodayCapacity(ymd(DateTime.now()), pieces);
    return s;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Future<VendorStats> getVendorStats() async {
    await _lag(0.3);
    final v = _myVendor;
    final now = DateTime.now();
    _autoPunchOut(v.settings, now);
    final mine = orders.values.where((o) => o.laundryName == v.shopName).toList();
    // Completed = packed or later (the vendor's part is done).
    final done = mine
        .where((o) =>
            o.status != OrderStatus.cancelled &&
            o.status.index >= OrderStatus.packed.index)
        .toList();
    DateTime doneAt(Order o) =>
        o.timestamps['packed'] ?? o.timestamps['delivered'] ?? o.createdAt;
    final today = mine.where((o) =>
        o.status != OrderStatus.cancelled && _sameDay(o.createdAt, now));
    final active = mine.where((o) => o.status.isActive);
    final load = {...today, ...active};
    final h = v.settings.hoursOn(now);
    return VendorStats(
      completedToday: done.where((o) => _sameDay(doneAt(o), now)).length,
      completedWeek: done
          .where((o) => now.difference(doneAt(o)) < const Duration(days: 7))
          .length,
      completedTotal: done.length + 1240,
      piecesToday: load.fold(0, (a, o) => a + o.pieces),
      todayCapacity: v.settings.capacityOn(now),
      expressToday: load.where((o) => o.speed == OrderSpeed.express).length,
      expressLimit: v.settings.expressSlots,
      punchedIn: v.settings.punchedIn,
      openNow: v.settings.isOpenAt(now),
      opensAt: h?.open,
      closesAt: h?.close,
    );
  }

  @override
  Future<List<VendorRate>> getVendorRates() async {
    await _lag(0.3);
    _myVendor;
    return [
      for (final r in vendorRates[_me.phone] ??= defaultVendorRates())
        VendorRate.fromJson({...r.toJson(), 'name': r.name, 'group': r.group, 'unit': r.unit}),
    ];
  }

  @override
  Future<List<VendorRate>> saveVendorRates(List<VendorRate> rates) async {
    await _lag(0.5);
    _myVendor;
    if (rates.any((r) => r.rate <= 0)) {
      throw ApiException('Every rate must be more than ₹0');
    }
    vendorRates[_me.phone] = rates;
    return getVendorRates();
  }

  @override
  Future<VendorProfile> saveVendorDetails(VendorProfile p) async {
    final v = vendors[_me.phone];
    if (v == null || v.status != VendorStatus.approved) {
      return submitVendorApplication(p);
    }
    await _lag();
    if (p.shopName.trim().isEmpty || p.ownerName.trim().isEmpty || p.address.trim().length < 9) {
      throw ApiException('Shop name, owner and address are needed');
    }
    if (p.lat == null || p.lng == null) {
      throw ApiException('Set the shop location first', code: 'location_needed');
    }
    final oldName = v.shopName;
    for (final o in orders.values.where((o) => o.laundryName == oldName)) {
      o.laundryName = p.shopName;
    }
    v
      ..shopName = p.shopName
      ..ownerName = p.ownerName
      ..address = p.address
      ..lat = p.lat
      ..lng = p.lng
      ..services = p.services.isEmpty ? vendorServices.toSet() : p.services
      ..docs = p.docs
      ..accountHolder = p.accountHolder
      ..accountNumber = p.accountNumber
      ..ifsc = p.ifsc
      ..upiId = p.upiId;
    return v;
  }

  VendorProfile get _myVendor {
    final v = vendors[_me.phone];
    if (v == null || v.status != VendorStatus.approved) {
      throw ApiException('Your laundry is not live yet');
    }
    return v;
  }

  @override
  Future<List<Order>> getVendorOrders() async {
    await _lag(0.4);
    final v = _myVendor;
    return orders.values
        .where((o) => o.laundryName == v.shopName && o.status.isActive)
        .toList()
      ..sort((a, b) {
        if (a.speed != b.speed) return a.speed == OrderSpeed.express ? -1 : 1;
        return a.promisedBy.compareTo(b.promisedBy);
      });
  }

  Future<Order> _vendorOrder(String id) async {
    final v = _myVendor;
    final o = orders[id];
    if (o == null || o.laundryName != v.shopName) {
      throw ApiException('Order not found');
    }
    return o;
  }

  @override
  Future<List<Order>> getVendorOrderHistory() async {
    await _lag(0.4);
    final v = _myVendor;
    DateTime at(Order o) =>
        o.timestamps['delivered'] ?? o.timestamps['cancelled'] ?? o.createdAt;
    return orders.values
        .where((o) => o.laundryName == v.shopName && !o.status.isActive)
        .toList()
      ..sort((a, b) => at(b).compareTo(at(a)));
  }

  @override
  Future<Order> acceptOrder(String id, {DateTime? readyBy}) async {
    await _lag();
    final o = await _vendorOrder(id);
    if (readyBy != null && readyBy.isBefore(DateTime.now())) {
      throw ApiException('Ready-by time must be later than now');
    }
    o.readyBy = o.speed == OrderSpeed.express ? null : readyBy;
    // The vendor's ready-by becomes the promise the customer sees.
    if (o.readyBy != null) o.promisedBy = o.readyBy!;
    o.status = OrderStatus.riderToPickup;
    o.rider ??= demoRider(o.speed == OrderSpeed.express ? 12 : 45);
    o.timestamps = {...o.timestamps, 'accepted': DateTime.now()};
    return o;
  }

  @override
  Future<void> declineOrder(String id, {String? reason}) async {
    await _lag();
    final o = await _vendorOrder(id);
    o.laundryName = null; // admin re-assigns
    o.status = OrderStatus.awaitingLaundry;
  }

  @override
  Future<Order> receiveOrder(String id,
      {required Map<String, int> counts,
      required PhotoRef openedPhoto,
      String? mismatchNote}) async {
    await _lag();
    final o = await _vendorOrder(id);
    for (final l in o.lines) {
      l.laundryCount = counts[l.itemId] ?? 0;
    }
    o
      ..receivePhoto = openedPhoto
      ..countMismatch = o.lines.any((l) => l.laundryCount != l.count)
      ..status = OrderStatus.receivedAtLaundry
      ..timestamps = {...o.timestamps, 'receivedAtLaundry': DateTime.now()};
    return o;
  }

  @override
  Future<Order> setOrderStage(String id, OrderStatus stage) async {
    await _lag(0.4);
    final o = await _vendorOrder(id);
    o.status = stage;
    o.timestamps = {...o.timestamps, stage.name: DateTime.now()};
    return o;
  }

  @override
  Future<Order> flagItem(String id, ItemFlag flag) async {
    await _lag();
    final o = await _vendorOrder(id);
    o.flags = [...o.flags, flag];
    return o;
  }

  @override
  Future<void> reportVendorIssue(String orderId,
      {required String type,
      required String description,
      required List<PhotoRef> photos}) async {
    await _lag();
    if (!vendorIssueTypes.contains(type)) throw ApiException('Pick an issue type');
    if (description.trim().length < 5) {
      throw ApiException('Tell us a little more about the issue');
    }
    final o = await _vendorOrder(orderId);
    o.vendorIssue = type;
  }

  @override
  Future<Order> packOrder(String id,
      {required int packedCount, required PhotoRef packingPhoto}) async {
    await _lag();
    final o = await _vendorOrder(id);
    final received = o.laundryPieces ?? o.pieces;
    if (packedCount != received) {
      throw ApiException('Packed count must equal the $received received.');
    }
    final now = DateTime.now();
    o
      ..packedCount = packedCount
      ..packingPhoto = packingPhoto
      ..status = OrderStatus.packed
      ..rider = demoRider(15)
      ..timestamps = {...o.timestamps, 'packed': now};
    return o;
  }

  @override
  Future<WeeklyEarnings> getEarnings({int weekOffset = 0}) async {
    await _lag(0.4);
    _myVendor;
    return demoEarnings(weekOffset);
  }

  @override
  Future<List<String>> addStaffPhone(String phone) async {
    await _lag();
    final v = _myVendor;
    v.staffPhones = [...v.staffPhones, phone];
    return v.staffPhones;
  }

  // ------------------------------------------------------------------ demo
  @override
  Future<Order> advanceOrder(String id) async {
    await _lag(0.4);
    final o = orders[id];
    if (o == null) throw ApiException('Order not found');
    final now = DateTime.now();
    void to(OrderStatus s) {
      o.status = s;
      o.timestamps = {...o.timestamps, s.name: now};
    }

    switch (o.status) {
      case OrderStatus.awaitingLaundry:
        to(OrderStatus.riderToPickup);
        o.rider = demoRider(12);
      case OrderStatus.riderToPickup:
        to(OrderStatus.pickedUp);
      case OrderStatus.pickedUp:
        for (final l in o.lines) {
          l.laundryCount ??= l.count;
        }
        o.receivePhoto ??= const PhotoRef(url: 'mock://received');
        to(OrderStatus.receivedAtLaundry);
      case OrderStatus.receivedAtLaundry:
        to(OrderStatus.washing);
      case OrderStatus.washing:
        to(OrderStatus.drying);
      case OrderStatus.drying:
        to(OrderStatus.ironing);
      case OrderStatus.ironing:
        o.packedCount ??= o.laundryPieces ?? o.pieces;
        o.packingPhoto ??= const PhotoRef(url: 'mock://packed');
        to(OrderStatus.packed);
      case OrderStatus.packed:
        o.rider = demoRider(25);
        to(OrderStatus.outForDelivery);
      case OrderStatus.outForDelivery:
        to(OrderStatus.delivered);
      case OrderStatus.delivered:
      case OrderStatus.cancelled:
        break;
    }
    return o;
  }

  @override
  Future<VendorProfile> approveVendor() async {
    await _lag();
    final v = vendors[_me.phone];
    if (v == null) throw ApiException('Submit your laundry first');
    v.status = VendorStatus.approved;
    // Demo: route new customer orders to this laundry from now on.
    defaultVendorPhone = _me.phone;
    return v;
  }

  Rider demoRider(int eta) {
    const names = ['Suresh M.', 'Akash P.', 'Vinod K.', 'Rahul S.'];
    final n = names[_rnd.nextInt(names.length)];
    return Rider(
      name: n,
      vehicle: 'Bike MH 02 AB ${1000 + _rnd.nextInt(9000)}',
      rating: 4.5 + _rnd.nextInt(5) / 10,
      provider: _rnd.nextBool() ? 'Porter' : 'Borzo',
      etaMinutes: eta,
      maskedPhone: '+91 80 4000 0000',
    );
  }
}

double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * atan2(sqrt(a), sqrt(1 - a));
}

List<PickupSlot> buildSlots(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  PickupSlot s(DateTime day, int h, String dayLabel) {
    final start = day.add(Duration(hours: h));
    final end = start.add(const Duration(hours: 2));
    String hh(int x) => x <= 12 ? '$x' : '${x - 12}';
    final ampm = h + 2 < 12 ? 'AM' : 'PM';
    return PickupSlot(
      id: '${day.day}-$h',
      label: '$dayLabel ${hh(h)}–${hh(h + 2)} $ampm',
      start: start,
      end: end,
      full: start.isBefore(now.add(const Duration(hours: 1))),
    );
  }

  return [
    s(today, 10, 'Today'),
    s(today, 14, 'Today'),
    s(today, 18, 'Today'),
    s(tomorrow, 8, 'Tomorrow'),
    s(tomorrow, 12, 'Tomorrow'),
    s(tomorrow, 18, 'Tomorrow'),
  ].where((x) => !(x.full && x.start.isBefore(now))).toList();
}
