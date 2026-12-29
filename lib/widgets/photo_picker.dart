import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Shows a Camera / Gallery bottom sheet and returns the picked file(s).
/// (image_picker handles the runtime permissions / system picker itself.)
Future<List<File>> pickPhotos(BuildContext context, {bool multiple = false, int limit = 1}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_camera),
          title: const Text('Camera'),
          onTap: () => Navigator.pop(ctx, ImageSource.camera),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library),
          title: const Text('Gallery'),
          onTap: () => Navigator.pop(ctx, ImageSource.gallery),
        ),
      ]),
    ),
  );
  if (source == null) return [];
  final picker = ImagePicker();
  try {
    if (multiple && source == ImageSource.gallery) {
      final files = await picker.pickMultiImage(
          imageQuality: 80, maxWidth: 1600, limit: limit < 2 ? null : limit);
      return files.map((f) => File(f.path)).toList();
    }
    final f = await picker.pickImage(source: source, imageQuality: 80, maxWidth: 1600);
    return f == null ? [] : [File(f.path)];
  } catch (_) {
    return [];
  }
}
