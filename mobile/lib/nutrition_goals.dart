import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'nutrition_ui.dart';
import 'water_tracking.dart';

const nutritionMetrics = {
  'calories': '热量',
  'protein': '蛋白质',
  'fat': '脂肪',
  'carbs': '碳水',
};

String nutritionUnit(String metric) => metric == 'calories' ? 'kcal' : 'g';

String nutritionAmount(num value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  if (value > 0 && value < .01) return value.toStringAsPrecision(2);
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
}

class NutritionGoalSettings extends StatefulWidget {
  final Api api;
  final VoidCallback onSaved;

  const NutritionGoalSettings(
      {super.key, required this.api, required this.onSaved});

  @override
  State<NutritionGoalSettings> createState() => _NutritionGoalSettingsState();
}

class _NutritionGoalSettingsState extends State<NutritionGoalSettings> {
  final form = GlobalKey<FormState>();
  final fields = {
    for (final metric in nutritionMetrics.keys) metric: TextEditingController()
  };
  String? today, effectiveDay, error;
  bool loading = true, saving = false, savingWater = false;
  bool waterSupported = false;
  int? waterGoal;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void readGoal(Map response, {required bool fillFields}) {
    today = response['today'] as String;
    if (response.containsKey('water_goal_ml')) {
      waterSupported = true;
      waterGoal = (response['water_goal_ml'] as num?)?.toInt();
    }
    final goal = response['goal'] as Map?;
    effectiveDay = goal?['effective_day'] as String?;
    if (fillFields) {
      for (final entry in fields.entries) {
        final value = goal?['targets'][entry.key] as num?;
        entry.value.text = value?.toString() ?? '';
      }
    }
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final response = await widget.api.request('GET', '/goals') as Map;
      if (mounted) setState(() => readGoal(response, fillFields: true));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    final date = today;
    if (saving || date == null || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final targets = fields.map(
        (metric, field) => MapEntry(metric, double.parse(field.text.trim())));
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final response = await widget.api.request('PUT', '/goals', {
        'effective_day': date,
        ...targets,
      }) as Map;
      saved(response);
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.status == 0 || e.status == 409 || e.status >= 500) {
        try {
          final response = await widget.api.request('GET', '/goals') as Map;
          if (!mounted) return;
          final goal = response['goal'] as Map?;
          if (goal?['effective_day'] == date &&
              targets.entries.every(
                  (entry) => goal!['targets'][entry.key] == entry.value)) {
            saved(response);
            return;
          }
          setState(() => readGoal(response, fillFields: false));
          if (response['today'] != date) {
            setState(() => error = '日期已变更，请核对后再次保存');
            return;
          }
        } on Exception {
          // Keep the draft if the server cannot confirm the save.
        }
      }
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> editWaterGoal() async {
    final date = today;
    if (date == null || savingWater || saving) return;
    final target = await pickWaterVolume(
      context,
      title: '每日饮水目标',
      current: waterGoal,
      limit: 50000,
    );
    if (target == null || !mounted) return;
    setState(() => savingWater = true);
    try {
      await widget.api.request('PUT', '/water/goal', {
        'effective_day': date,
        'target_ml': target,
      });
      if (!mounted) return;
      setState(() => waterGoal = target);
      widget.onSaved();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存饮水目标')),
      );
    } on ApiError catch (error) {
      if (!mounted) return;
      if (error.status == 409) {
        try {
          final response = await widget.api.request('GET', '/goals') as Map;
          if (mounted) setState(() => readGoal(response, fillFields: false));
        } on ApiError {
          // Preserve the nutrition form if the refresh also fails.
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } finally {
      if (mounted) setState(() => savingWater = false);
    }
  }

  void saved(Map response) {
    if (!mounted) return;
    setState(() => readGoal(response, fillFields: false));
    widget.onSaved();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已保存每日目标')));
  }

  String? validate(String metric, String? text) {
    final value = double.tryParse(text?.trim() ?? '');
    final limit = metric == 'calories' ? 50000 : 10000;
    if (value == null || !value.isFinite || value <= 0) return '须大于 0';
    if (value > limit) return '上限 $limit';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (today == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error ?? '无法读取目标', textAlign: TextAlign.center),
              TextButton(onPressed: load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 330;
          final roomy = constraints.maxHeight >= 530;
          final fieldGap = compact
              ? 5.0
              : roomy
              ? 14.0
              : 11.0;
          return Align(
            alignment: roomy ? const Alignment(0, -.45) : Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, compact ? 2 : 12, 16, 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Form(
                  key: form,
                  child: Container(
                    key: const ValueKey('nutrition-goals-panel'),
                    padding: EdgeInsets.all(compact ? 7 : 15),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0xffe8e8e0)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!compact) ...[
                          Container(
                            padding: EdgeInsets.all(roomy ? 17 : 11),
                            decoration: BoxDecoration(
                              color: const Color(0xff205940),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.flag_outlined,
                                  color: Color(0xffd7eadc),
                                  size: 23,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '每日营养目标',
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        effectiveDay == null
                                            ? '尚未设置目标'
                                            : '现有目标自 $effectiveDay 生效',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xffd7eadc),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 13),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: goalField(
                                'calories',
                                compact: compact,
                                roomy: roomy,
                              ),
                            ),
                            SizedBox(width: fieldGap),
                            Expanded(
                              child: goalField(
                                'protein',
                                compact: compact,
                                roomy: roomy,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: fieldGap),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: goalField(
                                'fat',
                                compact: compact,
                                roomy: roomy,
                              ),
                            ),
                            SizedBox(width: fieldGap),
                            Expanded(
                              child: goalField(
                                'carbs',
                                compact: compact,
                                roomy: roomy,
                              ),
                            ),
                          ],
                        ),
                        if (waterSupported) ...[
                          SizedBox(height: fieldGap),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xffedf4f4),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 10, right: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      waterGoal == null
                                          ? '每日饮水目标 · 未设置'
                                          : '每日饮水目标 · $waterGoal mL',
                                      style: const TextStyle(fontSize: 13, color: waterAccent),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: saving || savingWater ? null : editWaterGoal,
                                    style: TextButton.styleFrom(
                                      foregroundColor: waterAccent,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text('设置饮水目标'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (!compact) ...[
                          const SizedBox(height: 10),
                          Text(
                            '本次修改自 $today（北京时间）生效，历史日期沿用原目标。',
                            style: const TextStyle(
                              fontSize: 11,
                              height: 1.25,
                              color: nutritionMuted,
                            ),
                          ),
                        ],
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          ),
                        SizedBox(height: compact ? 4 : 10),
                        FilledButton(
                          onPressed: saving ? null : save,
                          child: Text(saving ? '正在保存…' : '保存目标'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget goalField(
    String metric, {
    required bool compact,
    required bool roomy,
  }) {
    final color = macroColors[metric] ?? accent;
    final icon = switch (metric) {
      'calories' => Icons.local_fire_department_outlined,
      'protein' => Icons.egg_outlined,
      'fat' => Icons.water_drop_outlined,
      _ => Icons.rice_bowl_outlined,
    };
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(compact ? 10 : 14),
      borderSide: BorderSide.none,
    );
    return TextFormField(
      key: ValueKey('goal-$metric'),
      controller: fields[metric],
      enabled: !saving,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: metric == 'carbs'
          ? TextInputAction.done
          : TextInputAction.next,
      style: TextStyle(
        fontSize: compact ? 15 : 19,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      decoration: InputDecoration(
        labelText: nutritionMetrics[metric],
        prefixIcon: roomy ? Icon(icon, size: 19, color: color) : null,
        prefixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 42,
        ),
        labelStyle: TextStyle(
          fontSize: compact ? 12 : 13,
          color: nutritionMuted,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixText: nutritionUnit(metric),
        suffixStyle: const TextStyle(fontSize: 12, color: nutritionMuted),
        isDense: true,
        filled: true,
        fillColor: Color.alphaBlend(color.withValues(alpha: .09), Colors.white),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: BorderSide(color: color)),
        errorBorder: border.copyWith(
          borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: compact
              ? 7
              : roomy
              ? 18
              : 13,
        ),
        errorStyle: const TextStyle(fontSize: 11, height: 1.15),
        errorMaxLines: 2,
      ),
      validator: (text) => validate(metric, text),
    );
  }
}
