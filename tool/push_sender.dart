// ignore_for_file: avoid_print
// Watches Firestore and sends push notifications (FCM) for new crowd reports,
// reviews and stalls. Keep it running while the app needs notifications.
//   dart run tool/push_sender.dart          # watch
//   dart run tool/push_sender.dart --test   # send one test notification
import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;

const project = 'food-hunter-uitm';
const base = 'https://firestore.googleapis.com/v1/projects/$project/databases/(default)/documents';
const every = Duration(seconds: 15);

late final http.Client client;

/// [topic] matches the keys in NotificationPrefs.
Future<void> send(String topic, String title, String body) async {
  final res = await client.post(
      Uri.parse('https://fcm.googleapis.com/v1/projects/$project/messages:send'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'message': {
          'topic': topic,
          'notification': {'title': title, 'body': body},
          'android': {'priority': 'HIGH'},
        }
      }));
  print(res.statusCode == 200
      ? '${DateTime.now().toIso8601String().substring(11, 19)} sent [$topic] $title - $body'
      : 'Send failed ${res.statusCode}: ${res.body}');
}

Future<List<(String, Map)>> newerThan(String collection, DateTime since) async {
  final res = await client.post(Uri.parse('$base:runQuery'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'structuredQuery': {
          'from': [
            {'collectionId': collection}
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': 'timestamp'},
              'op': 'GREATER_THAN',
              'value': {'timestampValue': since.toUtc().toIso8601String()},
            }
          },
          'limit': 20,
        }
      }));
  if (res.statusCode != 200) throw 'Query $collection: ${res.statusCode} ${res.body}';
  return [
    for (final row in jsonDecode(utf8.decode(res.bodyBytes)) as List)
      if (row['document'] != null)
        (row['document']['name'] as String, row['document']['fields'] as Map)
  ];
}

String text(Map f, String key, [String fallback = '']) =>
    '${(f[key] as Map?)?.values.first ?? fallback}';

Future<void> main(List<String> args) async {
  final sa = jsonDecode(File('tool/service-account.json').readAsStringSync()) as Map;
  if (sa['project_id'] != project) throw 'Wrong project';
  client = await clientViaServiceAccount(ServiceAccountCredentials.fromJson(sa),
      ['https://www.googleapis.com/auth/cloud-platform']);
  if (args.contains('--test')) {
    await send('crowd_alerts', 'Food Hunter UiTM', 'Test notification');
    client.close();
    return;
  }

  // Start slightly in the past: phone clocks and this computer may differ.
  final since = DateTime.now().subtract(const Duration(minutes: 2));
  final seen = <String>{};
  var priming = true; // don't notify about things that already happened
  print('Watching for new activity. Press Ctrl+C to stop.');
  while (true) {
    try {
      for (final (id, f) in await newerThan('crowd_reports', since)) {
        if (!seen.add(id) || priming) continue;
        final stall = text(f, 'stallName', 'A stall');
        await send('crowd_alerts', 'Crowd update',
            '$stall reported ${text(f, 'crowdLevel')} crowd by ${text(f, 'userName', 'a student')}');
      }
      for (final (id, f) in await newerThan('reviews', since)) {
        if (!seen.add(id) || priming) continue;
        await send('review_notifications', 'New review',
            '${text(f, 'userName', 'Someone')} rated ${text(f, 'stallName', 'a stall')} ${text(f, 'rating')} stars');
      }
      for (final (id, f) in await newerThan('food_stalls', since)) {
        if (!seen.add(id) || priming || text(f, 'isFromGoogleAPI') == 'true') continue;
        await send('new_locations', 'New food spot', '${text(f, 'stallName')} was added');
      }
      priming = false;
    } catch (e) {
      print('Will retry: $e');
    }
    await Future.delayed(every);
  }
}
