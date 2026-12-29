import 'package:flutter/foundation.dart';

import '../core/dedupe.dart';
import '../core/geo.dart';
import '../models/food_stall.dart';
import '../models/place_choice.dart';
import '../services/firestore_service.dart';
import '../services/geocoding_service.dart';
import '../services/location_choice_store.dart';
import '../services/location_service.dart';
import '../services/places_service.dart';

/// Flutter port of DataManager: loads Google Places + Firestore stalls,
/// merges them and caches the result for every screen.
class StallsProvider extends ChangeNotifier {
  final _places = PlacesService();
  final _db = FirestoreService.instance;

  List<FoodStall> _stalls = [];
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  double lat = LocationService.instance.lat;
  double lng = LocationService.instance.lng;

  /// Community-added stalls farther than this from the user are hidden.
  static const communityRadiusMeters = 5000;

  // ------------------------------------------------------------------
  // Search location: live GPS (default) or a place the user picked
  // ------------------------------------------------------------------

  /// The place the user picked; null means "use my GPS position".
  PlaceChoice? selected;
  List<PlaceChoice> recent = [];

  /// Readable name of the GPS position ("Seksyen 7, Shah Alam"); null until known.
  String? gpsLabel;

  bool get usingGps => selected == null;

  /// True when GPS/permission was unavailable and the UiTM default is used.
  bool get usingFallbackLocation => usingGps && !LocationService.instance.hasRealFix;

  /// Name shown in the Home location bar.
  String get locationLabel => selected?.label ??
      (usingFallbackLocation ? 'UiTM Shah Alam (default)' : (gpsLabel ?? 'Current location'));

  late final Future<void> _ready = _restore();
  bool _reloadQueued = false;

  Future<void> _restore() async {
    selected = await LocationChoiceStore.selected();
    recent = await LocationChoiceStore.recent();
    if (selected != null) {
      lat = selected!.lat;
      lng = selected!.lng;
    }
  }

  Future<void> useGps() async {
    selected = null;
    await LocationChoiceStore.saveSelected(null);
    notifyListeners();
    await load(force: true);
  }

  Future<void> selectLocation(PlaceChoice c) async {
    selected = c;
    await LocationChoiceStore.saveSelected(c);
    recent = await LocationChoiceStore.addRecent(c);
    notifyListeners();
    await load(force: true);
  }

  List<FoodStall> get stalls => List.unmodifiable(_stalls);
  bool get isLoading => _loading;
  bool get isLoaded => _loaded;
  String? get error => _error;

  /// Loads data once (cached). Pass [force] to re-fetch (pull-to-refresh,
  /// after a new crowd report, etc).
  Future<void> load({bool force = false}) async {
    await _ready;
    if (_loading) {
      if (force) _reloadQueued = true; // location changed mid-load: run again after
      return;
    }
    if (_loaded && !force && _stalls.isNotEmpty) return;

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final pos = await LocationService.instance.getCurrent();
      if (selected != null) {
        lat = selected!.lat;
        lng = selected!.lng;
      } else {
        lat = pos.lat;
        lng = pos.lng;
        _resolveGpsLabel(pos.lat, pos.lng); // async, updates the bar when ready
      }

      List<FoodStall> apiStalls = [];
      try {
        apiStalls = await _places.searchNearby(lat, lng);
      } catch (e) {
        _error = e.toString().replaceFirst('Exception: ', '');
      }

      Map<String, FoodStall> fsMap = {};
      try {
        fsMap = await _db.fetchStalls(lat, lng);
      } catch (e) {
        _error ??= 'Could not load community data';
      }

      final merged = <FoodStall>[];
      for (final api in apiStalls) {
        final fs = fsMap.remove(api.id);
        if (fs != null) {
          // Community data (crowd, rating) wins over Google's.
          api.crowd = fs.crowd;
          if (fs.reviewCount > 0) {
            api.rating = fs.rating;
            api.reviewCount = fs.reviewCount;
          }
          if (fs.imageUrl.isNotEmpty) {
            api.imageUrl = fs.imageUrl;
            api.imageUrls = fs.imageUrls;
          }
        }
        merged.add(api);
      }
      // Remaining Firestore docs near the user: community stalls, plus Google places
      // saved earlier (by the old Android app) that the live search did not return.
      for (final s in fsMap.values) {
        if (!s.hasCoordinates || s.distanceInMeters > communityRadiusMeters) {
          continue;
        }
        // Same place already returned live under a different id (e.g. a seeded
        // OpenStreetMap entry vs. the Google place_id): merge, don't duplicate.
        final twin = _findTwin(merged, s);
        if (twin == null) {
          merged.add(s);
        } else {
          twin.crowd = s.crowd;
          if (s.reviewCount > 0 && twin.reviewCount == 0) {
            twin.rating = s.rating;
            twin.reviewCount = s.reviewCount;
          }
        }
      }

      // Stalls with no price at all are not listed.
      merged.removeWhere((s) => s.price == FoodStall.unknownPrice);

      // Nearest first, whatever the source (live results, seeded or community).
      merged.sort((a, b) => a.distanceInMeters.compareTo(b.distanceInMeters));
      // Same name = one entry: the nearest branch (the list is sorted by distance).
      _stalls = uniqueByName(merged);
      _loaded = true;
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
      if (_reloadQueued) {
        _reloadQueued = false;
        load(force: true);
      }
    }
  }

  Future<void> _resolveGpsLabel(double la, double ln) async {
    if (!LocationService.instance.hasRealFix) return;
    final label = await GeocodingService.instance.labelFor(la, ln);
    if (label != null && label != gpsLabel) {
      gpsLabel = label;
      notifyListeners();
    }
  }

  static String _norm(String n) => n.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// An already-listed stall with the same name within ~120 m of [s], if any.
  static FoodStall? _findTwin(List<FoodStall> list, FoodStall s) {
    final n = _norm(s.name);
    if (n.isEmpty) return null;
    for (final o in list) {
      if (_norm(o.name) == n &&
          distanceMeters(o.latitude, o.longitude, s.latitude, s.longitude) < 120) {
        return o;
      }
    }
    return null;
  }

  Future<void> refresh() => load(force: true);

  FoodStall? byId(String id) {
    for (final s in _stalls) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Optimistic local update after a crowd report / review.
  void applyUpdate(String id, {String? crowd, double? rating, int? reviewCount}) {
    final s = byId(id);
    if (s == null) return;
    if (crowd != null) s.crowd = crowd;
    if (rating != null) s.rating = rating;
    if (reviewCount != null) s.reviewCount = reviewCount;
    notifyListeners();
  }

  void clear() {
    _stalls = [];
    _loaded = false;
    notifyListeners();
  }
}
