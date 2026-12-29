import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../models/food_stall.dart';
import '../providers/stalls_provider.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';
import '../widgets/photo_picker.dart';
import 'map_picker_screen.dart';

/// Change the details of a stall the signed-in user added.
class EditStallScreen extends StatefulWidget {
  final FoodStall stall;
  const EditStallScreen({super.key, required this.stall});

  @override
  State<EditStallScreen> createState() => _EditStallScreenState();
}

class _EditStallScreenState extends State<EditStallScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.stall.name);
  late final _location = TextEditingController(text: widget.stall.location);
  late final _price = TextEditingController(text: widget.stall.price);
  late final _hours = TextEditingController(text: widget.stall.openingHours);
  late final _desc = TextEditingController(text: widget.stall.description);
  late LatLng _pin = LatLng(widget.stall.latitude, widget.stall.longitude);
  final List<File> _photos = [];
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _location, _price, _hours, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final failed = await FirestoreService.instance.updateStall(
        widget.stall,
        name: _name.text.trim(),
        location: _location.text.trim(),
        priceRange: _price.text.trim(),
        operatingHours: _hours.text.trim(),
        description: _desc.text.trim(),
        latitude: _pin.latitude,
        longitude: _pin.longitude,
        newPhotos: _photos,
      );
      if (!mounted) return;
      context.read<StallsProvider>().refresh();
      showSnack(
          context,
          failed == 0
              ? 'Changes saved'
              : 'Saved, but $failed photo(s) did not upload. Photo storage is not set up.',
          error: failed > 0);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, 'Failed to save: $e', error: true);
    }
  }

  Widget _field(String label, TextEditingController c, {bool required = true, int lines = 1}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel(label),
      TextFormField(
        controller: c,
        maxLines: lines,
        validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Location')),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _field('STALL NAME', _name),
            _field('LOCATION', _location),
            const FieldLabel('MAP PIN'),
            OutlinedButton.icon(
              icon: const Icon(Icons.place_outlined),
              label: Text(
                  '${_pin.latitude.toStringAsFixed(5)}, ${_pin.longitude.toStringAsFixed(5)}'),
              onPressed: () async {
                final p = await Navigator.of(context).push<LatLng>(
                    MaterialPageRoute(builder: (_) => MapPickerScreen(initial: _pin)));
                if (p != null) setState(() => _pin = p);
              },
            ),
            _field('PRICE RANGE', _price),
            _field('OPERATING HOURS', _hours),
            _field('DESCRIPTION', _desc, required: false, lines: 3),
            const FieldLabel('PHOTO'),
            if (_photos.isNotEmpty || widget.stall.imageUrl.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _photos.isNotEmpty
                    ? Image.file(_photos.first, height: 160, fit: BoxFit.cover)
                    : StallImage(url: widget.stall.imageUrl, height: 160),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(_photos.isEmpty
                  ? 'Choose new photos'
                  : '${_photos.length} chosen (replaces the old ones)'),
              onPressed: () async {
                final files = await pickPhotos(context, multiple: true, limit: 5);
                if (files.isNotEmpty) {
                  setState(() => _photos
                    ..clear()
                    ..addAll(files));
                }
              },
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save Changes'),
            ),
          ]),
        ),
      ),
    );
  }
}
