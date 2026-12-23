import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_journal/api.dart';
import 'package:food_journal/food_catalog.dart';
import 'package:food_journal/main.dart' show JournalScreen;
import 'package:food_journal/meal_carousel.dart';
import 'package:food_journal/meal_editor.dart';
import 'package:food_journal/nutrition_ui.dart' show FoodTile, MealPhoto, WeekStrip, accent;
import 'package:food_journal/record_entry.dart';
import 'package:food_journal/trends_screen.dart';
import 'package:image/image.dart' as image;
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

class _PhotoApi extends Api {
  _PhotoApi() : super('http://localhost');

  final response = Completer<Map<String, dynamic>>();
  bool requested = false;

  @override
  Future<Map<String, dynamic>> analyze(Uint8List bytes, String filename) {
    expect(bytes, isNotEmpty);
    requested = true;
    return response.future;
  }
}

class _TestGalleryPicker extends ImagePickerPlatform {
  @override
  Future<LostDataResponse> getLostData() async => LostDataResponse.empty();

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    expect(source, ImageSource.gallery);
    return XFile.fromData(image.encodeJpg(image.Image(width: 4, height: 4)));
  }
}

Map<String, dynamic> food(int i) => {
      'name': '米饭$i',
      'grams': 150,
      'calories': 174,
      'protein': 3.9,
      'fat': 0.5,
      'carbs': 38
    };
Map<String, dynamic> meal(int id) => {
      'id': id,
      'day': '2026-12-13',
      'meal_type': '晚餐',
      'total_calories': 174,
      'note': '',
      'items': List.generate(20, food)
    };
Api offline() => Api('http://localhost',
    client: MockClient((_) async => http.Response('{}', 200)));
void narrow(WidgetTester tester, {double width = 320}) {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget page(Widget child, {double scale = 1}) => MaterialApp(
    builder: (ctx, c) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(scale)),
        child: c!),
    home: child);
void expectHomeSplit(WidgetTester tester) {
  final screenWidth =
      tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final topSpace = screenWidth >= 500 ? 12.0 : 8.0;
  expect(tester.getTopLeft(find.byType(AppBar)).dy, closeTo(topSpace, .01));
  final overview = tester.getRect(
    find.byKey(const ValueKey('home-overview-region')),
  );
  final meals = tester.getRect(find.byKey(const ValueKey('home-meals-region')));
  const toolbarHeight = 48.0;
  final total = toolbarHeight + overview.height + meals.height;
  expect(overview.bottom, closeTo(meals.top, .01));
  expect((toolbarHeight + overview.height) / total, closeTo(.45, .002));
  expect(meals.height / total, closeTo(.55, .002));
}

void main() {
  test('食物匹配覆盖误配、别名、形状与混合菜示意', () {
    for (final e in {
      '水煮西兰花': 'broccoli',
      '水煮西蓝花': 'broccoli',
      '蒜香虾仁': 'shrimp',
      '煎鸡丁': 'chicken_dice',
      '烤南瓜片': 'pumpkin',
      '水煮鸡蛋': 'boiled_egg',
      '番茄炒鸡蛋': 'tomato_egg',
      '宫保鸡丁': 'kung_pao',
      '鱼香肉丝': 'pork',
      '鸡胸肉': 'chicken_breast',
      '酸奶': 'yogurt'
    }.entries) {
      expect(matchFood(e.key, 'drink').key, e.value, reason: e.key);
    }
    expect(matchFood('番茄牛腩').illustrative, isTrue);
    expect(matchFood('鱼香肉丝').illustrative, isTrue);
    expect(matchFood('咖喱鸡肉').illustrative, isTrue);
    expect(matchFood('未知菜品').key, 'generic');
    expect(matchFood('水煮西兰花').illustrative, isFalse);
    expect(matchFood('煎蛋').illustrative, isFalse);
    expect(foodSheets.values.expand((v) => v).toSet().length, 54);
  });
  test('大照片按长边缩小并拒绝无效图片', () {
    final source = image.Image(width: 2000, height: 1000);
    final out = normalizeMealPhoto(image.encodePng(source));
    final result = image.decodeJpg(out)!;
    expect(result.width, 1600);
    expect(result.height, 800);
    expect(
        () => normalizeMealPhoto(
                image.encodePng(image.Image(width: 4, height: 4)))
            .length,
        returnsNormally);
    expect(() => normalizeMealPhoto(Uint8List(0)),
        throwsA(isA<FormatException>()));
  });
  testWidgets('餐卡每次横滑只翻一页，内部可纵向滚动，删除后定位邻餐', (t) async {
    narrow(t);
    var meals = [meal(3), meal(2), meal(1)];
    Widget carousel() => page(Scaffold(
        body: SizedBox(
            height: 620,
            child: MealCarousel(
                api: offline(),
                meals: meals,
                onEdit: (_) {},
                onDelete: (_) {}))));
    await t.pumpWidget(carousel());
    await t.pumpAndSettle();
    final deck = find.byKey(const ValueKey('meal-deck-swipe'));
    Finder card(int id) => find.descendant(
        of: find.byKey(ValueKey(id)), matching: find.byType(MealCard));
    int front() =>
        t.widgetList<MealCard>(find.byType(MealCard)).last.meal['id'];
    expect(front(), 3);
    expect(card(1), findsNothing);
    expect(card(2), findsNothing);
    final firstList = find.byKey(const PageStorageKey('foods-3'));
    final first = t.widget<ListView>(firstList).controller!;
    await t.drag(firstList, const Offset(0, -350));
    await t.pumpAndSettle();
    expect(first.offset, greaterThan(0));
    final offset = first.offset;
    final firstRect = t.getRect(card(3));
    final longSwipe =
        await t.startGesture(t.getCenter(deck), kind: PointerDeviceKind.mouse);
    await longSwipe.moveBy(const Offset(-320, 0));
    await longSwipe.moveBy(const Offset(-400, 0));
    await t.pump();
    expect(front(), 3);
    expect(t.getRect(card(3)), firstRect);
    await longSwipe.up();
    await t.pumpAndSettle();
    expect(front(), 2);
    expect(card(3), findsNothing);
    expect(card(1), findsNothing);
    await t.drag(deck, const Offset(-260, 0));
    await t.pumpAndSettle();
    expect(front(), 1);
    expect(card(3), findsNothing);
    expect(card(2), findsNothing);
    await t.fling(deck, const Offset(640, 0), 3800);
    await t.pumpAndSettle();
    expect(front(), 2);
    await t.drag(deck, const Offset(8, 0));
    await t.pumpAndSettle();
    expect(front(), 2);
    final canceled = await t.startGesture(t.getCenter(deck));
    await canceled.moveBy(const Offset(120, 0));
    await canceled.cancel();
    await t.pumpAndSettle();
    expect(front(), 2);
    await t.drag(deck, const Offset(260, 0));
    await t.pumpAndSettle();
    expect(t.widget<ListView>(firstList).controller!.offset, offset);
    await t.drag(deck, const Offset(260, 0));
    await t.pumpAndSettle();
    expect(front(), 3);
    meals = [meal(2), meal(1)];
    await t.pumpWidget(carousel());
    await t.pumpAndSettle();
    expect(front(), 2);
    meals = [meal(2)];
    await t.pumpWidget(carousel());
    await t.pumpAndSettle();
    expect(find.byType(MealCard), findsOneWidget);
    expect(find.byKey(const ValueKey('meal-thumbnail-strip')), findsNothing);
    meals = [];
    await t.pumpWidget(carousel());
    await t.pumpAndSettle();
    expect(find.byType(MealCard), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('保存目标后首页用新目标，校验和保存失败保留表单', (t) async {
    narrow(t);
    var attempts = 0;
    Map<String, dynamic>? targets;
    final api = Api('http://localhost', client: MockClient((request) async {
      final date = request.url.queryParameters['day'];
      switch (request.url.path) {
        case '/meals':
          return http.Response('[]', 200);
        case '/summary':
          return http.Response(
              jsonEncode({
                'day': date,
                'meal_count': 1,
                'total_calories': 1500,
                'total_protein': null,
                'total_fat': 0,
                'total_carbs': 40,
                'targets': targets,
              }),
              200);
        case '/goals':
          if (request.method == 'PUT') {
            attempts++;
            if (attempts == 1) {
              return http.Response('{"detail":"保存失败"}', 503,
                  headers: {'content-type': 'application/json; charset=utf-8'});
            }
            targets = (jsonDecode(request.body) as Map<String, dynamic>)
              ..remove('effective_day');
          }
          return http.Response(
              jsonEncode({
                'today': '2026-12-13',
                'goal': targets == null
                    ? null
                    : {'effective_day': '2026-12-13', 'targets': targets},
              }),
              200);
        default:
          throw StateError(request.url.path);
      }
    }));
    await t.pumpWidget(
        page(JournalScreen(api: api, username: 'tester', onSignOut: () {})));
    await t.pumpAndSettle();
    await t.tap(find.text('设置营养目标'));
    await t.pumpAndSettle();
    final save = find.text('保存目标');
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    expect(attempts, 0);
    for (final entry in {
      'calories': '2000',
      'protein': '100',
      'fat': '65',
      'carbs': '250'
    }.entries) {
      final field = find.byKey(ValueKey('goal-${entry.key}'));
      await t.ensureVisible(field);
      await t.enterText(field, entry.value);
    }
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    expect(find.text('保存失败'), findsOneWidget);
    final calories =
        t.widget<TextFormField>(find.byKey(const ValueKey('goal-calories')));
    expect(calories.controller!.text, '2000');
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('返回今日餐食'));
    await t.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('1500 / 2000 kcal'), findsOneWidget);
    expect(find.text('未记录 / 100 g'), findsOneWidget);
    expect(find.text('0 / 65 g'), findsOneWidget);
    double? progress(String metric) => t
        .widget<LinearProgressIndicator>(
          find.byKey(ValueKey('daily-$metric-progress')),
        )
        .value;
    expect(progress('calories'), .75);
    expect(progress('protein'), 0);
    expect(progress('fat'), 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('小屏首页餐卡放在一屏内，目标使用等宽进度底条', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPadding);
    Map<String, int>? targets = {
      'calories': 2000,
      'protein': 70,
      'fat': 20,
      'carbs': 200,
    };
    final api = Api(
      'http://localhost',
      client: MockClient((request) async {
        final body = switch (request.url.path) {
          '/meals' => [
            meal(3),
            {...meal(2), 'analysis_id': 'fixture', 'note': '拍照估算'},
          ],
          '/summary' => {
            'meal_count': 2,
            'total_calories': 774,
            'total_protein': 47.2,
            'total_fat': 37.1,
            'total_carbs': 61.4,
            'targets': targets,
          },
          _ => null,
        };
        return body == null
            ? http.Response('', 404)
            : http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    );
    await t.pumpWidget(
      page(JournalScreen(api: api, username: 'tester', onSignOut: () {})),
    );
    await t.pumpAndSettle();

    final deck = find.byType(MealCarousel);
    final add = find.byTooltip('添加记录');
    final edit = find.byKey(const ValueKey(2));
    final original = find.descendant(of: edit, matching: find.text('查看原照片'));
    final detail = find.byKey(const PageStorageKey('foods-2'));
    final photo = find.byKey(const ValueKey('meal-preview-2'));
    final adjust = find.descendant(of: edit, matching: find.text('调整份量与营养'));
    Finder progress(String metric) =>
        find.byKey(ValueKey('daily-$metric-progress'));
    void expectOneScreen() {
      expectHomeSplit(t);
      expect(t.getSize(find.byType(WeekStrip)).height, greaterThanOrEqualTo(48));
      expect(
        find.ancestor(of: deck, matching: find.byType(Scrollable)),
        findsNothing,
      );
      expect(t.getBottomLeft(deck).dy, lessThan(t.getTopLeft(add).dy));
      expect(original.hitTestable(), findsOneWidget);
      expect(adjust.hitTestable(), findsOneWidget);
      expect(t.getTopRight(photo).dx, lessThan(t.getTopLeft(detail).dx));
      expect(t.getTopLeft(original).dy, greaterThan(t.getTopLeft(detail).dy));
      expect(t.getSize(detail).height, greaterThan(48));
      final strip = find.byKey(const ValueKey('meal-thumbnail-strip'));
      expect(t.getBottomLeft(strip).dy, lessThan(t.getTopLeft(add).dy));
      expect(find.byKey(const ValueKey('meal-thumbnail-2')).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    }

    expectOneScreen();
    expect(find.text('774 / 2000 kcal'), findsOneWidget);
    expect(find.text('47.2 / 70 g'), findsOneWidget);
    expect(find.text('37.1 / 20 g'), findsOneWidget);
    expect(
      t.widget<LinearProgressIndicator>(progress('calories')).value,
      closeTo(.387, .001),
    );
    expect(t.widget<LinearProgressIndicator>(progress('fat')).value, 1);
    expect(
      t.getSize(progress('protein')).width,
      t.getSize(progress('fat')).width,
    );
    expect(
      t.getSize(progress('fat')).width,
      t.getSize(progress('carbs')).width,
    );

    final returnToday = find.text('回到今天');
    expect(returnToday, findsNothing);
    final today = DateTime.now();
    final otherDay = DateTime(
      today.year, today.month, today.day + (today.weekday == 7 ? -1 : 1),
    );

    void expectHighlighted(DateTime date) {
      final dayTile = find.byWidgetPredicate(
        (widget) => widget is Semantics &&
            widget.properties.label == '${date.month}月${date.day}日' &&
            widget.properties.selected == true,
      );
      final highlight = find.descendant(
        of: dayTile,
        matching: find.byWidgetPredicate(
          (widget) => widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color == accent,
        ),
      );
      const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
      expect(highlight, findsOneWidget);
      for (final text in [weekdays[date.weekday - 1], '${date.day}']) {
        final label = find.descendant(of: highlight, matching: find.text(text));
        expect(label, findsOneWidget);
        expect(t.widget<Text>(label).style?.color, Colors.white);
      }
    }

    expectHighlighted(today);
    await t.tap(find.descendant(
      of: find.byType(WeekStrip),
      matching: find.text('${otherDay.day}'),
    ));
    await t.pumpAndSettle();
    expect(returnToday.hitTestable(), findsOneWidget);
    expectHighlighted(otherDay);
    targets = null;
    await t.tap(returnToday);
    await t.pumpAndSettle();
    expect(returnToday, findsNothing);
    expectHighlighted(today);
    expectOneScreen();
    expect(find.text('774 kcal'), findsOneWidget);
    expect(find.text('47.2 g'), findsOneWidget);
    expect(t.widget<LinearProgressIndicator>(progress('protein')).value, 0);

    await t.drag(detail, const Offset(0, -100));
    await t.pumpAndSettle();
    expect(t.widget<ListView>(detail).controller!.offset, greaterThan(0));

    t.view.physicalSize = const Size(390, 844);
    await t.pumpWidget(
      page(
        JournalScreen(api: api, username: 'tester', onSignOut: () {}),
        scale: 1.6,
      ),
    );
    await t.pumpAndSettle();
    expectOneScreen();
  });

  testWidgets('桌面首页按 45% 和 55% 分区，固定餐卡容纳三条明细', (t) async {
    narrow(t, width: 620);
    final short = {
      ...meal(1),
      'analysis_id': 'fixture',
      'items': [
        {...food(1), 'name': '砂锅鸡杂（含金针菇、青椒、洋葱等）'},
      ],
    };
    final api = Api(
      'http://localhost',
      client: MockClient((request) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(switch (request.url.path) {
              '/meals' => [
                {
                  ...meal(2),
                  'items': List.generate(20, (i) => {
                    ...food(i), 'protein': null, 'fat': null, 'carbs': null,
                  }),
                },
                short,
              ],
              '/summary' => {'meal_count': 2, 'total_calories': 348},
              _ => null,
            }),
          ),
          200,
        );
      }),
    );

    final deck = find.byType(MealCarousel);
    final add = find.byTooltip('添加记录');
    Finder photo(int id) => find.byKey(ValueKey('meal-preview-$id'));
    Finder details(int id) => find.byKey(PageStorageKey('foods-$id'));
    int active() =>
        t.widgetList<MealCard>(find.byType(MealCard)).last.meal['id'] as int;

    for (final height in [880.0, 1100.0]) {
      t.view.physicalSize = Size(620, height);
      await t.pumpWidget(
        page(JournalScreen(api: api, username: 'tester', onSignOut: () {})),
      );
      await t.pumpAndSettle();
      expectHomeSplit(t);
      expect(t.getSize(find.byType(WeekStrip)).height, greaterThanOrEqualTo(60));
      final deckHeight = t.getSize(deck).height;
      final mealRegion = find.byKey(const ValueKey('home-meals-region'));
      expect(
        t.getBottomLeft(deck).dy,
        closeTo(t.getBottomLeft(mealRegion).dy - 5, .1),
      );
      expect(deckHeight, greaterThan(t.getSize(mealRegion).height * .8));
      expect(t.getBottomLeft(deck).dy, lessThan(t.getTopLeft(add).dy));
      expect(active(), 1);
      expect(t.getTopRight(photo(1)).dx, lessThan(t.getTopLeft(details(1)).dx));
      expect(find.text('砂锅鸡杂（含金针菇、青椒、洋葱等）').hitTestable(), findsOneWidget);
      expect(find.text('查看原照片').hitTestable(), findsOneWidget);
      final cardHeight = t.getSize(find.byKey(const ValueKey(1))).height;
      expect(t.widget<MealPhoto>(find.byType(MealPhoto)).size, greaterThan(172));
      final strip = find.byKey(const ValueKey('meal-thumbnail-strip'));
      expect(
        t.getTopLeft(strip).dy - t.getBottomLeft(find.byKey(const ValueKey(1))).dy,
        closeTo(12, .1),
      );
      expect(t.getBottomLeft(strip).dy, lessThan(t.getTopLeft(add).dy));

      await t.tap(find.byKey(const ValueKey('meal-thumbnail-2')));
      await t.pumpAndSettle();
      expect(active(), 2);
      expect(t.getSize(deck).height, deckHeight);
      expect(t.getSize(find.byKey(const ValueKey(2))).height, closeTo(cardHeight, .01));
      final position = t.widget<ListView>(details(2)).controller!.position;
      position.jumpTo(0);
      await t.pumpAndSettle();
      final viewport = t.getRect(details(2));
      final tiles = find.byType(FoodTile);
      expect(t.getRect(tiles.at(2)).bottom, lessThanOrEqualTo(viewport.bottom + .1));
      final fourth = find.byWidgetPredicate(
        (widget) => widget is FoodTile && widget.food['name'] == '米饭3',
      );
      expect(fourth.hitTestable(), findsNothing);
      expect(t.getTopRight(photo(2)).dx, lessThan(t.getTopLeft(details(2)).dx));
      await t.drag(details(2), const Offset(0, -120));
      await t.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      expect(fourth.hitTestable(), findsOneWidget);
      expect(active(), 2);
      await t.drag(details(2), const Offset(135, 0));
      await t.pumpAndSettle();
      expect(active(), 1);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('缩略图从左到右按添加顺序排列，保存后显示新餐并定位缩略图', (t) async {
    narrow(t);
    var rows = [for (var id = 5; id >= 1; id--) meal(id)];
    final api = Api(
      'http://localhost',
      client: MockClient((request) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(
              request.url.path == '/meals'
                  ? rows
                  : {
                      'meal_count': rows.length,
                      'total_calories': 174 * rows.length,
                    },
            ),
          ),
          200,
        );
      }),
    );
    await t.pumpWidget(
      page(JournalScreen(api: api, username: 'tester', onSignOut: () {})),
    );
    await t.pumpAndSettle();
    int front() =>
        t.widgetList<MealCard>(find.byType(MealCard)).last.meal['id'] as int;
    Finder thumbnail(int id) => find.byKey(ValueKey('meal-thumbnail-$id'));
    expect(front(), 1);
    for (var id = 1; id < 4; id++) {
      expect(t.getTopLeft(thumbnail(id)).dx, lessThan(t.getTopLeft(thumbnail(id + 1)).dx));
    }
    expect(t.widget<Semantics>(thumbnail(1)).properties.selected, isTrue);

    await t.tap(thumbnail(3));
    await t.pumpAndSettle();
    expect(front(), 3);
    expect(t.widget<Semantics>(thumbnail(3)).properties.selected, isTrue);

    await t.tap(find.byTooltip('添加记录'));
    await t.pumpAndSettle();
    rows = [meal(6), ...rows];
    Navigator.of(t.element(find.byType(RecordEntryScreen)))
        .pop({'day': dayKey(DateTime.now()), 'id': 6});
    await t.pumpAndSettle();
    expect(front(), 6);
    expect(thumbnail(6).hitTestable(), findsOneWidget);
    expect(t.getTopLeft(thumbnail(5)).dx, lessThan(t.getTopLeft(thumbnail(6)).dx));
    expect(t.widget<Semantics>(thumbnail(6)).properties.selected, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('趋势四个周期和目标表单在小屏无需滚动', (t) async {
    narrow(t);
    t.view.physicalSize = const Size(320, 568);
    t.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(t.view.resetPadding);
    addTearDown(t.view.resetViewInsets);
    final api = Api(
      'http://localhost',
      client: MockClient((request) async {
        final period = request.url.queryParameters['period'];
        final point = {
          'key': '2026-12-13',
          'label': '13',
          'meal_count': 1,
          'recorded_day_count': 1,
          'valid_day_count': {'calories': 1},
          'values': {'calories': 620},
          if (period != 'year') 'targets': {'calories': 2000},
          'goal_comparison': {
            'calories': {'actual': 620, 'target': 2000, 'days': 1},
          },
        };
        final count =
            {'day': 4, 'week': 7, 'month': 31, 'year': 12}[period] ?? 1;
        final data = switch (request.url.path) {
          '/meals' => [],
          '/summary' => {'meal_count': 0},
          '/goals' => {'today': '2026-12-13', 'goal': null},
          '/trends' => {
            'period': period,
            'anchor': request.url.queryParameters['anchor'],
            'start': '2026-12-01',
            'end': '2026-12-31',
            'points': List.generate(
              count,
              (i) => {...point, 'key': '2026-12-${i + 1}'},
            ),
            'day_total': point,
          },
          _ => throw StateError(request.url.path),
        };
        return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
      }),
    );
    await t.pumpWidget(
      page(JournalScreen(api: api, username: 'tester', onSignOut: () {})),
    );
    await t.pumpAndSettle();

    expect(find.byTooltip('账号'), findsOneWidget);
    await t.tap(find.text('趋势'));
    await t.pumpAndSettle();
    expect(find.byTooltip('账号'), findsNothing);
    expect(find.byTooltip('刷新趋势'), findsNothing);
    final chart = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is TrendBars,
    );
    final trend = find.byKey(const ValueKey('trends-panel'));
    final nav = find.byTooltip('添加记录');
    for (final period in ['日', '周', '月', '年']) {
      await t.tap(find.text(period));
      await t.pumpAndSettle();
      expect(t.getSize(chart).height, greaterThan(75));
      expect(t.getBottomLeft(trend).dy, lessThan(t.getTopLeft(nav).dy));
      expect(find.byType(Scrollable), findsNothing);
      expect(t.takeException(), isNull);
    }

    t.view.physicalSize = const Size(620, 900);
    await t.pumpAndSettle();
    expect(t.getSize(chart).height, lessThanOrEqualTo(274));
    t.view.physicalSize = const Size(320, 568);
    await t.pumpAndSettle();

    await t.tap(find.text('目标设置').last);
    await t.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, '保存目标');
    expect(save.hitTestable(), findsOneWidget);
    expect(find.byType(TextFormField).hitTestable(), findsNWidgets(4));
    expect(t.getBottomLeft(save).dy, lessThan(t.getTopLeft(nav).dy));
    await t.tap(save);
    await t.pumpAndSettle();
    expect(find.text('须大于 0'), findsNWidgets(4));
    expect(save.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);

    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(save).dy, lessThanOrEqualTo(318));
    expect(find.byType(TextFormField).hitTestable(), findsNWidgets(4));
    expect(t.takeException(), isNull);
  });

  testWidgets('切换趋势周期后不显示旧日期，失败可重试', (t) async {
    final pending = Completer<http.Response>();
    final api = Api('http://localhost', client: MockClient((request) async {
      final parameters = request.url.queryParameters;
      if (parameters['period'] == 'month') return pending.future;
      return http.Response(
          jsonEncode({
            'period': 'week',
            'anchor': parameters['anchor'],
            'start': '2026-12-07',
            'end': '2026-12-13',
            'points': [],
          }),
          200);
    }));
    await t.pumpWidget(page(Scaffold(
        body: TrendsPanel(api: api, initialDay: DateTime(2026, 12, 13)))));
    await t.pumpAndSettle();
    final oldRange = find.text('12.07 – 12.13');
    expect(oldRange, findsOneWidget);
    await t.tap(find.text('月'));
    await t.pump();
    expect(oldRange, findsNothing);
    pending.complete(http.Response('{"detail":"读取失败"}', 503,
        headers: {'content-type': 'application/json; charset=utf-8'}));
    await t.pumpAndSettle();
    expect(oldRange, findsNothing);
    expect(find.text('重试'), findsOneWidget);
  });

  testWidgets('趋势柱形更新图表上方信息，再次进入时自动读取', (t) async {
    narrow(t, width: 390);
    var requests = 0;
    final api = Api('http://localhost', client: MockClient((request) async {
      final body = switch (request.url.path) {
        '/meals' => [],
        '/summary' => {'meal_count': 0},
        '/trends' => () {
          requests++;
          return {
            'period': 'week',
            'anchor': request.url.queryParameters['anchor'],
            'points': [
              for (var i = 0; i < 7; i++)
                {
                  'key': dayKey(DateTime(2026, 12, i + 7)), 'label': '一二三四五六日'[i],
                  'meal_count': 1,
                  'values': {'calories': 500 + i * 100},
                  'targets': {'calories': 1700 + i * 50},
                },
            ],
          };
        }(),
        _ => throw StateError(request.url.path),
      };
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    }));
    await t.pumpWidget(
      page(JournalScreen(api: api, username: 'tester', onSignOut: () {})),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('趋势'));
    await t.pumpAndSettle();
    expect(requests, 1);
    final bubble = find.byKey(const ValueKey('trend-selection-bubble'));
    final plot = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is TrendBars,
    );
    final rect = t.getRect(plot);
    expect(t.getBottomLeft(bubble).dy, lessThanOrEqualTo(rect.top));
    await t.tapAt(rect.topLeft + Offset(TrendBars.columnCenter(rect.width, 7, 1), 30));
    await t.pumpAndSettle();
    expect(find.descendant(of: bubble, matching: find.text('600.0 kcal')), findsOneWidget);
    expect(find.descendant(of: bubble, matching: find.text('目标 1750 kcal')), findsOneWidget);
    expect(find.descendant(of: bubble, matching: find.text('2026年12月8日')), findsOneWidget);

    await t.tap(find.byTooltip('返回今日餐食'));
    await t.pumpAndSettle();
    expect(find.byTooltip('账号'), findsOneWidget);
    await t.tap(find.text('趋势'));
    await t.pumpAndSettle();
    expect(requests, 2);
    expect(find.descendant(of: bubble, matching: find.text('目标 1750 kcal')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('餐食跨日保存后，加载失败也不会显示旧日期的餐卡', (t) async {
    narrow(t);
    final movedDay = DateTime.now().subtract(const Duration(days: 1));
    final pending = Completer<http.Response>();
    final api = Api('http://localhost', client: MockClient((request) async {
      final date = request.url.queryParameters['day'];
      if (request.url.path == '/meals') {
        if (date == dayKey(movedDay)) return pending.future;
        return http.Response.bytes(
            utf8.encode(jsonEncode([
              {...meal(3), 'day': date, 'meal_type': '晚餐'},
            ])),
            200);
      }
      return http.Response(
          jsonEncode({'day': date, 'meal_count': 1, 'total_calories': 174}),
          200);
    }));
    await t.pumpWidget(
        page(JournalScreen(api: api, username: 'tester', onSignOut: () {})));
    await t.pumpAndSettle();
    final actions = find.byTooltip('餐食操作');
    await t.ensureVisible(actions);
    await t.tap(actions);
    await t.pumpAndSettle();
    await t.tap(find.text('编辑这餐'));
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(MealEditor)))
        .pop({'day': dayKey(movedDay), 'id': 3});
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('${movedDay.month}月${movedDay.day}日'), findsOneWidget);
    expect(find.byType(MealCarousel), findsNothing);
    pending.complete(http.Response('{"detail":"offline"}', 503));
    await t.pumpAndSettle();
    expect(find.text('offline'), findsOneWidget);
    expect(find.byType(MealCarousel), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('输入和手动填写共存，返回及切换模式保留会话草稿', (t) async {
    narrow(t);
    await t.pumpWidget(page(RecordEntryScreen(
        api: offline(),
        day: DateTime(2026, 12, 13),
        openCameraOnStart: false)));
    await t.tap(find.text('输入'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '150克米饭');
    await t.ensureVisible(find.text('逐项手动填写'));
    await t.tap(find.text('逐项手动填写'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, '鸡蛋草稿');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('相机'));
    await t.pumpAndSettle();
    await t.tap(find.text('输入'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
        '150克米饭');
    await t.ensureVisible(find.text('继续手动填写草稿'));
    await t.tap(find.text('继续手动填写草稿'));
    await t.pumpAndSettle();
    expect(find.text('鸡蛋草稿'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('相册识别时在预览中央显示状态，识别失败可重试', (t) async {
    narrow(t);
    final originalPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TestGalleryPicker();
    addTearDown(() => ImagePickerPlatform.instance = originalPicker);
    final api = _PhotoApi();
    await t.pumpWidget(
      page(
        RecordEntryScreen(
          api: api,
          day: DateTime(2026, 12, 13),
          openCameraOnStart: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('相册'));
    for (var attempt = 0; attempt < 100 && !api.requested; attempt++) {
      await t.pump();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    expect(api.requested, isTrue);
    await t.pump();
    final status = find.text('正在识别中…');
    final preview = find
        .ancestor(of: status, matching: find.byType(ClipRRect))
        .first;
    expect(status, findsOneWidget);
    expect(t.getCenter(status).dx, closeTo(t.getCenter(preview).dx, 1));
    expect(t.getCenter(status).dy, closeTo(t.getCenter(preview).dy, 45));
    expect(find.textContaining('相机尚未启用'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    api.response.completeError(ApiError('AI 暂时不可用', 502));
    await t.pumpAndSettle();
    expect(status, findsNothing);
    expect(find.text('AI 暂时不可用'), findsOneWidget);
    expect(
      t.widget<TextButton>(find.widgetWithText(TextButton, '相册')).onPressed,
      isNotNull,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('文字估算失败可重试且确认前不保存', (t) async {
    var fail = true;
    var saves = 0;
    final api = Api('http://localhost', client: MockClient((r) async {
      if (r.url.path == '/estimates/text') {
        return http.Response(
            jsonEncode(fail
                ? {'detail': 'AI 暂时不可用'}
                : {
                    'items': [food(1)],
                    'note': '按常见份量估算'
                  }),
            fail ? 502 : 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      saves++;
      return http.Response('{"detail":"保存结果不确定"}', 500,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    narrow(t, width: 390);
    await t.pumpWidget(page(RecordEntryScreen(
        api: api, day: DateTime(2026, 12, 13), openCameraOnStart: false)));
    await t.tap(find.text('输入'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '一碗米饭');
    await t.tap(find.text('AI 估算后确认'));
    await t.pumpAndSettle();
    expect(find.text('AI 暂时不可用'), findsOneWidget);
    expect(find.text('一碗米饭'), findsOneWidget);
    fail = false;
    await t.tap(find.text('AI 估算后确认'));
    await t.pumpAndSettle();
    expect(find.byType(MealEditor), findsOneWidget);
    expect(saves, 0);
    await t.scrollUntilVisible(find.text('确认并保存'), 250,
        scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('确认并保存'));
    await t.pumpAndSettle();
    expect(saves, 1);
    expect(find.text('返回记录列表核实'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('继续上次文字估算的确认与修改'));
    await t.tap(find.text('继续上次文字估算的确认与修改'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('确认并保存'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, '确认并保存'))
            .onPressed,
        isNull);
    expect(saves, 1);
    expect(t.takeException(), isNull);
  });
  testWidgets('年图可切换营养并显示记录天数与有效日数', (t) async {
    narrow(t);
    final calls = <String>[];
    final api = Api('http://localhost', client: MockClient((r) async {
      calls.add(r.url.queryParameters['period']!);
      final annual = r.url.queryParameters['period'] == 'year';
      return http.Response(
          jsonEncode({
            'period': annual ? 'year' : 'week',
            'start': '2026-01-01',
            'end': '2026-12-31',
            'aggregation': annual ? 'recorded_day_average' : 'total',
            'points': [
              {
                'key': '2026-01',
                'label': '1月',
                'values': {
                  'calories': 200,
                  'protein': null,
                  'fat': 0,
                  'carbs': 30
                },
                'meal_count': 3,
                'recorded_day_count': 2,
                'valid_day_count': {
                  'calories': 2,
                  'protein': 0,
                  'fat': 2,
                  'carbs': 2
                },
                if (annual)
                  'goal_comparison': {
                    'calories': {'actual': 150, 'target': 200, 'days': 1}
                  },
                'is_future': false
              }
            ]
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    await t.pumpWidget(page(Scaffold(
        body: TrendsPanel(api: api, initialDay: DateTime(2026, 12, 13)))));
    await t.pumpAndSettle();
    await t.tap(find.text('年'));
    await t.pumpAndSettle();
    expect(calls, ['week', 'year']);
    expect(find.textContaining('记录 2 天'), findsWidgets);
    expect(find.text('150 / 200 kcal / 日 · 75%'), findsOneWidget);
    final selector = find.byTooltip('切换趋势指标');
    final selectedOption = find.widgetWithIcon(
      PopupMenuItem<String>,
      Icons.check_rounded,
    );
    await t.tap(selector);
    await t.pumpAndSettle();
    expect(t.widget<PopupMenuItem<String>>(selectedOption).value, 'calories');
    await t.tap(find.text('蛋白质').last);
    await t.pumpAndSettle();
    await t.tap(selector);
    await t.pumpAndSettle();
    expect(t.widget<PopupMenuItem<String>>(selectedOption).value, 'protein');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.textContaining('营养数据不完整'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  for (final width in [320.0, 390.0]) {
    testWidgets('表单与餐卡在 $width 宽度与大字体下无溢出', (t) async {
      narrow(t, width: width);
      await t.pumpWidget(page(
          MealEditor(api: offline(), day: DateTime(2026, 12, 13), analysis: {
            'items': [food(1)]
          }),
          scale: 1.6));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('确认并保存'), 250,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(page(
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                  height: 620,
                  child: MealCarousel(
                    api: offline(),
                    meals: [meal(3), meal(2), meal(1)],
                    selectedId: 2,
                    onEdit: (_) {},
                    onDelete: (_) {},
                  )),
            ),
          ),
          scale: 1.6));
      await t.pumpAndSettle();
      expect(find.byType(MealCard), findsOneWidget);
      expect(find.byKey(const ValueKey('meal-thumbnail-2')).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
