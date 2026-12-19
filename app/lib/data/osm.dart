import 'dart:convert';

import 'package:http/http.dart' as http;

/// An address read from OpenStreetMap for a map point.
class OsmAddress {
  OsmAddress({
    required this.line,
    required this.area,
    required this.city,
    required this.state,
    required this.pincode,
    required this.display,
  });

  /// House / building / road, e.g. "12, Boring Road".
  final String line;

  /// Locality, e.g. "Sri Krishna Puri".
  final String area;
  final String city;
  final String state;
  final String pincode;

  /// Nominatim's full text.
  final String display;

  /// "12, Boring Road, Sri Krishna Puri, Patna, Bihar 800001"
  String get full => [
        line,
        area,
        city,
        if (state.isNotEmpty) '$state${pincode.isEmpty ? '' : ' $pincode'}' else pincode,
      ].where((s) => s.trim().isNotEmpty).join(', ');

  /// Parses a Nominatim `format=jsonv2&addressdetails=1` reply.
  factory OsmAddress.fromNominatim(Map<String, dynamic> j) {
    final a = (j['address'] as Map?)?.cast<String, dynamic>() ?? {};
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = a[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    final line = [
      pick(['house_number']),
      pick(['building', 'amenity', 'shop']),
      pick(['road', 'pedestrian', 'street']),
    ].where((s) => s.isNotEmpty).join(', ');
    final city = pick(['city', 'town', 'village', 'municipality', 'county', 'state_district']);
    var area = pick(['neighbourhood', 'suburb', 'quarter', 'hamlet', 'city_district', 'residential']);
    if (area == city) area = '';
    return OsmAddress(
      line: line,
      area: area,
      city: city,
      state: pick(['state']),
      pincode: pick(['postcode']).replaceAll(' ', ''),
      display: j['display_name'] as String? ?? '',
    );
  }
}

/// Reverse geocoding with OpenStreetMap's Nominatim.
///
/// The public server allows light use (1 request a second, an app name in
/// the User-Agent). Before launch, point [baseUrl] at our own Nominatim or
/// Photon on the VPS, or move this call to the backend.
class OsmGeocoder {
  OsmGeocoder({http.Client? client, this.baseUrl = 'https://nominatim.openstreetmap.org'})
      : _http = client ?? http.Client();

  final http.Client _http;
  final String baseUrl;

  static OsmGeocoder instance = OsmGeocoder();

  Future<OsmAddress> reverse(double lat, double lng) async {
    final uri = Uri.parse('$baseUrl/reverse').replace(queryParameters: {
      'format': 'jsonv2',
      'lat': lat.toStringAsFixed(6),
      'lon': lng.toStringAsFixed(6),
      'addressdetails': '1',
      'zoom': '18',
      'accept-language': 'en',
    });
    final res = await _http.get(uri, headers: {
      'User-Agent': 'Swoopdry/1.0 (in.swoopdry.app)',
    }).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception("Couldn't read the address here. Type it in.");
    }
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    if (j['error'] != null) throw Exception("No address found at this pin. Type it in.");
    return OsmAddress.fromNominatim(j);
  }
}
