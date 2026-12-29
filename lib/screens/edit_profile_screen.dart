import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/firestore_service.dart';
import '../widgets/common.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _studentId = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _studentId.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    try {
      final d = await FirestoreService.instance.getUserDoc(u.uid);
      _name.text = (d?['displayName'] as String?) ?? u.displayName ?? '';
      _studentId.text = (d?['studentId'] as String?) ?? '';
    } catch (_) {
      _name.text = u.displayName ?? '';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    setState(() => _saving = true);
    try {
      await FirestoreService.instance.updateUserProfile(u.uid,
          displayName: _name.text.trim(), studentId: _studentId.text.trim());
      if (!mounted) return;
      showSnack(context, 'Profile updated');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, 'Failed to update profile: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(padding: const EdgeInsets.all(20), children: [
                const FieldLabel('FULL NAME'),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name cannot be empty' : null,
                ),
                const FieldLabel('STUDENT ID'),
                TextFormField(
                  controller: _studentId,
                  keyboardType: TextInputType.number,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Student ID is required' : null,
                ),
                const SizedBox(height: 28),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving...' : 'Save Changes'),
                ),
              ]),
            ),
    );
  }
}
