import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';
import '../providers/stalls_provider.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';
import '../widgets/photo_picker.dart';

class ReviewScreen extends StatefulWidget {
  final FoodStall stall;
  const ReviewScreen({super.key, required this.stall});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  static const _labels = ['', 'Poor 😞', 'Fair 😐', 'Good 🙂', 'Very Good 😄', 'Excellent! 🤩'];
  static const _tagOptions = [
    'Must Try', 'Good Value', 'Halal', 'Affordable',
    'Friendly Staff', 'Sedap!', 'Big Portion'
  ];

  final _comment = TextEditingController();
  final _tags = <String>{};
  int _rating = 0;
  File? _photo;
  bool _submitting = false;
  String _buttonText = 'Submit Review';

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final files = await pickPhotos(context);
    if (files.isNotEmpty) setState(() => _photo = files.first);
  }

  Future<void> _submit() async {
    if (_rating == 0) return showSnack(context, 'Please select a rating');
    if (_comment.text.trim().isEmpty) {
      return showSnack(context, 'Please write a comment');
    }
    setState(() {
      _submitting = true;
      _buttonText = _photo != null ? 'Uploading photo...' : 'Submitting...';
    });
    try {
      final res = await FirestoreService.instance.submitReview(
        stall: widget.stall,
        rating: _rating,
        comment: _comment.text.trim(),
        tags: _tags.toList(),
        photo: _photo,
      );
      if (!mounted) return;
      context
          .read<StallsProvider>()
          .applyUpdate(widget.stall.id, rating: res.avg, reviewCount: res.count);
      showSnack(
          context,
          res.photoFailed
              ? 'Review saved, but the photo failed to upload.'
              : 'Review submitted! Thank you 🎉',
          error: res.photoFailed);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _buttonText = 'Submit Review';
      });
      showSnack(context, 'Failed to save review: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.stall;
    return Scaffold(
      appBar: AppBar(title: const Text('Write a Review')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            StallImage(url: s.imageUrl, width: 56, height: 56, radius: BorderRadius.circular(12)),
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
          const SizedBox(height: 24),
          const Center(
              child: Text('How was your experience?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                iconSize: 40,
                onPressed: () => setState(() => _rating = i),
                icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: AppColors.star),
              ),
          ]),
          if (_rating > 0)
            Center(
                child: Text(_labels[_rating],
                    style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600))),
          const FieldLabel('YOUR REVIEW'),
          TextField(
            controller: _comment,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(hintText: 'Tell others about the food, price, service…'),
          ),
          const FieldLabel('TAGS'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _tagOptions)
              FilterPill(
                label: t,
                selected: _tags.contains(t),
                selectedColor: tagColor(t),
                onTap: () => setState(() => _tags.contains(t) ? _tags.remove(t) : _tags.add(t)),
              ),
          ]),
          const FieldLabel('ADD A PHOTO (OPTIONAL)'),
          if (_photo == null)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _pickPhoto,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Camera / Gallery'),
            )
          else
            Stack(children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(_photo!,
                      height: 180, width: double.infinity, fit: BoxFit.cover)),
              Positioned(
                top: 6,
                right: 6,
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.black54,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close, size: 18, color: Colors.white),
                    onPressed: () => setState(() => _photo = null),
                  ),
                ),
              ),
            ]),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: (_submitting || _rating == 0) ? null : _submit,
            child: _submitting
                ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
                    const SizedBox(width: 10),
                    Text(_buttonText),
                  ])
                : Text(_buttonText),
          ),
        ]),
      ),
    );
  }
}
