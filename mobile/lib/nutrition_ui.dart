import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'food_catalog.dart';

const ink = Color(0xff1d2622);
const accent = Color(0xff087d57);
const nutritionMuted = Color(0xff626d66);
const macroColors = {
  'protein': Color(0xff46ad7c),
  'fat': Color(0xffdba73b),
  'carbs': Color(0xff6495d6),
};
String amount(dynamic n) =>
    n == null ? '未记录' : '${(n as num).toStringAsFixed(1)} g';

class MacroRow extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool compact;
  const MacroRow(this.data, {super.key, this.compact = false});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final columns = compact && c.maxWidth < 210 ? 2 : 3;
        return Wrap(spacing: 8, runSpacing: 10, children: [
          for (final e in [
            ('protein', '蛋白质'),
            ('fat', '脂肪'),
            ('carbs', '碳水')
          ])
            SizedBox(
                width: (c.maxWidth - 8 * (columns - 1)) / columns,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.$2,
                          style: const TextStyle(
                              color: Color(0xff78817c), fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(amount(data[e.$1]),
                          style: TextStyle(
                              fontSize: compact ? 13 : 19,
                              fontWeight: FontWeight.w600,
                              color: ink)),
                      if (!compact) ...[
                        const SizedBox(height: 8),
                        Container(height: 3, width: 30, color: macroColors[e.$1])
                      ],
                    ]))
        ]);
      });
}

IconData categoryIcon(String category, String name) {
  if (category == 'grain' || RegExp('饭|面|粥|面包|薯').hasMatch(name)) {
    return Icons.rice_bowl_outlined;
  }
  if (category == 'egg' || name.contains('蛋')) return Icons.egg_outlined;
  if (category == 'vegetable' || RegExp('菜|菇|笋').hasMatch(name)) {
    return Icons.grass;
  }
  if (category == 'fruit' || RegExp('果|蕉|橙|桃').hasMatch(name)) {
    return Icons.apple_outlined;
  }
  if (category == 'drink' || RegExp('茶|奶|水|咖啡').hasMatch(name)) {
    return Icons.local_cafe_outlined;
  }
  if (category == 'seafood' || RegExp('鱼|虾').hasMatch(name)) {
    return Icons.set_meal_outlined;
  }
  return Icons.restaurant_outlined;
}

class PrivatePhoto extends StatefulWidget {
  final Api api;
  final String path;
  final Widget fallback;
  final double size;
  const PrivatePhoto(
      {super.key,
      required this.api,
      required this.path,
      required this.fallback,
      this.size = 82});
  @override
  State<PrivatePhoto> createState() => _PrivatePhotoState();
}

class _PrivatePhotoState extends State<PrivatePhoto> {
  late Future<Uint8List?> photo;
  Future<Uint8List?> fetch() async {
    try {
      final r = await widget.api.client
          .get(Uri.parse('${widget.api.baseUrl}${widget.path}'), headers: {
        'Authorization': 'Bearer ${widget.api.token}'
      }).timeout(const Duration(seconds: 15));
      return r.statusCode == 200 ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    photo = fetch();
  }

  @override
  void didUpdateWidget(covariant PrivatePhoto old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.api.token != widget.api.token) {
      photo = fetch();
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: widget.size,
      height: widget.size,
      child: FutureBuilder<Uint8List?>(
          future: photo,
          builder: (context, snapshot) => snapshot.data == null
              ? widget.fallback
              : Image.memory(snapshot.data!,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => widget.fallback)));
}

class FoodTile extends StatelessWidget {
  final Api api;
  final Map<String, dynamic> food;
  final String? analysisId;
  const FoodTile({
    super.key,
    required this.api,
    required this.food,
    this.analysisId,
  });
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FoodPresetImage(
            category: food['category'] ?? 'other',
            name: food['name'],
            size: 40,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  food['name'],
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                if (matchFood(
                  food['name'],
                  food['category'] ?? 'other',
                ).illustrative)
                  const Text(
                    '主食材示意',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                const SizedBox(height: 2),
                Text(
                  '约 ${(food['grams'] as num).toStringAsFixed(0)} g  ·  ${(food['calories'] as num).toStringAsFixed(0)} kcal',
                  style: const TextStyle(
                    fontSize: 12,
                    color: accent,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                MacroRow(food, compact: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class WeekStrip extends StatelessWidget {
  final DateTime day;
  final ValueChanged<DateTime> onChanged;
  const WeekStrip({super.key, required this.day, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final start = DateTime(day.year, day.month, day.day - day.weekday + 1);
    final today = DateTime.now();
    return Material(
      color: const Color(0xfffbfaf6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xffe8e8e0)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _dayButton(
                  DateTime(start.year, start.month, start.day + i),
                  today,
                  ['一', '二', '三', '四', '五', '六', '日'][i],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dayButton(DateTime date, DateTime today, String weekday) {
    final chosen = DateUtils.isSameDay(day, date);
    final isToday = DateUtils.isSameDay(today, date);
    return Semantics(
      selected: chosen,
      label: '${date.month}月${date.day}日',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(date),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                weekday,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.12,
                  color: nutritionMuted,
                ),
              ),
              const SizedBox(height: 2),
              Center(
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 27,
                    minHeight: 26,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: chosen ? accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: isToday && !chosen
                        ? Border.all(color: const Color(0xffb9d6c6))
                        : null,
                  ),
                  child: Text(
                    '${date.day}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.12,
                      fontWeight: FontWeight.w700,
                      color: chosen
                          ? Colors.white
                          : isToday
                          ? accent
                          : ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 随 App 保存的食物插画，只用于展示。
class FoodPresetImage extends StatelessWidget {
  final String category, name;
  final double size;
  const FoodPresetImage(
      {super.key, required this.category, required this.name, this.size = 64});
  @override
  Widget build(BuildContext context) {
    final art = matchFood(name, category);
    if (art.sheet == 'luncheon-meat') {
      return Image.asset('assets/food/luncheon-meat.png',
          width: size, height: size, fit: BoxFit.contain);
    }
    return Semantics(
        label: '食物预置示意图',
        child: ClipRect(
            child: SizedBox(
                width: size,
                height: size,
                child: OverflowBox(
                  maxWidth: size * 3,
                  maxHeight: size * 3,
                  alignment: Alignment(art.cell % 3 - 1.0, art.cell ~/ 3 - 1.0),
                  child: Image.asset('assets/food/${art.sheet}.png',
                      width: size * 3, height: size * 3, fit: BoxFit.fill),
                ))));
  }
}

class MealPhoto extends StatelessWidget {
  final Api api;
  final String analysisId;
  final double size;
  const MealPhoto(
      {super.key,
      required this.api,
      required this.analysisId,
      this.size = 210});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: const Color(0xffedddc5),
          borderRadius: BorderRadius.circular(22)),
      child: Center(
          child: PrivatePhoto(
              api: api,
              path: '/analyses/$analysisId/sticker',
              size: size,
              fallback: PrivatePhoto(
                  api: api,
                  path: '/analyses/$analysisId/image',
                  size: size,
                  fallback: const Icon(Icons.photo_outlined,
                      color: Colors.grey, size: 40)))));
}
