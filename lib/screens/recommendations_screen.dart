import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../providers/stalls_provider.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/stall_card.dart';
import 'home_screen.dart';

/// Stalls ranked by the in-house API for the user's current search location.
class RecommendationsScreen extends StatefulWidget {
  const RecommendationsScreen({super.key});

  @override
  State<RecommendationsScreen> createState() => _RecommendationsScreenState();
}

class _RecommendationsScreenState extends State<RecommendationsScreen> {
  static const _budgets = <String, int?>{
    'Any Price': null,
    'Up to RM 5': 5,
    'Up to RM 10': 10,
  };

  String _budget = _budgets.keys.first;
  late Future<List<Recommendation>> _results = _load();

  Future<List<Recommendation>> _load() {
    final p = context.read<StallsProvider>();
    return ApiService.instance.recommendations(p.lat, p.lng,
        maxPrice: _budgets[_budget], nearby: p.stalls);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _results = next;
    });
    try {
      await next;
    } catch (_) {/* shown by the FutureBuilder */}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.gray50,
      appBar: AppBar(title: const Text('Recommended for you')),
      body: Column(children: [
        SizedBox(
          height: 56,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            scrollDirection: Axis.horizontal,
            children: [
              for (final b in _budgets.keys)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: FilterPill(
                    label: b,
                    selected: b == _budget,
                    onTap: () {
                      _budget = b;
                      _refresh();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Recommendation>>(
            future: _results,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  EmptyState(emoji: '⚠️', message: '${snap.error}'),
                  TextButton(onPressed: _refresh, child: const Text('Try again')),
                ]);
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return const EmptyState(
                    emoji: '🍽️', message: 'No open stalls match. Try another price.');
              }
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _item(list[i]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _item(Recommendation r) {
    // Prefer the copy other screens use, so a new report updates it everywhere.
    final stall = context.read<StallsProvider>().byId(r.stall.id) ?? r.stall;
    final notes = [
      if (r.waitMinutes != null) 'About ${r.waitMinutes} min wait',
      ...r.reasons,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      StallCard(stall: stall, onTap: () => openStall(context, stall)),
      if (notes.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 6),
          child: Text(notes.join(' · '),
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary)),
        ),
    ]);
  }
}
