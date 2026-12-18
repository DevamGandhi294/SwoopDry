import '../../models/address.dart';
import '../../models/catalog.dart';
import '../../models/order.dart';
import '../../models/photo.dart';
import '../../models/pricing.dart';
import '../../models/user.dart';
import '../../models/vendor.dart';
import 'mock_api.dart';

/// Sample data that matches the design canvas.

/// (area name, lat, lng) of live zones; pickups within 5 km.
const liveZones = [
  ('Powai', 19.1176, 72.9060),
  ('Andheri E', 19.1136, 72.8697),
  ('Bandra W', 19.0596, 72.8295),
  ('Ghatkopar', 19.0790, 72.9080),
];

final mockPlaces = [
  Place(name: 'Hiranandani Gardens, Powai', city: 'Mumbai', pincode: '400076', lat: 19.1176, lng: 72.9060),
  Place(name: 'IIT Bombay, Powai', city: 'Mumbai', pincode: '400076', lat: 19.1334, lng: 72.9133),
  Place(name: 'Chandivali, Andheri E', city: 'Mumbai', pincode: '400072', lat: 19.1090, lng: 72.8970),
  Place(name: 'Marol, Andheri E', city: 'Mumbai', pincode: '400059', lat: 19.1197, lng: 72.8790),
  Place(name: 'Pali Hill, Bandra W', city: 'Mumbai', pincode: '400050', lat: 19.0680, lng: 72.8270),
  Place(name: 'Ghatkopar East', city: 'Mumbai', pincode: '400077', lat: 19.0785, lng: 72.9120),
  Place(name: 'Vikhroli West', city: 'Mumbai', pincode: '400083', lat: 19.1110, lng: 72.9280),
  Place(name: 'Majiwada, Thane West', city: 'Thane', pincode: '400601', lat: 19.2183, lng: 72.9781),
  Place(name: 'Vashi, Navi Mumbai', city: 'Navi Mumbai', pincode: '400703', lat: 19.0771, lng: 72.9986),
  Place(name: 'Colaba', city: 'Mumbai', pincode: '400005', lat: 18.9067, lng: 72.8147),
];

/// Laundry's sample rates (Dec 2026). Swoopdry's charge comes on top later.
final mockCatalog = [
  ItemType(id: 'shirt', name: 'Shirts', group: 'Wash + Iron', rate: 40),
  ItemType(id: 'tshirt', name: 'T-shirts', group: 'Wash + Iron', rate: 35),
  ItemType(id: 'pant', name: 'Pants & jeans', group: 'Wash + Iron', rate: 45),
  ItemType(id: 'under', name: 'Undergarments', group: 'Wash & fold', rate: 12),
  ItemType(id: 'sheet', name: 'Bedsheets & towels', group: 'Wash & fold', rate: 50),
  ItemType(id: 'iron', name: 'Iron only', group: 'Other', rate: 12),
  ItemType(id: 'shoes', name: 'Shoe cleaning (pair)', group: 'Other', rate: 250, unit: 'pair'),
];

final mockServiceRates = [
  ServiceRate(title: 'Wash + Iron', subtitle: 'Shirts, T-shirts, pants', priceText: '₹30–50', kind: 'wash'),
  ServiceRate(title: 'Undergarments', subtitle: 'Wash & fold', priceText: '₹10–12', kind: 'fold'),
  ServiceRate(title: 'Iron only', subtitle: 'Per piece', priceText: '₹10–12', kind: 'iron'),
  ServiceRate(title: 'Shoe cleaning', subtitle: 'Per pair', priceText: '₹200–300', kind: 'shoe'),
];

/// What the vendor earns: their own rate x pieces.
int vendorPayoutFor(List<VendorRate> rates, Map<String, int> counts) => rates.fold(
    0, (s, r) => s + r.rate * (counts[r.itemId] ?? 0));

/// Starting vendor rates (vendor edits them; customers never see them).
List<VendorRate> defaultVendorRates() => [
      VendorRate(itemId: 'shirt', name: 'Shirts', group: 'Wash + Iron', rate: 30),
      VendorRate(itemId: 'tshirt', name: 'T-shirts', group: 'Wash + Iron', rate: 30),
      VendorRate(itemId: 'pant', name: 'Pants & jeans', group: 'Wash + Iron', rate: 35),
      VendorRate(itemId: 'under', name: 'Undergarments', group: 'Wash & fold', rate: 10),
      VendorRate(itemId: 'sheet', name: 'Bedsheets & towels', group: 'Wash & fold', rate: 40),
      VendorRate(itemId: 'iron', name: 'Iron only', group: 'Other', rate: 10),
      VendorRate(itemId: 'shoes', name: 'Shoe cleaning (pair)', group: 'Other', rate: 200, unit: 'pair'),
    ];

WeeklyEarnings demoEarnings(int weekOffset) {
  final f = 1 + weekOffset * 0.07;
  int r(num x) => (x * f).round();
  final lines = [
    EarningsLine('Shirts, T-shirts, pants · ${r(392)}', r(15680)),
    EarningsLine('Undergarments · ${r(486)}', r(5832)),
    EarningsLine('Iron only · ${r(18)}', r(216)),
    EarningsLine('Shoes · ${r(6)} pairs', r(1500)),
    EarningsLine('Rework deduction · 1', -200),
  ];
  final total = lines.fold<int>(0, (s, l) => s + l.amount);
  final labels = weekOffset == 0
      ? 'THIS WEEK · 11–17 DEC'
      : 'WEEK ${-weekOffset} AGO';
  return WeeklyEarnings(
    weekLabel: labels,
    total: total,
    orders: r(41),
    pieces: r(902),
    nextPayout: 'Mon 22 Dec',
    daily: [
      ('Fr', r(2900)), ('Sa', r(3900)), ('Su', r(4200)), ('Mo', r(2600)),
      ('Tu', r(2800)), ('We', r(3300)), ('Th', r(3300)),
    ],
    lines: lines,
    payoutTo: 'HDFC ••4412',
  );
}

Order _order({
  required MockSwoopdryApi api,
  required String id,
  required String owner,
  required OrderSpeed speed,
  required OrderStatus status,
  required Map<String, int> counts,
  required Address address,
  required DateTime created,
  required int ordersBefore,
  String? customerName,
  bool hasIssue = false,
  int? rating,
}) {
  final bill = Pricing.compute(
      catalog: mockCatalog, counts: counts, speed: speed, ordersPlaced: ordersBefore);
  final done = status.index >= OrderStatus.receivedAtLaundry.index;
  final o = Order(
    id: id,
    speed: speed,
    status: status,
    lines: [
      for (final it in mockCatalog)
        if ((counts[it.id] ?? 0) > 0)
          OrderLine(
            itemId: it.id,
            name: it.name,
            group: it.group,
            rate: it.rate,
            count: counts[it.id]!,
            laundryCount: done ? counts[it.id] : null,
          ),
    ],
    address: address,
    createdAt: created,
    promisedBy: created.add(Duration(hours: speed == OrderSpeed.express ? 4 : 30)),
    total: bill.total,
    bill: bill,
    pickupCode: '4821',
    slotLabel: speed == OrderSpeed.express ? 'Now' : 'Today 6–8 PM',
    laundryName: 'Clean Wave Laundry',
    laundryArea: 'Powai',
    laundryDistanceKm: 2.1,
    customerPhotos: const [PhotoRef(url: 'mock://c1'), PhotoRef(url: 'mock://c2')],
    receivePhoto: done ? const PhotoRef(url: 'mock://received') : null,
    packingPhoto: status.index >= OrderStatus.packed.index
        ? const PhotoRef(url: 'mock://packed')
        : null,
    packedCount: status.index >= OrderStatus.packed.index
        ? counts.values.fold<int>(0, (a, b) => a + b)
        : null,
    timestamps: {
      'paid': created,
      if (status.index >= OrderStatus.pickedUp.index)
        'pickedUp': created.add(const Duration(minutes: 32)),
      if (done) 'receivedAtLaundry': created.add(const Duration(minutes: 55)),
      if (status.index >= OrderStatus.washing.index)
        'washing': created.add(const Duration(minutes: 70)),
      if (status.index >= OrderStatus.drying.index)
        'drying': created.add(const Duration(minutes: 150)),
      if (status.index >= OrderStatus.ironing.index)
        'ironing': created.add(const Duration(minutes: 200)),
      if (status.index >= OrderStatus.packed.index && status != OrderStatus.cancelled)
        'packed': created.add(speed == OrderSpeed.express
            ? const Duration(hours: 2, minutes: 45)
            : const Duration(hours: 6)),
      if (status == OrderStatus.delivered)
        'delivered': created.add(speed == OrderSpeed.express
            ? const Duration(hours: 3, minutes: 30)
            : const Duration(hours: 22)),
    },
    paymentMethod: 'upi',
    invoiceNo: status == OrderStatus.delivered ? 'SWD/26-27/0${id.substring(3)}' : null,
    customerName: customerName,
    vendorPayout: vendorPayoutFor(defaultVendorRates(), counts),
    hasIssue: hasIssue,
    rating: rating,
  );
  api.orders[id] = o;
  api.orderOwner[id] = owner;
  return o;
}

void seed(MockSwoopdryApi api) {
  final now = DateTime.now();

  // Customer with history.
  const cPhone = '9820012345';
  api.users[cPhone] = AppUser(
    id: 'u_$cPhone',
    phone: cPhone,
    role: UserRole.customer,
    name: 'Rohan Kulkarni',
    email: 'rohan@example.com',
    myReferralCode: 'SWOOP-ROHAN',
    ordersPlaced: 2,
  );
  final home = Address(
    id: 'a_home',
    label: AddressLabel.home,
    building: 'B-1204, Eden Tower',
    area: 'Hiranandani Gardens, Powai',
    city: 'Mumbai',
    pincode: '400076',
    landmark: 'Opposite Galleria gate 2',
    lat: 19.1176,
    lng: 72.9060,
  );
  final work = Address(
    id: 'a_work',
    label: AddressLabel.work,
    building: '5th floor, Delphi B Wing',
    area: 'Hiranandani Gardens, Powai',
    city: 'Mumbai',
    pincode: '400076',
    lat: 19.1190,
    lng: 72.9080,
  );
  api.addresses[cPhone] = [home, work];

  final other = Address(
    id: 'a_x',
    label: AddressLabel.home,
    building: 'Flat 3, Sai Kripa',
    area: 'Chandivali, Andheri E',
    city: 'Mumbai',
    pincode: '400072',
    lat: 19.1090,
    lng: 72.8970,
  );

  _order(api: api, id: 'SD-23998', owner: cPhone, speed: OrderSpeed.express,
      status: OrderStatus.delivered, counts: {'shirt': 5, 'tshirt': 3, 'under': 4},
      address: home, created: now.subtract(const Duration(days: 15)),
      ordersBefore: 0, hasIssue: true, rating: 3, customerName: 'Rohan K.');
  _order(api: api, id: 'SD-24210', owner: cPhone, speed: OrderSpeed.standard,
      status: OrderStatus.delivered,
      counts: {'shirt': 4, 'pant': 4, 'under': 10, 'shoes': 1},
      address: home, created: now.subtract(const Duration(days: 10)), ordersBefore: 0, rating: 5, customerName: 'Rohan K.');
  _order(api: api, id: 'SD-24533', owner: cPhone, speed: OrderSpeed.standard,
      status: OrderStatus.delivered,
      counts: {'shirt': 8, 'tshirt': 6, 'pant': 4, 'under': 8},
      address: home, created: now.subtract(const Duration(days: 6)), ordersBefore: 1, rating: 5, customerName: 'Rohan K.');
  final active = _order(api: api, id: 'SD-24817', owner: cPhone, speed: OrderSpeed.express,
      status: OrderStatus.pickedUp,
      counts: {'shirt': 6, 'tshirt': 4, 'pant': 3, 'under': 8, 'sheet': 1},
      address: home, created: now.subtract(const Duration(minutes: 40)),
      ordersBefore: 2, customerName: 'Rohan K.');
  active.rider = api.demoRider(9);

  // Other customers' orders, so the laundry inbox has work in it.
  const oPhone = '9000000001';
  _order(api: api, id: 'SD-24822', owner: oPhone, speed: OrderSpeed.standard,
      status: OrderStatus.riderToPickup,
      counts: {'shirt': 6, 'pant': 4, 'under': 8},
      address: other, created: now.subtract(const Duration(minutes: 20)),
      ordersBefore: 4, customerName: 'Priya N.').rider = api.demoRider(55);
  _order(api: api, id: 'SD-24825', owner: oPhone, speed: OrderSpeed.standard,
      status: OrderStatus.awaitingLaundry,
      counts: {'shirt': 10, 'tshirt': 6, 'under': 15, 'shoes': 1},
      address: home, created: now.subtract(const Duration(minutes: 5)),
      ordersBefore: 4, customerName: 'Sunrise PG');
  _order(api: api, id: 'SD-24801', owner: oPhone, speed: OrderSpeed.standard,
      status: OrderStatus.washing,
      counts: {'shirt': 7, 'tshirt': 5, 'pant': 2, 'under': 6},
      address: other, created: now.subtract(const Duration(hours: 5)),
      ordersBefore: 4, customerName: 'Priya N.');
  _order(api: api, id: 'SD-24790', owner: oPhone, speed: OrderSpeed.express,
      status: OrderStatus.packed,
      counts: {'shirt': 3, 'pant': 3, 'under': 4},
      address: other, created: now.subtract(const Duration(hours: 3)),
      ordersBefore: 4, customerName: 'Aman V.');

  _order(api: api, id: 'SD-24780', owner: oPhone, speed: OrderSpeed.express,
      status: OrderStatus.delivered,
      counts: {'shirt': 4, 'tshirt': 4, 'under': 6},
      address: other, created: now.subtract(const Duration(hours: 5)),
      ordersBefore: 4, customerName: 'Aman V.', rating: 5);
  _order(api: api, id: 'SD-24771', owner: oPhone, speed: OrderSpeed.standard,
      status: OrderStatus.delivered,
      counts: {'shirt': 5, 'pant': 5, 'under': 10, 'sheet': 2},
      address: other, created: now.subtract(const Duration(hours: 23)),
      ordersBefore: 4, customerName: 'Priya N.', rating: 4);

  // Approved laundry.
  const vPhone = '9930055210';
  api.users[vPhone] = AppUser(
      id: 'u_$vPhone', phone: vPhone, role: UserRole.laundry, name: 'Imran Shaikh');
  api.vendors[vPhone] = VendorProfile(
    shopName: 'Clean Wave Laundry',
    ownerName: 'Imran Shaikh',
    address: 'Shop 4, Powai Plaza, Hiranandani Gardens, Powai 400076',
    lat: 19.1197,
    lng: 72.9050,
    services: {'Wash & iron', 'Wash & fold', 'Iron only', 'Shoes'},
    status: VendorStatus.approved,
    settings: VendorSettings(punchedIn: true, punchedInAt: now.subtract(const Duration(hours: 2))),
    accountHolder: 'Clean Wave Laundry',
    accountNumber: '50100234414412',
    ifsc: 'HDFC0000123',
    submittedAt: now.subtract(const Duration(days: 40)),
    rating: 4.7,
    ratingCount: 312,
    onTimePct: 98,
    countIssuePct: 0.4,
    reworkPct: 1.1,
    staffPhones: ['9876500001', '9876500002'],
  );
}
