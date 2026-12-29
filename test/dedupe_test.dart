import 'package:flutter_test/flutter_test.dart';
import 'package:foodhunteruitm/core/dedupe.dart';
import 'package:foodhunteruitm/models/food_stall.dart';

void main() {
  test('keeps the first of each name; same address alone is not a duplicate', () {
    FoodStall s(String id, String name) =>
        FoodStall(id: id, name: name, location: 'Jalan Plumbum');
    final out = uniqueByName([
      s('1', 'KFC'),
      s('2', 'Kfc'),
      s('3', 'RESTAURANT HAJI QASIM BISTRO'),
      s('4', 'Restoran Haji Qasim Bistro'),
      s('5', 'Subway'),
    ]);
    expect(out.map((e) => e.id), ['1', '3', '5']);
  });
}
