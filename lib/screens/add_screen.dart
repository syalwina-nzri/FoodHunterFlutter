import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../providers/stalls_provider.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';
import '../widgets/photo_picker.dart';
import 'map_picker_screen.dart';

class AddScreen extends StatefulWidget {
  const AddScreen({super.key});

  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  static const _maxPhotos = 5;
  static const _requiredTags = {'Food', 'Campus'};
  static const _availableTags = [
    'Food', 'Campus', 'Halal', 'Affordable',
    'Popular', 'Must Try', 'Budget', 'Premium',
    'Cafe', 'Local Food', 'Fast Food', 'Takeaway',
  ];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _location = TextEditingController();
  final _price = TextEditingController();
  final _hours = TextEditingController();
  final _desc = TextEditingController();
  final _tags = <String>{..._requiredTags};
  final _photos = <File>[];
  LatLng? _picked;
  bool _submitting = false;
  bool _success = false;

  @override
  void dispose() {
    for (final c in [_name, _location, _price, _hours, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final left = _maxPhotos - _photos.length;
    if (left <= 0) return showSnack(context, 'Maximum $_maxPhotos photos allowed');
    final files = await pickPhotos(context, multiple: true, limit: left);
    if (files.isEmpty) return;
    setState(() => _photos.addAll(files.take(left)));
  }

  Future<void> _pickLocation() async {
    final p = await Navigator.of(context).push<LatLng>(
        MaterialPageRoute(builder: (_) => MapPickerScreen(initial: _picked)));
    if (p != null) {
      setState(() => _picked = p);
      if (mounted) showSnack(context, 'Location saved!');
    }
  }

  void _toggleTag(String t) {
    if (_requiredTags.contains(t)) {
      return showSnack(context, 'Food and Campus tags are required');
    }
    setState(() => _tags.contains(t) ? _tags.remove(t) : _tags.add(t));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_picked == null) {
      return showSnack(context, 'Please pick the stall location on the map');
    }
    setState(() => _submitting = true);
    try {
      final failed = await FirestoreService.instance.addStall(
        name: _name.text.trim(),
        location: _location.text.trim(),
        priceRange: _price.text.trim(),
        operatingHours: _hours.text.trim(),
        description: _desc.text.trim(),
        latitude: _picked!.latitude,
        longitude: _picked!.longitude,
        tags: _tags.toList(),
        photos: _photos,
      );
      if (!mounted) return;
      setState(() => _success = true);
      context.read<StallsProvider>().refresh();
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      if (failed > 0) {
        showSnack(context,
            'Location saved, but $failed photo(s) failed to upload. Check your connection / Cloudinary settings.',
            error: true);
      } else {
        showSnack(context, 'Location added successfully! 🎉');
      }
      _reset();
    } catch (e) {
      if (mounted) showSnack(context, 'Failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _reset() {
    _formKey.currentState?.reset();
    for (final c in [_name, _location, _price, _hours, _desc]) {
      c.clear();
    }
    setState(() {
      _photos.clear();
      _picked = null;
      _success = false;
      _tags
        ..clear()
        ..addAll(_requiredTags);
    });
  }

  String? _req(String? v, String msg) => (v == null || v.trim().isEmpty) ? msg : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.gray50,
      appBar: AppBar(title: const Text('Add a Food Location')),
      body: Stack(children: [
        Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const FieldLabel('STALL NAME'),
            TextFormField(
                controller: _name,
                decoration: const InputDecoration(hintText: 'e.g. Warung Kak Ina'),
                validator: (v) => _req(v, 'Stall name is required')),
            const FieldLabel('LOCATION'),
            TextFormField(
                controller: _location,
                decoration: const InputDecoration(hintText: 'e.g. Canteen Utama'),
                validator: (v) => _req(v, 'Location is required')),
            const FieldLabel('MAP PIN'),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _pickLocation,
              icon: const Icon(Icons.place_outlined),
              label: Text(_picked == null ? 'Pick Location on Map' : 'Change Location'),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                _picked == null
                    ? 'No location selected'
                    : '📍 ${_picked!.latitude.toStringAsFixed(5)}, ${_picked!.longitude.toStringAsFixed(5)}',
                style: TextStyle(
                    fontSize: 12,
                    color: _picked == null ? AppColors.textSecondary : AppColors.primary),
              ),
            ),
            const FieldLabel('PRICE RANGE'),
            TextFormField(
                controller: _price,
                decoration: const InputDecoration(hintText: 'e.g. RM 3-8'),
                validator: (v) => _req(v, 'Price range is required')),
            const FieldLabel('OPERATING HOURS'),
            TextFormField(
                controller: _hours,
                decoration: const InputDecoration(hintText: 'e.g. 7:00am - 3:00pm'),
                validator: (v) => _req(v, 'Operating hours are required')),
            const FieldLabel('DESCRIPTION'),
            TextFormField(
                controller: _desc,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'What makes this place special?')),
            const FieldLabel('TAGS'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in _availableTags)
                FilterPill(label: t, selected: _tags.contains(t), onTap: () => _toggleTag(t)),
            ]),
            FieldLabel('PHOTOS (${_photos.length}/$_maxPhotos)'),
            SizedBox(
              height: 90,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (var i = 0; i < _photos.length; i++)
                  Stack(children: [
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(_photos[i], width: 90, height: 90, fit: BoxFit.cover)),
                    ),
                    Positioned(
                      top: 2,
                      right: 10,
                      child: GestureDetector(
                        onTap: () => setState(() => _photos.removeAt(i)),
                        child: const CircleAvatar(
                            radius: 11,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.close, size: 14, color: Colors.white)),
                      ),
                    ),
                  ]),
                if (_photos.length < _maxPhotos)
                  GestureDetector(
                    onTap: _addPhotos,
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.gray300),
                      ),
                      child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_a_photo_outlined, color: AppColors.textSecondary),
                            SizedBox(height: 4),
                            Text('Add', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                          ]),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Submitting...' : 'Submit Location'),
            ),
            const SizedBox(height: 16),
          ]),
        ),
        if (_success)
          Container(
            color: Colors.black54,
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration:
                  BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: const Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.check_circle, color: AppColors.primary, size: 64),
                SizedBox(height: 12),
                Text('Location added!',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
      ]),
    );
  }
}
