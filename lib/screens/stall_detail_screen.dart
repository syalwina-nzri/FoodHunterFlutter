import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';
import '../models/review.dart';
import '../providers/stalls_provider.dart';
import '../services/api_service.dart';
import '../services/firestore_service.dart';
import '../services/maps_launcher.dart';
import '../widgets/common.dart';
import 'report_screen.dart';
import 'review_screen.dart';

class StallDetailScreen extends StatefulWidget {
  final FoodStall stall;
  const StallDetailScreen({super.key, required this.stall});

  @override
  State<StallDetailScreen> createState() => _StallDetailScreenState();
}

class _StallDetailScreenState extends State<StallDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<Review> _reviews = [];
  bool _loadingReviews = true;
  String? _reviewError;
  late Future<WaitTime> _wait = ApiService.instance.waitTime(s.id);

  FoodStall get s => widget.stall;
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadReviews() async {
    setState(() {
      _loadingReviews = true;
      _reviewError = null;
    });
    try {
      final list = await FirestoreService.instance.reviewsForStall(s.id);
      if (mounted) setState(() => _reviews = list);
    } catch (_) {
      if (mounted) setState(() => _reviewError = 'Failed to load reviews');
    } finally {
      if (mounted) setState(() => _loadingReviews = false);
    }
  }

  Future<void> _deleteReview(Review r) async {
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
      final res = await FirestoreService.instance.deleteReview(r);
      if (!mounted) return;
      context
          .read<StallsProvider>()
          .applyUpdate(s.id, rating: res.avg, reviewCount: res.count);
      showSnack(context, 'Review deleted');
      _loadReviews();
    } catch (e) {
      if (mounted) showSnack(context, 'Failed to delete review: $e', error: true);
    }
  }

  Future<void> _openReview() async {
    final done = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => ReviewScreen(stall: s)));
    if (done == true) _loadReviews();
  }

  Future<void> _openReport() async {
    await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => ReportScreen(stall: s)));
    if (!mounted) return;
    // Crowd and waiting time may have changed.
    setState(() {
      _wait = ApiService.instance.waitTime(s.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<StallsProvider>(); // rebuild when crowd/rating updates
    return Scaffold(
      backgroundColor: AppColors.gray50,
      body: NestedScrollView(
        headerSliverBuilder: (_, _) => [
          SliverAppBar(
            expandedHeight: 230,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.pin,
              background: Stack(fit: StackFit.expand, children: [
                s.imageUrls.length > 1
                    ? PageView(children: [for (final u in s.imageUrls) StallImage(url: u)])
                    : StallImage(url: s.imageUrl),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xB3000000)],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16 + kTextTabBarHeight, // keep clear of the pinned TabBar
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.place, size: 14, color: Colors.white70),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text('${s.location} · ${s.distance}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      ),
                    ]),
                  ]),
                ),
              ]),
            ),
            bottom: TabBar(
              controller: _tabs,
              indicatorColor: Colors.white,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              tabs: [
                const Tab(text: 'Overview'),
                Tab(text: 'Reviews (${_reviews.isNotEmpty ? _reviews.length : s.reviewCount})'),
              ],
            ),
          ),
        ],
        body: TabBarView(controller: _tabs, children: [_overview(), _reviewsTab()]),
      ),
    );
  }

  // ---------------- Overview ----------------
  Widget _overview() {
    final hasHours = s.openingHours.isNotEmpty && s.openingHours != 'Unknown';
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Text(
            s.rating > 0 ? '★ ${s.rating.toStringAsFixed(1)}' : 'No reviews yet',
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.star)),
        if (s.reviewCount > 0) ...[
          const SizedBox(width: 8),
          Text('(${s.reviewCount} reviews)',
              style: const TextStyle(color: AppColors.textSecondary)),
        ],
        const Spacer(),
        OpenStatusChip(open: s.isOpen, known: s.hasKnownHours),
      ]),
      const SizedBox(height: 16),

      // Live crowd card
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Crowd.background(s.crowd),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('LIVE CROWD STATUS',
              style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Text(Crowd.labelWithEmoji(s.crowd),
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, color: Crowd.color(s.crowd))),
          const SizedBox(height: 6),
          FutureBuilder<WaitTime>(
            future: _wait,
            builder: (_, snap) => Text(
              _waitText(snap),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Crowd.color(s.crowd),
                minimumSize: const Size.fromHeight(44)),
            onPressed: _openReport,
            child: const Text('Update Crowd Report'),
          ),
        ]),
      ),
      const SizedBox(height: 16),

      _infoRow(
          '🕐',
          'HOURS',
          s.weeklyHours != null
              ? [
                  for (var i = 0; i < 7; i++)
                    '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i]}: '
                        '${s.weeklyHours![i]}'
                        '${i == DateTime.now().weekday - 1 ? '  (today)' : ''}'
                ].join('\n')
              : hasHours
                  ? s.openingHours
                  : s.estimatedHours == null
                      ? 'Hours not available'
                      : [
                          'Estimate only, not confirmed by the shop',
                          for (final d in const [
                            'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'
                          ])
                            '$d: ${s.estimatedHours}',
                        ].join('\n')),
      _infoRow('💰', 'PRICE', s.price),
      _infoRow('📍', 'LOCATION', s.location),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: (s.tags.isEmpty ? ['Food'] : s.tags).map((t) => TagPill(t)).toList(),
      ),
      const SizedBox(height: 20),
      ElevatedButton.icon(
        onPressed: () async {
          try {
            await navigateTo(s);
          } catch (e) {
            if (mounted) showSnack(context, 'Error opening Google Maps: $e', error: true);
          }
        },
        icon: const Icon(Icons.navigation),
        label: const Text('Navigate via Google Maps'),
      ),
    ]);
  }

  static String _waitText(AsyncSnapshot<WaitTime> snap) {
    if (snap.connectionState != ConnectionState.done) return '⏱ Checking waiting time...';
    final wait = snap.data;
    if (wait == null) return '⏱ Waiting time unavailable';
    final minutes = wait.minutes;
    if (minutes == null) return '⏱ No reports in the last 2 hours';
    return '⏱ About $minutes min wait '
        '(${wait.reports} recent report${wait.reports == 1 ? '' : 's'})';
  }

  Widget _infoRow(String emoji, String label, String value) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(emoji, style: const TextStyle(fontSize: 20)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontSize: 14)),
          ]),
        ),
      ]),
    );
  }

  // ---------------- Reviews ----------------
  Widget _reviewsTab() {
    final empty = _reviews.isEmpty;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: ElevatedButton.icon(
          onPressed: _openReview,
          icon: const Icon(Icons.rate_review_outlined),
          label: const Text('Write a Review'),
        ),
      ),
      Expanded(
        child: _loadingReviews
            ? const Center(child: CircularProgressIndicator())
            : _reviewError != null
                ? EmptyState(emoji: '⚠️', message: _reviewError!)
                : empty
                    ? const EmptyState(emoji: '💬', message: 'No reviews yet. Be the first!')
                    : RefreshIndicator(
                        onRefresh: _loadReviews,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          children: [
                            if (_reviews.isNotEmpty) ...[
                              const _SectionLabel('FOOD HUNTER REVIEWS'),
                              for (final r in _reviews)
                                ReviewTile(
                                  review: r,
                                  onDelete: r.userId == _uid ? () => _deleteReview(r) : null,
                                ),
                            ],
                          ],
                        ),
                      ),
      ),
    ]);
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 11,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary)),
      );
}

class ReviewTile extends StatelessWidget {
  final Review review;
  final VoidCallback? onDelete;
  final bool showStallName;
  const ReviewTile({
    super.key,
    required this.review,
    this.onDelete,
    this.showStallName = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary,
              child: Text(review.initials,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(showStallName ? review.stallName : review.userName,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(timeAgo(review.timestamp),
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ]),
            ),
            StarRow(rating: review.rating),
            if (onDelete != null)
              IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, color: AppColors.logoutRed),
                  onPressed: onDelete),
          ]),
          if (review.comment.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(review.comment),
          ],
          if (review.photoUrl != null && review.photoUrl!.isNotEmpty) ...[
            const SizedBox(height: 10),
            StallImage(
                url: review.photoUrl!,
                width: double.infinity,
                height: 160,
                radius: BorderRadius.circular(10)),
          ],
        ]),
      ),
    );
  }
}
