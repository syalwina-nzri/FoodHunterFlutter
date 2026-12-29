import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' show Placemark;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foodhunteruitm/models/place_choice.dart';
import 'package:foodhunteruitm/services/geocoding_service.dart';
import 'package:foodhunteruitm/services/location_choice_store.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('PlaceChoice survives encode/decode', () {
    const c = PlaceChoice(label: 'Seksyen 7, Shah Alam', lat: 3.07, lng: 101.49);
    final back = PlaceChoice.decode(c.encode())!;
    expect(back.label, c.label);
    expect(back.lat, c.lat);
    expect(back.lng, c.lng);
    expect(PlaceChoice.decode('not json'), isNull);
    expect(PlaceChoice.decode(null), isNull);
  });

  test('selected location is saved and cleared (null = use GPS)', () async {
    expect(await LocationChoiceStore.selected(), isNull);
    await LocationChoiceStore.saveSelected(PlaceChoice.uitm);
    expect((await LocationChoiceStore.selected())!.label, 'UiTM Shah Alam');
    await LocationChoiceStore.saveSelected(null);
    expect(await LocationChoiceStore.selected(), isNull);
  });

  test('recent list is newest-first, de-duplicated and capped', () async {
    for (var i = 0; i < 7; i++) {
      await LocationChoiceStore.addRecent(
          PlaceChoice(label: 'Place $i', lat: 3.0 + i * 0.01, lng: 101.5));
    }
    // Same spot again (a few metres away) moves it to the front, no duplicate.
    final list = await LocationChoiceStore.addRecent(
        const PlaceChoice(label: 'Place 4 again', lat: 3.04001, lng: 101.5));
    expect(list.length, LocationChoiceStore.maxRecent);
    expect(list.first.label, 'Place 4 again');
    expect(list.where((c) => c.isSameSpot(list.first)).length, 1);
  });

  test('placemark is formatted as "area, city"', () {
    expect(
        GeocodingService.formatPlacemark(
            Placemark(subLocality: 'Seksyen 7', locality: 'Shah Alam', street: 'Jalan X')),
        'Seksyen 7, Shah Alam');
    expect(GeocodingService.formatPlacemark(Placemark(locality: 'Kuala Lumpur')),
        'Kuala Lumpur');
    expect(GeocodingService.formatPlacemark(Placemark()), isNull);
  });
}
