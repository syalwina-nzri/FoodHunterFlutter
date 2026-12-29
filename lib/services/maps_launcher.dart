import 'package:url_launcher/url_launcher.dart';

import '../models/food_stall.dart';

/// Opens turn-by-turn navigation in Google Maps (falls back to the web).
Future<bool> navigateTo(FoodStall stall) async {
  final Uri primary;
  if (stall.hasCoordinates) {
    primary = Uri.parse('google.navigation:q=${stall.latitude},${stall.longitude}');
  } else {
    primary = Uri.parse('geo:0,0?q=${Uri.encodeComponent('${stall.name} ${stall.location}')}');
  }
  if (await canLaunchUrl(primary)) {
    return launchUrl(primary, mode: LaunchMode.externalApplication);
  }
  // Search by coordinates when we have them: names and addresses can match elsewhere.
  final query = stall.hasCoordinates
      ? '${stall.latitude},${stall.longitude}'
      : '${stall.name} ${stall.location}';
  final web = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}');
  return launchUrl(web, mode: LaunchMode.externalApplication);
}
