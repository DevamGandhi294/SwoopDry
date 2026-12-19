// Thin typed views over the JSON the backend returns from /v1/admin
// (backend/src/lib/serialize.js: orderJson(o, 'admin') and vendorJson).

typedef Json = Map<String, dynamic>;

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
int _int(Object? v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
Json _map(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};
List<Json> _list(Object? v) => v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : [];

/// Same order as the backend's STATUSES and the app's OrderStatus enum.
const orderStatuses = [
  'awaitingLaundry',
  'riderToPickup',
  'pickedUp',
  'receivedAtLaundry',
  'washing',
  'drying',
  'ironing',
  'packed',
  'outForDelivery',
  'delivered',
  'cancelled',
];

const statusLabels = {
  'awaitingLaundry': 'Finding laundry',
  'riderToPickup': 'Rider to pickup',
  'pickedUp': 'Picked up',
  'receivedAtLaundry': 'At laundry',
  'washing': 'Washing',
  'drying': 'Drying',
  'ironing': 'Ironing',
  'packed': 'Packed',
  'outForDelivery': 'Out for delivery',
  'delivered': 'Delivered',
  'cancelled': 'Cancelled',
};

String statusLabel(String s) => statusLabels[s] ?? s;

/// Dashboard stage buckets.
const stageBuckets = <String, List<String>>{
  'Finding laundry': ['awaitingLaundry'],
  'Pickup on way': ['riderToPickup', 'pickedUp'],
  'At laundry': ['receivedAtLaundry', 'washing', 'drying', 'ironing'],
  'Ready': ['packed'],
  'Out for delivery': ['outForDelivery'],
  'Delivered': ['delivered'],
};

class AdminOrder {
  AdminOrder(this.raw);
  final Json raw;

  String get id => raw['id'] as String? ?? '';
  String get speed => raw['speed'] as String? ?? 'standard';
  bool get express => speed == 'express';
  String get status => raw['status'] as String? ?? '';
  int get total => _int(raw['total']);
  DateTime? get createdAt => _date(raw['createdAt']);
  DateTime? get promisedBy => _date(raw['promisedBy']);
  String? get customerName => raw['customerName'] as String?;
  String? get customerPhone => raw['customerPhone'] as String?;
  String? get customerId => raw['customerId'] as String?;
  String? get vendorId => raw['vendorId'] as String?;
  String? get laundryName => raw['laundryName'] as String?;
  String? get laundryArea => raw['laundryArea'] as String?;
  String? get needsAttention => raw['needsAttention'] as String?;
  bool get countMismatch => raw['countMismatch'] == true;
  bool get hasIssue => raw['hasIssue'] == true;
  String? get slotLabel => raw['slotLabel'] as String?;
  String? get riderNote => raw['riderNote'] as String?;
  String? get pickupCode => raw['pickupCode'] as String?;
  String? get paymentMethod => raw['paymentMethod'] as String?;
  String? get invoiceNo => raw['invoiceNo'] as String?;
  int? get rating => raw['rating'] == null ? null : _int(raw['rating']);
  int? get packedCount => raw['packedCount'] == null ? null : _int(raw['packedCount']);
  int? get vendorPayout => raw['vendorPayout'] == null ? null : _int(raw['vendorPayout']);
  Json get address => _map(raw['address']);
  Json? get rider => raw['rider'] is Map ? _map(raw['rider']) : null;
  List<Json> get lines => _list(raw['lines']);
  List<Json> get billLines => _list(_map(raw['bill'])['lines']);

  /// Laundry flags: {type, item, photo}.
  List<Json> get flags => _list(raw['flags']);
  Map<String, DateTime> get timestamps => {
    for (final e in _map(raw['timestamps']).entries)
      if (_date(e.value) != null) e.key: _date(e.value)!,
  };
  List<String> get customerPhotos => _photoUrls(raw['customerPhotos']);
  String? get receivePhoto => _photoUrl(raw['receivePhoto']);
  String? get packingPhoto => _photoUrl(raw['packingPhoto']);

  int get pieces => lines.fold(0, (s, l) => s + _int(l['count']));
  int? get laundryPieces {
    if (lines.every((l) => l['laundryCount'] == null)) return null;
    return lines.fold<int>(0, (s, l) => s + _int(l['laundryCount'] ?? l['count']));
  }

  bool get active => status != 'delivered' && status != 'cancelled';
  bool get needsAction => needsAttention != null || countMismatch || hasIssue;

  /// Short reason for the alert list, or null.
  String? get alertTitle {
    final n = needsAttention;
    if (n != null) {
      if (n.startsWith('no_laundry')) return 'No laundry available';
      if (n.startsWith('ride_booking_failed')) return 'Rider booking failed';
      return n.replaceAll('_', ' ');
    }
    if (countMismatch) return 'Count mismatch';
    if (hasIssue) return 'Customer reported an issue';
    return null;
  }

  String get addressLine {
    final a = address;
    return [a['building'], a['area'], a['city'], a['pincode']].where((e) => e != null && '$e'.isNotEmpty).join(', ');
  }

  String get areaName => (address['area'] as String?) ?? '';
}

String? _photoUrl(Object? v) {
  if (v is String && v.isNotEmpty) return v;
  if (v is Map) return (v['url'] ?? v['path']) as String?;
  return null;
}

List<String> _photoUrls(Object? v) => v is List ? v.map(_photoUrl).whereType<String>().toList() : const [];

class Vendor {
  Vendor(this.raw);
  final Json raw;

  String get id => raw['id'] as String? ?? '';
  String get shopName => raw['shopName'] as String? ?? 'Unnamed laundry';
  String? get ownerName => raw['ownerName'] as String?;
  String? get phone => raw['phone'] as String?;
  String? get address => raw['address'] as String?;
  double? get lat => (raw['lat'] as num?)?.toDouble();
  double? get lng => (raw['lng'] as num?)?.toDouble();
  String get status => raw['status'] as String? ?? 'draft';
  List<String> get services => (raw['services'] as List? ?? []).map((e) => '$e').toList();
  Json get settings => _map(raw['settings']);
  DateTime? get submittedAt => _date(raw['submittedAt']);
  String? get rejectReason => raw['rejectReason'] as String?;
  String? get upiId => raw['upiId'] as String?;
  String? get accountNumber => raw['accountNumber'] as String?;
  String? get ifsc => raw['ifsc'] as String?;
  String? get accountHolder => raw['accountHolder'] as String?;
  Json get docs => _map(raw['docs']);
  Json get rateCard => _map(raw['rateCard']);
  double get rating => (raw['rating'] as num?)?.toDouble() ?? 0;

  bool get punchedIn => settings['punchedIn'] == true;
  bool get autoAccept => settings['autoAccept'] != false;
  bool get express => settings['express'] != false;
  int get expressSlots => _int(settings['expressSlots'] ?? 0);
  int get capacityPieces {
    final t = settings['todayCapacity'];
    if (t is Map && t['date'] == _ymd(DateTime.now())) return _int(t['pieces']);
    return _int(settings['capacityPieces'] ?? 0);
  }

  double get radiusKm => (settings['radiusKm'] as num?)?.toDouble() ?? 0;

  /// "1".."7" (Mon..Sun) -> {open, close} or null when closed.
  Json? hoursFor(int weekday) {
    final h = _map(settings['hours'])['$weekday'];
    return h is Map ? h.cast<String, dynamic>() : null;
  }

  /// Short area name: last part of the address, without the pin code.
  String get area {
    final parts = (address ?? '').split(',').map((s) => s.replaceAll(RegExp(r'\b\d{6}\b'), '').trim()).where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? '' : parts.last;
  }

  List<MapEntry<String, String>> get docPhotos => [
    for (final e in docs.entries)
      if (_photoUrl(e.value) != null) MapEntry(e.key, _photoUrl(e.value)!),
  ];
}

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A price-list item. [rate] is the BASE laundry rate (paid to a laundry that
/// hasn't set its own). The customer price is worked out on the server:
/// laundry rate (highest/average/lowest of approved laundries) + margin,
/// unless [fixedPrice] is set. See backend/src/lib/customerPrice.js.
class CatalogItem {
  CatalogItem({
    required this.id,
    required this.name,
    required this.group,
    required this.rate,
    this.unit = 'piece',
    this.sort = 0,
    this.active = true,
    this.marginType,
    this.marginValue,
    this.fixedPrice,
    this.customerPrice,
    this.laundryRate,
    this.minLaundryRate,
    this.maxLaundryRate,
    this.laundries = 0,
  });

  factory CatalogItem.fromJson(Json j) => CatalogItem(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    group: j['group'] as String? ?? '',
    rate: _int(j['rate']),
    unit: j['unit'] as String? ?? 'piece',
    sort: _int(j['sort']),
    active: j['active'] != false,
    marginType: j['marginType'] as String?,
    marginValue: (j['marginValue'] as num?)?.toDouble(),
    fixedPrice: j['fixedPrice'] == null ? null : _int(j['fixedPrice']),
    customerPrice: j['customerPrice'] == null ? null : _int(j['customerPrice']),
    laundryRate: j['laundryRate'] == null ? null : _int(j['laundryRate']),
    minLaundryRate: j['minLaundryRate'] == null ? null : _int(j['minLaundryRate']),
    maxLaundryRate: j['maxLaundryRate'] == null ? null : _int(j['maxLaundryRate']),
    laundries: _int(j['laundries'] ?? 0),
  );

  final String id;
  String name;
  String group;
  int rate;
  String unit;
  int sort;
  bool active;

  /// null = use the default margin. 'pct' or 'flat'.
  String? marginType;
  double? marginValue;

  /// Admin override of the customer price. null = worked out.
  int? fixedPrice;

  // Read-only, from the server.
  final int? customerPrice;
  final int? laundryRate;
  final int? minLaundryRate;
  final int? maxLaundryRate;
  final int laundries;

  Json toJson() => {
    'name': name,
    'group': group,
    'rate': rate,
    'unit': unit,
    'sort': sort,
    'active': active,
    'marginType': marginType,
    'marginValue': marginType == null ? null : (marginValue ?? 0),
    'fixedPrice': fixedPrice,
  };

  String get editKey => '$name|$group|$rate|$unit|$sort|$active|$marginType|${marginType == null ? null : marginValue}|$fixedPrice';

  CatalogItem copy() => CatalogItem(
    id: id,
    name: name,
    group: group,
    rate: rate,
    unit: unit,
    sort: sort,
    active: active,
    marginType: marginType,
    marginValue: marginValue,
    fixedPrice: fixedPrice,
    customerPrice: customerPrice,
    laundryRate: laundryRate,
    minLaundryRate: minLaundryRate,
    maxLaundryRate: maxLaundryRate,
    laundries: laundries,
  );
}

/// Same rule as the backend, for the live preview while editing.
int previewPrice(CatalogItem it, Json pricing) {
  if (it.fixedPrice != null) return it.fixedPrice!;
  final base = it.laundries > 0 && it.laundryRate != null ? it.laundryRate! : it.rate;
  final type = it.marginType ?? (pricing['marginType'] as String? ?? 'pct');
  final value = it.marginType != null ? (it.marginValue ?? 0) : ((pricing['marginValue'] as num?)?.toDouble() ?? 0);
  final raw = base + (type == 'flat' ? value : base * value / 100);
  final step = ((pricing['roundTo'] as num?) ?? 1).clamp(1, 1000);
  return (((raw * 100).round() / 100) / step).ceil() * step.toInt();
}

class Ticket {
  Ticket(this.raw);
  final Json raw;

  int get id => _int(raw['id']);
  String get orderId => raw['order_id'] as String? ?? '';
  String get type => raw['type'] as String? ?? '';
  String get source => raw['source'] as String? ?? 'customer';
  String get status => raw['status'] as String? ?? 'open';
  String? get description => raw['description'] as String?;
  DateTime? get createdAt => _date(raw['created_at']);
  List<String> get photos => _photoUrls(raw['photos']);
  List<String> get items => (raw['items'] as List? ?? []).map((e) => '$e').toList();
  bool get open => status == 'open';
  String get typeLabel => type.isEmpty ? 'Issue' : type;
}

class WaitlistEntry {
  WaitlistEntry(this.raw);
  final Json raw;
  String get name => raw['name'] as String? ?? '';
  double get lat => (raw['lat'] as num?)?.toDouble() ?? 0;
  double get lng => (raw['lng'] as num?)?.toDouble() ?? 0;
  DateTime? get createdAt => _date(raw['created_at']);
}

class AdminStats {
  AdminStats(this.raw);
  final Json raw;

  Map<String, int> get ordersByStatus => {for (final r in _list(raw['ordersByStatus'])) '${r['status']}': _int(r['n'])};
  Map<String, int> get usersByRole => {for (final r in _list(raw['usersByRole'])) '${r['role']}': _int(r['n'])};
}
