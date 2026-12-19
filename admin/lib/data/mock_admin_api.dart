import 'admin_api.dart';
import 'models.dart';

/// Demo data for local runs (--dart-define=USE_MOCK=true) and screenshots.
/// Any token works. Nothing is saved.
class MockAdminApi extends AdminApi {
  MockAdminApi() {
    _seed();
  }

  final _orders = <String, Json>{};
  final _vendors = <String, Json>{};
  final _tickets = <Json>[];
  final _catalog = <CatalogItem>[];
  late Json _settings;

  Future<T> _later<T>(T v) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return v;
  }

  static String _iso(DateTime d) => d.toUtc().toIso8601String();

  void _seed() {
    final now = DateTime.now();
    DateTime ago(int min) => now.subtract(Duration(minutes: min));
    Json hours(String open, String close, {bool sunday = true}) => {
      for (var d = 1; d <= 7; d++) '$d': d == 7 && !sunday ? null : {'open': open, 'close': close},
    };

    void vendor(
      String id,
      String shop,
      String owner,
      String phone,
      String address,
      String status, {
      bool punchedIn = false,
      int capacity = 300,
      int express = 6,
      int submittedDaysAgo = 10,
      double? lat,
      double? lng,
      String? upi,
      String? reason,
    }) {
      _vendors[id] = {
        'id': id,
        'shopName': shop,
        'ownerName': owner,
        'phone': phone,
        'address': address,
        'lat': lat,
        'lng': lng,
        'services': ['Wash & iron', 'Wash & fold', 'Iron only'],
        'status': status,
        'settings': {
          'autoAccept': true,
          'express': express > 0,
          'expressSlots': express,
          'capacityPieces': capacity,
          'radiusKm': 5,
          'hours': hours('08:00', '21:00', sunday: id != 'v_3'),
          'punchedIn': punchedIn,
          'todayCapacity': null,
        },
        'upiId': upi,
        'submittedAt': _iso(now.subtract(Duration(days: submittedDaysAgo))),
        'rejectReason': reason,
        'docs': {'shopPhoto': 'mock://shop', 'machinesPhoto': 'mock://machines'},
      };
    }

    vendor(
      'v_1',
      'Clean Wave Laundry',
      'Imran Shaikh',
      '9930055210',
      'Shop 4, Powai Plaza, Hiranandani Gardens, Powai 400076',
      'approved',
      punchedIn: true,
      capacity: 300,
      lat: 19.1176,
      lng: 72.906,
      upi: 'cleanwave@okhdfc',
      submittedDaysAgo: 30,
    );
    vendor(
      'v_2',
      'FreshFold',
      'Sunita Patil',
      '9819012345',
      '12 MIDC Road, Andheri E 400093',
      'approved',
      punchedIn: false,
      capacity: 200,
      express: 4,
      lat: 19.1136,
      lng: 72.8697,
      submittedDaysAgo: 21,
    );
    vendor(
      'v_3',
      'Bubbles Laundry',
      'Farhan Qureshi',
      '9819077123',
      'Shop 12, LBS Marg, Ghatkopar W 400086',
      'pending',
      submittedDaysAgo: 2,
      lat: 19.0790,
      lng: 72.9080,
      upi: 'bubbles@okaxis',
    );
    vendor(
      'v_4',
      'Laundromax',
      'Rahul Mehta',
      '9867011122',
      '3 Hill Road, Bandra W 400050',
      'pending',
      submittedDaysAgo: 1,
      lat: 19.0596,
      lng: 72.8295,
    );
    vendor(
      'v_5',
      'Dhobi Express',
      'Ramesh Kadam',
      '9821044455',
      'Station Road, Thane W 400601',
      'rejected',
      submittedDaysAgo: 5,
      reason: 'Outside our service area for now (Thane).',
    );

    Json line(String id, String name, String group, int rate, int count, [int? laundry]) => {
      'itemId': id,
      'name': name,
      'group': group,
      'rate': rate,
      'count': count,
      'laundryCount': laundry,
    };

    void order(
      String id,
      String status,
      String speed,
      String name,
      String phone,
      String area,
      int minutesAgo,
      List<Json> lines, {
      String? vendor,
      String? attention,
      bool mismatch = false,
      bool issue = false,
      int? rating,
    }) {
      final items = lines.fold<int>(0, (s, l) => s + (l['rate'] as int) * (l['count'] as int));
      final express = speed == 'express' ? 149 : 0;
      final total = items + express;
      final created = ago(minutesAgo);
      final v = vendor == null ? null : _vendors[vendor];
      final idx = orderStatuses.indexOf(status);
      final ts = <String, String>{'placed': _iso(created)};
      for (var i = 1; i <= idx && i < 10; i++) {
        ts[orderStatuses[i]] = _iso(created.add(Duration(minutes: 12 * i)));
      }
      _orders[id] = {
        'id': id,
        'speed': speed,
        'status': status,
        'lines': lines,
        'address': {
          'label': 'home',
          'building': 'B-1204 Eden Tower',
          'area': area,
          'city': 'Mumbai',
          'pincode': '400076',
          'lat': 19.12,
          'lng': 72.9,
        },
        'createdAt': _iso(created),
        'promisedBy': _iso(created.add(Duration(hours: speed == 'express' ? 4 : 36))),
        'total': total,
        'bill': {
          'lines': [
            {'label': 'Items · ${lines.fold<int>(0, (s, l) => s + (l['count'] as int))} pieces', 'amount': items},
            {'label': 'Swoopdry service fee', 'amount': null, 'note': 'TBD'},
            if (express > 0) {'label': 'Express', 'amount': express},
            {'label': 'Pickup & delivery', 'amount': 0, 'note': 'Free · order 1 of 3'},
          ],
          'total': total,
        },
        'pickupCode': '4821',
        'slotLabel': speed == 'express' ? 'Now' : 'Today, 6–8 PM',
        'laundryName': v?['shopName'],
        'laundryArea': v == null ? null : Vendor(v).area,
        'rider': idx >= 1 && idx <= 2 || status == 'outForDelivery'
            ? {'name': 'Suresh M.', 'phone': '9876543210', 'provider': 'porter', 'vehicle': 'Bike'}
            : null,
        'customerPhotos': ['mock://bag', 'mock://clothes'],
        'receivePhoto': idx >= 3 ? 'mock://received' : null,
        'packingPhoto': idx >= 7 && idx < 10 ? 'mock://packed' : null,
        'packedCount': idx >= 7 && idx < 10 ? lines.fold<int>(0, (s, l) => s + ((l['laundryCount'] ?? l['count']) as int)) : null,
        'flags': mismatch
            ? [
                {'type': 'Stain', 'item': 'White shirt', 'photo': 'mock://flag'},
              ]
            : [],
        'timestamps': ts,
        'countMismatch': mismatch,
        'paymentMethod': 'UPI',
        'invoiceNo': 'SD/26-27/${id.substring(3)}',
        'rating': rating,
        'hasIssue': issue,
        'customerName': name,
        'customerPhone': phone,
        'customerId': 'u_$id',
        'vendorId': vendor,
        'vendorPayout': vendor == null ? null : (items * 0.8).round(),
        'needsAttention': attention,
      };
    }

    order('SD-1042', 'ironing', 'express', 'Rohan Kulkarni', '9820012345', 'Powai', 95, [
      line('shirt', 'Shirts', 'Wash + Iron', 40, 6, 6),
      line('pant', 'Pants & jeans', 'Wash + Iron', 45, 4, 4),
      line('under', 'Undergarments', 'Wash & fold', 12, 5, 5),
    ], vendor: 'v_1');
    order(
      'SD-1041',
      'receivedAtLaundry',
      'standard',
      'Sunrise PG',
      '9867055501',
      'Powai',
      180,
      [
        line('shirt', 'Shirts', 'Wash + Iron', 40, 18, 17),
        line('tshirt', 'T-shirts', 'Wash + Iron', 35, 20, 20),
        line('sheet', 'Bedsheets & towels', 'Wash & fold', 50, 8, 8),
      ],
      vendor: 'v_1',
      mismatch: true,
    );
    order('SD-1043', 'awaitingLaundry', 'express', 'Aman Tiwari', '9930012121', 'Andheri E', 14, [
      line('tshirt', 'T-shirts', 'Wash + Iron', 35, 5),
      line('pant', 'Pants & jeans', 'Wash + Iron', 45, 3),
    ], attention: 'no_laundry_available: call laundries');
    order('SD-1040', 'riderToPickup', 'standard', 'Priya Shah', '9821234567', 'Powai', 40, [
      line('shirt', 'Shirts', 'Wash + Iron', 40, 8),
      line('under', 'Undergarments', 'Wash & fold', 12, 10),
    ], vendor: 'v_1');
    order(
      'SD-1039',
      'packed',
      'standard',
      'Neha Rao',
      '9769011223',
      'Powai',
      600,
      [line('tshirt', 'T-shirts', 'Wash + Iron', 35, 12, 12), line('iron', 'Iron only', 'Other', 12, 8, 8)],
      vendor: 'v_1',
      attention: 'ride_booking_failed (return): Porter: no rider accepted',
    );
    order('SD-1038', 'outForDelivery', 'express', 'Kiran Desai', '9833344455', 'Powai', 230, [
      line('shirt', 'Shirts', 'Wash + Iron', 40, 4, 4),
    ], vendor: 'v_1');
    order(
      'SD-1037',
      'delivered',
      'standard',
      'Vikram Joshi',
      '9820456789',
      'Powai',
      1500,
      [line('pant', 'Pants & jeans', 'Wash + Iron', 45, 6, 6), line('shoes', 'Shoe cleaning (pair)', 'Other', 250, 1, 1)],
      vendor: 'v_1',
      issue: true,
      rating: 3,
    );
    order(
      'SD-1036',
      'delivered',
      'express',
      'Rohan Kulkarni',
      '9820012345',
      'Powai',
      2900,
      [line('shirt', 'Shirts', 'Wash + Iron', 40, 5, 5)],
      vendor: 'v_1',
      rating: 5,
    );
    order('SD-1035', 'cancelled', 'standard', 'Meera Iyer', '9819988776', 'Powai', 3100, [
      line('tshirt', 'T-shirts', 'Wash + Iron', 35, 6),
    ]);

    _tickets.addAll([
      {
        'id': 7,
        'order_id': 'SD-1037',
        'user_id': 'u_SD-1037',
        'type': 'Missing clothes',
        'source': 'customer',
        'items': ['Black jeans'],
        'photos': [],
        'description': 'Got 5 pants back instead of 6. Black Levi\'s jeans missing.',
        'status': 'open',
        'created_at': _iso(ago(300)),
      },
      {
        'id': 6,
        'order_id': 'SD-1041',
        'user_id': 'u_v1',
        'type': 'Clothes missing',
        'source': 'vendor',
        'items': ['Shirts'],
        'photos': ['mock://t'],
        'description': 'Customer wrote 18 shirts, bag had 17.',
        'status': 'open',
        'created_at': _iso(ago(150)),
      },
      {
        'id': 5,
        'order_id': 'SD-1036',
        'user_id': 'u_SD-1036',
        'type': 'Delivery problem',
        'source': 'customer',
        'items': [],
        'photos': [],
        'description': 'Rider came 30 minutes late.',
        'status': 'resolved',
        'created_at': _iso(ago(2800)),
      },
    ]);

    var sort = 0;
    for (final it in [
      ('shirt', 'Shirts', 'Wash + Iron', 40, 'piece'),
      ('tshirt', 'T-shirts', 'Wash + Iron', 35, 'piece'),
      ('pant', 'Pants & jeans', 'Wash + Iron', 45, 'piece'),
      ('under', 'Undergarments', 'Wash & fold', 12, 'piece'),
      ('sheet', 'Bedsheets & towels', 'Wash & fold', 50, 'piece'),
      ('iron', 'Iron only', 'Other', 12, 'piece'),
      ('shoes', 'Shoe cleaning (pair)', 'Other', 250, 'pair'),
    ]) {
      _catalog.add(
        CatalogItem(
          id: it.$1,
          name: it.$2,
          group: it.$3,
          rate: it.$4,
          unit: it.$5,
          sort: sort++,
          marginType: it.$1 == 'shoes' ? 'flat' : null,
          marginValue: it.$1 == 'shoes' ? 40 : null,
          fixedPrice: it.$1 == 'iron' ? 15 : null,
        ),
      );
    }

    _settings = {
      'pricing': {
        'deliveryFeeMode': 'freeForFirstOrders',
        'introOrderCount': 3,
        'deliveryFee': 49,
        'expressFee': 149,
        'serviceFee': null,
        'priceBasis': 'highest',
        'marginType': 'pct',
        'marginValue': 10,
        'roundTo': 5,
      },
      'service': {
        'expressOpenHour': 8,
        'expressCloseHour': 19,
        'expressPickupMinutes': 15,
        'expressReturnHours': 4,
        'standardReturnHours': 36,
        'slotHours': [8, 10, 12, 14, 18],
        'slotLengthHours': 2,
        'cancelFreeUntil': 'riderToPickup',
      },
      'zones': {
        'radiusKm': 5,
        'areas': [
          {'name': 'Powai', 'lat': 19.1176, 'lng': 72.906},
          {'name': 'Andheri E', 'lat': 19.1136, 'lng': 72.8697},
          {'name': 'Bandra W', 'lat': 19.0596, 'lng': 72.8295},
          {'name': 'Ghatkopar', 'lat': 19.079, 'lng': 72.908},
        ],
      },
      'serviceRates': [
        {'title': 'Wash + Iron', 'subtitle': 'Shirts, T-shirts, pants', 'priceText': '₹30–50', 'kind': 'wash'},
        {'title': 'Undergarments', 'subtitle': 'Wash & fold', 'priceText': '₹10–12', 'kind': 'fold'},
        {'title': 'Iron only', 'subtitle': 'Per piece', 'priceText': '₹10–12', 'kind': 'iron'},
        {'title': 'Shoe cleaning', 'subtitle': 'Per pair', 'priceText': '₹200–300', 'kind': 'shoe'},
      ],
    };
  }

  @override
  Future<({String token, String username})> login(String username, String password) =>
      _later((token: 'demo', username: username.trim().toLowerCase()));

  @override
  Future<String> me() => _later('devv');

  @override
  Future<void> logout() => _later(null);

  Json _o(String id) {
    final o = _orders[id];
    if (o == null) throw ApiException('Order not found', status: 404);
    return o;
  }

  @override
  Future<AdminStats> stats() {
    final by = <String, int>{};
    for (final o in _orders.values) {
      by[o['status'] as String] = (by[o['status']] ?? 0) + 1;
    }
    return _later(
      AdminStats({
        'ordersByStatus': [
          for (final e in by.entries) {'status': e.key, 'n': e.value},
        ],
        'usersByRole': [
          {'role': 'customer', 'n': 64},
          {'role': 'laundry', 'n': _vendors.length},
        ],
      }),
    );
  }

  @override
  Future<List<AdminOrder>> orders({String? status, bool attention = false}) {
    final list = _orders.values.map(AdminOrder.new).where((o) {
      if (status != null && o.status != status) return false;
      if (attention && !o.needsAction) return false;
      return true;
    }).toList()..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
    return _later(list);
  }

  @override
  Future<OrderDetail> order(String id) {
    final o = _o(id);
    return _later(
      OrderDetail(
        order: AdminOrder(o),
        rawStatus: o['status'] as String,
        payments: [
          {'id': 'pay_$id', 'provider': 'mock', 'amount': o['total'], 'method': 'upi', 'status': 'captured', 'created_at': o['createdAt']},
        ],
        deliveries: [
          if (o['vendorId'] != null)
            {
              'id': 'del_$id',
              'leg': 'pickup',
              'provider': 'porter',
              'booking_id': 'PT-88213',
              'status': 'completed',
              'data': {'fare': 64},
              'created_at': o['createdAt'],
            },
        ],
        tickets: _tickets.where((t) => t['order_id'] == id).map(Ticket.new).toList(),
      ),
    );
  }

  @override
  Future<AdminOrder> assign(String orderId, String vendorId) {
    final o = _o(orderId);
    final v = _vendors[vendorId]!;
    o
      ..['vendorId'] = vendorId
      ..['laundryName'] = v['shopName']
      ..['laundryArea'] = Vendor(v).area
      ..['needsAttention'] = null
      ..['status'] = 'riderToPickup';
    return _later(AdminOrder(o));
  }

  @override
  Future<AdminOrder> rebook(String orderId, String leg) {
    final o = _o(orderId)..['needsAttention'] = null;
    return _later(AdminOrder(o));
  }

  @override
  Future<AdminOrder> riderStatus(String orderId, String status) {
    final o = _o(orderId)..['status'] = status;
    return _later(AdminOrder(o));
  }

  @override
  Future<AdminOrder> advance(String orderId) {
    final o = _o(orderId);
    final i = orderStatuses.indexOf(o['status'] as String);
    if (i >= 0 && i < 9) o['status'] = orderStatuses[i + 1];
    return _later(AdminOrder(o));
  }

  @override
  Future<List<Vendor>> vendors({String? status}) => _later(
    _vendors.values.map(Vendor.new).where((v) => status == null || v.status == status).toList()
      ..sort((a, b) => (b.submittedAt ?? DateTime(2000)).compareTo(a.submittedAt ?? DateTime(2000))),
  );

  @override
  Future<Vendor> approve(String vendorId, {double? lat, double? lng}) {
    final v = _vendors[vendorId]!
      ..['status'] = 'approved'
      ..['rejectReason'] = null;
    if (lat != null) v['lat'] = lat;
    if (lng != null) v['lng'] = lng;
    return _later(Vendor(v));
  }

  @override
  Future<Vendor> reject(String vendorId, String reason) {
    final v = _vendors[vendorId]!
      ..['status'] = 'rejected'
      ..['rejectReason'] = reason;
    return _later(Vendor(v));
  }

  @override
  Future<Json> settings() => _later(Map<String, dynamic>.from(_settings));

  @override
  Future<Json> patchSettings(Json patch) {
    final out = <String, dynamic>{};
    for (final e in patch.entries) {
      final cur = _settings[e.key];
      _settings[e.key] = cur is Map && e.value is Map ? {...cur, ...(e.value as Map)} : e.value;
      out[e.key] = _settings[e.key];
    }
    return _later(out);
  }

  @override
  Future<List<CatalogItem>> catalog() => _later(_catalog.map(_priced).toList());

  /// Demo laundries' own rates (approved: Clean Wave and FreshFold).
  static const _ownRates = {
    'shirt': [40, 45],
    'tshirt': [35, 35],
    'pant': [45, 50],
    'under': [12, 10],
  };

  CatalogItem _priced(CatalogItem c) {
    final rates = _ownRates[c.id] ?? [c.rate, c.rate];
    final p = _settings['pricing'] as Json;
    final basis = p['priceBasis'] ?? 'highest';
    final lr = basis == 'lowest'
        ? rates.reduce((a, b) => a < b ? a : b)
        : basis == 'average'
        ? (rates.reduce((a, b) => a + b) / rates.length).round()
        : rates.reduce((a, b) => a > b ? a : b);
    final shaped = CatalogItem.fromJson({
      ...c.toJson(),
      'id': c.id,
      'laundryRate': lr,
      'minLaundryRate': rates.reduce((a, b) => a < b ? a : b),
      'maxLaundryRate': rates.reduce((a, b) => a > b ? a : b),
      'laundries': rates.length,
    });
    return CatalogItem.fromJson({
      ...shaped.toJson(),
      'id': c.id,
      'laundryRate': lr,
      'minLaundryRate': shaped.minLaundryRate,
      'maxLaundryRate': shaped.maxLaundryRate,
      'laundries': rates.length,
      'customerPrice': previewPrice(shaped, p),
    });
  }

  @override
  Future<List<CatalogItem>> saveCatalogItem(String id, CatalogItem item) {
    final i = _catalog.indexWhere((c) => c.id == id);
    final saved = item.copy();
    if (i >= 0) {
      _catalog[i] = saved;
    } else {
      _catalog.add(saved);
    }
    _catalog.sort((a, b) => a.sort.compareTo(b.sort));
    return catalog();
  }

  @override
  Future<List<Ticket>> tickets() => _later(_tickets.map(Ticket.new).toList());

  @override
  Future<void> setTicketStatus(int id, String status) {
    for (final t in _tickets) {
      if (t['id'] == id) t['status'] = status;
    }
    return _later(null);
  }

  @override
  Future<List<WaitlistEntry>> waitlist() => _later([
    WaitlistEntry({'name': 'Kurla W', 'lat': 19.07, 'lng': 72.88, 'created_at': _iso(DateTime.now().subtract(const Duration(hours: 5)))}),
    WaitlistEntry({'name': 'Thane W', 'lat': 19.19, 'lng': 72.97, 'created_at': _iso(DateTime.now().subtract(const Duration(days: 1)))}),
    WaitlistEntry({'name': 'Chembur', 'lat': 19.06, 'lng': 72.9, 'created_at': _iso(DateTime.now().subtract(const Duration(days: 2)))}),
  ]);
}
