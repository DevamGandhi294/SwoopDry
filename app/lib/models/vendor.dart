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

/// One day's opening hours, 24 h "HH:mm" (e.g. "09:00" to "21:00").
class DayHours {
  const DayHours(this.open, this.close);
  final String open;
  final String close;

  static int _min(String t) {
    final p = t.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  int get openMin => _min(open);
  int get closeMin => _min(close);

  bool contains(DateTime t) {
    final m = t.hour * 60 + t.minute;
    return m >= openMin && m < closeMin;
  }

  String get text => '${hhmmText(open)} – ${hhmmText(close)}';

  Map<String, dynamic> toJson() => {'open': open, 'close': close};
  static DayHours? fromJson(dynamic j) => j == null
      ? null
      : DayHours((j as Map)['open'] as String, j['close'] as String);
}

/// "21:30" -> "9:30 PM".
String hhmmText(String t) {
  final p = t.split(':');
  final h = int.parse(p[0]);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${p[1]} ${h < 12 ? 'AM' : 'PM'}';
}

String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

Map<int, DayHours?> defaultHours() =>
    {for (var d = 1; d <= 7; d++) d: const DayHours('09:00', '21:00')};

/// Capacity the vendor set for one day only (overrides [VendorSettings.capacityPieces]).
class TodayCapacity {
  const TodayCapacity(this.date, this.pieces);

  /// yyyy-mm-dd
  final String date;
  final int pieces;
}

class VendorSettings {
  VendorSettings({
    this.autoAccept = true,
    this.express = true,
    this.expressSlots = 6,
    this.capacityPieces = 300,
    this.radiusKm = 5,
    Map<int, DayHours?>? hours,
    this.punchedIn = false,
    this.punchedInAt,
    this.todayCapacity,
  }) : hours = hours ?? defaultHours();

  /// On by default, like a KOT: every order lands directly. Off: the vendor
  /// accepts each order and gives a ready-by time.
  bool autoAccept;
  bool express;

  /// Most Express orders per day (Express is a 4 hour promise).
  int expressSlots;

  /// Default pieces per day. Only the system uses it, to assign orders.
  int capacityPieces;
  double radiusKm;

  /// 1 = Monday ... 7 = Sunday; null = closed that day.
  Map<int, DayHours?> hours;

  /// Punch in / punch out = online / offline. The backend punches the
  /// vendor out at closing time.
  bool punchedIn;
  DateTime? punchedInAt;
  TodayCapacity? todayCapacity;

  DayHours? hoursOn(DateTime d) => hours[d.weekday];
  bool isOpenAt(DateTime now) => hoursOn(now)?.contains(now) ?? false;

  /// Takes orders only when punched in.
  bool get online => punchedIn;

  int capacityOn(DateTime now) =>
      todayCapacity != null && todayCapacity!.date == ymd(now)
          ? todayCapacity!.pieces
          : capacityPieces;

  /// "Opens 9:00 AM" / "Opens Mon 9:00 AM" / null if never open.
  String? nextOpenText(DateTime now) {
    final today = hoursOn(now);
    if (today != null && now.hour * 60 + now.minute < today.openMin) {
      return 'Opens ${hhmmText(today.open)}';
    }
    for (var i = 1; i <= 7; i++) {
      final d = now.add(Duration(days: i));
      final h = hoursOn(d);
      if (h != null) {
        return i == 1
            ? 'Opens tomorrow ${hhmmText(h.open)}'
            : 'Opens ${weekdayShort[d.weekday - 1]} ${hhmmText(h.open)}';
      }
    }
    return null;
  }

  /// Auto punch-out: true when a closing time has passed since punch-in.
  bool closedSincePunchIn(DateTime now) {
    final since = punchedInAt;
    if (!punchedIn || since == null) return false;
    for (var d = DateTime(since.year, since.month, since.day);
        !d.isAfter(now);
        d = d.add(const Duration(days: 1))) {
      final h = hoursOn(d);
      if (h == null) continue;
      final close = d.add(Duration(minutes: h.closeMin));
      if (close.isAfter(since) && !close.isAfter(now)) return true;
    }
    return false;
  }

  VendorSettings copy() => VendorSettings.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'autoAccept': autoAccept,
        'express': express,
        'expressSlots': expressSlots,
        'capacityPieces': capacityPieces,
        'radiusKm': radiusKm,
        'hours': {for (final e in hours.entries) '${e.key}': e.value?.toJson()},
        'punchedIn': punchedIn,
        'punchedInAt': punchedInAt?.toUtc().toIso8601String(),
        'todayCapacity': todayCapacity == null
            ? null
            : {'date': todayCapacity!.date, 'pieces': todayCapacity!.pieces},
      };

  factory VendorSettings.fromJson(Map<String, dynamic> j) {
    final h = j['hours'] as Map?;
    final tc = j['todayCapacity'] as Map?;
    return VendorSettings(
      autoAccept: j['autoAccept'] as bool? ?? true,
      express: j['express'] as bool? ?? true,
      expressSlots: (j['expressSlots'] as num?)?.toInt() ?? 6,
      capacityPieces: (j['capacityPieces'] as num?)?.toInt() ?? 300,
      radiusKm: (j['radiusKm'] as num?)?.toDouble() ?? 5,
      hours: h == null
          ? null
          : {for (var d = 1; d <= 7; d++) d: DayHours.fromJson(h['$d'])},
      punchedIn: j['punchedIn'] as bool? ?? false,
      punchedInAt: j['punchedInAt'] == null
          ? null
          : DateTime.parse(j['punchedInAt'] as String).toLocal(),
      todayCapacity: tc == null
          ? null
          : TodayCapacity(tc['date'] as String, (tc['pieces'] as num).toInt()),
    );
  }
}

/// The vendor's own rate for one item. Kept apart from the Swoopdry price
/// list: customers never see it; it is what the vendor is paid.
class VendorRate {
  VendorRate({
    required this.itemId,
    required this.name,
    required this.group,
    required this.rate,
    this.unit = 'piece',
  });
  final String itemId;
  final String name;
  final String group;
  int rate;
  final String unit;

  factory VendorRate.fromJson(Map<String, dynamic> j) => VendorRate(
        itemId: j['itemId'] as String,
        name: j['name'] as String,
        group: j['group'] as String? ?? '',
        rate: (j['rate'] as num).toInt(),
        unit: j['unit'] as String? ?? 'piece',
      );
  Map<String, dynamic> toJson() => {'itemId': itemId, 'rate': rate};
}

/// Numbers for the vendor Home.
class VendorStats {
  VendorStats({
    required this.completedToday,
    required this.completedWeek,
    required this.completedTotal,
    required this.piecesToday,
    required this.todayCapacity,
    required this.expressToday,
    required this.expressLimit,
    required this.punchedIn,
    required this.openNow,
    this.opensAt,
    this.closesAt,
  });

  final int completedToday;
  final int completedWeek;
  final int completedTotal;

  /// Pieces assigned today (received or on the way).
  final int piecesToday;
  final int todayCapacity;
  final int expressToday;
  final int expressLimit;
  final bool punchedIn;

  /// Inside today's weekly hours.
  final bool openNow;

  /// "HH:mm" for today, null if closed today.
  final String? opensAt;
  final String? closesAt;

  factory VendorStats.fromJson(Map<String, dynamic> j) => VendorStats(
        completedToday: (j['completedToday'] as num).toInt(),
        completedWeek: (j['completedWeek'] as num).toInt(),
        completedTotal: (j['completedTotal'] as num).toInt(),
        piecesToday: (j['piecesToday'] as num).toInt(),
        todayCapacity: (j['todayCapacity'] as num).toInt(),
        expressToday: (j['expressToday'] as num).toInt(),
        expressLimit: (j['expressLimit'] as num).toInt(),
        punchedIn: j['punchedIn'] as bool,
        openNow: j['openNow'] as bool,
        opensAt: j['opensAt'] as String?,
        closesAt: j['closesAt'] as String?,
      );
}

/// Report types on an order.
const vendorIssueTypes = [
  'Clothes missing',
  'Customer issue',
  'Delivery problem',
  'Other',
];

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
