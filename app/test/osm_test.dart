import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:swoopdry/data/osm.dart';

const _patna = {
  'display_name': '12, Boring Road, Sri Krishna Puri, Patna, Bihar, 800001, India',
  'address': {
    'house_number': '12',
    'road': 'Boring Road',
    'neighbourhood': 'Sri Krishna Puri',
    'city': 'Patna',
    'state_district': 'Patna',
    'state': 'Bihar',
    'postcode': '800001',
    'country': 'India',
  },
};

void main() {
  test('Nominatim reply becomes a full Indian address', () {
    final a = OsmAddress.fromNominatim(_patna);
    expect(a.city, 'Patna');
    expect(a.pincode, '800001');
    expect(a.full, '12, Boring Road, Sri Krishna Puri, Patna, Bihar 800001');
  });

  test('village without a city still gets a place name', () {
    final a = OsmAddress.fromNominatim({
      'display_name': 'x',
      'address': {'village': 'Bihta', 'state': 'Bihar', 'postcode': '801 103'},
    });
    expect(a.city, 'Bihta');
    expect(a.pincode, '801103');
  });

  test('reverse() calls Nominatim with the exact point and an app User-Agent', () async {
    late http.Request seen;
    final g = OsmGeocoder(client: MockClient((r) async {
      seen = r;
      return http.Response(jsonEncode(_patna), 200);
    }));
    final a = await g.reverse(25.6100, 85.1300);
    expect(seen.url.queryParameters['lat'], '25.610000');
    expect(seen.url.queryParameters['lon'], '85.130000');
    expect(seen.headers['User-Agent'], contains('Swoopdry'));
    expect(a.state, 'Bihar');
  });
}
