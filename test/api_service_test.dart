import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:foodhunteruitm/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late http.Request sent;
  ApiService api(int status, Object body) => ApiService(
        baseUrl: 'https://api.test/',
        idToken: () async => 'token',
        client: MockClient((r) async {
          sent = r;
          return http.Response(jsonEncode(body), status);
        }),
      );

  test('waiting time sends the login token', () async {
    final w = await api(200, {'estimatedWaitMinutes': 12, 'reportsUsed': 3}).waitTime('s1');
    expect(w, (minutes: 12, reports: 3));
    expect(sent.url.toString(), 'https://api.test/api/stalls/s1/wait-time');
    expect(sent.headers['Authorization'], 'Bearer token');
  });

  test('a stall that is not saved yet has no waiting time', () async {
    final w = await api(404, {'error': {'message': 'Stall not found'}}).waitTime('new');
    expect(w, (minutes: null, reports: 0));
  });

  test('crowd report', () async {
    final r = await api(201, {'crowdLevel': 'high', 'votes': 3, 'votesNeeded': 3})
        .submitCrowdReport('s1', 'high', 'long queue');
    expect(r, (crowd: 'high', votes: 3, votesNeeded: 3));
    expect(jsonDecode(sent.body),
        {'stallId': 's1', 'crowdLevel': 'high', 'note': 'long queue'});
  });

  test('the message of the server is shown to the user', () {
    expect(
      api(429, {'error': {'message': 'Try again in 6 minutes.'}})
          .submitCrowdReport('s1', 'low', ''),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', 'Try again in 6 minutes.')
          .having((e) => e.status, 'status', 429)),
    );
  });

  test('recommendations', () async {
    final list = await api(200, {
      'results': [
        {
          'id': 's1', 'stallName': 'Kafe Contoh', 'location': 'Seksyen 7', 'latitude': 3.07,
          'longitude': 101.5, 'distanceMeters': 250, 'priceRange': 'RM 5-10',
          'operatingHours': 'Unknown', 'description': '', 'crowdLevel': 'low', 'rating': 4,
          'reviewCount': 2, 'imageUrl': '', 'tags': ['Food'], 'estimatedWaitMinutes': null,
          'reasons': ['Near you'],
        }
      ]
    }).recommendations(3.07, 101.5, maxPrice: 10);
    expect(sent.method, 'POST');
    expect(jsonDecode(sent.body), {'lat': 3.07, 'lng': 101.5, 'maxPrice': 10, 'stalls': []});
    expect(list.single.stall.distance, '250 m');
    expect(list.single.waitMinutes, isNull);
    expect(list.single.reasons, ['Near you']);
  });
}
