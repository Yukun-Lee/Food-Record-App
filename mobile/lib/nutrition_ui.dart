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
  const MacroRow(this.data, {super.key, required this.compact});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 2,
    children: [
      for (final (key, label) in [
        ('protein', '蛋白质'),
        ('fat', '脂肪'),
        ('carbs', '碳水'),
      ])
        Text(
          '$label ${amount(data[key])}',
          style: TextStyle(
            fontSize: compact ? 10 : 11,
            height: 1.2,
            color: nutritionMuted,
          ),
        ),
    ],
  );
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
  final Map<String, dynamic> food;
  final bool compact;

  const FoodTile({super.key, required this.food, required this.compact});

  @override
  Widget build(BuildContext context) {
    final category = food['category'] ?? 'other';
    final name = food['name'] as String;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 4 : 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!compact) ...[
            FoodPresetImage(category: category, name: name, size: 28),
            const SizedBox(width: 7),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: compact ? 13 : 15,
                    height: 1.18,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                if (!compact && matchFood(name, category).illustrative)
                  const Text(
                    '主食材示意',
                    style: TextStyle(fontSize: 10, color: nutritionMuted),
                  ),
                const SizedBox(height: 2),
                Text(
                  '约 ${(food['grams'] as num).toStringAsFixed(0)} g · ${(food['calories'] as num).toStringAsFixed(0)} kcal',
                  style: TextStyle(
                    fontSize: compact ? 11 : 12,
                    height: 1.2,
                    color: accent,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                MacroRow(food, compact: compact),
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
  final double height;
  final bool compact;
  const WeekStrip({
    super.key,
    required this.day,
    required this.onChanged,
    required this.height,
    this.compact = false,
  });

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
      child: SizedBox(
        height: height,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 5,
            vertical: compact ? 2 : 5,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: _dayLabel(date, weekday, chosen, isToday),
        ),
      ),
    );
  }

  Widget _dayLabel(DateTime date, String weekday, bool chosen, bool isToday) =>
      Container(
        constraints: BoxConstraints(minWidth: compact ? 36 : 44),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 6,
          vertical: compact ? 2 : 3,
        ),
        decoration: BoxDecoration(
          color: chosen ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isToday && !chosen
                ? const Color(0xffb9d6c6)
                : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              weekday,
              style: TextStyle(
                fontSize: compact ? 12 : 14,
                height: 1.12,
                color: chosen ? Colors.white : nutritionMuted,
              ),
            ),
            SizedBox(height: compact ? 3 : 4),
            Text(
              '${date.day}',
              style: TextStyle(
                fontSize: compact ? 16 : 18,
                height: 1.12,
                fontWeight: FontWeight.w700,
                color: chosen
                    ? Colors.white
                    : isToday
                    ? accent
                    : ink,
              ),
            ),
          ],
        ),
      );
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
  final double size, inset;
  const MealPhoto(
      {super.key,
      required this.api,
      required this.analysisId,
      this.size = 210,
      this.inset = 12});
  @override
  Widget build(BuildContext context) => Container(
      padding: EdgeInsets.all(inset),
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
