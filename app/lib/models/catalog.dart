/// One line of the price list, e.g. "Shirts · ₹40 per piece".
/// Rates come from the admin panel (laundry rate + Swoopdry charges).
class ItemType {
  ItemType({
    required this.id,
    required this.name,
    required this.group,
    required this.rate,
    this.unit = 'piece',
  });

  final String id;
  final String name;

  /// Section heading on the count screen: "Wash + Iron", "Wash & fold", "Other".
  final String group;

  /// Rupees per [unit].
  final int rate;
  final String unit;

  factory ItemType.fromJson(Map<String, dynamic> j) => ItemType(
        id: j['id'] as String,
        name: j['name'] as String,
        group: j['group'] as String,
        rate: (j['rate'] as num).toInt(),
        unit: j['unit'] as String? ?? 'piece',
      );
}

/// Shown on the customer home "Services" list.
class ServiceRate {
  ServiceRate({
    required this.title,
    required this.subtitle,
    required this.priceText,
    required this.kind,
  });
  final String title;
  final String subtitle;
  final String priceText;

  /// wash | fold | iron | shoe (picks the icon)
  final String kind;

  factory ServiceRate.fromJson(Map<String, dynamic> j) => ServiceRate(
        title: j['title'] as String,
        subtitle: j['subtitle'] as String,
        priceText: j['priceText'] as String,
        kind: j['kind'] as String? ?? 'wash',
      );
}

class PickupSlot {
  PickupSlot({
    required this.id,
    required this.label,
    required this.start,
    required this.end,
    this.full = false,
  });
  final String id;
  final String label;
  final DateTime start;
  final DateTime end;
  final bool full;

  factory PickupSlot.fromJson(Map<String, dynamic> j) => PickupSlot(
        id: j['id'] as String,
        label: j['label'] as String,
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
        full: j['full'] as bool? ?? false,
      );
}

/// What can be booked right now, for the customer's address.
class ServiceStatus {
  ServiceStatus({
    required this.expressAvailable,
    required this.expressOpenTill,
    required this.nextExpressAt,
    required this.expressPickupMinutes,
    required this.expressReturnHours,
    required this.slots,
  });

  final bool expressAvailable;

  /// e.g. "7 PM"
  final String expressOpenTill;

  /// e.g. "8 AM", shown when Express is greyed out.
  final String nextExpressAt;
  final int expressPickupMinutes;
  final int expressReturnHours;
  final List<PickupSlot> slots;

  /// Used when the status can't be loaded (e.g. guest before login). The real
  /// status is loaded again once the customer has an address.
  factory ServiceStatus.fallback(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    PickupSlot slot(DateTime day, int h, String label) => PickupSlot(
          id: '${day.day}-$h',
          label: label,
          start: day.add(Duration(hours: h)),
          end: day.add(Duration(hours: h + 2)),
        );
    final tomorrow = today.add(const Duration(days: 1));
    return ServiceStatus(
      expressAvailable: now.hour >= 8 && now.hour < 19,
      expressOpenTill: '7 PM',
      nextExpressAt: '8 AM',
      expressPickupMinutes: 15,
      expressReturnHours: 4,
      slots: [
        if (now.hour < 17) slot(today, 18, 'Today 6–8 PM'),
        slot(tomorrow, 8, 'Tomorrow 8–10 AM'),
        slot(tomorrow, 12, 'Tomorrow 12–2 PM'),
        slot(tomorrow, 18, 'Tomorrow 6–8 PM'),
      ],
    );
  }

  factory ServiceStatus.fromJson(Map<String, dynamic> j) => ServiceStatus(
        expressAvailable: j['expressAvailable'] as bool,
        expressOpenTill: j['expressOpenTill'] as String,
        nextExpressAt: j['nextExpressAt'] as String,
        expressPickupMinutes: (j['expressPickupMinutes'] as num).toInt(),
        expressReturnHours: (j['expressReturnHours'] as num).toInt(),
        slots: (j['slots'] as List)
            .map((e) => PickupSlot.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
