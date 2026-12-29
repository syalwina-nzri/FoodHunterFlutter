import 'package:cloud_firestore/cloud_firestore.dart';

class Review {
  final String id;
  final String stallId;
  final String stallName;
  final String userId;
  final String userName;
  final int rating;
  final String comment;
  final String? photoUrl;
  final DateTime? timestamp;

  const Review({
    required this.id,
    required this.stallId,
    required this.stallName,
    required this.userId,
    required this.userName,
    required this.rating,
    required this.comment,
    this.photoUrl,
    this.timestamp,
  });

  String get initials {
    final parts = userName.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  factory Review.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Review(
      id: doc.id,
      stallId: d['stallId'] as String? ?? '',
      stallName: (d['stallName'] as String?) ?? 'a stall',
      userId: d['userId'] as String? ?? '',
      userName: (d['userName'] as String?)?.isNotEmpty == true ? d['userName'] as String : 'User',
      rating: (d['rating'] as num?)?.toInt() ?? 0,
      comment: d['comment'] as String? ?? '',
      photoUrl: d['photoUrl'] as String?,
      timestamp: (d['timestamp'] as Timestamp?)?.toDate(),
    );
  }
}
