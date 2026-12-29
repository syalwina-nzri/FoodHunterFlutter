import 'dart:convert';

/// A location the user picked as the centre of the food search
/// (instead of their live GPS position).
class PlaceChoice {
  final String label;
  final double lat;
  final double lng;

  const PlaceChoice({required this.label, required this.lat, required this.lng});

  /// Built-in shortcut for the campus.
  static const uitm = PlaceChoice(label: 'UiTM Shah Alam', lat: 3.0687, lng: 101.4996);

  Map<String, dynamic> toJson() => {'label': label, 'lat': lat, 'lng': lng};

  factory PlaceChoice.fromJson(Map<String, dynamic> j) => PlaceChoice(
        label: j['label'] as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
      );

  String encode() => jsonEncode(toJson());
  static PlaceChoice? decode(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      return PlaceChoice.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Same spot (within ~50 m) - used to avoid duplicate "recent" entries.
  bool isSameSpot(PlaceChoice o) =>
      (lat - o.lat).abs() < 0.0005 && (lng - o.lng).abs() < 0.0005;
}
