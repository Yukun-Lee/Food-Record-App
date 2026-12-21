import 'package:flutter_test/flutter_test.dart';
import 'package:food_journal/main.dart';

void main() {
  test('重量变化按比例更新营养，未知保持未知', () {
    final food = FoodDraft({
      'name': '米饭',
      'grams': 100,
      'calories': 116,
      'protein': 2.6,
      'fat': null,
      'carbs': 25.3
    });
    // 模拟用户逐字输入 150，避免每次四舍五入累积误差。
    for (final grams in [1.0, 15.0, 150.0]) {
      food.changeGrams(grams);
    }
    expect(double.parse(food.calories.text), 174);
    expect(double.parse(food.nutrients['protein']!.text), 3.9);
    expect(food.nutrients['fat']!.text, '');
    expect(double.parse(food.nutrients['carbs']!.text), 37.95);
    food.changeGrams(0);
    expect(double.parse(food.calories.text), 174);
    food.calories.text = '200';
    food.changeGrams(300);
    expect(double.parse(food.calories.text), 400);
    food.dispose();
  });
}
