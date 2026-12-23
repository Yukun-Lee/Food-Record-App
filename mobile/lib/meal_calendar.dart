import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'nutrition_ui.dart';

Future<DateTime?> showMealDatePicker(
  BuildContext context, {
  required Api api,
  required DateTime initialDate,
}) => showDialog<DateTime>(
  context: context,
  builder: (_) => _MealCalendar(api: api, initialDate: initialDate),
);

class _MealCalendar extends StatefulWidget {
  final Api api;
  final DateTime initialDate;

  const _MealCalendar({required this.api, required this.initialDate});

  @override
  State<_MealCalendar> createState() => _MealCalendarState();
}

class _MealCalendarState extends State<_MealCalendar> {
  final firstDate = DateTime(2020);
  final lastDate = DateTime(2100);
  final today = DateUtils.dateOnly(DateTime.now());
  late DateTime selected;
  late DateTime month;
  late Future<Set<String>> recordedDays;
  bool choosingYear = false;

  @override
  void initState() {
    super.initState();
    final initial = DateUtils.dateOnly(widget.initialDate);
    selected = initial.isBefore(firstDate)
        ? firstDate
        : initial.isAfter(lastDate)
        ? lastDate
        : initial;
    month = DateTime(selected.year, selected.month);
    recordedDays = loadRecordedDays();
  }

  Future<Set<String>> loadRecordedDays() async {
    final anchor = dayKey(month);
    try {
      final days = await widget.api.request(
        'GET',
        '/meals/recorded-days?month=$anchor',
      );
      return (days as List).cast<String>().toSet();
    } on ApiError catch (error) {
      // Older backends may route recorded-days through the integer meal ID route.
      if (error.status != 404 && error.status != 422) rethrow;
    }
    final response = await widget.api.request(
      'GET',
      '/trends?period=month&anchor=$anchor',
    );
    final points = (response as Map)['points'] as List;
    return {
      for (final point in points.cast<Map>())
        if ((point['meal_count'] as num) > 0) point['key'] as String,
    };
  }

  void displayMonth(DateTime next) {
    setState(() {
      month = next.isAfter(lastDate) ? lastDate : next;
      choosingYear = false;
      recordedDays = loadRecordedDays();
    });
  }

  Future<void> enterDate() async {
    final day = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: firstDate,
      lastDate: lastDate,
      initialEntryMode: DatePickerEntryMode.inputOnly,
      helpText: '输入日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (mounted && day != null) Navigator.pop(context, day);
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 370),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '选择日期',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: '输入日期',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: enterDate,
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: '上个月',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: choosingYear || !month.isAfter(firstDate)
                      ? null
                      : () =>
                            displayMonth(DateTime(month.year, month.month - 1)),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () =>
                        setState(() => choosingYear = !choosingYear),
                    child: Text(
                      choosingYear
                          ? '选择年份'
                          : '${month.year} 年 ${month.month} 月',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '下个月',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: choosingYear || !month.isBefore(lastDate)
                      ? null
                      : () =>
                            displayMonth(DateTime(month.year, month.month + 1)),
                ),
              ],
            ),
            if (choosingYear)
              SizedBox(
                height: 264,
                child: YearPicker(
                  firstDate: firstDate,
                  lastDate: lastDate,
                  selectedDate: month,
                  onChanged: (year) =>
                      displayMonth(DateTime(year.year, month.month)),
                ),
              )
            else
              FutureBuilder<Set<String>>(
                future: recordedDays,
                builder: (context, snapshot) {
                  final loading =
                      snapshot.connectionState != ConnectionState.done;
                  return monthGrid(
                    days: loading ? const {} : snapshot.data ?? const {},
                    loading: loading,
                    failed: !loading && snapshot.hasError,
                  );
                },
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, selected),
                  child: const Text('确定'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget monthGrid({
    required Set<String> days,
    required bool loading,
    required bool failed,
  }) {
    final offset = month.weekday - 1;
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    return Column(
      children: [
        Row(
          children: [
            for (final label in const ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: const TextStyle(color: nutritionMuted),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        for (var week = 0; week < 6; week++)
          Row(
            children: [
              for (
                var i = week * 7 - offset + 1;
                i <= week * 7 - offset + 7;
                i++
              )
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: i < 1 || i > count
                        ? null
                        : dateCell(DateTime(month.year, month.month, i), days),
                  ),
                ),
            ],
          ),
        SizedBox(
          height: 42,
          child: Center(
            child: failed
                ? TextButton(
                    onPressed: () =>
                        setState(() => recordedDays = loadRecordedDays()),
                    child: const Text('记录标记加载失败，点击重试'),
                  )
                : loading
                ? const Text(
                    '正在加载记录标记…',
                    style: TextStyle(fontSize: 12, color: nutritionMuted),
                  )
                : const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _RecordDot(color: accent),
                      SizedBox(width: 6),
                      Text(
                        '有餐食记录',
                        style: TextStyle(fontSize: 12, color: nutritionMuted),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget dateCell(DateTime date, Set<String> days) {
    final key = dayKey(date);
    final hasRecord = days.contains(key);
    final chosen = DateUtils.isSameDay(date, selected);
    final isToday = DateUtils.isSameDay(date, today);
    final enabled = !date.isBefore(firstDate) && !date.isAfter(lastDate);
    final foreground = chosen
        ? Colors.white
        : enabled
        ? ink
        : nutritionMuted;
    return Semantics(
      label: '${date.month}月${date.day}日${hasRecord ? '，有餐食记录' : ''}',
      selected: chosen,
      button: true,
      child: InkWell(
        key: ValueKey('meal-calendar-day-$key'),
        onTap: enabled ? () => setState(() => selected = date) : null,
        borderRadius: BorderRadius.circular(12),
        child: ExcludeSemantics(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
              decoration: BoxDecoration(
                color: chosen ? accent : null,
                border: isToday && !chosen ? Border.all(color: accent) : null,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    '${date.day}',
                    maxLines: 1,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 14,
                      height: 1.05,
                      fontWeight: chosen || isToday
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (hasRecord)
                    _RecordDot(
                      key: ValueKey('meal-calendar-record-$key'),
                      color: chosen ? Colors.white : accent,
                    )
                  else
                    const SizedBox(height: 5),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordDot extends StatelessWidget {
  final Color color;

  const _RecordDot({super.key, required this.color});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 5,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}
