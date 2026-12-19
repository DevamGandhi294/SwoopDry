import '../models/address.dart';
import '../models/catalog.dart';
import '../models/order.dart';
import '../models/photo.dart';
import '../models/user.dart';
import '../models/vendor.dart';

/// Everything the app asks the backend. The screens only talk to this
/// interface, so the mock backend can be swapped for the real Node API
/// (see remote/remote_api.dart) without touching any screen.
abstract class SwoopdryApi {
  /// Set after sign-in; sent as `Authorization: Bearer <token>`.
  String? get token;
  set token(String? value);

  // ----------------------------------------------------------- auth (both)
  /// Sends a 6-digit code on WhatsApp (or SMS when [viaSms]).
  /// Backend rule: max 3 codes per number in 10 minutes.
  Future<OtpRequestResult> requestOtp(String phone, {bool viaSms = false});

  /// Code valid 5 minutes; 5 wrong tries locks the number for 15 minutes.
  /// Throws [ApiException] on a wrong code.
  Future<AuthResult> verifyOtp(String phone, String code,
      {bool whatsappUpdates = true});

  /// Who is signed in with [token]; null if the token expired.
  Future<AppUser?> me();

  /// New users only, once. One role per phone number in phase 1.
  Future<AppUser> setRole(UserRole role);
  Future<void> logout();

  /// Deletes the account (Play Store rule). Refused while orders are active.
  /// Orders and invoices are kept, without the person's details.
  Future<void> deleteAccount();

  // ------------------------------------------------------------- customer
  Future<AppUser> updateProfile({
    required String name,
    String? email,
    String? referralCode,
    bool? whatsappUpdates,
    bool? pushUpdates,
  });

  Future<List<Place>> searchPlaces(String query);

  /// Place for the phone's GPS position (backend reverse-geocodes).
  Future<Place> placeForLocation(double lat, double lng);
  Future<ServiceCheck> checkServiceArea(Place place);

  /// "Notify me when you launch here": saves the pin as a waitlist lead.
  Future<void> joinWaitlist(Place place);

  Future<List<Address>> getAddresses();
  Future<Address> saveAddress(Address address);
  Future<Address> updateAddress(Address address);
  Future<void> deleteAddress(String id);

  /// Per-piece price list (laundry rate + Swoopdry charges, set in admin).
  Future<List<ItemType>> getPriceList();
  Future<List<ServiceRate>> getServiceRates();
  /// [addressId] null = general status for guests (no login, no address).
  Future<ServiceStatus> getServiceStatus(String? addressId);

  Future<PhotoRef> uploadPhoto(PhotoRef photo, {required String purpose});

  /// Creates the order in "awaiting payment" state and returns what the
  /// payment sheet (Razorpay) needs.
  Future<PaymentIntent> createOrder(OrderRequest request);

  /// Called after the payment sheet succeeds. Backend verifies the signature,
  /// assigns the laundry and books the Porter/Borzo ride.
  Future<Order> confirmPayment(PaymentIntent intent, PaymentResult result);

  Future<List<Order>> getMyOrders();
  Future<Order> getOrder(String id);

  /// Free until the rider picks up.
  Future<Order> cancelOrder(String id);
  Future<void> confirmAllItems(String orderId);
  Future<void> rateOrder(String orderId,
      {required int stars, required List<String> tags, String? comment});
  Future<void> reportProblem(String orderId,
      {required String type,
      required List<String> items,
      required List<PhotoRef> photos,
      required String description});

  // -------------------------------------------------------------- laundry
  /// null until the laundry has submitted its sign-up.
  Future<VendorProfile?> getVendorProfile();
  Future<VendorProfile> submitVendorApplication(VendorProfile profile);
  Future<VendorSettings> updateVendorSettings(VendorSettings settings);

  /// Edits shop details, documents and bank. Not the phone number (it is
  /// the account). Before approval this re-sends the application.
  Future<VendorProfile> saveVendorDetails(VendorProfile profile);

  /// Punch in / punch out (online / offline). Orders are assigned only to a
  /// punched-in vendor; the backend punches out at closing time.
  Future<VendorSettings> setPunchedIn(bool on);

  /// Capacity for today only (pieces). Never shown to customers.
  Future<VendorSettings> setTodayCapacity(int pieces);
  Future<VendorStats> getVendorStats();

  /// The vendor's own rates. Separate from the Swoopdry price list and
  /// never shown to customers; used for payouts.
  Future<List<VendorRate>> getVendorRates();
  Future<List<VendorRate>> saveVendorRates(List<VendorRate> rates);

  /// Active orders (not delivered or cancelled).
  Future<List<Order>> getVendorOrders();

  /// Delivered and cancelled orders, newest first.
  Future<List<Order>> getVendorOrderHistory();

  /// [readyBy] is the vendor's promise when auto-accept is off (Standard
  /// only; Express always has the 4 hour promise).
  Future<Order> acceptOrder(String id, {DateTime? readyBy});
  Future<void> declineOrder(String id, {String? reason});

  /// Laundry's count per item id + opened-box photo. A count that differs
  /// from the customer's flags the order for admin; price never changes.
  Future<Order> receiveOrder(String id,
      {required Map<String, int> counts,
      required PhotoRef openedPhoto,
      String? mismatchNote});
  Future<Order> setOrderStage(String id, OrderStatus stage);
  Future<Order> flagItem(String id, ItemFlag flag);

  /// Vendor's report on an order, type from [vendorIssueTypes].
  Future<void> reportVendorIssue(String orderId,
      {required String type,
      required String description,
      required List<PhotoRef> photos});

  /// Packed count must equal the received count. Backend books the return ride.
  Future<Order> packOrder(String id,
      {required int packedCount, required PhotoRef packingPhoto});

  /// [weekOffset] 0 = this week, -1 = last week, ...
  Future<WeeklyEarnings> getEarnings({int weekOffset = 0});
  Future<List<String>> addStaffPhone(String phone);
}

class ApiException implements Exception {
  ApiException(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

/// Sent by the booking flow.
class OrderRequest {
  OrderRequest({
    required this.speed,
    required this.addressId,
    required this.counts,
    required this.photos,
    this.slotId,
    this.riderNote,
    this.expectedTotal,
  });

  final OrderSpeed speed;
  final String addressId;

  /// item id -> pieces
  final Map<String, int> counts;

  /// [0] all clothes spread out, [1] packed box/bag showing its size.
  final List<PhotoRef> photos;

  /// Standard only.
  final String? slotId;
  final String? riderNote;

  /// What the app showed; backend rejects if its own total differs.
  final int? expectedTotal;

  Map<String, dynamic> toJson() => {
        'speed': speed.name,
        'addressId': addressId,
        'counts': counts,
        'photos': photos.map((p) => p.url).toList(),
        'slotId': slotId,
        'riderNote': riderNote,
        'expectedTotal': expectedTotal,
      };
}

class PaymentIntent {
  PaymentIntent({
    required this.orderId,
    required this.amount,
    required this.gatewayOrderId,
  });

  /// Swoopdry order id, e.g. SD-24818. Shown to write on the bag.
  final String orderId;
  final int amount;

  /// Razorpay order id from the backend.
  final String gatewayOrderId;

  factory PaymentIntent.fromJson(Map<String, dynamic> j) => PaymentIntent(
        orderId: j['orderId'] as String,
        amount: (j['amount'] as num).toInt(),
        gatewayOrderId: j['gatewayOrderId'] as String,
      );
}

class PaymentResult {
  PaymentResult({
    required this.success,
    required this.method,
    this.paymentId,
    this.signature,
    this.error,
  });
  final bool success;

  /// upi | card | wallet
  final String method;
  final String? paymentId;
  final String? signature;
  final String? error;
}

/// Extra hooks only the mock backend has, used by the "Demo" buttons so the
/// whole flow can be clicked through without a backend, admin or rider.
abstract class DemoControls {
  /// Moves an order one step forward as if the rider / laundry acted.
  Future<Order> advanceOrder(String id);

  /// Approves the signed-in laundry as if the admin did it.
  Future<VendorProfile> approveVendor();

  /// The code that works in the mock (shown on the OTP screen).
  String get demoOtp;
}
