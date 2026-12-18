enum AddressLabel { home, work, other }

class Address {
  Address({
    required this.id,
    required this.label,
    required this.building,
    required this.area,
    required this.city,
    required this.pincode,
    required this.lat,
    required this.lng,
    this.landmark,
  });

  final String id;
  final AddressLabel label;

  /// Flat / floor / building, e.g. "B-1204, Eden Tower".
  final String building;

  /// Locality from the map/search, e.g. "Hiranandani Gardens, Powai".
  final String area;
  final String city;
  final String pincode;
  final String? landmark;
  final double lat;
  final double lng;

  String get labelText => switch (label) {
        AddressLabel.home => 'Home',
        AddressLabel.work => 'Work',
        AddressLabel.other => 'Other',
      };

  String get short => building;
  String get full => '$building, $area, $city $pincode';

  factory Address.fromJson(Map<String, dynamic> j) => Address(
        id: j['id'] as String,
        label: AddressLabel.values.byName(j['label'] as String? ?? 'home'),
        building: j['building'] as String,
        area: j['area'] as String,
        city: j['city'] as String? ?? 'Mumbai',
        pincode: j['pincode'] as String? ?? '',
        landmark: j['landmark'] as String?,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label.name,
        'building': building,
        'area': area,
        'city': city,
        'pincode': pincode,
        'landmark': landmark,
        'lat': lat,
        'lng': lng,
      };
}

/// A place from search or GPS, already checked against live zones.
class Place {
  Place({
    required this.name,
    required this.city,
    required this.pincode,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String city;
  final String pincode;
  final double lat;
  final double lng;

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        name: j['name'] as String,
        city: j['city'] as String? ?? 'Mumbai',
        pincode: j['pincode'] as String? ?? '',
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
      );
}

class ServiceCheck {
  ServiceCheck({
    required this.serviceable,
    required this.areaName,
    required this.nearestLaundryKm,
    required this.radiusKm,
    required this.liveAreas,
  });

  final bool serviceable;
  final String areaName;
  final double nearestLaundryKm;
  final double radiusKm;
  final List<String> liveAreas;

  factory ServiceCheck.fromJson(Map<String, dynamic> j) => ServiceCheck(
        serviceable: j['serviceable'] as bool,
        areaName: j['areaName'] as String,
        nearestLaundryKm: (j['nearestLaundryKm'] as num).toDouble(),
        radiusKm: (j['radiusKm'] as num).toDouble(),
        liveAreas: (j['liveAreas'] as List).cast<String>(),
      );
}
