import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../providers/stalls_provider.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/push_service.dart';
import '../widgets/common.dart';
import '../widgets/photo_picker.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'my_locations_screen.dart';
import 'my_reports_screen.dart';
import 'my_reviews_screen.dart';
import 'notification_settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _db = FirestoreService.instance;
  User? get _user => FirebaseAuth.instance.currentUser;

  String _name = 'User';
  String _studentId = 'Loading...';
  String? _photoUrl;
  bool _uploading = false;
  ({int reviews, int reports, int locations}) _stats = (reviews: 0, reports: 0, locations: 0);

  @override
  void initState() {
    super.initState();
    _name = _user?.displayName ?? 'User';
    _load();
  }

  Future<void> _load() async {
    final u = _user;
    if (u == null) return;
    try {
      final d = await _db.getUserDoc(u.uid);
      if (mounted) {
        setState(() {
          _name = (d?['displayName'] as String?)?.isNotEmpty == true
              ? d!['displayName'] as String
              : (u.displayName ?? 'User');
          _studentId = (d?['studentId'] as String?)?.isNotEmpty == true
              ? d!['studentId'] as String
              : 'Not set';
          _photoUrl = (d?['profileImageUrl'] ?? d?['profilePhotoUrl']) as String?;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _studentId = 'Error loading');
    }
    try {
      final s = await _db.profileStats(u.uid);
      if (mounted) setState(() => _stats = s);
    } catch (_) {}
  }

  Future<void> _changePhoto() async {
    final u = _user;
    if (u == null) return showSnack(context, 'Please login first');
    final files = await pickPhotos(context);
    if (files.isEmpty || !mounted) return;
    setState(() => _uploading = true);
    showSnack(context, 'Uploading profile picture...');
    try {
      final url = await _db.uploadProfilePhoto(u.uid, files.first);
      if (mounted) setState(() => _photoUrl = url);
    } catch (e) {
      if (mounted) showSnack(context, 'Failed to upload: $e', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Camera button: with a photo set, offer to change or remove it.
  Future<void> _photoMenu() async {
    if (_photoUrl == null || _photoUrl!.isEmpty) return _changePhoto();
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Change photo'),
            onTap: () => Navigator.pop(ctx, 'change'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppColors.logoutRed),
            title: const Text('Remove photo'),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
        ]),
      ),
    );
    if (!mounted) return;
    if (choice == 'change') return _changePhoto();
    final u = _user;
    if (choice != 'remove' || u == null) return;
    try {
      await _db.removeProfilePhoto(u.uid);
      if (!mounted) return;
      setState(() => _photoUrl = '');
      showSnack(context, 'Profile picture removed');
    } catch (e) {
      if (mounted) showSnack(context, 'Failed to remove: $e', error: true);
    }
  }

  Future<void> _logout() async {
    await PushService.unsubscribeAll();
    await AuthService.instance.signOut();
    if (!mounted) return;
    context.read<StallsProvider>().clear();
    showSnack(context, 'Logged out');
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    _load(); // counts / name may have changed
  }

  String get _initials {
    final p = _name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (p.isEmpty) return 'U';
    if (p.length == 1) return p.first[0].toUpperCase();
    return (p.first[0] + p.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.profileBackground,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          Container(
            padding: EdgeInsets.fromLTRB(
                20, MediaQuery.of(context).padding.top + 16, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.primaryDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(children: [
              Row(children: [
                const Expanded(
                  child: Text('My Profile',
                      style: TextStyle(
                          color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  onPressed: () => _push(const EditProfileScreen()),
                  child: const Text('Edit', style: TextStyle(color: Colors.white)),
                ),
              ]),
              const SizedBox(height: 8),
              Stack(children: [
                CircleAvatar(
                  radius: 44,
                  backgroundColor: Colors.white24,
                  backgroundImage: (_photoUrl != null && _photoUrl!.isNotEmpty)
                      ? NetworkImage(_photoUrl!)
                      : null,
                  child: (_photoUrl == null || _photoUrl!.isEmpty)
                      ? Text(_initials,
                          style: const TextStyle(
                              fontSize: 28,
                              color: Colors.white,
                              fontWeight: FontWeight.bold))
                      : null,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    onTap: _uploading ? null : _photoMenu,
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: Colors.white,
                      child: _uploading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.photo_camera,
                              size: 16, color: AppColors.primary),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Text(_name,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              Text(_user?.email ?? 'No email',
                  style: const TextStyle(color: Color(0xB3FFFFFF))),
              const SizedBox(height: 2),
              Text('Student ID: $_studentId',
                  style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(children: [
              _stat('${_stats.reviews}', 'Reviews'),
              const SizedBox(width: 10),
              _stat('${_stats.reports}', 'Reports'),
              const SizedBox(width: 10),
              _stat('${_stats.locations}', 'Locations'),
            ]),
          ),
          const SizedBox(height: 16),
          _menu(Icons.star_outline, AppColors.star, 'My Reviews',
              () => _push(const MyReviewsScreen())),
          _menu(Icons.groups_outlined, AppColors.orangeGold, 'My Crowd Reports',
              () => _push(const MyReportsScreen())),
          _menu(Icons.place_outlined, AppColors.primary, 'Locations I Added',
              () => _push(const MyLocationsScreen())),
          _menu(Icons.notifications_outlined, AppColors.menuBlue, 'Notification Settings',
              () => _push(const NotificationSettingsScreen())),
          _menu(Icons.logout, AppColors.logoutRed, 'Logout', _logout, danger: true),
          const SizedBox(height: 16),
          const Center(
              child: Text('Food Hunter UiTM v1.0',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12))),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  Widget _stat(String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration:
              BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(value,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primary)),
            Text(label,
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ]),
        ),
      );

  Widget _menu(IconData icon, Color color, String title, VoidCallback onTap,
      {bool danger = false}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration:
          BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(icon, color: color, size: 20)),
        title: Text(title,
            style: TextStyle(
                fontWeight: FontWeight.w600,
                color: danger ? AppColors.logoutRed : AppColors.textPrimary)),
        trailing: danger ? null : const Icon(Icons.chevron_right),
      ),
    );
  }
}
