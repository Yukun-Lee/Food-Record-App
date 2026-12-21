import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'nutrition_goals.dart';
import 'nutrition_ui.dart';

const trendPeriods = {'day': '日', 'week': '周', 'month': '月', 'year': '年'};

class TrendsPanel extends StatefulWidget {
  final Api api;
  final DateTime initialDay;
  final int revision;
  const TrendsPanel(
      {super.key,
      required this.api,
      required this.initialDay,
      this.revision = 0});
  @override
  State<TrendsPanel> createState() => _TrendsPanelState();
}

class _TrendsPanelState extends State<TrendsPanel> {
  late DateTime anchor;
  String period = 'week', metric = 'calories';
  Map<String, dynamic>? data;
  String? error;
  bool loading = true;
  int generation = 0, selected = 0;
  List<dynamic> get points => data?['points'] ?? [];
  @override
  void initState() {
    super.initState();
    anchor = widget.initialDay;
    load();
  }

  @override
  void didUpdateWidget(covariant TrendsPanel old) {
    super.didUpdateWidget(old);
    if (dayKey(old.initialDay) != dayKey(widget.initialDay)) {
      anchor = widget.initialDay;
      load();
    } else if (old.revision != widget.revision) {
      load();
    }
  }

  Future<void> load() async {
    final epoch = ++generation;
    final requestDay = dayKey(anchor);
    final requestPeriod = period;
    final sameRange =
        data?['anchor'] == requestDay && data?['period'] == requestPeriod;
    final selectedKey =
        sameRange && points.isNotEmpty ? points[selected]['key'] : null;
    setState(() {
      loading = true;
      error = null;
      if (!sameRange) data = null;
    });
    try {
      final result = await widget.api
          .request('GET', '/trends?period=$requestPeriod&anchor=$requestDay');
      if (!mounted || epoch != generation) return;
      setState(() {
        data = Map<String, dynamic>.from(result);
        final previous = selectedKey == null
            ? -1
            : points.indexWhere((point) => point['key'] == selectedKey);
        final lastRecorded =
            points.lastIndexWhere((p) => (p['meal_count'] as num) > 0);
        selected = previous >= 0 ? previous : math.max(0, lastRecorded);
      });
    } catch (e) {
      if (mounted && epoch == generation) setState(() => error = e.toString());
    } finally {
      if (mounted && epoch == generation) setState(() => loading = false);
    }
  }

  void shift(int delta) {
    setState(() => anchor = switch (period) {
          'day' => anchor.add(Duration(days: delta)),
          'week' => anchor.add(Duration(days: 7 * delta)),
          'month' => DateTime(anchor.year, anchor.month + delta, 1),
          _ => DateTime(anchor.year + delta, 1, 1)
        });
    load();
  }

  String unit() => nutritionUnit(metric);
  String missing(Map point) => point['is_future'] == true
      ? '未到日期'
      : point['meal_count'] == 0
          ? '未记录'
          : '营养数据不完整';

  Widget goalDetail(Map point) {
    if (point['is_future'] == true) {
      return const Text('未到日期', style: TextStyle(color: Colors.grey));
    }
    if (period == 'year') {
      final paired = (point['goal_comparison'] as Map?)?[metric] as Map?;
      if (paired == null) {
        return const Text('当月没有可与目标对照的记录日',
            style: TextStyle(color: Colors.grey));
      }
      return GoalProgressLine(
        label: '日均目标对照 · ${paired['days']} 天',
        unit: '${unit()} / 日',
        actual: paired['actual'] as num,
        target: paired['target'] as num,
        missing: '未记录',
      );
    }
    final target = (point['targets'] as Map?)?[metric] as num?;
    if (target == null) {
      return Text(period == 'day' ? '当日未设置目标' : '该日未设置目标',
          style: const TextStyle(color: Colors.grey));
    }
    return GoalProgressLine(
      label: period == 'day' ? '全天目标进度' : '当日目标进度',
      unit: unit(),
      actual: point['values'][metric] as num?,
      target: target,
      missing: missing(point),
    );
  }

  static const selectorDecoration = InputDecoration(
    isDense: true,
    filled: true,
    fillColor: Color(0xfff4f7f2),
    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide.none,
    ),
  );

  Future<void> pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: anchor,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    setState(() => anchor = date);
    load();
  }

  Widget chart() => LayoutBuilder(
    builder: (context, constraints) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final width = constraints.maxWidth - 56;
          if (width <= 0 || details.localPosition.dx < 44) return;
          setState(
            () => selected =
                ((details.localPosition.dx - 44) / width * points.length)
                    .floor()
                    .clamp(0, points.length - 1),
          );
        },
        child: Semantics(
          label: '${nutritionMetrics[metric]}趋势图，点击柱形或下方菜单选择数据',
          child: CustomPaint(
            size: constraints.biggest,
            painter: TrendBars(
              points: points,
              metric: metric,
              selected: selected,
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final date = switch (period) {
      'year' => '${anchor.year}年',
      'month' => '${anchor.year}年${anchor.month}月',
      _ => dayKey(anchor),
    };
    final range = data == null || period == 'day' || period == 'year'
        ? date
        : '${data!['start']} — ${data!['end']}';
    final point = !loading && error == null && points.isNotEmpty
        ? points[selected] as Map<String, dynamic>
        : null;
    final comparison = period == 'day' ? (data?['day_total'] as Map?) : point;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 510;
        final gap = compact ? 7.0 : 15.0;
        return Padding(
          key: const ValueKey('trends-panel'),
          padding: EdgeInsets.fromLTRB(16, compact ? 1 : 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: '上个周期',
                    onPressed: anchor.year <= 2020 ? null : () => shift(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: pickDate,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          range,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '下个周期',
                    onPressed: anchor.year >= 2100 ? null : () => shift(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  IconButton(
                    tooltip: '刷新趋势',
                    onPressed: loading ? null : load,
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                ],
              ),
              periodSelector(),
              SizedBox(height: gap),
              Flexible(child: chartCard(point, compact: compact)),
              if (point != null) ...[
                SizedBox(height: gap),
                selectionCard(point, comparison, compact: compact),
              ],
              SizedBox(height: gap),
              Text(
                period == 'year'
                    ? '日均仅计入该项数据完整的记录日，反映已记录的摄入。'
                    : '仅统计已保存的食物，营养缺失不计作零。',
                style: const TextStyle(color: nutritionMuted, fontSize: 11),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget periodSelector() => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xffeaece4),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final entry in trendPeriods.entries)
            Expanded(
              child: Semantics(
                selected: period == entry.key,
                child: Material(
                  color: period == entry.key
                      ? const Color(0xffd4e9da)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () {
                      if (period == entry.key) return;
                      setState(() => period = entry.key);
                      load();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        entry.value,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: period == entry.key ? accent : nutritionMuted,
                          fontWeight: period == entry.key
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget chartCard(Map<String, dynamic>? point, {required bool compact}) {
    final showTargets =
        point != null &&
        points.any((p) => (p['targets'] as Map?)?[metric] != null);
    return Container(
      padding: EdgeInsets.fromLTRB(12, compact ? 5 : 12, 12, compact ? 5 : 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xffe8e8e0)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  period == 'year'
                      ? '有记录日均${nutritionMetrics[metric]}'
                      : '已记录${nutritionMetrics[metric]}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: compact ? 92 : 108,
                child: Semantics(
                  label: '查看指标',
                  child: DropdownButtonFormField<String>(
                    initialValue: metric,
                    isExpanded: true,
                    decoration: selectorDecoration,
                    items: [
                      for (final entry in nutritionMetrics.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            entry.value,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => metric = value!),
                  ),
                ),
              ),
            ],
          ),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 214),
              child: SizedBox.expand(
                child: point != null
                    ? chart()
                    : Center(
                        child: loading
                            ? const CircularProgressIndicator()
                            : error == null
                            ? const Text('暂无记录')
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(error!, textAlign: TextAlign.center),
                                  TextButton(
                                    onPressed: load,
                                    child: const Text('重试'),
                                  ),
                                ],
                              ),
                      ),
              ),
            ),
          ),
          if (point != null)
            Row(
              children: [
                Text(
                  period == 'year' ? '${unit()} / 有效记录日' : unit(),
                  style: const TextStyle(fontSize: 11, color: nutritionMuted),
                ),
                if (showTargets) ...[
                  const Spacer(),
                  Container(
                    width: 11,
                    height: 2,
                    color: const Color(0xff956127),
                  ),
                  const SizedBox(width: 5),
                  const Text(
                    '当日目标',
                    style: TextStyle(fontSize: 11, color: nutritionMuted),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget selectionCard(
    Map<String, dynamic> point,
    Map? comparison, {
    required bool compact,
  }) {
    final actual = (point['values'] as Map)[metric] as num?;
    final count = period == 'year'
        ? '记录 ${point['recorded_day_count']} 天 · 该项有效记录 ${point['valid_day_count'][metric]} 天'
        : '${point['meal_count']} 餐记录';
    return Container(
      padding: EdgeInsets.all(compact ? 8 : 14),
      decoration: BoxDecoration(
        color: const Color(0xffeaf2eb),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        actual == null
                            ? missing(point)
                            : '${actual.toStringAsFixed(1)} ${unit()}${period == 'year' ? ' / 日' : ''}',
                        style: TextStyle(
                          fontSize: compact ? 19 : 25,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                    Text(
                      count,
                      style: const TextStyle(
                        fontSize: 11,
                        color: nutritionMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Semantics(
                  label: '选择数据日期',
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('$period-${data!['anchor']}-$selected'),
                    initialValue: selected,
                    isExpanded: true,
                    decoration: selectorDecoration.copyWith(
                      fillColor: const Color(0xfffafcf8),
                    ),
                    selectedItemBuilder: (context) => [
                      for (final row in points)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              row['key'],
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                    ],
                    items: [
                      for (var i = 0; i < points.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            points[i]['key'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => selected = value!),
                  ),
                ),
              ),
            ],
          ),
          if (comparison != null && comparison['is_future'] != true)
            goalDetail(comparison),
        ],
      ),
    );
  }
}

class TrendBars extends CustomPainter {
  final List<dynamic> points;
  final String metric;
  final int selected;
  final String? fontFamily;
  TrendBars({
    required this.points,
    required this.metric,
    required this.selected,
    this.fontFamily,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      for (final point in points) ...[
        point['values'][metric] as num?,
        (point['targets'] as Map?)?[metric] as num?,
      ],
    ].whereType<num>().toList();
    final area = Rect.fromLTRB(44, 11, size.width - 12, size.height - 23);
    if (area.width <= 0 || area.height <= 0) return;
    final divisions = area.height < 72 ? 2 : 3;
    final maxValue = values.isEmpty ? 1.0 : values.reduce(math.max).toDouble();
    final rawStep = math.max(.01, maxValue / divisions);
    final magnitude = math
        .pow(10, (math.log(rawStep) / math.ln10).floor())
        .toDouble();
    final stepValue =
        [
          1.0,
          2.0,
          2.5,
          5.0,
          10.0,
        ].firstWhere((multiple) => multiple * magnitude >= rawStep) *
        magnitude;
    final ceiling = stepValue * divisions;
    final step = area.width / points.length;
    final selectedBar = area.left + step * selected;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          selectedBar + 1,
          area.top,
          math.max(0, step - 2),
          area.height,
        ),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xffeff6ef),
    );
    void text(
      String value,
      Offset offset, {
      bool centered = false,
      Color color = const Color(0xff758178),
    }) {
      final p = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(fontSize: 11, color: color, fontFamily: fontFamily),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(
        canvas,
        Offset(centered ? offset.dx - p.width / 2 : offset.dx, offset.dy),
      );
    }

    for (var i = 0; i <= divisions; i++) {
      final y = area.bottom - area.height * i / divisions;
      canvas.drawLine(
        Offset(area.left, y),
        Offset(area.right, y),
        Paint()
          ..color = const Color(0xffedf0eb)
          ..strokeWidth = 1,
      );
      text(nutritionAmount(stepValue * i), Offset(0, y - 7));
    }
    for (var i = 0; i < points.length; i++) {
      final x = area.left + step * (i + .5);
      final v = points[i]['values'][metric] as num?;
      if (v == null) {
        canvas.drawLine(
          Offset(x - 3, area.bottom - 2),
          Offset(x + 3, area.bottom - 2),
          Paint()
            ..color = points[i]['is_future'] == true
                ? const Color(0xffd9ded9)
                : const Color(0xff9ba69c)
            ..strokeWidth = 2,
        );
      } else {
        final h = math.max(2.0, area.height * v / ceiling);
        final w = math.min(24.0, step * .65);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - w / 2, area.bottom - h, w, h),
            const Radius.circular(3),
          ),
          Paint()
            ..color = i == selected ? accent : accent.withValues(alpha: .58),
        );
      }
      final target = (points[i]['targets'] as Map?)?[metric] as num?;
      if (target != null) {
        final y = area.bottom - area.height * target / ceiling;
        final halfWidth = math.min(14.0, step * .35);
        canvas.drawLine(
          Offset(x - halfWidth, y),
          Offset(x + halfWidth, y),
          Paint()
            ..color = const Color(0xff956127)
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
        );
      }
      final interval = points.length > 20
          ? 5
          : points.length > 10
          ? 2
          : 1;
      if (i % interval == 0 || i == points.length - 1) {
        text(
          (points[i]['label'] as String).replaceAll('月', ''),
          Offset(x, area.bottom + 6),
          centered: true,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant TrendBars old) => true;
}
