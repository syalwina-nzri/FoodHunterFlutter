import 'package:flutter_test/flutter_test.dart';
import 'package:foodhunteruitm/models/food_stall.dart';

void main() {
  group('FoodStall.isOpenAt', () {
    final noon = DateTime(2026, 1, 1, 12, 0);
    final lateNight = DateTime(2026, 1, 1, 23, 30);

    test('inside normal hours', () {
      expect(FoodStall.isOpenAt('7:00am – 3:00pm', noon), isTrue);
    });
    test('outside normal hours', () {
      expect(FoodStall.isOpenAt('7:00am – 11:00am', noon), isFalse);
    });
    test('24 hours', () {
      expect(FoodStall.isOpenAt('Open 24 hours', lateNight), isTrue);
    });
    test('hours spanning midnight', () {
      expect(FoodStall.isOpenAt('6:00pm – 2:00am', lateNight), isTrue);
    });
    test('after midnight in a range that started in the evening', () {
      expect(FoodStall.isOpenAt('5:00 PM – 3:00 AM', DateTime(2026, 1, 1, 2)), isTrue);
      expect(FoodStall.isOpenAt('5:00 PM – 3:00 AM', DateTime(2026, 1, 1, 4)), isFalse);
    });
    test('unknown / closed', () {
      expect(FoodStall.isOpenAt('Unknown', noon), isFalse);
      expect(FoodStall.isOpenAt('Closed', noon), isFalse);
    });
    test('12pm / 12am edge cases', () {
      expect(FoodStall.isOpenAt('12:00pm - 1:00pm', noon), isTrue);
      expect(FoodStall.isOpenAt('12:00am - 6:00am', DateTime(2026, 1, 1, 0, 30)), isTrue);
    });
  });

  test('distance formatting', () {
    expect((FoodStall(id: '1', name: 'a', distanceInMeters: 250)).distance, '250 m');
    expect((FoodStall(id: '1', name: 'a', distanceInMeters: 1250)).distance, '1.3 km');
  });
}
