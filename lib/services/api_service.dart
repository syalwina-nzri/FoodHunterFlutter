import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/food_stall.dart';

/// A problem with a message that can be shown to the user.
class ApiException implements Exception {
  final String message;
  final int? status;
  const ApiException(this.message, [this.status]);

  @override
  String toString() => message;
}

/// [minutes] is null when nobody reported the stall in the last two hours.
typedef WaitTime = ({int? minutes, int reports});

typedef Recommendation = ({FoodStall stall, int? waitMinutes, List<String> reasons});

typedef CrowdResult = ({String crowd, int votes, int votesNeeded});

/// Client of the in-house REST API (see backend/).
/// The address is injected at build time:  flutter run --dart-define-from-file=env.json
class ApiService {
  ApiService({http.Client? client, String? baseUrl, Future<String?> Function()? idToken})
      : _client = client ?? http.Client(),
        _baseUrl = (baseUrl ?? const String.fromEnvironment('API_BASE_URL'))
            .replaceFirst(RegExp(r'/+$'), ''),
        _idToken = idToken ?? _firebaseToken;

  static final instance = ApiService();

  final http.Client _client;
  final String _baseUrl;
  final Future<String?> Function() _idToken;

  static Future<String?> _firebaseToken() async =>
      FirebaseAuth.instance.currentUser?.getIdToken();

  Future<WaitTime> waitTime(String stallId) async {
    try {
      final json = await _call('GET', '/api/stalls/${Uri.encodeComponent(stallId)}/wait-time');
      return (
        minutes: (json['estimatedWaitMinutes'] as num?)?.toInt(),
        reports: (json['reportsUsed'] as num).toInt(),
      );
    } on ApiException catch (e) {
      // Google places are saved to Firestore only after a first review or report.
      if (e.status == 404) return (minutes: null, reports: 0);
      rethrow;
    }
  }

  /// [nearby] are the stalls on screen, including live Google Places results the
  /// server does not have; they are ranked together with the saved stalls.
  Future<List<Recommendation>> recommendations(double lat, double lng,
      {int? maxPrice, List<FoodStall> nearby = const []}) async {
    final json = await _call('POST', '/api/stalls/recommendations', body: {
      'lat': lat,
      'lng': lng,
      'maxPrice': ?maxPrice,
      'stalls': [
        // No imageUrl: a Google photo address contains the API key.
        for (final s in nearby.take(150))
          {
            'id': s.id,
            'stallName': s.name,
            'location': s.location,
            'latitude': s.latitude,
            'longitude': s.longitude,
            'priceRange': s.price,
            'operatingHours': s.openingHours,
            'description': s.description,
            'crowdLevel': s.crowd,
            'rating': s.rating,
            'reviewCount': s.reviewCount,
            'tags': s.tags,
          },
      ],
    });
    return [
      for (final r in (json['results'] as List).cast<Map<String, dynamic>>())
        (
          stall: FoodStall(
            id: r['id'] as String,
            name: r['stallName'] as String,
            location: r['location'] as String,
            latitude: (r['latitude'] as num).toDouble(),
            longitude: (r['longitude'] as num).toDouble(),
            distanceInMeters: (r['distanceMeters'] as num).toDouble(),
            price: r['priceRange'] as String,
            openingHours: r['operatingHours'] as String,
            description: r['description'] as String,
            crowd: r['crowdLevel'] as String,
            rating: (r['rating'] as num).toDouble(),
            reviewCount: (r['reviewCount'] as num).toInt(),
            imageUrl: r['imageUrl'] as String,
            tags: (r['tags'] as List).cast<String>().toList(),
          ),
          waitMinutes: (r['estimatedWaitMinutes'] as num?)?.toInt(),
          reasons: (r['reasons'] as List).cast<String>().toList(),
        ),
    ];
  }

  Future<CrowdResult> submitCrowdReport(String stallId, String level, String note) async {
    final json = await _call('POST', '/api/crowd-reports',
        body: {'stallId': stallId, 'crowdLevel': level, 'note': note});
    return (
      crowd: json['crowdLevel'] as String,
      votes: (json['votes'] as num).toInt(),
      votesNeeded: (json['votesNeeded'] as num).toInt(),
    );
  }

  Future<Map<String, dynamic>> _call(String method, String path,
      {Map<String, dynamic>? body}) async {
    if (_baseUrl.isEmpty) {
      throw const ApiException(
          'API_BASE_URL not set. Run with --dart-define-from-file=env.json');
    }
    final token = await _idToken();
    if (token == null) throw const ApiException('Please login first');

    final request = http.Request(method, Uri.parse('$_baseUrl$path'))
      ..headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final int status;
    final Object? json;
    try {
      final res = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
      status = res.statusCode;
      json = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const ApiException('Cannot reach the Food Hunter server. Please try again.');
    }
    if (json is! Map<String, dynamic>) {
      throw const ApiException('The server sent an unexpected answer');
    }
    if (status >= 400) {
      final error = json['error'];
      final message = error is Map ? error['message'] : null;
      throw ApiException(message is String ? message : 'Server error ($status)', status);
    }
    return json;
  }
}
