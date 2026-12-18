import 'package:flutter/foundation.dart';

import '../models/address.dart';
import '../models/catalog.dart';
import '../models/order.dart';
import '../models/photo.dart';
import '../models/pricing.dart';

/// Everything the customer picks across the 4 booking screens.
class BookingDraft extends ChangeNotifier {
  BookingDraft({
    required this.speed,
    required this.address,
    required this.catalog,
    required this.status,
    required this.ordersPlaced,
    Map<String, int>? counts,
  }) : counts = counts ?? {};

  OrderSpeed speed;
  Address address;
  final List<ItemType> catalog;
  final ServiceStatus status;
  final int ordersPlaced;
  final Map<String, int> counts;

  PhotoRef? clothesPhoto;
  PhotoRef? packedPhoto;
  PickupSlot? slot;
  String riderNote = '';
  String paymentMethod = 'upi';

  int count(String id) => counts[id] ?? 0;

  void setCount(String id, int v) {
    counts[id] = v < 0 ? 0 : (v > 99 ? 99 : v);
    notifyListeners();
  }

  void setSpeed(OrderSpeed s) {
    speed = s;
    notifyListeners();
  }

  void setSlot(PickupSlot? s) {
    slot = s;
    notifyListeners();
  }

  void setAddress(Address a) {
    address = a;
    notifyListeners();
  }

  void setPhotos({PhotoRef? clothes, PhotoRef? packed}) {
    if (clothes != null) clothesPhoto = clothes;
    if (packed != null) packedPhoto = packed;
    notifyListeners();
  }

  void setPayment(String m) {
    paymentMethod = m;
    notifyListeners();
  }

  (int, int) get itemsTotal => Pricing.itemsTotal(catalog, counts);
  int get pieces => itemsTotal.$1;
  bool get hasItems => pieces > 0;
  bool get hasPhotos => clothesPhoto != null && packedPhoto != null;
  bool get pickupChosen => speed == OrderSpeed.express || slot != null;

  Bill get bill => Pricing.compute(
        catalog: catalog,
        counts: counts,
        speed: speed,
        ordersPlaced: ordersPlaced,
      );

  DateTime get promisedReturn {
    if (speed == OrderSpeed.express) {
      return DateTime.now().add(Duration(hours: status.expressReturnHours));
    }
    final s = slot?.end ?? DateTime.now();
    return s.add(const Duration(hours: 24));
  }
}
