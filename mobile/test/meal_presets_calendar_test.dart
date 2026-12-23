import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_journal/api.dart';
import 'package:food_journal/main.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response jsonResponse(Object? body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('营养预设可搜索，按当前克数带入并可编辑保存', (tester) async {
    phone(tester);
    Map<String, dynamic>? saved;
    final day = DateTime(2026, 12, 21);
    final api = Api(
      'http://localhost',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/meals');
        saved = jsonDecode(request.body) as Map<String, dynamic>;
        return jsonResponse({'id': 1, 'day': dayKey(day)});
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<Map<String, dynamic>>(
                context,
                MaterialPageRoute(
                  builder: (_) => MealEditor(
                    api: api,
                    day: day,
                    draft: const {
                      'items': [
                        {'grams': 150},
                      ],
                    },
                  ),
                ),
              ),
              child: const Text('打开编辑器'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开编辑器'));
    await tester.pumpAndSettle();

    Finder field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );
    Future<void> scrollTo(Finder finder) => tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    String fieldValue(String label) =>
        tester.widget<TextField>(field(label)).controller!.text;

    await scrollTo(find.text('选用营养预设'));
    expect(find.text('选用营养预设').hitTestable(), findsOneWidget);
    await tester.tap(find.text('选用营养预设'));
    await tester.pumpAndSettle();
    await tester.enterText(field('搜索食物'), '米饭');
    await tester.pumpAndSettle();
    expect(find.text('白米饭（熟）'), findsOneWidget);
    expect(find.text('水煮鸡蛋'), findsNothing);
    await tester.tap(find.text('白米饭（熟）'));
    await tester.pumpAndSettle();
    await scrollTo(field('热量'));
    expect(fieldValue('热量'), '195.00');
    expect(fieldValue('预估重量'), '150');
    await tester.ensureVisible(field('预估重量'));
    await tester.enterText(field('预估重量'), '200');
    expect(fieldValue('热量'), '260.00');
    await tester.enterText(field('热量'), '255');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, '确认并保存');
    await scrollTo(save);
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saved?['items'], [
      {
        'name': '白米饭（熟）',
        'category': 'grain',
        'source_index': null,
        'grams': 200.0,
        'calories': 255.0,
        'protein': 5.38,
        'fat': .56,
        'carbs': 56.34,
      },
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('首页月历按月标记记录并可切换到选中的日期', (tester) async {
    phone(tester);
    final today = DateTime.now();
    final firstMonth = DateTime(today.year, today.month);
    final secondMonth = DateTime(today.year, today.month + 1);
    final firstRecordedDay = DateTime(today.year, today.month, 3);
    final secondRecordedDay = DateTime(secondMonth.year, secondMonth.month, 7);
    final next = Completer<http.Response>();
    String? selectedDay;
    final api = Api(
      'http://localhost',
      client: MockClient((request) async {
        return switch (request.url.path) {
          '/meals' => () {
            selectedDay = request.url.queryParameters['day'];
            return jsonResponse([]);
          }(),
          '/summary' => jsonResponse({'meal_count': 0}),
          '/meals/recorded-days' =>
            request.url.queryParameters['month'] == dayKey(firstMonth)
                ? jsonResponse([dayKey(firstRecordedDay)])
                : next.future,
          _ => throw StateError(request.url.path),
        };
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: JournalScreen(api: api, username: 'tester', onSignOut: () {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('选择日期'));
    await tester.pumpAndSettle();
    Finder dot(DateTime day) =>
        find.byKey(ValueKey('meal-calendar-record-${dayKey(day)}'));
    expect(dot(firstRecordedDay), findsOneWidget);
    expect(dot(secondRecordedDay), findsNothing);

    await tester.tap(find.byTooltip('下个月'));
    await tester.pumpAndSettle();
    expect(find.text('正在加载记录标记…'), findsOneWidget);
    expect(dot(firstRecordedDay), findsNothing);
    next.complete(jsonResponse([dayKey(secondRecordedDay)]));
    await tester.pumpAndSettle();
    expect(dot(secondRecordedDay), findsOneWidget);
    await tester.tap(
      find.byKey(ValueKey('meal-calendar-day-${dayKey(secondRecordedDay)}')),
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(selectedDay, dayKey(secondRecordedDay));
    expect(find.text('回到今天'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final status in [404, 422]) {
    testWidgets('旧版后端返回 $status 时使用月趋势标记餐食日期', (tester) async {
      phone(tester);
      final today = DateTime.now();
      final month = DateTime(today.year, today.month);
      final recorded = dayKey(month);
      final empty = dayKey(DateTime(today.year, today.month, 2));
      final api = Api(
        'http://localhost',
        client: MockClient((request) async {
          if (request.url.path == '/trends') {
            expect(request.url.queryParameters, {
              'period': 'month',
              'anchor': recorded,
            });
          }
          return switch (request.url.path) {
            '/meals' => jsonResponse([]),
            '/summary' => jsonResponse({'meal_count': 0}),
            '/meals/recorded-days' => http.Response(
              '{"detail":"Not available"}',
              status,
            ),
            '/trends' => jsonResponse({
              'points': [
                {'key': recorded, 'meal_count': 2},
                {'key': empty, 'meal_count': 0},
              ],
            }),
            _ => throw StateError(request.url.path),
          };
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: JournalScreen(api: api, username: 'tester', onSignOut: () {}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('选择日期'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('meal-calendar-record-$recorded')),
        findsOneWidget,
      );
      expect(find.byKey(ValueKey('meal-calendar-record-$empty')), findsNothing);
      expect(find.text('记录标记加载失败，点击重试'), findsNothing);
    });
  }
}
