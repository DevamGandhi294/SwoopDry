import 'photo.dart';

enum VendorStatus { draft, pending, approved, rejected }

const vendorServices = [
  'Wash & iron',
  'Wash & fold',
  'Iron only',
  'Shoes',
  'Dry clean',
];

class VendorDocs {
  PhotoRef? shopPhoto;
  PhotoRef? machinesPhoto;
  PhotoRef? ownerId;
  PhotoRef? licence;
  PhotoRef? gst;

  bool get requiredDone =>
      shopPhoto != null && machinesPhoto != null && ownerId != null &&
      licence != null;
}

class VendorSettings {
  VendorSettings({
    this.accepting = true,
    this.autoAccept = true,
    this.express = true,
    this.expressSlots = 6,
    this.capacityPieces = 300,
    this.radiusKm = 5,
    this.opens = '8:00 AM',
    this.closes = '9:00 PM',
    Set<int>? days,
  }) : days = days ?? {1, 2, 3, 4, 5, 6, 7};

  bool accepting;

  /// On by default: with one laundry at launch every order lands directly.
  bool autoAccept;
  bool express;
  int expressSlots;
  int capacityPieces;
  double radiusKm;
  String opens;
  String closes;

  /// 1 = Monday ... 7 = Sunday.
  Set<int> days;

  Map<String, dynamic> toJson() => {
        'accepting': accepting,
        'autoAccept': autoAccept,
        'express': express,
        'expressSlots': expressSlots,
        'capacityPieces': capacityPieces,
        'radiusKm': radiusKm,
        'opens': opens,
        'closes': closes,
        'days': days.toList(),
      };
}

class VendorProfile {
  VendorProfile({
    required this.shopName,
    required this.ownerName,
    required this.address,
    required this.services,
    required this.status,
    required this.settings,
    this.lat,
    this.lng,
    this.accountHolder,
    this.accountNumber,
    this.ifsc,
    this.upiId,
    this.submittedAt,
    this.rejectReason,
    this.rating = 0,
    this.ratingCount = 0,
    this.onTimePct = 0,
    this.countIssuePct = 0,
    this.reworkPct = 0,
    this.rateCard = const {},
    this.staffPhones = const [],
    VendorDocs? docs,
  }) : docs = docs ?? VendorDocs();

  String shopName;
  String ownerName;
  String address;
  double? lat;
  double? lng;
  Set<String> services;
  VendorStatus status;
  VendorSettings settings;
  VendorDocs docs;
  String? accountHolder;
  String? accountNumber;
  String? ifsc;
  String? upiId;
  DateTime? submittedAt;
  String? rejectReason;
  double rating;
  int ratingCount;
  double onTimePct;
  double countIssuePct;
  double reworkPct;

  /// Item name -> rupees the laundry earns per piece (agreed with admin).
  Map<String, int> rateCard;
  List<String> staffPhones;

  String get payoutText {
    if ((accountNumber ?? '').length >= 4) {
      return 'A/c ••${accountNumber!.substring(accountNumber!.length - 4)}';
    }
    if ((upiId ?? '').isNotEmpty) return upiId!;
    return 'Not added';
  }
}

class EarningsLine {
  EarningsLine(this.label, this.amount);
  final String label;
  final int amount;
}

class WeeklyEarnings {
  WeeklyEarnings({
    required this.weekLabel,
    required this.total,
    required this.orders,
    required this.pieces,
    required this.nextPayout,
    required this.daily,
    required this.lines,
    required this.payoutTo,
  });

  final String weekLabel;
  final int total;
  final int orders;
  final int pieces;
  final String nextPayout;

  /// 7 values, oldest first, with day initials.
  final List<(String, int)> daily;
  final List<EarningsLine> lines;
  final String payoutTo;
}
