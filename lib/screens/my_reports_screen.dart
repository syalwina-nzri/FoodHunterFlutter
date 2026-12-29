import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/crowd_report.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  List<CrowdReport> _reports = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return setState(() => _loading = false);
    try {
      final list = await FirestoreService.instance.myReports(u.uid);
      if (mounted) setState(() => _reports = list);
    } catch (_) {
      if (mounted) showSnack(context, 'Failed to load reports', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.gray50,
      appBar: AppBar(title: const Text('My Crowd Reports')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _reports.isEmpty
              ? const EmptyState(emoji: '📊', message: "You haven't submitted any crowd reports yet")
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _reports.length,
                    itemBuilder: (_, i) {
                      final r = _reports[i];
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Expanded(
                                    child: Text(r.stallName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700, fontSize: 15)),
                                  ),
                                  CrowdBadge(crowd: r.crowdLevel),
                                ]),
                                const SizedBox(height: 4),
                                Text(timeAgo(r.timestamp),
                                    style: const TextStyle(
                                        fontSize: 11, color: AppColors.textSecondary)),
                                if (r.note.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(r.note),
                                ],
                              ]),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
