import 'package:shared_preferences/shared_preferences.dart';

import '../models/place_choice.dart';

/// Remembers the chosen search location and the last few places used.
class LocationChoiceStore {
  static const _selectedKey = 'loc_selected'; // absent = use GPS
  static const _recentKey = 'loc_recent';
  static const maxRecent = 5;

  static Future<PlaceChoice?> selected() async =>
      PlaceChoice.decode((await SharedPreferences.getInstance()).getString(_selectedKey));

  static Future<void> saveSelected(PlaceChoice? c) async {
    final p = await SharedPreferences.getInstance();
    if (c == null) {
      await p.remove(_selectedKey);
    } else {
      await p.setString(_selectedKey, c.encode());
    }
  }

  static Future<List<PlaceChoice>> recent() async {
    final raw = (await SharedPreferences.getInstance()).getStringList(_recentKey) ?? const [];
    return raw.map(PlaceChoice.decode).whereType<PlaceChoice>().toList();
  }

  /// Puts [c] first in the recent list (de-duplicated by spot, max [maxRecent]).
  static Future<List<PlaceChoice>> addRecent(PlaceChoice c) async {
    final list = await recent();
    list.removeWhere(c.isSameSpot);
    list.insert(0, c);
    final trimmed = list.take(maxRecent).toList();
    await (await SharedPreferences.getInstance())
        .setStringList(_recentKey, trimmed.map((e) => e.encode()).toList());
    return trimmed;
  }
}
