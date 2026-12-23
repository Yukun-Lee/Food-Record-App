import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_journal/api.dart';
import 'package:food_journal/main.dart';
import 'package:food_journal/nutrition_ui.dart' show FoodTile, WeekStrip;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('缩略图居中，饮水快捷量、今日合计和目标可保存并进入趋势', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final day = dayKey(DateTime.now());
    int total = 0, serving = 500, drinks = 0;
    int? goal;
    Map<String, dynamic> water() => {
      'total_ml': total,
      'goal_ml': goal,
      'serving_ml': serving,
    };
    final api = Api(
      'http://localhost',
      client: MockClient((request) async {
        final body = request.body.isEmpty
            ? null
            : jsonDecode(request.body) as Map;
        final point = {
          'key': day,
          'label': '当日',
          'values': {'water': total},
          'targets': {'water': goal},
          'water_count': drinks,
        };
        final payload = switch (request.url.path) {
          '/meals' => [
            for (var id = 3; id >= 1; id--)
              {
                'id': id,
                'meal_type': '午餐',
                'total_calories': 200,
                'items': [
                  for (
                    var dish = 0;
                    dish <
                        (id == 1
                            ? 4
                            : id == 2
                            ? 1
                            : 3);
                    dish++
                  )
                    {'name': '米饭${dish + 1}', 'grams': 150, 'calories': 200},
                ],
              },
          ],
          '/summary' => {
            'meal_count': 3,
            'total_calories': 600,
            'water': water(),
          },
          '/goals' => {'today': day, 'goal': null, 'water_goal_ml': goal},
          '/water/serving' => {
            'serving_ml': serving = body!['amount_ml'] as int,
          },
          '/water/goal' => {'target_ml': goal = body!['target_ml'] as int},
          '/water/drinks' => () {
            expect(body!['day'], day);
            total += body['amount_ml'] as int;
            drinks++;
            return water();
          }(),
          '/trends' => {
            'anchor': request.url.queryParameters['anchor'],
            'period': request.url.queryParameters['period'],
            'start': day,
            'end': day,
            'points': [],
            'water_points': [point],
          },
          _ => throw StateError(request.url.path),
        };
        return http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: JournalScreen(api: api, username: 'tester', onSignOut: () {}),
      ),
    );
    await tester.pumpAndSettle();

    Finder key(String value) => find.byKey(ValueKey(value));
    final recordButton = key('record-water');
    final servingSettings = find.byTooltip('设置快捷饮水量');
    final settingsIcon = find.descendant(
      of: servingSettings,
      matching: find.byIcon(Icons.tune),
    );
    void expectWaterActions({required double iconSize}) {
      final amount = tester.getRect(key('water-amount-panel'));
      final button = tester.getRect(
        find.descendant(of: recordButton, matching: find.byType(Material)),
      );
      final settings = tester.getRect(servingSettings);
      expect(button.height, closeTo(amount.height * .8, .01));
      expect(button.center.dy, closeTo(amount.center.dy, .01));
      expect(settings.center.dy, closeTo(button.center.dy, .01));
      expect(settings.left - button.right, closeTo(6, .01));
      expect(tester.getSize(settingsIcon), Size.square(iconSize));
    }

    void expectSplitIncludesWater() {
      final overview = tester.getRect(key('home-overview-region'));
      final water = tester.getRect(key('home-water-$day'));
      final meals = tester.getRect(key('home-meals-region'));
      const toolbarHeight = 48;
      final upper = toolbarHeight + meals.top - overview.top;
      final totalHeight = upper + meals.height;
      expect(upper / totalHeight, closeTo(.45, .002));
      expect(meals.height / totalHeight, closeTo(.55, .002));
      expect(water.top, greaterThanOrEqualTo(overview.bottom));
      expect(water.bottom, lessThanOrEqualTo(meals.top));
    }

    expectSplitIncludesWater();
    final strip = tester.getRect(key('meal-thumbnail-strip'));
    final first = tester.getRect(key('meal-thumbnail-1'));
    final last = tester.getRect(key('meal-thumbnail-3'));
    expect(first.left - strip.left, closeTo(strip.right - last.right, .1));
    expect(first.left, greaterThan(strip.left));
    expect(
      tester.widget<ListView>(key('meal-thumbnail-strip')).physics,
      isA<NeverScrollableScrollPhysics>(),
    );
    expect(
      tester.getRect(key('home-water-$day')).bottom,
      lessThanOrEqualTo(tester.getTopLeft(key('home-meals-region')).dy),
    );
    expect(
      strip.bottom,
      lessThan(tester.getTopLeft(find.byTooltip('添加记录')).dy),
    );

    final amountPanel = tester.getRect(key('water-amount-panel'));
    final actionsPanel = tester.getRect(key('water-actions-panel'));
    expect(amountPanel.right, lessThan(actionsPanel.left));
    expect(amountPanel.height, closeTo(actionsPanel.height, .01));
    expect(amountPanel.top, closeTo(actionsPanel.top, .01));
    expect(amountPanel.height, 72);
    expectWaterActions(iconSize: 23);
    expect(recordButton.hitTestable(), findsOneWidget);
    expect(tester.getSize(recordButton).width, greaterThan(100));
    expect(
      tester.widget<CustomPaint>(key('water-button-artwork')).size,
      const Size.square(23),
    );
    expect(tester.widget<Text>(find.text('+ 500 mL')).style?.fontSize, 14);

    final calendar = find.byType(WeekStrip);
    final monday = find.descendant(of: calendar, matching: find.text('一'));
    final todayNumber = find.descendant(
      of: calendar,
      matching: find.text('${DateTime.now().day}'),
    );
    expect(tester.widget<Text>(monday).style?.fontSize, 14);
    expect(tester.widget<Text>(todayNumber).style?.fontSize, 18);

    final tiles = find.byType(FoodTile);
    final detailList = find.byKey(const PageStorageKey('foods-1'));
    final detail = tester.getRect(detailList);
    expect(
      tester.getRect(tiles.at(2)).bottom,
      lessThanOrEqualTo(detail.bottom + .1),
    );
    final fourth = find.byWidgetPredicate(
      (widget) => widget is FoodTile && widget.food['name'] == '米饭4',
    );
    expect(fourth.hitTestable(), findsNothing);
    await tester.drag(detailList, const Offset(0, -90));
    await tester.pumpAndSettle();
    expect(fourth.hitTestable(), findsOneWidget);
    final cardHeight = tester.getSize(find.byKey(const ValueKey(1))).height;
    await tester.tap(key('meal-thumbnail-2'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey(2))).height,
      closeTo(cardHeight, .01),
    );
    await tester.tap(key('meal-thumbnail-1'));
    await tester.pumpAndSettle();

    Future<void> enterVolume(int amount) async {
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(field, amount.toString());
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
    }

    await tester.tap(servingSettings);
    await enterVolume(350);
    expect(find.text('+ 350 mL'), findsOneWidget);
    await tester.tap(key('record-water'));
    await tester.pumpAndSettle();
    expect(find.text('350 mL · 未设目标', findRichText: true), findsOneWidget);

    await tester.tap(find.text('目标设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置饮水目标'));
    await enterVolume(1800);
    expect(find.text('每日饮水目标 · 1800 mL'), findsOneWidget);

    await tester.tap(find.text('趋势'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换趋势指标'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('饮水量').last);
    await tester.pumpAndSettle();
    expect(find.text('已记录饮水量'), findsOneWidget);
    expect(find.text('350 mL'), findsOneWidget);
    expect(find.text('1 次饮水记录'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('返回今日餐食'));
    await tester.pumpAndSettle();
    expect(find.text('350 / 1800 mL', findRichText: true), findsOneWidget);
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    expectSplitIncludesWater();
    expectWaterActions(iconSize: 20);
    expect(key('record-water').hitTestable(), findsOneWidget);
    expect(find.text('调整份量与营养').hitTestable(), findsOneWidget);
    expect(
      tester.getRect(key('meal-thumbnail-strip')).bottom,
      lessThan(tester.getTopLeft(find.byTooltip('添加记录')).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
