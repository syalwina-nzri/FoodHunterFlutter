import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../core/food_filters.dart';
import '../models/food_stall.dart';
import '../providers/stalls_provider.dart';
import '../widgets/common.dart';
import '../widgets/stall_card.dart';
import 'home_screen.dart' show openStall;

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  String _sort = 'Nearest';
  String _crowd = 'all';
  String _type = 'Any Food';
  String _price = priceRanges.first;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<StallsProvider>().load());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<FoodStall> _results(List<FoodStall> all) {
    final q = _ctrl.text.trim().toLowerCase();
    final list = all.where((s) {
      final matchQ = q.isEmpty ||
          s.name.toLowerCase().contains(q) ||
          s.location.toLowerCase().contains(q);
      final matchC = _crowd == 'all' || s.crowd == _crowd;
      return matchQ && matchC && matchesFoodType(s, _type) && matchesPrice(s, _price);
    }).toList();
    switch (_sort) {
      case 'Nearest':
        list.sort((a, b) => a.distanceInMeters.compareTo(b.distanceInMeters));
      case 'Top Rated':
        list.sort((a, b) => b.rating.compareTo(a.rating));
      case 'Price: Low':
        list.sort((a, b) => a.minPrice.compareTo(b.minPrice));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<StallsProvider>();
    final results = _results(p.stalls);
    final q = _ctrl.text.trim();

    return Scaffold(
      backgroundColor: AppColors.gray50,
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: Colors.white),
          cursorColor: Colors.white,
          decoration: InputDecoration(
            hintText: 'Search food stalls…',
            hintStyle: const TextStyle(color: Color(0x99FFFFFF)),
            filled: false,
            border: InputBorder.none,
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => setState(_ctrl.clear)),
          ),
        ),
      ),
      body: Column(children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: [
            _chipRow(['Nearest', 'Top Rated', 'Price: Low'], _sort,
                (v) => setState(() => _sort = v)),
            const SizedBox(height: 6),
            _chipRow(['Any Crowd', 'Low', 'Moderate', 'High'],
                _crowd == 'all' ? 'Any Crowd' : _crowd[0].toUpperCase() + _crowd.substring(1),
                (v) => setState(() => _crowd = v == 'Any Crowd' ? 'all' : v.toLowerCase())),
            const SizedBox(height: 6),
            _chipRow(['Any Food', ...foodTypes.keys], _type,
                (v) => setState(() => _type = v)),
            const SizedBox(height: 6),
            _chipRow(priceRanges, _price, (v) => setState(() => _price = v)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
                results.isEmpty
                    ? '0 results${q.isEmpty ? '' : ' for "$q"'}'
                    : '${results.length} result${results.length == 1 ? '' : 's'}',
                style: const TextStyle(color: AppColors.textSecondary)),
          ),
        ),
        Expanded(
          child: p.isLoading && p.stalls.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : results.isEmpty
                  ? const EmptyState(emoji: '🔍', message: 'No stalls match your search')
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (_, i) => StallCard(
                          stall: results[i], onTap: () => openStall(context, results[i])),
                    ),
        ),
      ]),
    );
  }

  Widget _chipRow(List<String> items, String selected, ValueChanged<String> onTap) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => FilterPill(
            label: items[i], selected: selected == items[i], onTap: () => onTap(items[i])),
      ),
    );
  }
}
