import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';
import '../providers/stalls_provider.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';
import 'edit_stall_screen.dart';

class MyLocationsScreen extends StatelessWidget {
  const MyLocationsScreen({super.key});

  Future<void> _delete(BuildContext context, FoodStall s) async {
    final provider = context.read<StallsProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete location'),
        content: Text('Delete "${s.name}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: AppColors.logoutRed))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await FirestoreService.instance.deleteStall(s.id);
      await provider.refresh();
    } catch (e) {
      if (context.mounted) showSnack(context, 'Failed to delete: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return Scaffold(
      backgroundColor: AppColors.gray50,
      appBar: AppBar(title: const Text('Locations I Added')),
      body: uid == null
          ? const EmptyState(emoji: '🔒', message: 'Please login first')
          : StreamBuilder(
              stream: FirestoreService.instance.myStalls(uid),
              builder: (context, snap) {
                if (snap.hasError) {
                  return const EmptyState(emoji: '⚠️', message: 'Failed to load locations');
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data!;
                if (list.isEmpty) {
                  return const EmptyState(
                      emoji: '📍', message: "You haven't added any locations yet");
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final s = list[i];
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape:
                          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          StallImage(
                              url: s.imageUrl,
                              width: 64,
                              height: 64,
                              radius: BorderRadius.circular(10)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700, fontSize: 15)),
                                  Text(s.location,
                                      style: const TextStyle(
                                          fontSize: 12, color: AppColors.textSecondary)),
                                  const SizedBox(height: 4),
                                  Text('${s.price} · ${s.openingHours}',
                                      style: const TextStyle(fontSize: 12)),
                                ]),
                          ),
                          Column(children: [
                            IconButton(
                              tooltip: 'Edit',
                              icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
                              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) => EditStallScreen(stall: s))),
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline, color: AppColors.logoutRed),
                              onPressed: () => _delete(context, s),
                            ),
                          ]),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
