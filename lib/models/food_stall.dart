/// A food stall - either from Google Places or added by a user (Firestore).
class FoodStall {
  String id;
  String name;
  String location;
  double distanceInMeters;
  String price;
  double rating;
  int reviewCount;
  String crowd; // low | moderate | high
  String imageUrl;
  List<String> imageUrls;
  double latitude;
  double longitude;
  String openingHours;

  /// Hours for Monday..Sunday when known day by day; [openingHours] is today's.
  List<String>? weeklyHours;

  /// Guessed hours when none are listed. Display only; does not affect [isOpen].
  String? estimatedHours;
  String description;
  List<String> tags;
  String? addedBy;
  bool isUserAdded;

  /// True when the stall comes from Google Places (live API result, or a
  /// Firestore doc that only caches one: `isFromGoogleAPI`).
  bool isFromGoogle;

  /// Shown when no real price is known. Never invent a price range.
  static const unknownPrice = 'Price N/A';

  FoodStall({
    required this.id,
    required this.name,
    this.location = '',
    this.distanceInMeters = 0,
    this.price = unknownPrice,
    this.rating = 0,
    this.reviewCount = 0,
    this.crowd = 'low',
    this.imageUrl = '',
    List<String>? imageUrls,
    this.latitude = 0,
    this.longitude = 0,
    this.openingHours = 'Unknown',
    this.description = '',
    List<String>? tags,
    this.addedBy,
    this.isUserAdded = false,
    this.isFromGoogle = false,
  })  : tags = tags ?? [],
        imageUrls = imageUrls ?? (imageUrl.isEmpty ? [] : [imageUrl]);

  bool get hasCoordinates => latitude != 0 || longitude != 0;

  /// "250 m" or "1.2 km".
  String get distance => distanceInMeters < 1000
      ? '${distanceInMeters.toStringAsFixed(0)} m'
      : '${(distanceInMeters / 1000).toStringAsFixed(1)} km';

  bool get isOpen => isOpenAt(openingHours, DateTime.now());

  /// False when no usable opening hours exist (so UI shouldn't claim "Closed").
  bool get hasKnownHours {
    final h = openingHours.trim().toLowerCase();
    return h.isNotEmpty && h != 'unknown' && h != 'n/a';
  }

  /// Lowest price number in [price], used for "Affordable" filter / sorting.
  double get minPrice {
    final m = RegExp(r'(\d+(\.\d+)?)').firstMatch(price);
    return m == null ? double.maxFinite : double.parse(m.group(1)!);
  }

  // ---------------------------------------------------------------
  // Opening hours parsing (port of FoodStallItem.checkIsOpen)
  // ---------------------------------------------------------------
  static bool isOpenAt(String? hours, DateTime now) {
    if (hours == null) return false;
    final h = hours.trim();
    if (h.isEmpty || h.toLowerCase() == 'unknown' || h.toLowerCase() == 'n/a') {
      return false;
    }
    final lower = h.toLowerCase();
    if (lower.contains('24 hours') ||
        lower.contains('24hr') ||
        lower.contains('open 24') ||
        lower == '24/7') {
      return true;
    }
    if (lower.contains('closed')) return false;

    final cleaned = lower
        .replaceAll(RegExp(r'[\u202F\u2009\u00A0\u2005\u2006\u2007\u2008]'), ' ')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Google can return several ranges: "7:00 AM - 3:00 PM, 5:00 PM - 10:00 PM".
    final current = now.hour * 60 + now.minute;
    for (final range in cleaned.split(',')) {
      final parts = range.split('-');
      if (parts.length < 2) continue;
      // "5:00 - 10:00 pm": the start shares the end's am/pm.
      final meridiem = RegExp(r'[ap]m').firstMatch(parts[1])?[0];
      final start = meridiem == null || parts[0].contains(RegExp(r'[ap]m'))
          ? parts[0]
          : '${parts[0]} $meridiem';
      final open = _parseTime(start);
      final close = _parseTime(parts[1]);
      if (open == null || close == null) continue;
      final openM = open.$1 * 60 + open.$2;
      var closeM = close.$1 * 60 + close.$2;
      if (closeM < openM) closeM += 24 * 60; // spans midnight
      // Also check the small hours of a range that started the evening before.
      if ((current >= openM && current <= closeM) || current + 24 * 60 <= closeM) return true;
    }
    return false;
  }

  static (int, int)? _parseTime(String raw) {
    try {
      final t = raw.trim().toLowerCase();
      final isPm = t.contains('pm');
      final isAm = t.contains('am');
      final only = t.replaceAll('am', '').replaceAll('pm', '').trim();
      final p = only.split(':');
      var hour = int.parse(p[0].trim());
      final minute = p.length >= 2 ? int.parse(p[1].trim()) : 0;
      if (isPm && hour != 12) hour += 12;
      if (isAm && hour == 12) hour = 0;
      if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
      return (hour, minute);
    } catch (_) {
      return null;
    }
  }
}
