import 'package:flutter_test/flutter_test.dart';
import 'package:foodhunteruitm/core/food_filters.dart';
import 'package:foodhunteruitm/core/uitm_email.dart';
import 'package:foodhunteruitm/models/food_stall.dart';

void main() {
  FoodStall s(String name, [String price = 'RM 7']) =>
      FoodStall(id: name, name: name, location: 'x', price: price);

  test('food type is read from the name', () {
    expect(matchesFoodType(s('Nasi Kandar Saddam'), 'Rice'), isTrue);
    expect(matchesFoodType(s('Mee Tarik Muslim'), 'Noodles'), isTrue);
    expect(matchesFoodType(s('Steak House'), 'Drinks & Cafe'), isFalse);
    expect(matchesFoodType(s('Anything'), 'Any Food'), isTrue);
  });

  test('price range uses the lowest price', () {
    expect(matchesPrice(s('a', 'Est. RM 4-12'), 'Up to RM 5'), isTrue);
    expect(matchesPrice(s('a', 'RM 10-20'), 'RM 5-10'), isTrue);
    expect(matchesPrice(s('a', 'Price N/A'), 'Above RM 10'), isFalse);
  });

  test('only UiTM emails may register', () {
    expect(isUitmEmail('2025158117@student.uitm.edu.my'), isTrue);
    expect(isUitmEmail('lecturer@uitm.edu.my'), isTrue);
    expect(isUitmEmail('someone@gmail.com'), isFalse);
    expect(isUitmEmail('a@uitm.edu.my.evil.com'), isFalse);
  });
}
