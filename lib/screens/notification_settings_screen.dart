import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/notification_prefs.dart';
import '../services/push_service.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  final _values = <String, bool>{
    NotificationPrefs.crowd: false,
    NotificationPrefs.locations: false,
    NotificationPrefs.reviews: false,
  };

  @override
  void initState() {
    super.initState();
    () async {
      for (final k in _values.keys.toList()) {
        _values[k] = await NotificationPrefs.get(k);
      }
      if (mounted) setState(() {});
    }();
  }

  Widget _row(String key, String title, String sub, IconData icon, Color color) {
    return SwitchListTile(
      value: _values[key]!,
      activeThumbColor: AppColors.primary,
      secondary: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color, size: 20)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
      onChanged: (v) {
        setState(() => _values[key] = v);
        NotificationPrefs.set(key, v).then((_) => PushService.sync());
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.gray50,
      appBar: AppBar(title: const Text('Notification Settings')),
      body: ListView(children: [
        const SizedBox(height: 8),
        _row(NotificationPrefs.crowd, 'Crowd Alerts',
            'Get notified when crowd levels change', Icons.groups, AppColors.orangeGold),
        _row(NotificationPrefs.locations, 'New Locations',
            'Get notified when new stalls are added', Icons.add_location_alt, AppColors.primary),
        _row(NotificationPrefs.reviews, 'Review Notifications',
            'Get notified about new reviews', Icons.star, AppColors.star),
      ]),
    );
  }
}
