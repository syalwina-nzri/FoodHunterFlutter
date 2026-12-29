import '../models/food_stall.dart';

/// Name without case, punctuation, "restoran/restaurant" or area suffixes, so
/// "RESTAURANT HAJI QASIM BISTRO" and "Restoran Haji Qasim Bistro" match.
String nameKey(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'\(.*?\)|\b(restoran|restaurant|shah alam|se[ky]+sy?en \d+)\b'), '')
    .replaceAll(RegExp(r'[\s\p{P}\p{S}]+', unicode: true), '');

/// Keeps the first stall of each name (pass the list nearest-first).
List<FoodStall> uniqueByName(List<FoodStall> stalls) {
  final seen = <String>{};
  return [
    for (final s in stalls)
      // Stalls people added themselves are always listed.
      if (seen.add(nameKey(s.name)) || s.isUserAdded || nameKey(s.name).isEmpty) s
  ];
}
