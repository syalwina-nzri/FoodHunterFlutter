import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:foodhunteruitm/services/osm_places_service.dart';

void main() {
  const lat = 3.0738, lng = 101.5183;

  OsmPlacesService svc(List<Map<String, dynamic>> elements, {int status = 200}) =>
      OsmPlacesService(
        client: MockClient((_) async => http.Response.bytes(
            utf8.encode(jsonEncode({'elements': elements})), status,
            headers: {'content-type': 'application/json; charset=utf-8'})),
      );

  test('maps real named food places, skips unnamed ones', () async {
    final stalls = await svc([
      {
        'type': 'node', 'id': 1, 'lat': 3.0745, 'lon': 101.5183,
        'tags': {
          'amenity': 'restaurant', 'name': 'Restoran Sedap',
          'opening_hours': 'Mo-Su 08:00-22:00', 'diet:halal': 'yes',
          'addr:street': 'Jalan Seroja 25',
        }
      },
      {
        'type': 'way', 'id': 2, 'center': {'lat': 3.0750, 'lon': 101.5190},
        'tags': {'amenity': 'cafe', 'name': 'Kopi Corner'}
      },
      {
        'type': 'node', 'id': 3, 'lat': 3.0740, 'lon': 101.5183,
        'tags': {'amenity': 'restaurant'} // no name
      },
    ]).searchNearby(lat, lng);

    expect(stalls.map((s) => s.name), ['Restoran Sedap', 'Kopi Corner']);
    final first = stalls.first;
    expect(first.id, 'osm_node_1');
    expect(first.openingHours, '08:00 - 22:00');
    expect(first.tags, containsAll(['Food', 'Halal']));
    expect(first.rating, 0, reason: 'OSM has no ratings; never invent one');
    expect(first.imageUrl, isEmpty);
  });

  test('throws when every endpoint fails', () async {
    expect(svc([], status: 500).searchNearby(lat, lng), throwsException);
  });

  test('opening hours simplification', () {
    expect(OsmPlacesService.simplifyHours('24/7'), 'Open 24 hours');
    expect(OsmPlacesService.simplifyHours('Mo-Fr 07:00-15:00'), '07:00 - 15:00');
    expect(OsmPlacesService.simplifyHours('Mo-Fr 07:00-15:00; Sa 08:00-12:00'), 'Unknown');
    expect(OsmPlacesService.simplifyHours(null), 'Unknown');
  });
}
