import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../models/address.dart';
import '../../models/catalog.dart';
import '../../models/order.dart';
import '../../models/photo.dart';
import '../../models/user.dart';
import '../../models/vendor.dart';
import '../api.dart';
import 'json_parsers.dart';

/// Talks to the real Node backend (api.swoopdry.in).
///
/// The endpoint list below is the proposed REST contract for the backend.
/// All bodies are JSON; errors come back as `{ "error": { "code", "message" } }`.
/// Turn it on with `--dart-define=USE_MOCK=false`.
class RemoteSwoopdryApi implements SwoopdryApi {
  RemoteSwoopdryApi({String? baseUrl, http.Client? client})
      : _base = baseUrl ?? AppConfig.apiBaseUrl,
        _http = client ?? http.Client();

  final String _base;
  final http.Client _http;

  @override
  String? token;

  Uri _u(String path, [Map<String, String>? q]) =>
      Uri.parse('$_base/v1$path').replace(queryParameters: q);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> _send(String method, String path,
      {Object? body, Map<String, String>? query}) async {
    final req = http.Request(method, _u(path, query))..headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);
    final res = await http.Response.fromStream(await _http.send(req));
    final data = res.body.isEmpty ? null : jsonDecode(res.body);
    if (res.statusCode >= 400) {
      final err = (data is Map ? data['error'] : null) as Map?;
      throw ApiException(
          (err?['message'] as String?) ?? 'Something went wrong (${res.statusCode})',
          code: err?['code'] as String?);
    }
    return data;
  }

  Future<dynamic> _get(String p, [Map<String, String>? q]) => _send('GET', p, query: q);
  Future<dynamic> _post(String p, [Object? b]) => _send('POST', p, body: b ?? {});
  Future<dynamic> _patch(String p, Object b) => _send('PATCH', p, body: b);
  Future<dynamic> _put(String p, Object b) => _send('PUT', p, body: b);
  Future<dynamic> _delete(String p) => _send('DELETE', p);

  // ------------------------------------------------------------------ auth
  @override
  Future<OtpRequestResult> requestOtp(String phone, {bool viaSms = false}) async {
    // POST /v1/auth/otp  { phone, channel: whatsapp|sms }
    final j = await _post('/auth/otp',
        {'phone': phone, 'channel': viaSms ? 'sms' : 'whatsapp'}) as Map;
    return OtpRequestResult(
      sent: j['sent'] as bool? ?? true,
      retryAfter: j['retryAfterSec'] == null
          ? null
          : Duration(seconds: (j['retryAfterSec'] as num).toInt()),
      message: j['message'] as String?,
    );
  }

  @override
  Future<AuthResult> verifyOtp(String phone, String code,
      {bool whatsappUpdates = true}) async {
    // POST /v1/auth/verify  { phone, code, whatsappUpdates } -> { token, user }
    final j = await _post('/auth/verify',
        {'phone': phone, 'code': code, 'whatsappUpdates': whatsappUpdates}) as Map;
    token = j['token'] as String;
    return AuthResult(
        token: token!, user: AppUser.fromJson(j['user'] as Map<String, dynamic>));
  }

  @override
  Future<AppUser?> me() async {
    try {
      return AppUser.fromJson(await _get('/me') as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.code == 'unauthorized') return null;
      rethrow;
    }
  }

  @override
  Future<AppUser> setRole(UserRole role) async =>
      AppUser.fromJson(await _post('/me/role', {'role': role.name}) as Map<String, dynamic>);

  @override
  Future<void> deleteAccount() async {
    await _delete('/me');
    token = null;
  }

  @override
  Future<void> logout() async {
    try {
      await _post('/auth/logout');
    } finally {
      token = null;
    }
  }

  // -------------------------------------------------------------- customer
  @override
  Future<AppUser> updateProfile({
    required String name,
    String? email,
    String? referralCode,
    bool? whatsappUpdates,
    bool? pushUpdates,
  }) async =>
      AppUser.fromJson(await _patch('/me', {
        'name': name,
        'email': email,
        'referralCode': referralCode,
        'whatsappUpdates': ?whatsappUpdates,
        'pushUpdates': ?pushUpdates,
      }) as Map<String, dynamic>);

  @override
  Future<List<Place>> searchPlaces(String query) async =>
      ((await _get('/places/search', {'q': query})) as List)
          .map((e) => Place.fromJson(e as Map<String, dynamic>))
          .toList();

  @override
  Future<Place> placeForLocation(double lat, double lng) async =>
      Place.fromJson(await _get('/places/reverse', {'lat': '$lat', 'lng': '$lng'})
          as Map<String, dynamic>);

  @override
  Future<ServiceCheck> checkServiceArea(Place p) async => ServiceCheck.fromJson(
      await _get('/zones/check', {'lat': '${p.lat}', 'lng': '${p.lng}'})
          as Map<String, dynamic>);

  @override
  Future<void> joinWaitlist(Place p) =>
      _post('/waitlist', {'name': p.name, 'lat': p.lat, 'lng': p.lng});

  @override
  Future<List<Address>> getAddresses() async => ((await _get('/me/addresses')) as List)
      .map((e) => Address.fromJson(e as Map<String, dynamic>))
      .toList();

  @override
  Future<Address> saveAddress(Address a) async => Address.fromJson(
      await _post('/me/addresses', a.toJson()) as Map<String, dynamic>);

  @override
  Future<Address> updateAddress(Address a) async => Address.fromJson(
      await _patch('/me/addresses/${a.id}', a.toJson()) as Map<String, dynamic>);

  @override
  Future<void> deleteAddress(String id) => _delete('/me/addresses/$id');

  @override
  Future<List<ItemType>> getPriceList() async => ((await _get('/catalog/items')) as List)
      .map((e) => ItemType.fromJson(e as Map<String, dynamic>))
      .toList();

  @override
  Future<List<ServiceRate>> getServiceRates() async =>
      ((await _get('/catalog/services')) as List)
          .map((e) => ServiceRate.fromJson(e as Map<String, dynamic>))
          .toList();

  @override
  Future<ServiceStatus> getServiceStatus(String? addressId) async =>
      ServiceStatus.fromJson(await _get(
              '/availability', addressId == null ? null : {'addressId': addressId})
          as Map<String, dynamic>);

  @override
  Future<PhotoRef> uploadPhoto(PhotoRef photo, {required String purpose}) async {
    // POST /v1/uploads (multipart: file, purpose) -> { url }
    final req = http.MultipartRequest('POST', _u('/uploads'))
      ..headers.addAll({if (token != null) 'Authorization': 'Bearer $token'})
      ..fields['purpose'] = purpose
      ..files.add(http.MultipartFile.fromBytes('file', photo.bytes!,
          filename: '$purpose.jpg'));
    final res = await http.Response.fromStream(await _http.send(req));
    if (res.statusCode >= 400) throw ApiException('Photo upload failed');
    return PhotoRef(url: (jsonDecode(res.body) as Map)['url'] as String, bytes: photo.bytes);
  }

  @override
  Future<PaymentIntent> createOrder(OrderRequest r) async =>
      PaymentIntent.fromJson(await _post('/orders', r.toJson()) as Map<String, dynamic>);

  @override
  Future<Order> confirmPayment(PaymentIntent i, PaymentResult r) async =>
      parseOrder(await _post('/orders/${i.orderId}/payment', {
        'success': r.success,
        'method': r.method,
        'gatewayOrderId': i.gatewayOrderId,
        'paymentId': r.paymentId,
        'signature': r.signature,
      }));

  @override
  Future<List<Order>> getMyOrders() async =>
      ((await _get('/orders')) as List).map(parseOrder).toList();

  @override
  Future<Order> getOrder(String id) async => parseOrder(await _get('/orders/$id'));

  @override
  Future<Order> cancelOrder(String id) async =>
      parseOrder(await _post('/orders/$id/cancel'));

  @override
  Future<void> confirmAllItems(String orderId) =>
      _post('/orders/$orderId/confirm-items');

  @override
  Future<void> rateOrder(String orderId,
          {required int stars, required List<String> tags, String? comment}) =>
      _post('/orders/$orderId/rating',
          {'stars': stars, 'tags': tags, 'comment': comment});

  @override
  Future<void> reportProblem(String orderId,
          {required String type,
          required List<String> items,
          required List<PhotoRef> photos,
          required String description}) =>
      _post('/orders/$orderId/tickets', {
        'type': type,
        'items': items,
        'photos': photos.map((p) => p.url).toList(),
        'description': description,
      });

  // ---------------------------------------------------------------- laundry
  @override
  Future<VendorProfile?> getVendorProfile() async {
    final j = await _get('/vendor/me');
    return j == null ? null : parseVendor(j as Map<String, dynamic>);
  }

  @override
  Future<VendorProfile> submitVendorApplication(VendorProfile p) async =>
      parseVendor(await _post('/vendor/application', vendorToJson(p))
          as Map<String, dynamic>);

  @override
  Future<VendorSettings> updateVendorSettings(VendorSettings s) async =>
      parseVendorSettings(
          await _patch('/vendor/settings', s.toJson()) as Map<String, dynamic>);

  @override
  Future<VendorProfile> saveVendorDetails(VendorProfile p) async =>
      p.status == VendorStatus.approved
          ? parseVendor(await _patch('/vendor/me', vendorToJson(p)..remove('settings'))
              as Map<String, dynamic>)
          : await submitVendorApplication(p);

  @override
  Future<VendorSettings> setPunchedIn(bool on) async => parseVendorSettings(
      await _put('/vendor/punch', {'punchedIn': on}) as Map<String, dynamic>);

  @override
  Future<VendorSettings> setTodayCapacity(int pieces) async =>
      parseVendorSettings(await _put('/vendor/capacity/today', {'pieces': pieces})
          as Map<String, dynamic>);

  @override
  Future<VendorStats> getVendorStats() async =>
      VendorStats.fromJson(await _get('/vendor/stats') as Map<String, dynamic>);

  @override
  Future<List<VendorRate>> getVendorRates() async =>
      ((await _get('/vendor/rates')) as List)
          .map((e) => VendorRate.fromJson(e as Map<String, dynamic>))
          .toList();

  @override
  Future<List<VendorRate>> saveVendorRates(List<VendorRate> rates) async =>
      ((await _put('/vendor/rates', rates.map((r) => r.toJson()).toList()))
              as List)
          .map((e) => VendorRate.fromJson(e as Map<String, dynamic>))
          .toList();

  @override
  Future<List<Order>> getVendorOrders() async =>
      ((await _get('/vendor/orders')) as List).map(parseOrder).toList();

  @override
  Future<List<Order>> getVendorOrderHistory() async =>
      ((await _get('/vendor/orders', {'scope': 'history'})) as List)
          .map(parseOrder)
          .toList();

  @override
  Future<Order> acceptOrder(String id, {DateTime? readyBy}) async =>
      parseOrder(await _post('/vendor/orders/$id/accept',
          {'readyBy': ?readyBy?.toUtc().toIso8601String()}));

  @override
  Future<void> reportVendorIssue(String orderId,
          {required String type,
          required String description,
          required List<PhotoRef> photos}) =>
      _post('/vendor/orders/$orderId/tickets', {
        'type': type,
        'description': description,
        'photos': photos.map((p) => p.url).toList(),
      });

  @override
  Future<void> declineOrder(String id, {String? reason}) =>
      _post('/vendor/orders/$id/decline', {'reason': reason});

  @override
  Future<Order> receiveOrder(String id,
          {required Map<String, int> counts,
          required PhotoRef openedPhoto,
          String? mismatchNote}) async =>
      parseOrder(await _post('/vendor/orders/$id/receive', {
        'counts': counts,
        'openedPhoto': openedPhoto.url,
        'mismatchNote': mismatchNote,
      }));

  @override
  Future<Order> setOrderStage(String id, OrderStatus stage) async =>
      parseOrder(await _post('/vendor/orders/$id/stage', {'stage': stage.name}));

  @override
  Future<Order> flagItem(String id, ItemFlag f) async =>
      parseOrder(await _post('/vendor/orders/$id/flags',
          {'type': f.type, 'item': f.item, 'photo': f.photo?.url}));

  @override
  Future<Order> packOrder(String id,
          {required int packedCount, required PhotoRef packingPhoto}) async =>
      parseOrder(await _post('/vendor/orders/$id/pack',
          {'packedCount': packedCount, 'packingPhoto': packingPhoto.url}));

  @override
  Future<WeeklyEarnings> getEarnings({int weekOffset = 0}) async =>
      parseEarnings(await _get('/vendor/earnings', {'week': '$weekOffset'})
          as Map<String, dynamic>);

  @override
  Future<List<String>> addStaffPhone(String phone) async =>
      ((await _post('/vendor/staff', {'phone': phone})) as List).cast<String>();
}
