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
    this.address,
    required this.catalog,
    required this.status,
    required this.ordersPlaced,
    Map<String, int>? counts,
  }) : counts = counts ?? {};

  OrderSpeed speed;

  /// null while a guest is counting; set after login + address.
  Address? address;
  final List<ItemType> catalog;
  ServiceStatus status;
  int ordersPlaced;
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

  /// After login/address: real availability and order count for this customer.
  void refreshFor({required ServiceStatus status, required int ordersPlaced}) {
    this.status = status;
    this.ordersPlaced = ordersPlaced;
    if (speed == OrderSpeed.express && !status.expressAvailable) {
      speed = OrderSpeed.standard;
    }
    if (slot != null && !status.slots.any((s) => s.id == slot!.id)) slot = null;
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
