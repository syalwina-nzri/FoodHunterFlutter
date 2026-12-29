/// A review written on Google Maps (from Places API (New) place details).
class GoogleReview {
  final String author;
  final String? authorPhotoUrl;
  final int rating;
  final String text;
  final String when; // e.g. "2 months ago"

  const GoogleReview({
    required this.author,
    this.authorPhotoUrl,
    required this.rating,
    required this.text,
    required this.when,
  });

  factory GoogleReview.fromJson(Map<String, dynamic> j) {
    final attr = j['authorAttribution'] as Map<String, dynamic>? ?? const {};
    final text = (j['text'] ?? j['originalText']) as Map<String, dynamic>?;
    return GoogleReview(
      author: (attr['displayName'] as String?) ?? 'Google user',
      authorPhotoUrl: attr['photoUri'] as String?,
      rating: ((j['rating'] as num?) ?? 0).round().clamp(0, 5),
      text: (text?['text'] as String?) ?? '',
      when: (j['relativePublishTimeDescription'] as String?) ?? '',
    );
  }

  String get initials {
    final p = author.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (p.isEmpty) return 'G';
    if (p.length == 1) return p.first[0].toUpperCase();
    return (p.first[0] + p.last[0]).toUpperCase();
  }
}
