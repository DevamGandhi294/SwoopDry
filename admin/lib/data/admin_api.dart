import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.code, this.status});
  final String message;
  final String? code;
  final int? status;
  bool get unauthorized => status == 401;
  @override
  String toString() => message;
}

/// Everything the panel needs from /v1/admin (backend/src/routes/admin.js).
abstract class AdminApi {
  String? token;

  /// Username + password sign-in. Returns {token, username}.
  Future<({String token, String username})> login(String username, String password);
  Future<String> me();
  Future<void> logout();
  Future<void> changePassword(String current, String next);

  Future<AdminStats> stats();
  Future<List<AdminOrder>> orders({String? status, bool attention = false});
  Future<OrderDetail> order(String id);
  Future<AdminOrder> assign(String orderId, String vendorId);
  Future<AdminOrder> rebook(String orderId, String leg);
  Future<AdminOrder> riderStatus(String orderId, String status);
  Future<AdminOrder> advance(String orderId);

  Future<List<Vendor>> vendors({String? status});
  Future<Vendor> approve(String vendorId, {double? lat, double? lng});
  Future<Vendor> reject(String vendorId, String reason);

  Future<Json> settings();
  Future<Json> patchSettings(Json patch);
  Future<List<CatalogItem>> catalog();
  Future<List<CatalogItem>> saveCatalogItem(String id, CatalogItem item);

  Future<List<Ticket>> tickets();
  Future<void> setTicketStatus(int id, String status);
  Future<List<WaitlistEntry>> waitlist();
}

class OrderDetail {
  OrderDetail({required this.order, this.rawStatus, this.payments = const [], this.deliveries = const [], this.tickets = const []});
  final AdminOrder order;
  final String? rawStatus;
  final List<Json> payments;
  final List<Json> deliveries;
  final List<Ticket> tickets;
}

class HttpAdminApi extends AdminApi {
  HttpAdminApi({String? baseUrl, http.Client? client})
      : _base = baseUrl ?? AdminConfig.apiBaseUrl,
        _http = client ?? http.Client();

  final String _base;
  final http.Client _http;

  @override
  Future<({String token, String username})> login(String username, String password) async {
    final d = (await _post('/auth/login', {'username': username, 'password': password}) as Map).cast<String, dynamic>();
    return (token: d['token'] as String, username: d['username'] as String);
  }

  @override
  Future<String> me() async => (await _get('/auth/me') as Map)['username'] as String;

  @override
  Future<void> logout() => _post('/auth/logout');

  @override
  Future<void> changePassword(String current, String next) => _post('/auth/password', {'current': current, 'next': next});

  Uri _u(String path, [Map<String, String>? q]) {
    final u = Uri.parse('$_base/v1/admin$path');
    return q == null || q.isEmpty ? u : u.replace(queryParameters: q);
  }

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    final req = http.Request(method, _u(path, query))
      ..headers['Content-Type'] = 'application/json'
      ..headers['Authorization'] = 'Bearer ${token ?? ''}';
    if (body != null) {
      req.body = jsonEncode(body);
    }
    late http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req));
    } catch (_) {
      throw ApiException("Can't reach the server. Check your connection.");
    }
    dynamic data;
    try {
      data = res.body.isEmpty ? null : jsonDecode(res.body);
    } catch (_) {
      data = null;
    }
    if (res.statusCode >= 400) {
      final err = (data is Map ? data['error'] : null) as Map?;
      throw ApiException(
        (err?['message'] as String?) ?? 'Something went wrong (${res.statusCode})',
        code: err?['code'] as String?,
        status: res.statusCode,
      );
    }
    return data;
  }

  Future<dynamic> _get(String p, [Map<String, String>? q]) => _send('GET', p, query: q);
  Future<dynamic> _post(String p, [Object? b]) => _send('POST', p, body: b ?? {});

  List<Json> _rows(dynamic d) => (d as List).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();

  @override
  Future<AdminStats> stats() async => AdminStats((await _get('/stats') as Map).cast());

  @override
  Future<List<AdminOrder>> orders({String? status, bool attention = false}) async => _rows(await _get('/orders', {
        'status': ?status,
        if (attention) 'attention': '1',
      })).map(AdminOrder.new).toList();

  @override
  Future<OrderDetail> order(String id) async {
    final d = (await _get('/orders/${Uri.encodeComponent(id)}') as Map).cast<String, dynamic>();
    return OrderDetail(
      order: AdminOrder((d['order'] as Map).cast()),
      rawStatus: d['rawStatus'] as String?,
      payments: _rows(d['payments'] ?? []),
      deliveries: _rows(d['deliveries'] ?? []),
      tickets: _rows(d['tickets'] ?? []).map(Ticket.new).toList(),
    );
  }

  Future<AdminOrder> _orderAction(String id, String action, [Json? body]) async =>
      AdminOrder((await _post('/orders/${Uri.encodeComponent(id)}/$action', body) as Map).cast());

  @override
  Future<AdminOrder> assign(String orderId, String vendorId) => _orderAction(orderId, 'assign', {'vendorId': vendorId});
  @override
  Future<AdminOrder> rebook(String orderId, String leg) => _orderAction(orderId, 'rebook', {'leg': leg});
  @override
  Future<AdminOrder> riderStatus(String orderId, String status) => _orderAction(orderId, 'status', {'status': status});
  @override
  Future<AdminOrder> advance(String orderId) => _orderAction(orderId, 'advance');

  @override
  Future<List<Vendor>> vendors({String? status}) async =>
      _rows(await _get('/vendors', {'status': ?status})).map(Vendor.new).toList();

  @override
  Future<Vendor> approve(String vendorId, {double? lat, double? lng}) async =>
      Vendor((await _post('/vendors/$vendorId/approve', {'lat': ?lat, 'lng': ?lng}) as Map).cast());

  @override
  Future<Vendor> reject(String vendorId, String reason) async =>
      Vendor((await _post('/vendors/$vendorId/reject', {'reason': reason}) as Map).cast());

  @override
  Future<Json> settings() async => (await _get('/settings') as Map).cast();

  @override
  Future<Json> patchSettings(Json patch) async => (await _send('PATCH', '/settings', body: patch) as Map).cast();

  @override
  Future<List<CatalogItem>> catalog() async => _rows(await _get('/catalog')).map(CatalogItem.fromJson).toList();

  @override
  Future<List<CatalogItem>> saveCatalogItem(String id, CatalogItem item) async =>
      _rows(await _send('PUT', '/catalog/$id', body: item.toJson())).map(CatalogItem.fromJson).toList();

  @override
  Future<List<Ticket>> tickets() async => _rows(await _get('/tickets')).map(Ticket.new).toList();

  @override
  Future<void> setTicketStatus(int id, String status) => _post('/tickets/$id/status', {'status': status});

  @override
  Future<List<WaitlistEntry>> waitlist() async => _rows(await _get('/waitlist')).map(WaitlistEntry.new).toList();
}

/// Upload URLs are absolute (https://api.swoopdry.in/uploads/...). Load them
/// through this site's own /uploads/ proxy so the browser doesn't need CORS.
String photoSrc(String url) {
  if (AdminConfig.useMock || AdminConfig.apiBaseUrl.isNotEmpty) return url;
  final i = url.indexOf('/uploads/');
  return i >= 0 ? url.substring(i) : url;
}
