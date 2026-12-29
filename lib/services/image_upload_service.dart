import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Uploads images to Cloudinary (free tier, no credit card) using an
/// *unsigned* upload preset, so no secret ships in the app.
/// Values are injected at build time:  flutter run --dart-define-from-file=env.json
class ImageUploadService {
  static const _cloudName = String.fromEnvironment('CLOUDINARY_CLOUD_NAME');
  static const _preset = String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET');

  /// Uploads [file] into [folder] and returns the https URL.
  static Future<String> upload(File file, {String folder = 'foodhunter'}) async {
    if (_cloudName.isEmpty || _preset.isEmpty) {
      throw Exception('CLOUDINARY_CLOUD_NAME / CLOUDINARY_UPLOAD_PRESET not set. '
          'Run with --dart-define-from-file=env.json');
    }
    final req = http.MultipartRequest(
        'POST', Uri.parse('https://api.cloudinary.com/v1_1/$_cloudName/image/upload'))
      ..fields['upload_preset'] = _preset
      ..fields['folder'] = folder
      ..files.add(await http.MultipartFile.fromPath('file', file.path));
    final res = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 60)));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception('Upload failed: ${(body['error'] as Map?)?['message'] ?? res.statusCode}');
    }
    return body['secure_url'] as String;
  }
}
