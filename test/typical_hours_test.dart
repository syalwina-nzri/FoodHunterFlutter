import 'package:flutter_test/flutter_test.dart';
import 'package:foodhunteruitm/core/typical_hours.dart';

void main() {
  test('guesses from the name, or gives nothing', () {
    expect(typicalHours('Nasi Lemak Trojan'), '07:00 - 14:00');
    expect(typicalHours('KFC'), '08:00 - 23:00');
    expect(typicalHours('E MART'), isNull);
    expect(typicalHours('DC'), isNull);
  });
}
