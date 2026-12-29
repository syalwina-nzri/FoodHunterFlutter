import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'notification_prefs.dart';

/// Lets the foreground handler show a message on whatever screen is open.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Push notifications (Firebase Cloud Messaging). Each alert type in
/// Notification Settings is a topic; tool/push_sender.dart publishes to them.
class PushService {
  static const _topics = [
    NotificationPrefs.crowd,
    NotificationPrefs.locations,
    NotificationPrefs.reviews,
  ];

  /// While the app is open Android shows nothing by itself, so show a banner.
  static void listen() {
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n == null) return;
      messengerKey.currentState?.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        content: Text('${n.title ?? ''}\n${n.body ?? ''}'),
      ));
    });
  }

  /// Subscribes to the alert types the user switched on.
  static Future<void> sync() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      for (final topic in _topics) {
        await NotificationPrefs.get(topic)
            ? await messaging.subscribeToTopic(topic)
            : await messaging.unsubscribeFromTopic(topic);
      }
    } catch (e) {
      debugPrint('Push setup failed: $e'); // offline etc.; retried next start
    }
  }

  static Future<void> unsubscribeAll() async {
    try {
      for (final topic in _topics) {
        await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
      }
    } catch (_) {}
  }
}
