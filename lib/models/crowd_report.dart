import 'package:cloud_firestore/cloud_firestore.dart';

class CrowdReport {
  final String id;
  final String stallId;
  final String stallName;
  final String userId;
  final String userName;
  final String crowdLevel;
  final String note;
  final DateTime? timestamp;

  const CrowdReport({
    required this.id,
    required this.stallId,
    required this.stallName,
    required this.userId,
    required this.userName,
    required this.crowdLevel,
    required this.note,
    this.timestamp,
  });

  factory CrowdReport.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return CrowdReport(
      id: doc.id,
      stallId: d['stallId'] as String? ?? '',
      stallName: d['stallName'] as String? ?? '',
      userId: d['userId'] as String? ?? '',
      userName: d['userName'] as String? ?? '',
      crowdLevel: d['crowdLevel'] as String? ?? 'low',
      note: d['note'] as String? ?? '',
      timestamp: (d['timestamp'] as Timestamp?)?.toDate(),
    );
  }
}
