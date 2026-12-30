import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/geo.dart';
import '../models/food_stall.dart';
import '../models/google_review.dart';

/// Google **Places API (New)** client.
/// Key is injected at build time:  flutter run --dart-define-from-file=env.json
///
/// One Nearby/Text Search call returns everything the cards need - rating,
/// review count, price level, photo and weekly opening hours - so there is no
/// per-place "details" request. Written reviews are fetched lazily for one place
/// via [fetchReviews] when its detail screen opens.
///
/// Only *real, operating* food businesses around the user are kept: several
/// searches are merged, de-duplicated and filtered by place type, business status
/// and distance.
class PlacesService {
  PlacesService({http.Client? client, String? apiKey})
      : _client = client ?? http.Client(),
        _apiKey = apiKey ?? const String.fromEnvironment('PLACES_API_KEY');

  final http.Client _client;
  final String _apiKey;
  static const _base = 'https://places.googleapis.com/v1';

  static const _searchFields = 'places.id,places.displayName,places.formattedAddress,'
      'places.shortFormattedAddress,places.location,places.rating,places.userRatingCount,'
      'places.priceLevel,places.priceRange,places.photos,places.regularOpeningHours,places.businessStatus,'
      'places.types';

  /// Google place ids look like this; Firestore auto-ids and `osm_…` ids do not.
  static bool isGooglePlaceId(String id) => id.startsWith('ChIJ');

  static const _foodTypes = {
    'restaurant', 'cafe', 'coffee_shop', 'meal_takeaway', 'meal_delivery', 'bakery',
    'food_court', 'ice_cream_shop', 'tea_house', 'fast_food_restaurant', 'sandwich_shop',
    'dessert_shop', 'juice_shop', 'bar_and_grill', 'diner', 'brunch_restaurant',
    'breakfast_restaurant', 'hawker_stall', 'food_stand',
  };

  static const _notFoodTypes = {
    'lodging', 'hotel', 'gas_station', 'supermarket', 'grocery_store', 'convenience_store',
    'shopping_mall', 'department_store', 'store', 'school', 'university', 'hospital',
    'pharmacy', 'bank', 'atm', 'parking', 'real_estate_agency', 'lawyer', 'gym',
    'doctor', 'dentist',
  };

  /// Nearby Search (New) returns max 20 per call, so several type groups are used.
  static const _typeGroups = <List<String>>[
    ['restaurant'],
    ['cafe', 'coffee_shop', 'bakery'],
    ['meal_takeaway', 'fast_food_restaurant', 'food_court'],
  ];

  static const _keywordQuery = 'gerai makan food stall hawker warung food court';

  /// Google first, whichever API generation the key's project has enabled:
  /// Places API (New), then the legacy Places API (what the original Android app
  /// used). Throws only if both fail.
  Future<List<FoodStall>> searchNearby(double lat, double lng, {int radius = 2000}) async {
    if (_apiKey.isEmpty) {
      throw Exception('PLACES_API_KEY not set. Run with --dart-define-from-file=env.json');
    }
    Object? newErr;
    try {
      return await _searchNew(lat, lng, radius);
    } catch (e) {
      newErr = e;
    }
    Object? legacyErr;
    try {
      return await _searchLegacy(lat, lng, radius);
    } catch (e) {
      legacyErr = e;
    }
    // Prefer the message that explains the real problem (billing) over generic ones.
    final msgs = [newErr, legacyErr].map((e) => e.toString()).toList();
    throw Exception(msgs.firstWhere((m) => m.toLowerCase().contains('billing'),
        orElse: () => msgs.first));
  }

  Future<List<FoodStall>> _searchNew(double lat, double lng, int radius) async {

    final circle = {
      'center': {'latitude': lat, 'longitude': lng},
      'radius': radius.toDouble(),
    };
    final calls = <Future<({List<Map<String, dynamic>> places, String? error})>>[
      for (final types in _typeGroups)
        _post('places:searchNearby', {
          'includedTypes': types,
          'maxResultCount': 20,
          'rankPreference': 'DISTANCE',
          'locationRestriction': {'circle': circle},
        }),
      _post('places:searchText', {
        'textQuery': _keywordQuery,
        'pageSize': 20,
        'locationBias': {'circle': circle},
      }),
    ];
    final results = await Future.wait(calls);

    // Surface an API error only if every query failed (e.g. key / billing / API disabled).
    final errors = results.where((r) => r.error != null).toList();
    if (errors.length == results.length) throw Exception(errors.first.error);

    final byId = <String, FoodStall>{};
    for (final r in results) {
      for (final raw in r.places) {
        if (!_isRealFoodPlace(raw)) continue;
        final stall = _parse(raw, lat, lng);
        if (stall == null) continue;
        if (stall.distanceInMeters > radius * 1.25) continue; // keyword-search noise
        byId.putIfAbsent(stall.id, () => stall);
      }
    }
    return byId.values.toList()
      ..sort((a, b) => a.distanceInMeters.compareTo(b.distanceInMeters));
  }


  // ------------------------------------------------------------------
  // Legacy Places API (nearbysearch + details) - same calls as the original app
  // ------------------------------------------------------------------
  static const _legacyBase = 'https://maps.googleapis.com/maps/api/place';
  static const _legacyQueries = <Map<String, String>>[
    {'type': 'restaurant'},
    {'type': 'cafe'},
    {'type': 'meal_takeaway'},
    {'keyword': 'gerai makan food stall hawker warung food court'},
  ];
  static const _maxDetails = 40;

  Future<List<FoodStall>> _searchLegacy(double lat, double lng, int radius) async {
    final results = await Future.wait([
      for (final q in _legacyQueries) _legacyNearby(lat, lng, radius, q),
    ]);
    final errors = results.where((r) => r.error != null).toList();
    if (errors.length == results.length) throw Exception(errors.first.error);

    final byId = <String, FoodStall>{};
    for (final r in results) {
      for (final raw in r.places) {
        final normalised = _legacyToNew(raw);
        if (!_isRealFoodPlace(normalised)) continue;
        final stall = _parse(normalised, lat, lng);
        if (stall == null || stall.distanceInMeters > radius * 1.25) continue;
        byId.putIfAbsent(stall.id, () => stall);
      }
    }
    final stalls = byId.values.toList()
      ..sort((a, b) => a.distanceInMeters.compareTo(b.distanceInMeters));

    // Legacy search has no opening hours: one Details call per place (nearest first).
    await Future.wait(stalls.take(_maxDetails).map((s) async {
      s.openingHours = await _legacyHours(s.id);
    }));
    return stalls;
  }

  Future<({List<Map<String, dynamic>> places, String? error})> _legacyNearby(
      double lat, double lng, int radius, Map<String, String> q) async {
    try {
      final uri = Uri.parse('$_legacyBase/nearbysearch/json').replace(queryParameters: {
        'location': '$lat,$lng',
        'radius': '$radius',
        ...q,
        'key': _apiKey,
      });
      final res = await _client.get(uri).timeout(const Duration(seconds: 15));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final status = json['status'] as String?;
      if (status == 'ZERO_RESULTS') return (places: <Map<String, dynamic>>[], error: null);
      if (status != 'OK') {
        return (
          places: <Map<String, dynamic>>[],
          error: 'API Error: ${json['error_message'] ?? json['error']?['message'] ?? status}',
        );
      }
      return (places: (json['results'] as List).cast<Map<String, dynamic>>(), error: null);
    } catch (e) {
      return (places: <Map<String, dynamic>>[], error: 'Network error: $e');
    }
  }

  /// Legacy result -> the same shape Places API (New) returns, so one parser serves both.
  Map<String, dynamic> _legacyToNew(Map<String, dynamic> p) {
    final loc = p['geometry']?['location'];
    final photos = p['photos'] as List?;
    final level = (p['price_level'] as num?)?.toInt();
    return {
      'id': p['place_id'],
      'displayName': {'text': p['name']},
      'types': p['types'] ?? const [],
      'shortFormattedAddress': p['vicinity'] ?? p['formatted_address'],
      'businessStatus': p['business_status'],
      if (loc != null) 'location': {'latitude': loc['lat'], 'longitude': loc['lng']},
      'rating': p['rating'],
      'userRatingCount': p['user_ratings_total'],
      'priceLevel': switch (level) {
        0 => 'PRICE_LEVEL_FREE',
        1 => 'PRICE_LEVEL_INEXPENSIVE',
        2 => 'PRICE_LEVEL_MODERATE',
        3 => 'PRICE_LEVEL_EXPENSIVE',
        4 => 'PRICE_LEVEL_VERY_EXPENSIVE',
        _ => null,
      },
      if (photos != null && photos.isNotEmpty)
        'photos': [
          {'legacyReference': photos.first['photo_reference']}
        ],
    };
  }

  Future<String> _legacyHours(String placeId) async {
    try {
      final uri = Uri.parse('$_legacyBase/details/json').replace(queryParameters: {
        'place_id': placeId,
        'fields': 'opening_hours',
        'key': _apiKey,
      });
      final res = await _client.get(uri).timeout(const Duration(seconds: 10));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (json['status'] != 'OK') return 'Unknown';
      return todayHours(
          (json['result']?['opening_hours']?['weekday_text'] as List?)?.cast<String>());
    } catch (_) {
      return 'Unknown';
    }
  }

  Future<List<GoogleReview>> _legacyReviews(String placeId) async {
    try {
      final uri = Uri.parse('$_legacyBase/details/json').replace(queryParameters: {
        'place_id': placeId,
        'fields': 'reviews',
        'key': _apiKey,
      });
      final res = await _client.get(uri).timeout(const Duration(seconds: 12));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (json['status'] != 'OK') return const [];
      return ((json['result']?['reviews'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map((r) => GoogleReview(
                author: (r['author_name'] as String?) ?? 'Google user',
                authorPhotoUrl: r['profile_photo_url'] as String?,
                rating: ((r['rating'] as num?) ?? 0).round().clamp(0, 5),
                text: (r['text'] as String?) ?? '',
                when: (r['relative_time_description'] as String?) ?? '',
              ))
          .where((r) => r.text.trim().isNotEmpty || r.rating > 0)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Google reviews (up to 5 most relevant) for one place. Empty list on failure.
  Future<List<GoogleReview>> fetchReviews(String placeId) async {
    if (_apiKey.isEmpty || !isGooglePlaceId(placeId)) return const [];
    try {
      final res = await _client.get(
        Uri.parse('$_base/places/$placeId'),
        headers: {'X-Goog-Api-Key': _apiKey, 'X-Goog-FieldMask': 'reviews'},
      ).timeout(const Duration(seconds: 12));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (json['error'] != null) return await _legacyReviews(placeId);
      return ((json['reviews'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(GoogleReview.fromJson)
          .where((r) => r.text.trim().isNotEmpty || r.rating > 0)
          .toList();
    } catch (_) {
      return _legacyReviews(placeId);
    }
  }

  Future<({List<Map<String, dynamic>> places, String? error})> _post(
      String path, Map<String, dynamic> body) async {
    try {
      final res = await _client
          .post(
            Uri.parse('$_base/$path'),
            headers: {
              'Content-Type': 'application/json',
              'X-Goog-Api-Key': _apiKey,
              'X-Goog-FieldMask': _searchFields,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final err = json['error'] as Map<String, dynamic>?;
      if (err != null) {
        return (
          places: <Map<String, dynamic>>[],
          error: 'API Error: ${err['message'] ?? err['status']}',
        );
      }
      return (
        places: ((json['places'] as List?) ?? const []).cast<Map<String, dynamic>>(),
        error: null,
      );
    } catch (e) {
      return (places: <Map<String, dynamic>>[], error: 'Network error: $e');
    }
  }

  bool _isRealFoodPlace(Map<String, dynamic> p) {
    final status = p['businessStatus'] as String?;
    if (status != null && status != 'OPERATIONAL') return false;
    if (p['id'] == null || (p['displayName']?['text'] as String?)?.trim().isEmpty != false) {
      return false;
    }
    final types = ((p['types'] as List?) ?? const []).cast<String>().toSet();
    final isFood = types.intersection(_foodTypes).isNotEmpty ||
        types.any((t) => t.endsWith('_restaurant'));
    if (isFood) return true;
    return types.contains('food') && types.intersection(_notFoodTypes).isEmpty;
  }

  FoodStall? _parse(Map<String, dynamic> p, double userLat, double userLng) {
    try {
      final loc = p['location'] as Map<String, dynamic>?;
      if (loc == null) return null;
      final plat = (loc['latitude'] as num).toDouble();
      final plng = (loc['longitude'] as num).toDouble();

      String image = '';
      final photos = p['photos'] as List?;
      if (photos != null && photos.isNotEmpty) {
        final name = photos.first['name'] as String?;
        final legacyRef = photos.first['legacyReference'] as String?;
        if (name != null && name.isNotEmpty) {
          image = '$_base/$name/media?maxWidthPx=600&key=$_apiKey';
        } else if (legacyRef != null && legacyRef.isNotEmpty) {
          image = '$_legacyBase/photo?maxwidth=600&photoreference=$legacyRef&key=$_apiKey';
        }
      }

      final types = ((p['types'] as List?) ?? const []).cast<String>();
      return FoodStall(
        id: p['id'] as String,
        name: (p['displayName']['text'] as String).trim(),
        location: (p['shortFormattedAddress'] ?? p['formattedAddress'] ?? 'Near you') as String,
        latitude: plat,
        longitude: plng,
        distanceInMeters: distanceMeters(userLat, userLng, plat, plng),
        // 0 shows as "No reviews" in the UI; never invent a rating.
        rating: (p['rating'] as num?)?.toDouble() ?? 0,
        reviewCount: (p['userRatingCount'] as num?)?.toInt() ?? 0,
        crowd: 'low',
        price: _rangeString(p['priceRange']) ?? _priceString(p['priceLevel'] as String?),
        imageUrl: image,
        openingHours: todayHours(
            ((p['regularOpeningHours']?['weekdayDescriptions']) as List?)?.cast<String>()),
        tags: _tagsFor(types),
        isFromGoogle: true,
      );
    } catch (_) {
      return null;
    }
  }

  /// "Monday: 8:00 AM – 10:00 PM" lines -> today's hours, or 'Unknown'.
  static String todayHours(List<String>? weekday, {DateTime? now}) {
    if (weekday == null || weekday.isEmpty) return 'Unknown';
    final today = _dayName((now ?? DateTime.now()).weekday);
    final line = weekday.firstWhere((l) => l.startsWith(today), orElse: () => weekday.first);
    final idx = line.indexOf(':');
    return idx == -1 ? 'Unknown' : line.substring(idx + 1).trim();
  }

  static List<String> _tagsFor(List<String> types) => [
        'Food',
        if (types.contains('cafe') || types.contains('coffee_shop')) 'Cafe',
        if (types.contains('meal_takeaway')) 'Takeaway',
        if (types.contains('bakery')) 'Bakery',
        if (types.contains('fast_food_restaurant')) 'Fast Food',
      ];

  static String _dayName(int weekday) => const [
        'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
      ][weekday - 1];

  /// Google's own price range, e.g. "RM 1-20"; null when it gives none.
  static String? _rangeString(Object? range) {
    if (range is! Map) return null;
    final start = range['startPrice'], end = range['endPrice'];
    if (start is! Map || start['currencyCode'] != 'MYR') return null;
    final from = '${start['units'] ?? 0}';
    return end is Map ? 'RM $from-${end['units']}' : 'RM $from+';
  }

  static String _priceString(String? level) => switch (level) {
        'PRICE_LEVEL_FREE' => 'Free',
        'PRICE_LEVEL_INEXPENSIVE' => 'RM 1-10',
        'PRICE_LEVEL_MODERATE' => 'RM 10-30',
        'PRICE_LEVEL_EXPENSIVE' => 'RM 30-50',
        'PRICE_LEVEL_VERY_EXPENSIVE' => 'RM 50+',
        _ => FoodStall.unknownPrice,
      };
}
