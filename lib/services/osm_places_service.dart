import 'dart:convert';

import '../core/geo.dart';
import 'package:http/http.dart' as http;

import '../models/food_stall.dart';

/// Free fallback (no key, no billing) used when Google Places is unavailable.
/// Queries real, mapped food businesses from OpenStreetMap via Overpass.
/// OSM has no ratings or photos, so those stay empty ("No reviews") until the
/// community reviews a place in the app or Google Places is available again.
class OsmPlacesService {
  OsmPlacesService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _endpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  /// Overpass rejects anonymous/default user agents (HTTP 406/429).
  static const _headers = {
    'User-Agent': 'FoodHunterUiTM/1.0 (Flutter student food-discovery app)',
    'Accept': '*/*',
  };

  static const _amenities = 'restaurant|cafe|fast_food|food_court|ice_cream|biergarten';

  /// Id prefix so OSM ids never collide with Google place_ids in Firestore.
  static const idPrefix = 'osm_';

  Future<List<FoodStall>> searchNearby(double lat, double lng,
      {int radius = 2000, int limit = 80}) async {
    final query = '[out:json][timeout:25];('
        'nwr["amenity"~"^($_amenities)\$"]["name"](around:$radius,$lat,$lng);'
        ');out center tags $limit;';

    Object? lastError;
    for (final url in _endpoints) {
      try {
        final res = await _client
            .post(Uri.parse(url), headers: _headers, body: {'data': query})
            .timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) {
          lastError = 'HTTP ${res.statusCode}';
          continue;
        }
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final stalls = (json['elements'] as List)
            .map((e) => _parse(e as Map<String, dynamic>, lat, lng))
            .whereType<FoodStall>()
            .where((s) => s.distanceInMeters <= radius * 1.25)
            .toList()
          ..sort((a, b) => a.distanceInMeters.compareTo(b.distanceInMeters));
        return stalls;
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('OpenStreetMap lookup failed: $lastError');
  }

  FoodStall? _parse(Map<String, dynamic> e, double userLat, double userLng) {
    try {
      final tags = (e['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
      final name = (tags['name'] as String?)?.trim();
      if (name == null || name.isEmpty) return null;
      // Skip places OSM marks as closed/abandoned.
      if (tags.containsKey('disused:amenity') || tags['opening_hours'] == 'off') return null;

      final c = e['center'] as Map?;
      final plat = ((e['lat'] ?? c?['lat']) as num?)?.toDouble();
      final plng = ((e['lon'] ?? c?['lon']) as num?)?.toDouble();
      if (plat == null || plng == null) return null;

      final street = [tags['addr:housenumber'], tags['addr:street']]
          .whereType<String>()
          .join(' ')
          .trim();
      final city = tags['addr:city'] as String?;
      final location = [if (street.isNotEmpty) street, ?city].join(', ');

      return FoodStall(
        id: '$idPrefix${e['type']}_${e['id']}',
        name: name,
        location: location.isEmpty ? 'Near you' : location,
        latitude: plat,
        longitude: plng,
        distanceInMeters: distanceMeters(userLat, userLng, plat, plng),
        rating: 0,
        reviewCount: 0,
        crowd: 'low',
        price: FoodStall.unknownPrice,
        openingHours: simplifyHours(tags['opening_hours'] as String?),
        tags: _tagsFor(tags),
        isFromGoogle: true, // "external place cached in Firestore" – see StallsProvider
      );
    } catch (_) {
      return null;
    }
  }

  /// Converts OSM `opening_hours` ("Mo-Su 08:00-22:00", "24/7") into the
  /// "08:00 - 22:00" form [FoodStall.isOpenAt] understands. Anything more
  /// complex becomes 'Unknown' rather than a wrong open/closed state.
  static String simplifyHours(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Unknown';
    final h = raw.trim();
    if (h == '24/7') return 'Open 24 hours';
    final m = RegExp(r'^(?:[A-Za-z, \-]+ )?(\d{1,2}:\d{2})\s*-\s*(\d{1,2}:\d{2})$').firstMatch(h);
    return m == null ? 'Unknown' : '${m.group(1)} - ${m.group(2)}';
  }

  static List<String> _tagsFor(Map<String, dynamic> t) {
    final amenity = t['amenity'];
    return [
      'Food',
      if (amenity == 'cafe') 'Cafe',
      if (amenity == 'fast_food') 'Fast Food',
      if (t['diet:halal'] == 'yes') 'Halal',
      if (t['takeaway'] == 'yes' || t['takeaway'] == 'only') 'Takeaway',
    ];
  }
}
