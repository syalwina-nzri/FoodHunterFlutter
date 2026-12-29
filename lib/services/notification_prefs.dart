import 'package:shared_preferences/shared_preferences.dart';

/// Same keys as the Android SharedPreferences("NotificationSettings").
class NotificationPrefs {
  static const crowd = 'crowd_alerts';
  static const locations = 'new_locations';
  static const reviews = 'review_notifications';

  static Future<bool> get(String key) async =>
      (await SharedPreferences.getInstance()).getBool(key) ?? false;

  static Future<void> set(String key, bool value) async =>
      (await SharedPreferences.getInstance()).setBool(key, value);
}
