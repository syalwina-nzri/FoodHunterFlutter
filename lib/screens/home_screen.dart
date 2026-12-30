import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';
import '../providers/stalls_provider.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';
import '../widgets/location_sheet.dart';
import '../widgets/stall_card.dart';
import 'recommendations_screen.dart';
import 'search_screen.dart';
import 'stall_detail_screen.dart';

void openStall(BuildContext context, FoodStall stall) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => StallDetailScreen(stall: stall)));
}

class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenAlerts;
  const HomeScreen({super.key, required this.onOpenAlerts});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _filters = ['All', 'Low Crowd', 'Nearest', 'Top Rated', 'Affordable'];
  String _filter = 'All';
  String _name = 'User';

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _name = 'Guest');
      return;
    }
    setState(() => _name = user.displayName ?? 'User');
    try {
      final doc = await FirestoreService.instance.getUserDoc(user.uid);
      final n = doc?['displayName'] as String?;
      if (n != null && n.isNotEmpty && mounted) setState(() => _name = n);
    } catch (_) {}
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h >= 5 && h < 12) return 'Good morning 👋';
    if (h >= 12 && h < 17) return 'Good afternoon 👋';
    if (h >= 17 && h < 21) return 'Good evening 👋';
    return 'Good night 🌙';
  }

  List<FoodStall> _apply(List<FoodStall> all) {
    final list = List<FoodStall>.from(all);
    switch (_filter) {
      case 'Low Crowd':
        list.removeWhere((s) => s.crowd != 'low');
      case 'Affordable':
        // Lowest price under RM 10. Unknown prices are not assumed cheap.
        list.removeWhere((s) => s.minPrice >= 10 && s.price != 'Free');
      case 'Nearest':
        list.sort((a, b) => a.distanceInMeters.compareTo(b.distanceInMeters));
      case 'Top Rated':
        list.sort((a, b) => b.rating.compareTo(a.rating));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<StallsProvider>();
    final all = p.stalls;
    final shown = _apply(all);
    final low = all.where((s) => s.crowd == 'low').length;
    final mod = all.where((s) => s.crowd == 'moderate').length;
    final high = all.where((s) => s.crowd == 'high').length;

    return Scaffold(
      backgroundColor: AppColors.gray50,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: p.refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _header(context, p)),
            // Crowd summary cards
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Row(children: [
                  _stat(low, 'Low Crowd', const Color(0xFFF0FDF4), const Color(0xFF16A34A)),
                  const SizedBox(width: 12),
                  _stat(mod, 'Moderate', const Color(0xFFFFFBEB), const Color(0xFFF59E0B)),
                  const SizedBox(width: 12),
                  _stat(high, 'High Crowd', const Color(0xFFFEF2F2), const Color(0xFFEF4444)),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.recommend, color: AppColors.primary),
                    title: const Text('Recommended for you',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('Best stalls by distance, crowd, rating and price'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const RecommendationsScreen())),
                  ),
                ),
              ),
            ),
            // Filters
            SliverToBoxAdapter(
              child: SizedBox(
                height: 56,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => FilterPill(
                    label: _filters[i],
                    selected: _filter == _filters[i],
                    onTap: () => setState(() => _filter = _filters[i]),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    all.isEmpty && !p.isLoading
                        ? 'No stalls found'
                        : '${shown.length} stall${shown.length == 1 ? '' : 's'} nearby',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.tabInactive),
                  ),
                  if (p.isLoaded && p.usingFallbackLocation)
                    _note('📍 Location unavailable – showing places near UiTM Shah Alam. '
                        'Turn on GPS, or tap the location above to choose a place.'),
                ]),
              ),
            ),
            if (p.isLoading && all.isEmpty)
              const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()))
            else if (shown.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  emoji: '🍽️',
                  message: all.isEmpty
                      ? 'No stalls found\n\nPull down to retry.'
                      : 'No stalls found',
                ),
              )
            else
              SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) => StallCard(
                  stall: shown[i],
                  onTap: () => openStall(context, shown[i]),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, color: AppColors.textSecondary)),
      );

  Widget _header(BuildContext context, StallsProvider p) {
    final gpsOn = p.usingGps && !p.usingFallbackLocation;
    final pill = p.usingGps ? (gpsOn ? 'GPS Active' : 'GPS Off') : 'Custom';
    return Container(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 20, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_greeting,
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 14)),
              const SizedBox(height: 2),
              Text(_name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: widget.onOpenAlerts,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                  color: Color(0x33FFFFFF), shape: BoxShape.circle),
              child: const Icon(Icons.notifications_none, color: Colors.white),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        // "GPS Active" pill + current place; tap to change location
        InkWell(
          onTap: () => showLocationSheet(context),
          borderRadius: BorderRadius.circular(20),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                  color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      color: gpsOn ? const Color(0xFF86EFAC) : const Color(0xFFFCD34D),
                      shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(pill,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(p.locationLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13)),
            ),
            const Icon(Icons.keyboard_arrow_down, size: 18, color: Color(0xB3FFFFFF)),
          ]),
        ),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const SearchScreen())),
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: const Row(children: [
              Icon(Icons.search, color: AppColors.tabInactive),
              SizedBox(width: 10),
              Text('Search food stalls...',
                  style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 16,
                      fontWeight: FontWeight.w500)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _stat(int count, String label, Color bg, Color fg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Text('$count',
              style: TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}
