import 'package:geolocator/geolocator.dart';

import '../core/app_theme.dart';

class LocationService {
  LocationService._();
  static final instance = LocationService._();

  double lat = kDefaultLat;
  double lng = kDefaultLng;
  bool hasRealFix = false;

  /// Requests permission (if needed) and returns the current position.
  /// Falls back to UiTM Shah Alam if denied / unavailable.
  Future<({double lat, double lng})> getCurrent() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (enabled &&
          perm != LocationPermission.denied &&
          perm != LocationPermission.deniedForever) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        lat = pos.latitude;
        lng = pos.longitude;
        hasRealFix = true;
      }
    } catch (_) {
      // keep fallback / last known
    }
    return (lat: lat, lng: lng);
  }
}
