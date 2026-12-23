import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api.dart';
import 'nutrition_ui.dart';
import 'meal_editor.dart';
import 'record_entry.dart';
import 'meal_carousel.dart';
import 'meal_calendar.dart';
import 'nutrition_goals.dart';
import 'trends_screen.dart';
import 'water_tracking.dart';
export 'meal_editor.dart';

void main() => runApp(const FoodJournalApp());
const green = Color(0xff087d57);
String nutritionLabel(dynamic value) =>
    value == null ? '未记录' : '${(value as num).toStringAsFixed(1)} g';

class FoodJournalApp extends StatefulWidget {
  const FoodJournalApp({super.key});
  @override
  State<FoodJournalApp> createState() => _FoodJournalAppState();
}

class _FoodJournalAppState extends State<FoodJournalApp> {
  final storage = const FlutterSecureStorage();
  final api = Api(const String.fromEnvironment('API_BASE_URL',
      defaultValue: 'http://10.0.2.2:8000'));
  bool ready = false;
  String? username;
  @override
  void initState() {
    super.initState();
    api.onExpired = () {
      signOut(remote: false);
    };
    restore();
  }

  Future<void> restore() async {
    try {
      api.baseUrl = await storage.read(key: 'server') ?? api.baseUrl;
      api.token = await storage.read(key: 'token');
      if (api.token != null) {
        final me = await api.request('GET', '/auth/me');
        username = me['username'];
      }
    } catch (_) {
      api.token = null;
    }
    if (mounted) setState(() => ready = true);
  }

  Future<void> signedIn(Map<String, dynamic> data) async {
    api.token = data['access_token'];
    try {
      await storage.write(key: 'server', value: api.baseUrl);
      await storage.write(key: 'token', value: api.token);
    } catch (_) {/* 本次会话仍可使用；下次需重新登录。 */}
    if (mounted) setState(() => username = data['username']);
  }

  Future<void> signOut({bool remote = true}) async {
    try {
      if (remote && api.token != null) {
        await api.request('POST', '/auth/logout');
      }
    } catch (_) {/* 离线时仅清除本机凭据，服务器会话到期失效。 */}
    api.token = null;
    try {
      await storage.delete(key: 'token');
    } catch (_) {}
    if (mounted) setState(() => username = null);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: '食记',
        builder: (context, child) => ColoredBox(
            color: const Color(0xffe9edeb),
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: child!))),
        theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: green),
            scaffoldBackgroundColor: const Color(0xfff7f3ed),
            inputDecorationTheme: const InputDecorationTheme(
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14))),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                    borderSide: BorderSide(color: Color(0xffdbe3dc))),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 14, vertical: 18),
                filled: true,
                fillColor: Colors.white),
            appBarTheme: const AppBarTheme(
                backgroundColor: Color(0xfff7f3ed), foregroundColor: green)),
        home: !ready
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : username == null
                ? LoginScreen(api: api, onSignedIn: signedIn)
                : JournalScreen(
                    api: api, username: username!, onSignOut: () => signOut()),
      );
}

class LoginScreen extends StatefulWidget {
  final Api api;
  final Future<void> Function(Map<String, dynamic>) onSignedIn;
  const LoginScreen({super.key, required this.api, required this.onSignedIn});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final form = GlobalKey<FormState>();
  final username = TextEditingController(), password = TextEditingController();
  late final server = TextEditingController(text: widget.api.baseUrl);
  bool register = false, busy = false;
  String? error;
  @override
  void dispose() {
    username.dispose();
    password.dispose();
    server.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    widget.api.baseUrl = server.text.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final body = {
        'username': username.text.trim(),
        'password': password.text
      };
      if (register) await widget.api.request('POST', '/auth/register', body);
      final result = await widget.api.request('POST', '/auth/login', body);
      await widget.onSignedIn(Map<String, dynamic>.from(result));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Form(
                          key: form,
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Icon(Icons.eco_outlined,
                                    color: green, size: 56),
                                const SizedBox(height: 12),
                                const Text('食记',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: green,
                                        fontSize: 40,
                                        fontWeight: FontWeight.w700)),
                                const Text('把每一餐，记得更清楚',
                                    textAlign: TextAlign.center),
                                const SizedBox(height: 36),
                                Text(register ? '创建你的账号' : '欢迎回来',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall),
                                const SizedBox(height: 18),
                                TextFormField(
                                    controller: username,
                                    decoration: const InputDecoration(
                                        labelText: '用户名',
                                        hintText: '3—32 位字母、数字或下划线'),
                                    validator: (v) =>
                                        RegExp(r'^[a-zA-Z0-9_]{3,32}$')
                                                .hasMatch(v?.trim() ?? '')
                                            ? null
                                            : '请输入 3—32 位字母、数字或下划线'),
                                const SizedBox(height: 14),
                                TextFormField(
                                    controller: password,
                                    obscureText: true,
                                    decoration: const InputDecoration(
                                        labelText: '密码', hintText: '8—128 位'),
                                    validator: (v) => (v?.length ?? 0) >= 8 &&
                                            (v?.length ?? 0) <= 128
                                        ? null
                                        : '密码长度须为 8—128 位'),
                                ExpansionTile(
                                    title: const Text('连接设置'),
                                    tilePadding: EdgeInsets.zero,
                                    children: [
                                      TextFormField(
                                          controller: server,
                                          decoration: const InputDecoration(
                                              labelText: '后端服务地址',
                                              hintText: 'http://电脑局域网IP:8000'),
                                          validator: (v) {
                                            final uri =
                                                Uri.tryParse(v?.trim() ?? '');
                                            return uri != null &&
                                                    ['http', 'https']
                                                        .contains(uri.scheme) &&
                                                    uri.host.isNotEmpty &&
                                                    uri.userInfo.isEmpty
                                                ? null
                                                : '请输入有效的 HTTP 或 HTTPS 地址';
                                          }),
                                      const Padding(
                                          padding:
                                              EdgeInsets.symmetric(vertical: 8),
                                          child: Text(
                                              '真机请填电脑的局域网地址，并确认手机能连接该服务。')),
                                    ]),
                                if (error != null)
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: Text(error!,
                                          style: const TextStyle(
                                              color: Colors.red))),
                                FilledButton(
                                    onPressed: busy ? null : submit,
                                    child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Text(busy
                                            ? '连接中…'
                                            : register
                                                ? '注册并登录'
                                                : '登录'))),
                                TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => setState(() {
                                              register = !register;
                                              error = null;
                                            }),
                                    child: Text(
                                        register ? '已有账号？去登录' : '还没有账号？注册')),
                              ])))))));
}

class JournalScreen extends StatefulWidget {
  final Api api;
  final String username;
  final VoidCallback onSignOut;
  const JournalScreen(
      {super.key,
      required this.api,
      required this.username,
      required this.onSignOut});
  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  static const double _homeToolbarHeight = 48;
  DateTime day = DateTime.now();
  List<dynamic> meals = [];
  Map<String, dynamic> summary = {};
  bool busy = true, visitedTrends = false, visitedGoals = false;
  String? error;
  int generation = 0, tab = 0, revision = 0;
  int? selectedId;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<List<dynamic>> allMeals(DateTime d) async {
    final out = <dynamic>[];
    while (true) {
      final rows = await widget.api.request(
              'GET', '/meals?day=${dayKey(d)}&limit=200&offset=${out.length}')
          as List;
      out.addAll(rows);
      // The API returns newest first. Reverse after loading every page.
      if (rows.length < 200) return out.reversed.toList();
    }
  }

  Future<void> load({int? focusMealId}) async {
    final epoch = ++generation;
    final d = day;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await Future.wait([
        allMeals(d),
        widget.api.request('GET', '/summary?day=${dayKey(d)}')
      ]);
      if (mounted && epoch == generation) {
        setState(() {
          meals = result[0] as List;
          if (focusMealId != null) selectedId = focusMealId;
          summary = Map<String, dynamic>.from(result[1]);
        });
      }
    } catch (e) {
      if (mounted && epoch == generation) setState(() => error = e.toString());
    } finally {
      if (mounted && epoch == generation) setState(() => busy = false);
    }
  }

  void changeDay(DateTime d) {
    setState(() {
      day = d;
      meals = [];
      summary = {};
      selectedId = null;
    });
    load();
  }

  Future<void> changed(Map<String, dynamic>? result) async {
    if (result == null || !mounted) return;
    setState(() {
      final savedDay = DateTime.parse(result['day']);
      if (dayKey(day) != dayKey(savedDay)) {
        meals = [];
        summary = {};
        selectedId = null;
      }
      day = savedDay;
      tab = 0;
      revision++;
    });
    await load(focusMealId: result['id'] as int?);
    if (result['uncertain'] == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先核实本日记录，确认是否已保存。')));
    }
  }

  void openGoals() => setState(() {
        tab = 2;
        visitedGoals = true;
      });

  void goalsSaved() {
    setState(() => revision++);
    load();
  }

  void waterChanged(String savedDay, Map updates, {required bool recorded}) {
    if (!mounted) return;
    setState(() {
      if (savedDay == dayKey(day) && summary['water'] is Map) {
        summary = {...summary, 'water': {...summary['water'] as Map, ...updates}};
      }
      if (recorded) revision++;
    });
  }

  Future<void> add() async {
    await changed(await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) => RecordEntryScreen(api: widget.api, day: day))));
  }

  Future<void> edit(Map<String, dynamic> meal) async {
    await changed(await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                MealEditor(api: widget.api, day: day, meal: meal))));
  }

  Future<void> delete(Map<String, dynamic> meal) async {
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('删除这餐记录？'),
                content: const Text('删除后会同步更新当天和趋势统计。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('保留')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('删除'))
                ]));
    if (accepted != true) return;
    try {
      await widget.api.request('DELETE', '/meals/${meal['id']}');
      if (mounted) {
        setState(() => revision++);
        await load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  PreferredSizeWidget journalAppBar(BuildContext context) {
    final appBar = AppBar(
      toolbarHeight: tab == 0 ? _homeToolbarHeight : kToolbarHeight,
      leading: tab == 0
          ? null
          : IconButton(
              tooltip: '返回今日餐食',
              onPressed: () => setState(() => tab = 0),
              icon: const Icon(Icons.arrow_back),
            ),
      titleSpacing: tab == 0 ? 16 : null,
      title: tab == 0
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                children: [
                  const Text(
                    '食记',
                    style: TextStyle(fontWeight: FontWeight.w700, color: ink),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${day.month}月${day.day}日',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: nutritionMuted,
                    ),
                  ),
                ],
              ),
            )
          : Text(
              tab == 1 ? '饮食趋势' : '目标设置',
              style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
            ),
      actions: [
        if (tab == 0 && !DateUtils.isSameDay(day, DateTime.now()))
          TextButton(
            onPressed: () => changeDay(DateTime.now()),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: const Text('回到今天', style: TextStyle(fontSize: 12)),
          ),
        if (tab == 0)
          IconButton(
            tooltip: '选择日期',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () async {
              final d = await showMealDatePicker(
                context,
                api: widget.api,
                initialDate: day,
              );
              if (d != null && mounted) changeDay(d);
            },
          ),
        if (tab == 0)
          PopupMenuButton<String>(
            tooltip: '账号',
            onSelected: (_) => widget.onSignOut(),
            icon: const Icon(Icons.person_outline),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'logout',
                child: Text('${widget.username} · 退出登录'),
              ),
            ],
          ),
      ],
    );
    if (tab != 0) return appBar;
    final topSpace = MediaQuery.sizeOf(context).width >= 500 ? 12.0 : 8.0;
    return PreferredSize(
      preferredSize: Size.fromHeight(_homeToolbarHeight + topSpace),
      child: Padding(
        padding: EdgeInsets.only(top: topSpace),
        child: appBar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    appBar: journalAppBar(context),
    bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      tab = 1;
                      visitedTrends = true;
                    }),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bar_chart_outlined,
                          color: tab == 1 ? accent : Colors.grey,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '趋势',
                          style: TextStyle(
                            fontSize: 12,
                            color: tab == 1 ? accent : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Tooltip(
                    message: '添加记录',
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: FilledButton(
                        onPressed: add,
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                        ),
                        child: const Icon(Icons.add, size: 30),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: openGoals,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.flag_outlined,
                          color: tab == 2 ? accent : Colors.grey,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '目标设置',
                          style: TextStyle(
                            fontSize: 12,
                            color: tab == 2 ? accent : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
    body: IndexedStack(
      index: tab,
      children: [
        journalHome(),
        visitedTrends
            ? TrendsPanel(
                api: widget.api,
                initialDay: day,
                revision: revision,
                active: tab == 1,
              )
            : const SizedBox.shrink(),
        visitedGoals
            ? NutritionGoalSettings(api: widget.api, onSaved: goalsSaved)
            : const SizedBox.shrink(),
      ],
    ),
  );

  Widget journalHome() => LayoutBuilder(
    builder: (context, constraints) {
      final bodyHeight = constraints.maxHeight;
      final water = summary['water'] as Map?;
      final compactWater = bodyHeight < 560;
      final waterHeight = water == null ? 0.0 : (compactWater ? 50.0 : 76.0);
      // The toolbar and water card both count toward the upper 45%.
      final upperBodyHeight =
          ((bodyHeight + _homeToolbarHeight) * .45 - _homeToolbarHeight)
              .clamp(0.0, bodyHeight);
      final overviewHeight = (upperBodyHeight - waterHeight)
          .clamp(0.0, upperBodyHeight);
      final compact = overviewHeight < 190;
      final spacious = constraints.maxWidth >= 500 && overviewHeight >= 270;
      final weekHeight = spacious
          ? 68.0
          : compact
          ? 48.0
          : 60.0;
      final inset = spacious ? 24.0 : 16.0;
      return Column(
        key: const PageStorageKey('journal-home'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: const ValueKey('home-overview-region'),
            height: overviewHeight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                inset,
                spacious ? 12 : 0,
                inset,
                compact ? 2 : 7,
              ),
              child: journalOverview(
                compact: compact,
                spacious: spacious,
                weekHeight: weekHeight,
                oneRow: overviewHeight - weekHeight < 85,
              ),
            ),
          ),
          if (water != null)
            SizedBox(
              height: waterHeight,
              child: Padding(
                padding: EdgeInsets.fromLTRB(inset, 2, inset, 2),
                child: WaterTrackingCard(
                  key: ValueKey('home-water-${dayKey(day)}'),
                  api: widget.api,
                  day: day,
                  data: water,
                  enabled: !busy && summary['is_future'] != true,
                  compact: compactWater,
                  onChanged: waterChanged,
                ),
              ),
            ),
          Expanded(
            child: Padding(
              key: const ValueKey('home-meals-region'),
              padding: EdgeInsets.fromLTRB(inset, compact ? 4 : 12, inset, 5),
              child: mealSection(),
            ),
          ),
        ],
      );
    },
  );

  Widget journalOverview({
    required bool compact,
    required bool spacious,
    required double weekHeight,
    required bool oneRow,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      WeekStrip(
        day: day,
        onChanged: changeDay,
        height: weekHeight,
        compact: compact,
      ),
      SizedBox(
        height: spacious
            ? 17
            : compact
            ? 4
            : 10,
      ),
      Expanded(
        child: dailySummary(
          compact: compact,
          spacious: spacious,
          oneRow: oneRow,
        ),
      ),
    ],
  );

  Widget mealSection() {
    return Column(
      children: [
        Row(
          children: [
            const Text(
              '本日餐食',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            Text(
              '${meals.length} 餐',
              style: const TextStyle(color: nutritionMuted),
            ),
          ],
        ),
        if (busy) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: meals.isNotEmpty
              ? MealCarousel(
                  key: ValueKey(dayKey(day)),
                  api: widget.api,
                  meals: meals,
                  selectedId: selectedId,
                  onEdit: edit,
                  onDelete: delete,
                )
              : Center(
                  child: error != null
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(error!, textAlign: TextAlign.center),
                            TextButton(
                              onPressed: load,
                              child: const Text('重新加载'),
                            ),
                          ],
                        )
                      : busy
                      ? null
                      : const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.restaurant_outlined,
                              size: 30,
                              color: accent,
                            ),
                            SizedBox(height: 8),
                            Text(
                              '记录这一日的第一餐',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            SizedBox(height: 4),
                            Text(
                              '点击下方加号开始记录',
                              style: TextStyle(color: nutritionMuted),
                            ),
                          ],
                        ),
                ),
        ),
        if (error != null && meals.isNotEmpty)
          TextButton(onPressed: load, child: Text('$error · 重新加载')),
      ],
    );
  }

  Widget dailySummary({
    required bool compact,
    required bool spacious,
    required bool oneRow,
  }) {
    final hasRecords = (summary['meal_count'] as num? ?? 0) > 0;
    final targets = summary['targets'] as Map?;
    final future = summary['is_future'] == true;
    final canSetGoal = targets == null && !future && !busy && error == null;
    final footnote = Text(
      future ? '未到日期' : 'AI 数据为估算，缺失营养不计作零',
      style: TextStyle(
        fontSize: compact ? 10 : 11,
        height: 1.2,
        color: nutritionMuted,
      ),
    );

    Widget metric(String name, Color color) => _DailyMetric(
      metric: name,
      actual: hasRecords ? summary['total_$name'] as num? : null,
      target: targets?[name] as num?,
      color: color,
      pending: busy || error != null,
      compact: compact,
      spacious: spacious,
      inline: compact && !oneRow && name == 'calories',
    );

    final macros = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in macroColors.entries) ...[
          if (entry.key != 'protein') SizedBox(width: spacious ? 12 : 6),
          Expanded(child: metric(entry.key, entry.value)),
        ],
      ],
    );
    final energy = metric('calories', accent);
    final gap = spacious
        ? 14.0
        : compact
        ? 4.0
        : 8.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: oneRow
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 4, child: energy),
                    const SizedBox(width: 5),
                    Expanded(flex: 7, child: macros),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: compact ? 10 : 11, child: energy),
                    SizedBox(height: gap),
                    Expanded(flex: 10, child: macros),
                  ],
                ),
        ),
        SizedBox(height: compact ? 3 : 8),
        if (canSetGoal)
          Row(
            children: [
              Expanded(child: footnote),
              TextButton(
                onPressed: openGoals,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size(0, compact ? 22 : 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: Text(
                  '设置营养目标',
                  style: TextStyle(fontSize: compact ? 11 : 12),
                ),
              ),
            ],
          )
        else
          footnote,
      ],
    );
  }
}

class _DailyMetric extends StatelessWidget {
  final String metric;
  final num? actual, target;
  final Color color;
  final bool pending, compact, spacious, inline;

  const _DailyMetric({
    required this.metric,
    required this.actual,
    required this.target,
    required this.color,
    required this.pending,
    required this.compact,
    required this.spacious,
    required this.inline,
  });

  @override
  Widget build(BuildContext context) {
    final primary = metric == 'calories';
    final value = actual;
    final goal = target;
    final amount = value == null
        ? (pending ? '—' : '未记录')
        : primary
        ? value.toStringAsFixed(0)
        : nutritionAmount(value);
    final unit = nutritionUnit(metric);
    final suffix = goal == null
        ? (value == null ? '' : ' $unit')
        : ' / ${nutritionAmount(goal)} $unit';
    final ratio = value != null && goal != null ? value / goal : null;
    final labelColor = primary ? const Color(0xffdceedf) : nutritionMuted;
    final label = Text(
      primary ? '当日已记录热量' : nutritionMetrics[metric]!,
      style: TextStyle(
        fontSize: spacious
            ? 13
            : compact
            ? 10
            : 11,
        height: 1.15,
        color: labelColor,
      ),
    );
    final amountText = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: inline
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(
          text: amount,
          children: [
            TextSpan(
              text: suffix,
              style: TextStyle(
                fontSize: primary ? (compact ? 12 : 15) : 11,
                fontWeight: FontWeight.w500,
                color: labelColor,
              ),
            ),
          ],
        ),
        style: TextStyle(
          fontSize: primary
              ? (spacious
                    ? 41
                    : compact
                    ? 28
                    : 34)
              : (spacious ? 23 : 17),
          fontWeight: FontWeight.w700,
          color: primary ? Colors.white : ink,
          height: 1.08,
        ),
      ),
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacious
            ? 15
            : compact
            ? 8
            : 11,
        vertical: spacious
            ? 19
            : compact
            ? 3
            : 9,
      ),
      decoration: BoxDecoration(
        color: primary ? const Color(0xff24543f) : const Color(0xfffffefa),
        borderRadius: BorderRadius.circular(spacious ? 18 : 13),
        border: primary ? null : Border.all(color: const Color(0xffe8e2d6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: inline
                ? Row(
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: label,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(child: amountText),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: label,
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: primary && ratio != null && !compact
                            ? Row(
                                children: [
                                  Expanded(child: amountText),
                                  const SizedBox(width: 10),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 112,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: Text(
                                        ratio >= 100
                                            ? '已达 10000% 以上'
                                            : '已达 ${(ratio * 100).round()}%',
                                        style: TextStyle(
                                          fontSize: spacious ? 13 : 11,
                                          color: labelColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : amountText,
                      ),
                    ],
                  ),
          ),
          SizedBox(
            height: spacious
                ? 8
                : compact
                ? 2
                : 5,
          ),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              key: ValueKey('daily-$metric-progress'),
              value: (ratio ?? 0.0).clamp(0.0, 1.0),
              minHeight: spacious
                  ? 5
                  : compact
                  ? 3
                  : 4,
              borderRadius: BorderRadius.circular(4),
              color: primary ? const Color(0xffcce8cf) : color,
              backgroundColor: primary
                  ? const Color(0xff3e7257)
                  : const Color(0xffe8ede8),
              stopIndicatorRadius: 0,
              trackGap: 0,
            ),
          ),
        ],
      ),
    );
  }
}
