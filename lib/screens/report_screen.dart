import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';
import '../providers/stalls_provider.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';

class ReportScreen extends StatefulWidget {
  final FoodStall stall;
  const ReportScreen({super.key, required this.stall});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const _options = [
    ('low', '😊', 'Low Crowd', 'No queue, plenty of seats'),
    ('moderate', '😐', 'Moderate', 'Short queue, some seats'),
    ('high', '😰', 'High Crowd', 'Long queue, hard to find a seat'),
  ];
  final _note = TextEditingController();
  String? _selected;
  bool _submitting = false;
  bool _success = false;
  String _result = '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_selected == null) return showSnack(context, 'Please select a crowd level');
    setState(() => _submitting = true);
    try {
      final result = await FirestoreService.instance.submitCrowdReport(
        stall: widget.stall,
        level: _selected!,
        note: _note.text.trim(),
      );
      if (!mounted) return;
      context.read<StallsProvider>().applyUpdate(widget.stall.id, crowd: result.crowd);
      setState(() {
        _success = true;
        _result = result.crowd == _selected
            ? 'Status is now ${Crowd.labelWithEmoji(result.crowd)}'
            : '${result.votes} of ${result.votesNeeded} people needed have reported this.\n'
                'Status stays ${Crowd.labelWithEmoji(result.crowd)}';
      });
      await Future.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      showSnack(context, '✅ Report submitted successfully!');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showSnack(context, '$e'.replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.stall;
    return Scaffold(
      appBar: AppBar(title: const Text('Update Crowd Report')),
      body: Stack(children: [
        SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              StallImage(
                  url: s.imageUrl, width: 56, height: 56, radius: BorderRadius.circular(12)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  Text(s.location,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ]),
              ),
            ]),
            const SizedBox(height: 20),
            const Text('How crowded is it right now?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            for (final o in _options) _option(o.$1, o.$2, o.$3, o.$4),
            const FieldLabel('NOTE (OPTIONAL)'),
            TextField(
              controller: _note,
              maxLines: 3,
              maxLength: 300, // same limit as the API
              decoration: const InputDecoration(hintText: 'e.g. Queue is out the door'),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Submitting...' : 'Submit Report'),
            ),
          ]),
        ),
        if (_success)
          Container(
            color: Colors.black54,
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.check_circle, color: AppColors.primary, size: 64),
                const SizedBox(height: 12),
                const Text('Thanks for helping!',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(_result,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSecondary)),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _option(String key, String emoji, String title, String sub) {
    final sel = _selected == key;
    final c = Crowd.color(key);
    return GestureDetector(
      onTap: () => setState(() => _selected = key),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: sel ? Crowd.background(key) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? c : AppColors.gray200, width: sel ? 2 : 1),
        ),
        child: Row(children: [
          Text(emoji, style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: sel ? c : AppColors.textPrimary)),
              Text(sub,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          if (sel) Icon(Icons.check_circle, color: c),
        ]),
      ),
    );
  }
}
