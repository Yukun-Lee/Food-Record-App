import 'package:flutter_test/flutter_test.dart';
import 'package:food_journal/meal_time.dart';

void main() {
  test('20:23 defaults to dinner', () {
    expect(defaultMealType(DateTime(2026, 12, 9, 20, 23)), '晚餐');
  });
  test('local meal boundaries', () {
    final cases = {
      0: '加餐',
      4: '加餐',
      5: '早餐',
      10: '早餐',
      11: '午餐',
      14: '午餐',
      15: '加餐',
      16: '加餐',
      17: '晚餐',
      21: '晚餐',
      22: '加餐',
      23: '加餐'
    };
    cases.forEach((hour, expected) =>
        expect(defaultMealType(DateTime(2026, 12, 9, hour)), expected));
  });
}
