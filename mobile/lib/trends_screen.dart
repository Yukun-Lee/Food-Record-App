import 'dart:math' as math;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'nutrition_goals.dart';
import 'nutrition_ui.dart';
import 'water_tracking.dart';

const trendPeriods = {'day': '日', 'week': '周', 'month': '月', 'year': '年'};
const _targetColor = Color(0xff8c5c27);

class TrendsPanel extends StatefulWidget {
  final Api api;
  final DateTime initialDay;
  final int revision;
  final bool active;
  const TrendsPanel({
    super.key,
    required this.api,
    required this.initialDay,
    this.revision = 0,
    this.active = true,
  });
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
  bool get isWater => metric == 'water';
  String get metricLabel => isWater ? '饮水量' : nutritionMetrics[metric]!;
  List<dynamic> get points => data?[isWater ? 'water_points' : 'points'] ?? [];

  int get lastRecorded => math.max(
    0,
    points.lastIndexWhere(
      (point) => isWater
          ? point['values']['water'] != null
          : (point['meal_count'] as num) > 0,
    ),
  );

  void selectMetric(String next) {
    final key = selected < points.length ? points[selected]['key'] : null;
    setState(() {
      metric = next;
      final sameDate = points.indexWhere((point) => point['key'] == key);
      selected = sameDate >= 0 && points[sameDate]['values'][metric] != null
          ? sameDate
          : lastRecorded;
    });
  }

  @override
  void initState() {
    super.initState();
    anchor = widget.initialDay;
    load();
  }

  @override
  void didUpdateWidget(covariant TrendsPanel old) {
    super.didUpdateWidget(old);
    final dayChanged = !DateUtils.isSameDay(old.initialDay, widget.initialDay);
    if (dayChanged) anchor = widget.initialDay;
    if (widget.active &&
        (dayChanged || old.revision != widget.revision || !old.active)) {
      load();
    }
  }

  Future<void> load() async {
    final epoch = ++generation;
    final requestDay = dayKey(anchor);
    final requestPeriod = period;
    final sameRange =
        data?['anchor'] == requestDay && data?['period'] == requestPeriod;
    final selectedKey = sameRange && points.isNotEmpty
        ? points[selected]['key']
        : null;
    setState(() {
      loading = true;
      error = null;
      if (!sameRange) data = null;
    });
    try {
      final result = await widget.api.request(
        'GET',
        '/trends?period=$requestPeriod&anchor=$requestDay',
      );
      if (!mounted || epoch != generation) return;
      setState(() {
        data = Map<String, dynamic>.from(result);
        final previous = selectedKey == null
            ? -1
            : points.indexWhere((point) => point['key'] == selectedKey);
        selected = previous >= 0 ? previous : lastRecorded;
      });
    } catch (e) {
      if (mounted && epoch == generation) setState(() => error = e.toString());
    } finally {
      if (mounted && epoch == generation) setState(() => loading = false);
    }
  }

  DateTime shifted(int delta) => switch (period) {
    'day' => anchor.add(Duration(days: delta)),
    'week' => anchor.add(Duration(days: 7 * delta)),
    'month' => DateTime(anchor.year, anchor.month + delta, 1),
    _ => DateTime(anchor.year + delta, 1, 1),
  };

  void shift(DateTime date) {
    setState(() => anchor = date);
    load();
  }

  String unit() => isWater ? 'mL' : nutritionUnit(metric);
  String missing(Map point) => point['is_future'] == true
      ? '未到日期'
      : isWater || point['meal_count'] == 0
      ? '未记录'
      : '营养数据不完整';

  static final firstDate = DateTime(2020);
  static final lastDate = DateTime(2100, 12, 31);

  String monthDay(DateTime day) =>
      '${day.month.toString().padLeft(2, '0')}.${day.day.toString().padLeft(2, '0')}';

  Future<void> pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: anchor,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (date != null && mounted) shift(date);
  }

  Widget periodHeader({required bool compact}) {
    final weekStart = DateTime(
      anchor.year,
      anchor.month,
      anchor.day - anchor.weekday + 1,
    );
    final weekEnd = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + 6,
    );
    final year = period == 'week' && weekStart.year != weekEnd.year
        ? '${weekStart.year} – ${weekEnd.year} 年'
        : '${anchor.year} 年';
    final range = switch (period) {
      'day' => '${anchor.month} 月 ${anchor.day} 日',
      'week' => '${monthDay(weekStart)} – ${monthDay(weekEnd)}',
      'month' => '${anchor.month} 月',
      _ => '1 – 12 月',
    };
    final previous = shifted(-1);
    final next = shifted(1);
    final arrowStyle = IconButton.styleFrom(
      backgroundColor: const Color(0xffeaece4),
      foregroundColor: ink,
    );
    return Row(
      children: [
        IconButton(
          tooltip: '上个周期',
          style: arrowStyle,
          onPressed: previous.isBefore(firstDate)
              ? null
              : () => shift(previous),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: TextButton(
            onPressed: pickDate,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    year,
                    style: const TextStyle(fontSize: 12, color: nutritionMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    range,
                    style: TextStyle(
                      fontSize: compact ? 20 : 26,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: '下个周期',
          style: arrowStyle,
          onPressed: next.isAfter(lastDate) ? null : () => shift(next),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  void selectPoint(int index) {
    if (points.isEmpty) return;
    setState(() => selected = index.clamp(0, points.length - 1));
  }

  Widget chart({required num? dailyTarget}) => LayoutBuilder(
    builder: (context, constraints) {
      final plot = TrendBars.plotRect(constraints.biggest);
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              selectPoint(selected - 1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              selectPoint(selected + 1),
        },
        child: Focus(
          child: Semantics(
            label: '$metricLabel趋势图，点选柱形查看详情',
            onIncrease: selected < points.length - 1
                ? () => selectPoint(selected + 1)
                : null,
            onDecrease: selected > 0 ? () => selectPoint(selected - 1) : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                if (plot.width <= 0 ||
                    details.localPosition.dx < plot.left ||
                    details.localPosition.dx > plot.right) {
                  return;
                }
                selectPoint(
                  ((details.localPosition.dx - plot.left) /
                          plot.width *
                          points.length)
                      .floor(),
                );
              },
              child: CustomPaint(
                size: constraints.biggest,
                painter: TrendBars(
                  points: points,
                  metric: metric,
                  selected: selected,
                  fontFamily: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.fontFamily,
                  dailyTarget: dailyTarget,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxHeight < 510;
      final gap = compact ? 6.0 : 12.0;
      return Padding(
        key: const ValueKey('trends-panel'),
        padding: EdgeInsets.fromLTRB(16, compact ? 1 : 10, 16, 8),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                periodHeader(compact: compact),
                SizedBox(height: gap),
                periodSelector(),
                SizedBox(height: gap),
                Flexible(child: chartCard(compact: compact)),
              ],
            ),
          ),
        ),
      );
    },
  );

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

  PopupMenuItem<String> metricOption(String value, String label) {
    final isSelected = value == metric;
    final (icon, color) = switch (value) {
      'protein' => (Icons.egg_outlined, macroColors['protein']!),
      'fat' => (Icons.bubble_chart_outlined, macroColors['fat']!),
      'carbs' => (Icons.grain, macroColors['carbs']!),
      'water' => (Icons.water_drop_outlined, waterAccent),
      _ => (Icons.local_fire_department_outlined, accent),
    };
    return PopupMenuItem<String>(
      value: value,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Semantics(
        selected: isSelected,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xffe8f2e9) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: Color.lerp(color, ink, .32), size: 16),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: ink,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                value == 'water' ? 'mL' : nutritionUnit(value),
                style: const TextStyle(fontSize: 11, color: nutritionMuted),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 16,
                child: isSelected
                    ? const Icon(Icons.check_rounded, color: accent, size: 16)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget metricSelector({required bool compact}) {
    const radius = BorderRadius.all(Radius.circular(11));
    return SizedBox(
      width: compact ? 92 : 108,
      child: PopupMenuButton<String>(
        tooltip: '切换趋势指标',
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        color: const Color(0xfffffefa),
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        borderRadius: radius,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: const BorderSide(color: Color(0xffe3e9df)),
        ),
        constraints: const BoxConstraints.tightFor(width: 190),
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
        itemBuilder: (context) => [
          for (final entry in nutritionMetrics.entries)
            metricOption(entry.key, entry.value),
          if (data?['water_points'] is List || isWater)
            metricOption('water', '饮水量'),
        ],
        onSelected: selectMetric,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xfff0f5ed),
            borderRadius: radius,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  metricLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
              const Icon(Icons.expand_more_rounded, size: 17, color: accent),
            ],
          ),
        ),
      ),
    );
  }

  Widget chartCard({required bool compact}) {
    final point = error == null && selected < points.length
        ? points[selected] as Map
        : null;
    final dayTotal = period == 'day' && !isWater
        ? (data?['day_total'] as Map?)
        : null;
    final dailyTarget = (dayTotal?['targets'] as Map?)?[metric] as num?;
    final showTargets =
        point != null &&
        (dailyTarget != null ||
            points.any((p) => (p['targets'] as Map?)?[metric] != null));
    return Container(
      padding: EdgeInsets.fromLTRB(12, compact ? 6 : 12, 12, compact ? 7 : 12),
      decoration: BoxDecoration(
        color: const Color(0xfffffefa),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xffe8e8e0)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    period == 'year' ? '有记录日均$metricLabel' : '已记录$metricLabel',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              metricSelector(compact: compact),
            ],
          ),
          if (point != null) ...[
            SizedBox(height: compact ? 5 : 9),
            selectionBubble(point, dayTotal, compact: compact),
          ],
          Flexible(
            child: SizedBox(
              height: compact ? 220 : 274,
              child: point != null
                  ? chart(dailyTarget: dailyTarget)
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
          if (point != null)
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      period == 'year' ? '${unit()} / 有效记录日' : unit(),
                      style: const TextStyle(
                        fontSize: 11,
                        color: nutritionMuted,
                      ),
                    ),
                  ),
                ),
                if (showTargets) ...[
                  Container(width: 11, height: 2, color: _targetColor),
                  const SizedBox(width: 5),
                  Text(
                    dailyTarget == null ? '当日目标' : '全天目标',
                    style: const TextStyle(fontSize: 11, color: _targetColor),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  String selectionDate(Map point) {
    final dateKey = point['key'] as String;
    if (period == 'day' && !isWater) {
      return '${anchor.month}月${anchor.day}日 · $dateKey';
    }
    final date = DateTime.tryParse(period == 'year' ? '$dateKey-01' : dateKey);
    if (date == null) return dateKey;
    return period == 'year'
        ? '${date.year}年${date.month}月'
        : '${date.year}年${date.month}月${date.day}日';
  }

  String? goalSummary(Map point, Map? dayTotal) {
    if (point['is_future'] == true) return null;
    if (period == 'year') {
      final paired = (point['goal_comparison'] as Map?)?[metric] as Map?;
      if (paired == null) return null;
      final actual = paired['actual'] as num;
      final target = paired['target'] as num;
      return '${nutritionAmount(actual)} / ${nutritionAmount(target)} ${unit()} / 日 · ${(actual / target * 100).round()}%';
    }
    final comparison = dayTotal ?? point;
    final target = (comparison['targets'] as Map?)?[metric] as num?;
    if (target == null) return null;
    final overall = (dayTotal?['values'] as Map?)?[metric] as num?;
    if (overall != null) {
      return '全天 ${nutritionAmount(overall)} / ${nutritionAmount(target)} ${unit()}';
    }
    final prefix = dayTotal == null ? '目标' : '全天目标';
    return '$prefix ${nutritionAmount(target)} ${unit()}';
  }

  Widget selectionBubble(Map point, Map? dayTotal, {required bool compact}) {
    final actual = (point['values'] as Map)[metric] as num?;
    final count = isWater
        ? (period == 'year'
              ? '有饮水记录 ${point['recorded_day_count']} 天'
              : '${point['water_count']} 次饮水记录')
        : period == 'year'
        ? '记录 ${point['recorded_day_count']} 天 · 该项有效记录 ${(point['valid_day_count'] as Map?)?[metric] ?? 0} 天'
        : '${point['meal_count']} 餐记录';
    final goal = goalSummary(point, dayTotal);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, compact ? 202.0 : 234.0);
        final x = TrendBars.columnCenter(
          constraints.maxWidth,
          points.length,
          selected,
        );
        final left = (x - width / 2).clamp(0.0, constraints.maxWidth - width);
        Widget line(String text, TextStyle style) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(text, style: style),
        );
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: EdgeInsets.only(left: left),
            child: Semantics(
              liveRegion: true,
              child: Container(
                key: const ValueKey('trend-selection-bubble'),
                width: width,
                padding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: compact ? 4 : 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xffeaf2eb),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    line(
                      selectionDate(point),
                      const TextStyle(
                        fontSize: 11,
                        color: nutritionMuted,
                        height: 1.1,
                      ),
                    ),
                    line(
                      actual == null
                          ? missing(point)
                          : '${isWater ? nutritionAmount(actual) : actual.toStringAsFixed(1)} ${unit()}${period == 'year' ? ' / 日' : ''}',
                      TextStyle(
                        fontSize: compact ? 20 : 26,
                        height: 1.12,
                        fontWeight: FontWeight.w700,
                        color: isWater ? waterAccent : accent,
                      ),
                    ),
                    line(
                      count,
                      const TextStyle(
                        fontSize: 11,
                        color: nutritionMuted,
                        height: 1.15,
                      ),
                    ),
                    if (goal != null)
                      line(
                        goal,
                        const TextStyle(
                          fontSize: 11,
                          color: _targetColor,
                          height: 1.15,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class TrendBars extends CustomPainter {
  static const leftInset = 39.0;
  static const rightInset = 14.0;

  final List<dynamic> points;
  final String metric;
  final int selected;
  final String? fontFamily;
  final num? dailyTarget;

  TrendBars({
    required this.points,
    required this.metric,
    required this.selected,
    this.fontFamily,
    this.dailyTarget,
  });

  static Rect plotRect(Size size) =>
      Rect.fromLTRB(leftInset, 17, size.width - rightInset, size.height - 24);

  static double columnCenter(double width, int count, int index) =>
      leftInset + (width - leftInset - rightInset) * (index + .5) / count;

  @override
  void paint(Canvas canvas, Size size) {
    final area = plotRect(size);
    if (area.width <= 0 || area.height <= 0 || points.isEmpty) return;
    num? value(Map point) => (point['values'] as Map)[metric] as num?;
    num? target(Map point) => (point['targets'] as Map?)?[metric] as num?;
    final values = [
      for (final point in points.cast<Map>()) ...[value(point), target(point)],
      dailyTarget,
    ].whereType<num>();
    final maxValue = values.fold<num>(0, math.max);
    final divisions = area.height < 100 ? 2 : 3;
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
    final barColor = metric == 'water' ? waterAccent : accent;
    final selectedX = columnCenter(size.width, points.length, selected);
    double yFor(num amount) => area.bottom - area.height * amount / ceiling;

    TextPainter layoutText(
      String text,
      Color color, {
      double fontSize = 11,
      FontWeight? weight,
    }) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontFamily: fontFamily,
          fontWeight: weight,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(selectedX, area.center.dy),
          width: math.max(0, step - 4),
          height: area.height,
        ),
        const Radius.circular(6),
      ),
      Paint()..color = barColor.withValues(alpha: .07),
    );

    for (var i = 0; i <= divisions; i++) {
      final amount = stepValue * i;
      final y = yFor(amount);
      canvas.drawLine(
        Offset(area.left, y),
        Offset(area.right, y),
        Paint()..color = const Color(0xffe8ede5),
      );
      final label = layoutText(
        nutritionAmount(amount),
        nutritionMuted,
        fontSize: 10,
      );
      label.paint(canvas, Offset(0, y - label.height / 2));
      label.dispose();
    }

    final selectedValue = value(points[selected] as Map);
    canvas.drawLine(
      Offset(selectedX, 0),
      Offset(selectedX, yFor(selectedValue ?? 0)),
      Paint()..color = barColor.withValues(alpha: .30),
    );

    final targetPaint = Paint()
      ..color = _targetColor
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    final barWidth = math.min(30.0, step * .62);
    final labelInterval = points.length > 20
        ? 5
        : points.length > 10
        ? 2
        : 1;
    for (var i = 0; i < points.length; i++) {
      final point = points[i] as Map;
      final x = columnCenter(size.width, points.length, i);
      final amount = value(point);
      if (amount == null) {
        canvas.drawLine(
          Offset(x - 2, area.bottom - 1),
          Offset(x + 2, area.bottom - 1),
          Paint()
            ..strokeWidth = 2
            ..color = point['is_future'] == true
                ? const Color(0xffd9ded9)
                : const Color(0xff9ba69c),
        );
      } else {
        final h = math.max(2.0, area.bottom - yFor(amount));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - barWidth / 2, area.bottom - h, barWidth, h),
            const Radius.circular(4),
          ),
          Paint()
            ..color = i == selected
                ? barColor
                : barColor.withValues(alpha: .52),
        );
      }
      final goal = target(point);
      if (goal != null) {
        final y = yFor(goal);
        final halfWidth = math.min(15.0, step * .32);
        canvas.drawLine(
          Offset(x - halfWidth, y),
          Offset(x + halfWidth, y),
          targetPaint,
        );
      }
      if (i % labelInterval == 0 || i == points.length - 1) {
        final label = layoutText(
          (point['label'] as String).replaceAll('月', ''),
          nutritionMuted,
          fontSize: 10,
        );
        label.paint(canvas, Offset(x - label.width / 2, area.bottom + 5));
        label.dispose();
      }
    }

    final dayGoal = dailyTarget;
    if (dayGoal != null) {
      final y = yFor(dayGoal);
      for (double x = area.left; x < area.right; x += 8) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 4, area.right), y),
          targetPaint,
        );
      }
    }

    final occupied = <Rect>[];
    void goalLabel(
      String text,
      double centerX,
      num amount, {
      required bool emphasized,
    }) {
      final label = layoutText(
        text,
        _targetColor,
        fontSize: 10,
        weight: emphasized ? FontWeight.w700 : FontWeight.w500,
      );
      if (label.width > area.width) {
        label.dispose();
        return;
      }
      final x = (centerX - label.width / 2).clamp(
        area.left,
        area.right - label.width,
      );
      final y = math.max(0.0, yFor(amount) - label.height - 3);
      final bounds = Rect.fromLTWH(x, y, label.width, label.height);
      if (!occupied.any((rect) => rect.overlaps(bounds.inflate(2)))) {
        occupied.add(bounds.inflate(2));
        if (emphasized) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              bounds.inflate(2),
              const Radius.circular(3),
            ),
            Paint()..color = const Color(0xfffffefa),
          );
        }
        label.paint(canvas, Offset(x, y));
      }
      label.dispose();
    }

    if (dayGoal != null) {
      goalLabel(
        '全天目标 ${nutritionAmount(dayGoal)}',
        area.right,
        dayGoal,
        emphasized: true,
      );
    }
    // Reserve the selected value first. A month can have more labels than pixels.
    for (final i in [
      selected,
      for (var i = 0; i < points.length; i++)
        if (i != selected) i,
    ]) {
      final goal = target(points[i] as Map);
      if (goal != null) {
        goalLabel(
          nutritionAmount(goal),
          columnCenter(size.width, points.length, i),
          goal,
          emphasized: i == selected,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant TrendBars old) =>
      points != old.points ||
      metric != old.metric ||
      selected != old.selected ||
      fontFamily != old.fontFamily ||
      dailyTarget != old.dailyTarget;
}
