enum NotificationType { crowd, location, review }

class AppNotification {
  final String id;
  final String title;
  final NotificationType type;
  final DateTime? timestamp;
  bool isRead;

  AppNotification({
    required this.id,
    required this.title,
    required this.type,
    this.timestamp,
    this.isRead = false,
  });
}
