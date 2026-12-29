import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/place_choice.dart';
import '../providers/stalls_provider.dart';
import '../services/geocoding_service.dart';

/// Bottom sheet for choosing where to look for food:
/// current GPS position, a shortcut, a searched place, or a recent place.
Future<void> showLocationSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<StallsProvider>(),
      child: const _LocationSheet(),
    ),
  );
}

class _LocationSheet extends StatefulWidget {
  const _LocationSheet();

  @override
  State<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends State<_LocationSheet> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<PlaceChoice> _results = [];
  bool _searching = false;
  String _lastQuery = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().length < 3) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 600), () => _search(v));
  }

  Future<void> _search(String q) async {
    setState(() {
      _searching = true;
      _lastQuery = q;
    });
    final r = await GeocodingService.instance.search(q);
    if (!mounted || q != _lastQuery) return;
    setState(() {
      _results = r;
      _searching = false;
    });
  }

  Future<void> _choose(PlaceChoice c) async {
    final p = context.read<StallsProvider>();
    Navigator.of(context).pop();
    await p.selectLocation(c);
  }

  Future<void> _useGps() async {
    final p = context.read<StallsProvider>();
    Navigator.of(context).pop();
    await p.useGps();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<StallsProvider>();
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final recent = p.recent.where((r) => !(p.selected?.isSameSpot(r) ?? false)).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Center(
              child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppColors.gray300, borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 16),
            const Text('Choose location',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('Food places are searched around this spot.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              onSubmitted: _search,
              decoration: InputDecoration(
                hintText: 'Search a place, e.g. Seksyen 7, KLCC',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2)))
                    : null,
              ),
            ),
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final r in _results)
                _tile(Icons.place_outlined, r.label, 'Tap to search here', false, () => _choose(r)),
            ] else if (_lastQuery.isNotEmpty && !_searching && _ctrl.text.trim().length >= 3)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('No places found. Try another name.',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
            const SizedBox(height: 8),
            const Divider(),
            _tile(
              Icons.my_location,
              'Current location',
              p.usingFallbackLocation
                  ? 'GPS unavailable - turn on location to use this'
                  : (p.gpsLabel ?? 'Use my GPS position'),
              p.usingGps,
              _useGps,
            ),
            _tile(Icons.school_outlined, PlaceChoice.uitm.label, 'Campus and surroundings',
                p.selected?.isSameSpot(PlaceChoice.uitm) ?? false, () => _choose(PlaceChoice.uitm)),
            if (recent.isNotEmpty) ...[
              const Divider(),
              const Padding(
                padding: EdgeInsets.only(top: 8, bottom: 4),
                child: Text('RECENT',
                    style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary)),
              ),
              for (final r in recent)
                _tile(Icons.history, r.label, null, false, () => _choose(r)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tile(IconData icon, String title, String? subtitle, bool selected, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: (selected ? AppColors.primary : AppColors.gray300).withValues(alpha: 0.2),
        child: Icon(icon, color: selected ? AppColors.primary : AppColors.textSecondary, size: 20),
      ),
      title: Text(title,
          style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? AppColors.primary : AppColors.textPrimary)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      trailing: selected ? const Icon(Icons.check_circle, color: AppColors.primary) : null,
    );
  }
}

/// Compact "📍 label ▾" button used in headers. Opens [showLocationSheet].
class LocationChip extends StatelessWidget {
  const LocationChip({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<StallsProvider>();
    return InkWell(
      onTap: () => showLocationSheet(context),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
            color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(p.usingGps ? Icons.my_location : Icons.place, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(p.locationLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 2),
          const Icon(Icons.keyboard_arrow_down, size: 18, color: Colors.white),
        ]),
      ),
    );
  }
}
