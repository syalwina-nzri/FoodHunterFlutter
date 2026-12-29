import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/review.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';
import 'stall_detail_screen.dart' show ReviewTile;

class MyReviewsScreen extends StatefulWidget {
  const MyReviewsScreen({super.key});

  @override
  State<MyReviewsScreen> createState() => _MyReviewsScreenState();
}

class _MyReviewsScreenState extends State<MyReviewsScreen> {
  List<Review> _reviews = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) {
      setState(() => _loading = false);
      return showSnack(context, 'Please login first');
    }
    try {
      final list = await FirestoreService.instance.myReviews(u.uid);
      if (mounted) setState(() => _reviews = list);
    } catch (_) {
      if (mounted) showSnack(context, 'Failed to load reviews', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(Review r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Review'),
        content: const Text('Are you sure you want to delete this review?'),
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
      await FirestoreService.instance.deleteReview(r);
      if (!mounted) return;
      setState(() => _reviews.removeWhere((x) => x.id == r.id));
      showSnack(context, 'Review deleted');
    } catch (e) {
      if (mounted) showSnack(context, 'Failed to delete review: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.gray50,
      appBar: AppBar(title: const Text('My Reviews')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _reviews.isEmpty
              ? const EmptyState(emoji: '⭐', message: "You haven't written any reviews yet")
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _reviews.length,
                    itemBuilder: (_, i) => ReviewTile(
                      review: _reviews[i],
                      showStallName: true,
                      onDelete: () => _delete(_reviews[i]),
                    ),
                  ),
                ),
    );
  }
}
