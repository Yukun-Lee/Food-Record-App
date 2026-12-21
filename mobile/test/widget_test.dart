import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_journal/api.dart';
import 'package:food_journal/main.dart';

void main() {
  testWidgets('无效凭据在客户端阻止提交', (tester) async {
    var requests = 0;
    final api = Api('http://localhost', client: MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    }));
    await tester.pumpWidget(
        MaterialApp(home: LoginScreen(api: api, onSignedIn: (_) async {})));
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pump();
    expect(find.text('密码长度须为 8—128 位'), findsOneWidget);
    expect(requests, 0);
  });
  testWidgets('登录失败显示服务端错误并可重试', (tester) async {
    final api = Api('http://localhost',
        client: MockClient((_) async => http.Response(
            '{"detail":"用户名或密码错误"}', 401,
            headers: {'content-type': 'application/json; charset=utf-8'})));
    await tester.pumpWidget(
        MaterialApp(home: LoginScreen(api: api, onSignedIn: (_) async {})));
    await tester.enterText(find.byType(TextFormField).at(0), 'alice');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong123');
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();
    expect(find.text('用户名或密码错误'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '登录'), findsOneWidget);
  });
  testWidgets('手动记录不可保存空食品', (tester) async {
    var requests = 0;
    final api = Api('http://localhost', client: MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    }));
    await tester.pumpWidget(
        MaterialApp(home: MealEditor(api: api, day: DateTime(2026, 12, 9))));
    await tester.scrollUntilVisible(find.text('确认并保存'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('确认并保存'));
    await tester.pump();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(find.text('请填写食物名称'), findsOneWidget);
    expect(requests, 0);
  });
}
