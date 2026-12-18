import 'address.dart';
import 'photo.dart';

enum OrderSpeed { express, standard }

/// Order life-cycle. The same list drives the customer timeline and the
/// laundry's process screen.
enum OrderStatus {
  /// Paid, waiting for the laundry to accept (only when auto-accept is off).
  awaitingLaundry,

  /// Paid and laundry assigned, ride being booked / rider on the way.
  riderToPickup,
  pickedUp,
  receivedAtLaundry,
  washing,
  drying,
  ironing,
  packed,
  outForDelivery,
  delivered,
  cancelled,
}

extension OrderStatusText on OrderStatus {
  String get label => switch (this) {
        OrderStatus.awaitingLaundry => 'Finding laundry',
        OrderStatus.riderToPickup => 'Rider on the way',
        OrderStatus.pickedUp => 'Picked up',
        OrderStatus.receivedAtLaundry => 'At the laundry',
        OrderStatus.washing => 'At the laundry',
        OrderStatus.drying => 'At the laundry',
        OrderStatus.ironing => 'At the laundry',
        OrderStatus.packed => 'Packed',
        OrderStatus.outForDelivery => 'Out for delivery',
        OrderStatus.delivered => 'Delivered',
        OrderStatus.cancelled => 'Cancelled',
      };

  /// Short "what's happening" line for the active-order strip.
  String get activity => switch (this) {
        OrderStatus.awaitingLaundry => 'Assigning a laundry',
        OrderStatus.riderToPickup => 'Rider coming to pick up',
        OrderStatus.pickedUp => 'On the way to the laundry',
        OrderStatus.receivedAtLaundry => 'Counted at the laundry',
        OrderStatus.washing => 'Washing now',
        OrderStatus.drying => 'Drying now',
        OrderStatus.ironing => 'Ironing now',
        OrderStatus.packed => 'Packed, rider booked',
        OrderStatus.outForDelivery => 'On the way back to you',
        OrderStatus.delivered => 'Delivered',
        OrderStatus.cancelled => 'Cancelled',
      };

  bool get isActive =>
      this != OrderStatus.delivered && this != OrderStatus.cancelled;

  bool get atLaundry => index >= OrderStatus.receivedAtLaundry.index &&
      index <= OrderStatus.packed.index;

  /// 0..6 progress segments used by the home strip.
  int get step => switch (this) {
        OrderStatus.awaitingLaundry || OrderStatus.riderToPickup => 1,
        OrderStatus.pickedUp => 2,
        OrderStatus.receivedAtLaundry => 3,
        OrderStatus.washing || OrderStatus.drying || OrderStatus.ironing => 4,
        OrderStatus.packed => 5,
        OrderStatus.outForDelivery => 5,
        OrderStatus.delivered => 6,
        OrderStatus.cancelled => 0,
      };
}

/// One item type and its count on an order (rate frozen at booking).
class OrderLine {
  OrderLine({
    required this.itemId,
    required this.name,
    required this.group,
    required this.rate,
    required this.count,
    this.laundryCount,
  });

  final String itemId;
  final String name;
  final String group;
  final int rate;

  /// Customer's count.
  final int count;

  /// Laundry's count at receiving (null until received).
  int? laundryCount;

  int get amount => rate * count;

  factory OrderLine.fromJson(Map<String, dynamic> j) => OrderLine(
        itemId: j['itemId'] as String,
        name: j['name'] as String,
        group: j['group'] as String? ?? '',
        rate: (j['rate'] as num).toInt(),
        count: (j['count'] as num).toInt(),
        laundryCount: (j['laundryCount'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'itemId': itemId,
        'name': name,
        'group': group,
        'rate': rate,
        'count': count,
        'laundryCount': laundryCount,
      };
}

class BillLine {
  BillLine(this.label, this.amount, {this.note});
  final String label;

  /// null = to be decided (shown as "TBD").
  final int? amount;

  /// Shown instead of the amount when set, e.g. "Free · order 1 of 3".
  final String? note;
}

class Bill {
  Bill({required this.lines, required this.total, required this.pieces});
  final List<BillLine> lines;
  final int total;
  final int pieces;
}

class Rider {
  Rider({
    required this.name,
    required this.vehicle,
    required this.rating,
    required this.provider,
    required this.etaMinutes,
    this.maskedPhone,
  });
  final String name;
  final String vehicle;
  final double rating;

  /// "Porter" or "Borzo".
  final String provider;
  final int etaMinutes;
  final String? maskedPhone;

  String get initials => name
      .split(RegExp(r'[\s.]+'))
      .where((p) => p.isNotEmpty)
      .take(2)
      .map((p) => p[0])
      .join()
      .toUpperCase();

  factory Rider.fromJson(Map<String, dynamic> j) => Rider(
        name: j['name'] as String,
        vehicle: j['vehicle'] as String,
        rating: (j['rating'] as num).toDouble(),
        provider: j['provider'] as String,
        etaMinutes: (j['etaMinutes'] as num).toInt(),
        maskedPhone: j['maskedPhone'] as String?,
      );
}

const flagTypes = ['Stain', 'Torn / damaged', 'Colour bleed', 'Not ironable'];

class ItemFlag {
  ItemFlag({required this.type, required this.item, this.photo});
  final String type;
  final String item;
  final PhotoRef? photo;

  factory ItemFlag.fromJson(Map<String, dynamic> j) => ItemFlag(
        type: j['type'] as String,
        item: j['item'] as String,
        photo: j['photo'] == null ? null : PhotoRef.fromJson(j['photo']),
      );
}

class Order {
  Order({
    required this.id,
    required this.speed,
    required this.status,
    required this.lines,
    required this.address,
    required this.createdAt,
    required this.promisedBy,
    required this.total,
    required this.bill,
    required this.pickupCode,
    this.slotLabel,
    this.riderNote,
    this.laundryName,
    this.laundryArea,
    this.laundryDistanceKm,
    this.rider,
    this.customerPhotos = const [],
    this.receivePhoto,
    this.packingPhoto,
    this.packedCount,
    this.flags = const [],
    this.timestamps = const {},
    this.countMismatch = false,
    this.paymentMethod,
    this.invoiceNo,
    this.rating,
    this.customerName,
    this.vendorPayout,
    this.hasIssue = false,
    this.readyBy,
    this.vendorIssue,
  });

  final String id;
  final OrderSpeed speed;
  OrderStatus status;
  final List<OrderLine> lines;
  final Address address;
  final DateTime createdAt;
  final DateTime promisedBy;
  final int total;
  final Bill bill;

  /// Customer tells the rider this code at pickup.
  final String pickupCode;
  final String? slotLabel;
  final String? riderNote;
  String? laundryName;
  String? laundryArea;
  double? laundryDistanceKm;
  Rider? rider;
  final List<PhotoRef> customerPhotos;
  PhotoRef? receivePhoto;
  PhotoRef? packingPhoto;
  int? packedCount;
  List<ItemFlag> flags;

  /// status name -> time it happened.
  Map<String, DateTime> timestamps;
  bool countMismatch;
  String? paymentMethod;
  String? invoiceNo;
  int? rating;
  bool hasIssue;

  /// Set by the vendor on manual accept (Standard orders).
  DateTime? readyBy;

  /// Type of the vendor's last report on this order (vendor view).
  String? vendorIssue;

  /// Shown to customer and vendor on every order; same as [id].
  String get trackingId => id;

  /// Only for the laundry view.
  final String? customerName;

  /// What the laundry earns for this order (laundry view).
  final int? vendorPayout;

  int get pieces => lines.fold(0, (s, l) => s + l.count);
  int? get laundryPieces => lines.any((l) => l.laundryCount == null)
      ? null
      : lines.fold<int>(0, (s, l) => s + (l.laundryCount ?? 0));

  String get summary {
    final groups = lines.map((l) => l.group).toSet();
    final shoes = lines.where((l) => l.itemId == 'shoes' && l.count > 0);
    final s = shoes.isNotEmpty ? ' · ${shoes.first.count} pair shoes' : '';
    if (groups.contains('Wash + Iron')) return '$pieces pieces · wash + iron$s';
    return '$pieces pieces$s';
  }
}
