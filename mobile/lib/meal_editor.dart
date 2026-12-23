import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'food_nutrition_presets.dart';
import 'meal_calendar.dart';
import 'meal_time.dart';
import 'nutrition_ui.dart';

class FoodDraft {
  final TextEditingController name, grams, calories;
  final Map<String, TextEditingController> nutrients = {};
  String category = 'other';
  int? sourceIndex;
  double? previousGrams;
  final Map<TextEditingController, double> _baseValues = {};
  final Map<TextEditingController, double> _baseWeights = {};
  final Map<TextEditingController, String> _lastOutputs = {};
  FoodDraft([Map<String, dynamic>? data])
      : name = TextEditingController(text: data?['name']?.toString() ?? ''),
        grams = TextEditingController(text: data?['grams']?.toString() ?? ''),
        calories =
            TextEditingController(text: data?['calories']?.toString() ?? '') {
    category = data?['category'] ?? 'other';
    sourceIndex = data?['source_index'];
    previousGrams = double.tryParse(grams.text);
    for (final key in ['protein', 'fat', 'carbs']) {
      nutrients[key] =
          TextEditingController(text: data?[key]?.toString() ?? '');
    }
  }
  void applyNutritionPreset(FoodNutritionPreset preset) {
    final enteredWeight = double.tryParse(grams.text);
    final weight = enteredWeight != null &&
            enteredWeight.isFinite && enteredWeight > 0 && enteredWeight <= 10000
        ? enteredWeight
        : 100.0;
    if (weight != enteredWeight) grams.text = '100';
    name.text = preset.name;
    category = preset.category;
    previousGrams = weight;

    for (final entry in {
      calories: preset.calories,
      nutrients['protein']!: preset.protein,
      nutrients['fat']!: preset.fat,
      nutrients['carbs']!: preset.carbs,
    }.entries) {
      final controller = entry.key;
      _baseValues[controller] = entry.value;
      _baseWeights[controller] = 100;
      controller.text = (entry.value * weight / 100).toStringAsFixed(2);
      _lastOutputs[controller] = controller.text;
    }
  }

  void changeGrams(double next) {
    if (!next.isFinite || next <= 0 || next > 10000) return;
    final previous = previousGrams;
    if (previous != null && previous > 0) {
      for (final controller in [calories, ...nutrients.values]) {
        if (controller.text != _lastOutputs[controller]) {
          final value = double.tryParse(controller.text);
          if (value == null || !value.isFinite) {
            _baseValues.remove(controller);
          } else {
            _baseValues[controller] = value;
            _baseWeights[controller] = previous;
          }
        }
        final value = _baseValues[controller];
        if (value != null) {
          controller.text =
              (value * next / _baseWeights[controller]!).toStringAsFixed(2);
          _lastOutputs[controller] = controller.text;
        }
      }
    }
    previousGrams = next;
  }

  void dispose() {
    name.dispose();
    grams.dispose();
    calories.dispose();
    for (final controller in nutrients.values) {
      controller.dispose();
    }
  }

  Map<String, dynamic> rawJson() => {
        'name': name.text,
        'grams': grams.text,
        'calories': calories.text,
        'category': category,
        'source_index': sourceIndex,
        for (final e in nutrients.entries) e.key: e.value.text
      };

  Map<String, dynamic> toJson() => {
        'category': category,
        'source_index': sourceIndex,
        'name': name.text.trim(),
        'grams': double.parse(grams.text),
        'calories': double.parse(calories.text),
        for (final entry in nutrients.entries)
          entry.key: entry.value.text.trim().isEmpty
              ? null
              : double.parse(entry.value.text),
      };
}

class MealEditor extends StatefulWidget {
  final Api api;
  final DateTime day;
  final Map<String, dynamic>? meal, analysis, draft;
  final ValueChanged<Map<String, dynamic>>? onDraftChanged;
  const MealEditor(
      {super.key,
      required this.api,
      required this.day,
      this.meal,
      this.analysis,
      this.draft,
      this.onDraftChanged});
  @override
  State<MealEditor> createState() => _MealEditorState();
}

class _MealEditorState extends State<MealEditor> {
  final form = GlobalKey<FormState>();
  final note = TextEditingController();
  final List<FoodDraft> foods = [];
  late DateTime day;
  late String mealType;
  bool busy = false, saved = false, uncertain = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final data = widget.meal ?? widget.draft;
    uncertain = data?['uncertain'] == true;
    day = data?['day'] == null ? widget.day : DateTime.parse(data!['day']);
    mealType = data?['meal_type'] ?? defaultMealType(DateTime.now());
    note.text = data?['note'] ?? '';
    for (final item in data?['items'] ?? widget.analysis?['items'] ?? []) {
      foods.add(FoodDraft(Map<String, dynamic>.from(item)));
    }
    if (foods.isEmpty) foods.add(FoodDraft());
  }

  @override
  void dispose() {
    if (!saved) {
      widget.onDraftChanged?.call({
        'day': dayKey(day),
        'meal_type': mealType,
        'note': note.text,
        'uncertain': uncertain,
        'items': foods.map((f) => f.rawJson()).toList()
      });
    }
    for (final f in foods) {
      f.dispose();
    }
    note.dispose();
    super.dispose();
  }

  String? number(String? value, bool grams) {
    final n = double.tryParse(value ?? '');
    return n == null ||
            !n.isFinite ||
            (grams ? n <= 0 || n > 10000 : n < 0 || n > 50000)
        ? (grams ? '请输入大于0且不超过10000的重量' : '请输入0—50000的数值')
        : null;
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = widget.meal?['id'];
      final response = await widget.api.request(
          id == null ? 'POST' : 'PUT', id == null ? '/meals' : '/meals/$id', {
        'day': dayKey(day),
        'meal_type': mealType,
        'note': note.text,
        'analysis_id': widget.meal?['analysis_id'] ?? widget.analysis?['id'],
        'items': foods.map((f) => f.toJson()).toList()
      });
      saved = true;
      if (mounted) Navigator.pop(context, Map<String, dynamic>.from(response));
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          uncertain = widget.meal == null &&
              e is ApiError &&
              (e.status == 0 || e.status >= 500);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseNutritionPreset(FoodDraft food) async {
    final preset = await showFoodNutritionPresets(context);
    if (preset != null && mounted && foods.contains(food)) {
      setState(() => food.applyNutritionPreset(preset));
    }
  }

  Widget numeric(FoodDraft f, String label, TextEditingController controller,
          {bool weight = false, bool optional = false, String unit = 'g'}) =>
      TextFormField(
          controller: controller,
          enabled: !busy && !uncertain,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: weight
              ? (v) {
                  final n = double.tryParse(v);
                  if (n != null) f.changeGrams(n);
                }
              : null,
          decoration: InputDecoration(
              labelText: label,
              suffixText: unit,
              hintText: optional ? '未记录' : null,
              errorMaxLines: 3),
          validator: (v) {
            if (optional && (v == null || v.trim().isEmpty)) return null;
            return optional
                ? (double.tryParse(v ?? '') == null ||
                        !double.parse(v!).isFinite ||
                        double.parse(v) < 0 ||
                        double.parse(v) > 10000
                    ? '填写0—10000的数值'
                    : null)
                : number(v, weight);
          });
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(widget.meal == null ? '确认这一餐' : '编辑这一餐')),
      body: Form(
          key: form,
          child: ListView(padding: const EdgeInsets.all(20), children: [
            const Text('确认食物与份量',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w600)),
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('修改克数会同步调整这份食物的热量和营养。可逐项修正，未知营养留空。',
                    style: TextStyle(color: Color(0xff748177), fontSize: 13))),
            if ((widget.meal?['analysis_id'] ?? widget.analysis?['id']) != null)
              MealPhoto(
                  api: widget.api,
                  analysisId:
                      widget.meal?['analysis_id'] ?? widget.analysis!['id'],
                  size: 180),
            if ((widget.analysis?['note'] ?? '').isNotEmpty)
              Material(
                  color: Colors.transparent,
                  child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('查看 AI 估算依据',
                          style: TextStyle(fontSize: 13)),
                      children: [
                        Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(widget.analysis!['note'],
                                style: const TextStyle(fontSize: 13)))
                      ])),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              final d = await showMealDatePicker(
                                context,
                                api: widget.api,
                                initialDate: day,
                              );
                              if (d != null && mounted) setState(() => day = d);
                            },
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text(dayKey(day)))),
              const SizedBox(width: 12),
              DropdownButton<String>(
                  value: mealType,
                  items: ['早餐', '午餐', '晚餐', '加餐']
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: busy ? null : (v) => setState(() => mealType = v!))
            ]),
            const SizedBox(height: 20),
            for (final f in foods)
              Card(
                  key: ObjectKey(f),
                  color: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24)),
                  margin: const EdgeInsets.only(bottom: 20),
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              FoodPresetImage(
                                  category: f.category,
                                  name: f.name.text,
                                  size: 56),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Text('食品 ${foods.indexOf(f) + 1}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 16))),
                              IconButton(
                                  tooltip: '移除食品',
                                  onPressed: busy || foods.length == 1
                                      ? null
                                      : () {
                                          setState(() => foods.remove(f));
                                          WidgetsBinding.instance
                                              .addPostFrameCallback(
                                                  (_) => f.dispose());
                                        },
                                  icon: const Icon(Icons.close, size: 20))
                            ]),
                            const SizedBox(height: 18),
                            TextFormField(
                                controller: f.name,
                                enabled: !busy && !uncertain,
                                maxLength: 100,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                    labelText: '食物名称', counterText: ''),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? '请填写食物名称'
                                    : null),
                            TextButton.icon(
                              onPressed: busy || uncertain
                                  ? null
                                  : () => chooseNutritionPreset(f),
                              icon: const Icon(Icons.search, size: 18),
                              label: const Text('选用营养预设'),
                            ),
                            const SizedBox(height: 12),
                            LayoutBuilder(builder: (context, c) {
                              final single = c.maxWidth < 240;
                              return Wrap(
                                  spacing: 14,
                                  runSpacing: 22,
                                  children: [
                                    SizedBox(
                                        width: single
                                            ? c.maxWidth
                                            : (c.maxWidth - 14) / 2,
                                        child: numeric(f, '预估重量', f.grams,
                                            weight: true)),
                                    SizedBox(
                                        width: single
                                            ? c.maxWidth
                                            : (c.maxWidth - 14) / 2,
                                        child: numeric(f, '热量', f.calories,
                                            unit: 'kcal'))
                                  ]);
                            }),
                            const Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: Divider(height: 1)),
                            LayoutBuilder(builder: (context, c) {
                              final one = c.maxWidth < 250;
                              return Wrap(
                                  spacing: 14,
                                  runSpacing: 22,
                                  children: [
                                    for (final e in {
                                      'protein': '蛋白质',
                                      'fat': '脂肪',
                                      'carbs': '碳水'
                                    }.entries)
                                      SizedBox(
                                          width: one || e.key == 'carbs'
                                              ? c.maxWidth
                                              : (c.maxWidth - 14) / 2,
                                          child: numeric(
                                              f, e.value, f.nutrients[e.key]!,
                                              optional: true))
                                  ]);
                            }),
                          ]))),
            OutlinedButton.icon(
                onPressed: busy || uncertain || foods.length >= 50
                    ? null
                    : () => setState(() => foods.add(FoodDraft())),
                icon: const Icon(Icons.add),
                label: const Text('补充一项食物')),
            const SizedBox(height: 20),
            TextFormField(
                controller: note,
                enabled: !busy,
                maxLength: 500,
                maxLines: 2,
                decoration: const InputDecoration(labelText: '备注（选填）')),
            if (error != null)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child:
                      Text(error!, style: const TextStyle(color: Colors.red))),
            if (uncertain) ...[
              const Text('保存结果尚未确认，请先返回记录列表核实，避免重复记录。'),
              TextButton(
                  onPressed: () => Navigator.pop(
                      context, {'day': dayKey(day), 'uncertain': true}),
                  child: const Text('返回记录列表核实'))
            ],
            FilledButton(
                onPressed: busy || uncertain ? null : save,
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(busy ? '保存中…' : '确认并保存'))),
            const SizedBox(height: 24),
          ])));
}
