import '../../models/address.dart';
import '../../models/order.dart';
import '../../models/photo.dart';
import '../../models/vendor.dart';

DateTime _dt(dynamic v) => DateTime.parse(v as String).toLocal();
PhotoRef? _photo(dynamic v) => v == null ? null : PhotoRef(url: v as String);

Order parseOrder(dynamic raw) {
  final j = raw as Map<String, dynamic>;
  final bill = j['bill'] as Map<String, dynamic>;
  return Order(
    id: j['id'] as String,
    speed: OrderSpeed.values.byName(j['speed'] as String),
    status: OrderStatus.values.byName(j['status'] as String),
    lines: (j['lines'] as List)
        .map((e) => OrderLine.fromJson(e as Map<String, dynamic>))
        .toList(),
    address: Address.fromJson(j['address'] as Map<String, dynamic>),
    createdAt: _dt(j['createdAt']),
    promisedBy: _dt(j['promisedBy']),
    total: (j['total'] as num).toInt(),
    bill: Bill(
      total: (bill['total'] as num).toInt(),
      pieces: (bill['pieces'] as num).toInt(),
      lines: (bill['lines'] as List).map((e) {
        final m = e as Map<String, dynamic>;
        return BillLine(m['label'] as String, (m['amount'] as num?)?.toInt(),
            note: m['note'] as String?);
      }).toList(),
    ),
    pickupCode: j['pickupCode'] as String? ?? '',
    slotLabel: j['slotLabel'] as String?,
    riderNote: j['riderNote'] as String?,
    laundryName: j['laundryName'] as String?,
    laundryArea: j['laundryArea'] as String?,
    laundryDistanceKm: (j['laundryDistanceKm'] as num?)?.toDouble(),
    rider: j['rider'] == null ? null : Rider.fromJson(j['rider'] as Map<String, dynamic>),
    customerPhotos:
        ((j['customerPhotos'] as List?) ?? []).map((e) => PhotoRef(url: e as String)).toList(),
    receivePhoto: _photo(j['receivePhoto']),
    packingPhoto: _photo(j['packingPhoto']),
    packedCount: (j['packedCount'] as num?)?.toInt(),
    flags: ((j['flags'] as List?) ?? [])
        .map((e) => ItemFlag.fromJson(e as Map<String, dynamic>))
        .toList(),
    timestamps: ((j['timestamps'] as Map?) ?? {})
        .map((k, v) => MapEntry(k as String, _dt(v))),
    countMismatch: j['countMismatch'] as bool? ?? false,
    paymentMethod: j['paymentMethod'] as String?,
    invoiceNo: j['invoiceNo'] as String?,
    rating: (j['rating'] as num?)?.toInt(),
    customerName: j['customerName'] as String?,
    vendorPayout: (j['vendorPayout'] as num?)?.toInt(),
    hasIssue: j['hasIssue'] as bool? ?? false,
  );
}

VendorSettings parseVendorSettings(Map<String, dynamic> j) => VendorSettings(
      accepting: j['accepting'] as bool? ?? true,
      autoAccept: j['autoAccept'] as bool? ?? true,
      express: j['express'] as bool? ?? true,
      expressSlots: (j['expressSlots'] as num?)?.toInt() ?? 6,
      capacityPieces: (j['capacityPieces'] as num?)?.toInt() ?? 300,
      radiusKm: (j['radiusKm'] as num?)?.toDouble() ?? 5,
      opens: j['opens'] as String? ?? '8:00 AM',
      closes: j['closes'] as String? ?? '9:00 PM',
      days: ((j['days'] as List?) ?? [1, 2, 3, 4, 5, 6, 7])
          .map((e) => (e as num).toInt())
          .toSet(),
    );

VendorProfile parseVendor(Map<String, dynamic> j) => VendorProfile(
      shopName: j['shopName'] as String,
      ownerName: j['ownerName'] as String,
      address: j['address'] as String,
      lat: (j['lat'] as num?)?.toDouble(),
      lng: (j['lng'] as num?)?.toDouble(),
      services: ((j['services'] as List?) ?? []).cast<String>().toSet(),
      status: VendorStatus.values.byName(j['status'] as String),
      settings: parseVendorSettings((j['settings'] as Map<String, dynamic>?) ?? {}),
      accountHolder: j['accountHolder'] as String?,
      accountNumber: j['accountNumber'] as String?,
      ifsc: j['ifsc'] as String?,
      upiId: j['upiId'] as String?,
      submittedAt: j['submittedAt'] == null ? null : _dt(j['submittedAt']),
      rejectReason: j['rejectReason'] as String?,
      rating: (j['rating'] as num?)?.toDouble() ?? 0,
      ratingCount: (j['ratingCount'] as num?)?.toInt() ?? 0,
      onTimePct: (j['onTimePct'] as num?)?.toDouble() ?? 0,
      countIssuePct: (j['countIssuePct'] as num?)?.toDouble() ?? 0,
      reworkPct: (j['reworkPct'] as num?)?.toDouble() ?? 0,
      rateCard: ((j['rateCard'] as Map?) ?? {})
          .map((k, v) => MapEntry(k as String, (v as num).toInt())),
      staffPhones: ((j['staffPhones'] as List?) ?? []).cast<String>(),
    );

Map<String, dynamic> vendorToJson(VendorProfile p) {
  final docs = {
    'shopPhoto': p.docs.shopPhoto?.url,
    'machinesPhoto': p.docs.machinesPhoto?.url,
    'ownerId': p.docs.ownerId?.url,
    'licence': p.docs.licence?.url,
    'gst': p.docs.gst?.url,
  }..removeWhere((_, v) => v == null);
  // Only what's filled in: documents and bank details are optional.
  return {
    'shopName': p.shopName,
    'ownerName': p.ownerName,
    'address': p.address,
    'lat': p.lat,
    'lng': p.lng,
    'services': p.services.toList(),
    'settings': p.settings.toJson(),
    if (docs.isNotEmpty) 'docs': docs,
    'accountHolder': ?p.accountHolder,
    'accountNumber': ?p.accountNumber,
    'ifsc': ?p.ifsc,
    'upiId': ?p.upiId,
  };
}

WeeklyEarnings parseEarnings(Map<String, dynamic> j) => WeeklyEarnings(
      weekLabel: j['weekLabel'] as String,
      total: (j['total'] as num).toInt(),
      orders: (j['orders'] as num).toInt(),
      pieces: (j['pieces'] as num).toInt(),
      nextPayout: j['nextPayout'] as String,
      daily: (j['daily'] as List)
          .map((e) => ((e as Map)['day'] as String, (e['amount'] as num).toInt()))
          .toList(),
      lines: (j['lines'] as List)
          .map((e) => EarningsLine((e as Map)['label'] as String, (e['amount'] as num).toInt()))
          .toList(),
      payoutTo: j['payoutTo'] as String,
    );
