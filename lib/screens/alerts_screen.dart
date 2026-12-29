import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/app_notification.dart';
import '../services/firestore_service.dart';
import '../services/notification_prefs.dart';
import '../widgets/common.dart';

class AlertsScreen extends StatefulWidget {
  final bool active;
  const AlertsScreen({super.key, required this.active});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  static const _tabs = ['All', 'Crowd', 'Locations', 'Reviews'];

  final _byType = <NotificationType, List<AppNotification>>{
    NotificationType.crowd: [],
    NotificationType.location: [],
    NotificationType.review: [],
  };
  final _enabled = <NotificationType, bool>{
    NotificationType.crowd: false,
    NotificationType.location: false,
    NotificationType.review: false,
  };
  final _read = <String>{};
  final _subs = <StreamSubscription>[];
  String _tab = 'All';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    final db = FirestoreService.instance;
    void listen(NotificationType t, Stream<List<AppNotification>> s) {
      _subs.add(s.listen((list) {
        if (!mounted) return;
        setState(() {
          for (final n in list) {
            n.isRead = _read.contains('${t.name}:${n.id}');
          }
          _byType[t] = list;
          _loaded = true;
        });
      }, onError: (_) {
        if (mounted) setState(() => _loaded = true);
      }));
    }

    listen(NotificationType.crowd, db.crowdNotifications());
    listen(NotificationType.review, db.reviewNotifications());
    listen(NotificationType.location, db.locationNotifications());
  }

  @override
  void didUpdateWidget(covariant AlertsScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _loadPrefs(); // settings may have changed
  }

  Future<void> _loadPrefs() async {
    final c = await NotificationPrefs.get(NotificationPrefs.crowd);
    final l = await NotificationPrefs.get(NotificationPrefs.locations);
    final r = await NotificationPrefs.get(NotificationPrefs.reviews);
    if (!mounted) return;
    setState(() {
      _enabled[NotificationType.crowd] = c;
      _enabled[NotificationType.location] = l;
      _enabled[NotificationType.review] = r;
    });
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  List<AppNotification> get _visible {
    final all = <AppNotification>[
      for (final t in NotificationType.values)
        if (_enabled[t] == true) ..._byType[t]!,
    ];
    all.sort((a, b) => (b.timestamp ?? DateTime(0)).compareTo(a.timestamp ?? DateTime(0)));
    return switch (_tab) {
      'Crowd' => all.where((n) => n.type == NotificationType.crowd).toList(),
      'Locations' => all.where((n) => n.type == NotificationType.location).toList(),
      'Reviews' => all.where((n) => n.type == NotificationType.review).toList(),
      _ => all,
    };
  }

  void _markAllRead() {
    setState(() {
      for (final t in NotificationType.values) {
        for (final n in _byType[t]!) {
          n.isRead = true;
          _read.add('${t.name}:${n.id}');
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _visible;
    final unread = items.where((n) => !n.isRead).length;
    final anyEnabled = _enabled.values.any((v) => v);

    return Scaffold(
      backgroundColor: AppColors.gray50,
      body: Column(children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
              20, MediaQuery.of(context).padding.top + 16, 20, 16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primary, AppColors.primaryDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Alerts',
                    style: TextStyle(
                        color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(
                  !_loaded
                      ? 'Loading notifications...'
                      : items.isEmpty
                          ? 'No notifications'
                          : unread == 0
                              ? 'All caught up'
                              : '$unread new',
                  style: const TextStyle(color: Color(0xB3FFFFFF)),
                ),
              ]),
            ),
            if (unread > 0)
              TextButton(
                  onPressed: _markAllRead,
                  child: const Text('Mark all read', style: TextStyle(color: Colors.white))),
          ]),
        ),
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: _tabs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => FilterPill(
                label: _tabs[i],
                selected: _tab == _tabs[i],
                onTap: () => setState(() => _tab = _tabs[i])),
          ),
        ),
        Expanded(
          child: !_loaded
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? EmptyState(
                      emoji: '🔔',
                      message: anyEnabled
                          ? 'No notifications yet'
                          : 'No notifications.\nTurn alert types on in Profile → Notification Settings.')
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) => _tile(items[i]),
                    ),
        ),
      ]),
    );
  }

  Widget _tile(AppNotification n) {
    final (icon, color) = switch (n.type) {
      NotificationType.crowd => (Icons.groups, AppColors.orangeGold),
      NotificationType.location => (Icons.add_location_alt, AppColors.primary),
      NotificationType.review => (Icons.star, AppColors.star),
    };
    return InkWell(
      onTap: () => setState(() {
        n.isRead = true;
        _read.add('${n.type.name}:${n.id}');
      }),
      child: Container(
        color: n.isRead ? Colors.white : AppColors.notificationUnread,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.title,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: n.isRead ? FontWeight.normal : FontWeight.w600)),
              const SizedBox(height: 2),
              Text(timeAgo(n.timestamp),
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          if (!n.isRead)
            Container(
                width: 8,
                height: 8,
                decoration:
                    const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
        ]),
      ),
    );
  }
}
