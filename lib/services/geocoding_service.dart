import 'package:geocoding/geocoding.dart' as gc;

import '../models/place_choice.dart';

/// Place names <-> coordinates using the phone's built-in geocoder
/// (no API key, no billing). Every call fails soft.
class GeocodingService {
  GeocodingService._();
  static final instance = GeocodingService._();

  final _geo = gc.Geocoding();

  /// "Seksyen 7, Shah Alam" for a coordinate, or null if unavailable.
  Future<String?> labelFor(double lat, double lng) async {
    try {
      final list = await _geo
          .placemarkFromCoordinates(lat, lng)
          .timeout(const Duration(seconds: 6));
      if (list.isEmpty) return null;
      return formatPlacemark(list.first);
    } catch (_) {
      return null;
    }
  }

  /// Text search ("Seksyen 7", "KLCC", "Bukit Jelutong") -> up to 5 named places.
  /// Malaysia is tried first because this is a UiTM app.
  Future<List<PlaceChoice>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    try {
      var locs = await _geo.locationFromAddress('$q, Malaysia').timeout(const Duration(seconds: 8));
      if (locs.isEmpty) {
        locs = await _geo.locationFromAddress(q).timeout(const Duration(seconds: 8));
      }
      final out = <PlaceChoice>[];
      for (final l in locs.take(5)) {
        final label = await labelFor(l.latitude, l.longitude) ?? q;
        final c = PlaceChoice(label: label, lat: l.latitude, lng: l.longitude);
        if (!out.any(c.isSameSpot)) out.add(c);
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static String? formatPlacemark(gc.Placemark p) {
    String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    final area = clean(p.subLocality) ?? clean(p.street) ?? clean(p.name);
    final city = clean(p.locality) ?? clean(p.subAdministrativeArea) ?? clean(p.administrativeArea);
    final parts = <String>[
      ?area,
      if (city != null && city != area) city,
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }
}
