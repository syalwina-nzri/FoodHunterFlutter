import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:foodhunteruitm/models/food_stall.dart';
import 'package:foodhunteruitm/services/places_service.dart';

const _days = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
];

Map<String, dynamic> place(String id, String name, List<String> types,
        {double lat = 3.0687,
        double lng = 101.4996,
        String? status = 'OPERATIONAL',
        num? rating,
        int? count,
        String? price,
        bool photo = false,
        bool hours = false}) =>
    {
      'id': id,
      'displayName': {'text': name},
      'types': types,
      'shortFormattedAddress': 'Shah Alam',
      'businessStatus': ?status,
      'location': {'latitude': lat, 'longitude': lng},
      'rating': ?rating,
      'userRatingCount': ?count,
      'priceLevel': ?price,
      if (photo)
        'photos': [
          {'name': 'places/$id/photos/abc'}
        ],
      if (hours)
        'regularOpeningHours': {
          'weekdayDescriptions': [
            for (final d in _days) '$d: 8:00\u202fAM\u2009–\u200910:00\u202fPM'
          ]
        },
    };

void main() {
  const userLat = 3.0687, userLng = 101.4996;

  test('uses the price range Google gives, not a guess from the price level', () async {
    final raw = place('ChIJa', 'Kafe', ['restaurant'], price: 'PRICE_LEVEL_INEXPENSIVE')
      ..['priceRange'] = {
        'startPrice': {'currencyCode': 'MYR', 'units': '1'},
        'endPrice': {'currencyCode': 'MYR', 'units': '20'},
      };
    final client = MockClient((_) async => http.Response(jsonEncode({'places': [raw]}), 200));
    final list = await PlacesService(client: client, apiKey: 'k').searchNearby(userLat, userLng);
    expect(list.single.price, 'RM 1-20');
  });

  PlacesService serviceReturning(List<Map<String, dynamic>> places,
      {Map<String, dynamic>? error, Map<String, dynamic>? details}) {
    final client = MockClient((req) async {
      Map<String, dynamic> body;
      if (req.method == 'GET') {
        body = details ?? {};
      } else if (error != null) {
        body = {'error': error};
      } else {
        body = {'places': places};
      }
      return http.Response.bytes(utf8.encode(jsonEncode(body)), error != null ? 403 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    return PlacesService(client: client, apiKey: 'test-key');
  }

  test('keeps only real, operating food places and de-duplicates', () async {
    final svc = serviceReturning([
      place('a', 'Gerai Kak Ina', ['restaurant', 'food', 'point_of_interest']),
      place('a', 'Gerai Kak Ina', ['restaurant']), // same place from another query
      place('b', 'Kopi Corner', ['cafe', 'food']),
      place('c', 'Closed Diner', ['restaurant'], status: 'CLOSED_PERMANENTLY'),
      place('d', 'Hotel Grand', ['lodging', 'point_of_interest']),
      place('e', '99 Speedmart', ['convenience_store', 'food', 'store']),
      place('f', 'Pasar Mini', ['food', 'point_of_interest']),
      place('g', 'Far Away Restaurant', ['restaurant'], lat: 3.5, lng: 101.9),
      place('h', 'Hotel Restaurant', ['restaurant', 'lodging']),
      place('i', 'Nasi Kandar Pelita', ['malaysian_restaurant', 'food']),
    ]);

    final stalls = await svc.searchNearby(userLat, userLng);
    final names = stalls.map((s) => s.name).toSet();

    expect(names, {
      'Gerai Kak Ina', 'Kopi Corner', 'Pasar Mini', 'Hotel Restaurant', 'Nasi Kandar Pelita'
    });
    expect(stalls.where((s) => s.id == 'a').length, 1, reason: 'no duplicates');
  });

  test('maps rating, review count, price, photo and opening hours from Google', () async {
    final svc = serviceReturning([
      place('a', 'Rated', ['restaurant'],
          rating: 4.4,
          count: 321,
          price: 'PRICE_LEVEL_INEXPENSIVE',
          photo: true,
          hours: true),
      place('b', 'Unrated', ['restaurant']),
    ]);
    final stalls = await svc.searchNearby(userLat, userLng);
    final a = stalls.firstWhere((s) => s.id == 'a');
    expect(a.rating, 4.4);
    expect(a.reviewCount, 321);
    expect(a.price, 'RM 1-10');
    expect(a.imageUrl, contains('places/a/photos/abc/media'));
    expect(a.openingHours, contains('8:00'));
    expect(a.hasKnownHours, isTrue);

    final b = stalls.firstWhere((s) => s.id == 'b');
    expect(b.rating, 0, reason: 'never invent a rating');
    expect(b.openingHours, 'Unknown');
    expect(stalls.every((s) => s.isFromGoogle), isTrue);
  });

  test('today\'s hours are picked by weekday', () {
    final lines = [for (final d in _days) '$d: ${d.substring(0, 3)} hours'];
    expect(PlacesService.todayHours(lines, now: DateTime(2026, 12, 25)), 'Fri hours');
    expect(PlacesService.todayHours(null), 'Unknown');
  });

  test('results are sorted nearest first', () async {
    final svc = serviceReturning([
      place('far', 'Far', ['restaurant'], lat: 3.0780),
      place('near', 'Near', ['restaurant'], lat: 3.0690),
    ]);
    expect((await svc.searchNearby(userLat, userLng)).first.id, 'near');
  });

  test('surfaces the API error when every query is rejected', () async {
    final svc = serviceReturning([],
        error: {'status': 'PERMISSION_DENIED', 'message': 'Billing not enabled'});
    expect(
      svc.searchNearby(userLat, userLng),
      throwsA(predicate((e) => e.toString().contains('Billing not enabled'))),
    );
  });

  test('empty area returns an empty list, not an error', () async {
    expect(await serviceReturning([]).searchNearby(userLat, userLng), isEmpty);
  });

  group('Google reviews', () {
    test('parses author, stars, text and age', () async {
      final svc = serviceReturning([], details: {
        'reviews': [
          {
            'rating': 5,
            'text': {'text': 'Sedap gila!'},
            'relativePublishTimeDescription': '2 months ago',
            'authorAttribution': {'displayName': 'Aiman Hakim'},
          },
          {'rating': 3, 'authorAttribution': {'displayName': 'Nur'}, 'text': {'text': ''}},
        ]
      });
      final r = await svc.fetchReviews('ChIJabc');
      expect(r.length, 2);
      expect(r.first.author, 'Aiman Hakim');
      expect(r.first.rating, 5);
      expect(r.first.text, 'Sedap gila!');
      expect(r.first.when, '2 months ago');
      expect(r.first.initials, 'AH');
    });

    test('non-Google ids and failures return an empty list', () async {
      final svc = serviceReturning([], details: {'error': {'message': 'x'}});
      expect(await svc.fetchReviews('osm_node_1'), isEmpty);
      expect(await svc.fetchReviews('ChIJabc'), isEmpty);
    });
  });

  group('opening hours with several ranges', () {
    final afternoon = DateTime(2026, 1, 1, 16, 0);
    final evening = DateTime(2026, 1, 1, 19, 0);
    const split = '7:00\u202fAM – 3:00\u202fPM, 5:00\u202fPM – 10:00\u202fPM';
    test('closed in the afternoon break, open in the evening', () {
      expect(FoodStall.isOpenAt(split, afternoon), isFalse);
      expect(FoodStall.isOpenAt(split, evening), isTrue);
    });
  });

  group('legacy Places API fallback (key whose project only has the old API)', () {
    PlacesService legacyOnly() {
      final client = MockClient((req) async {
        Map<String, dynamic> body;
        var code = 200;
        if (req.url.host == 'places.googleapis.com') {
          code = 403; // Places API (New) not enabled
          body = {'error': {'status': 'PERMISSION_DENIED', 'message': 'Permission denied'}};
        } else if (req.url.path.endsWith('/details/json')) {
          body = req.url.queryParameters['fields'] == 'reviews'
              ? {
                  'status': 'OK',
                  'result': {
                    'reviews': [
                      {
                        'author_name': 'Aina',
                        'rating': 4,
                        'text': 'Sedap',
                        'relative_time_description': 'a week ago'
                      }
                    ]
                  }
                }
              : {
                  'status': 'OK',
                  'result': {
                    'opening_hours': {
                      'weekday_text': [for (final d in _days) '$d: 9:00 AM – 9:00 PM']
                    }
                  }
                };
        } else {
          body = {
            'status': 'OK',
            'results': [
              {
                'place_id': 'ChIJlegacy1',
                'name': 'Warung Lama',
                'vicinity': 'Seksyen 2',
                'types': ['restaurant', 'food'],
                'business_status': 'OPERATIONAL',
                'rating': 4.6,
                'user_ratings_total': 88,
                'price_level': 1,
                'photos': [
                  {'photo_reference': 'REF123'}
                ],
                'geometry': {
                  'location': {'lat': 3.0690, 'lng': 101.4996}
                },
              },
              {
                'place_id': 'ChIJhotel',
                'name': 'Hotel X',
                'types': ['lodging'],
                'geometry': {
                  'location': {'lat': 3.0690, 'lng': 101.4996}
                },
              },
            ]
          };
        }
        return http.Response.bytes(utf8.encode(jsonEncode(body)), code,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });
      return PlacesService(client: client, apiKey: 'legacy-key');
    }

    test('uses nearbysearch + details and returns rating, photo, hours', () async {
      final stalls = await legacyOnly().searchNearby(userLat, userLng);
      expect(stalls.map((s) => s.name), ['Warung Lama']);
      final s = stalls.single;
      expect(s.rating, 4.6);
      expect(s.reviewCount, 88);
      expect(s.price, 'RM 1-10');
      expect(s.imageUrl, contains('photoreference=REF123'));
      expect(s.openingHours, contains('9:00'));
    });

    test('reviews fall back to legacy place details', () async {
      final r = await legacyOnly().fetchReviews('ChIJlegacy1');
      expect(r.single.author, 'Aina');
      expect(r.single.text, 'Sedap');
      expect(r.single.when, 'a week ago');
    });
  });
}
