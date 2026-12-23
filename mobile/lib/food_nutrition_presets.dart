import 'package:material_ui/material_ui.dart';

import 'nutrition_ui.dart';

typedef FoodNutritionPreset = ({
  String name,
  String keywords,
  String category,
  double calories,
  double protein,
  double fat,
  double carbs,
});

// USDA FoodData Central, SR Legacy (April 2018), per 100 g edible portion.
// Nutrient IDs 1008 (kcal), 1003 (protein), 1004 (fat), 1005 (total carbohydrate).
// https://fdc.nal.usda.gov/download-datasets/
const foodNutritionPresets = <FoodNutritionPreset>[
  // FDC 169757
  (
    name: '白米饭（熟）',
    keywords: '米饭 白饭 大米 米 粳米 饭',
    category: 'grain',
    calories: 130,
    protein: 2.69,
    fat: 0.28,
    carbs: 28.17,
  ),
  // FDC 173424
  (
    name: '水煮鸡蛋',
    keywords: '鸡蛋 水煮蛋 煮蛋 蛋',
    category: 'egg',
    calories: 155,
    protein: 12.58,
    fat: 10.61,
    carbs: 1.12,
  ),
  // FDC 171477
  (
    name: '烤鸡胸肉（去皮）',
    keywords: '鸡胸 鸡肉 鸡脯肉',
    category: 'meat',
    calories: 165,
    protein: 31.02,
    fat: 3.57,
    carbs: 0,
  ),
  // FDC 172217
  (
    name: '全脂牛奶',
    keywords: '牛奶 纯牛奶 奶 全脂',
    category: 'drink',
    calories: 61,
    protein: 3.15,
    fat: 3.27,
    carbs: 4.78,
  ),
  // FDC 173944
  (
    name: '香蕉',
    keywords: '香蕉 水果',
    category: 'fruit',
    calories: 89,
    protein: 1.09,
    fat: 0.33,
    carbs: 22.84,
  ),
  // FDC 171688
  (
    name: '苹果（带皮）',
    keywords: '苹果 水果',
    category: 'fruit',
    calories: 52,
    protein: 0.26,
    fat: 0.17,
    carbs: 13.81,
  ),
  // FDC 169967
  (
    name: '水煮西兰花',
    keywords: '西兰花 青花菜 蔬菜',
    category: 'vegetable',
    calories: 35,
    protein: 2.38,
    fat: 0.41,
    carbs: 7.18,
  ),
  // FDC 168483
  (
    name: '烤红薯（去皮）',
    keywords: '红薯 地瓜 番薯 甘薯',
    category: 'grain',
    calories: 90,
    protein: 2.01,
    fat: 0.15,
    carbs: 20.71,
  ),
  // FDC 171284
  (
    name: '原味全脂酸奶',
    keywords: '酸奶 原味 纯酸奶',
    category: 'drink',
    calories: 61,
    protein: 3.47,
    fat: 3.25,
    carbs: 4.66,
  ),
  // FDC 173905
  (
    name: '燕麦粥（水煮）',
    keywords: '燕麦 燕麦片 燕麦粥 麦片',
    category: 'grain',
    calories: 71,
    protein: 2.54,
    fat: 1.52,
    carbs: 12,
  ),
  // FDC 172475
  (
    name: '硬豆腐（生）',
    keywords: '豆腐 北豆腐 老豆腐 豆制品',
    category: 'soy',
    calories: 144,
    protein: 17.27,
    fat: 8.72,
    carbs: 2.78,
  ),
  // FDC 170438
  (
    name: '水煮土豆（去皮）',
    keywords: '土豆 马铃薯 洋芋',
    category: 'grain',
    calories: 87,
    protein: 1.87,
    fat: 0.1,
    carbs: 20.13,
  ),
  // FDC 175168
  (
    name: '烤三文鱼',
    keywords: '大西洋鲑 三文鱼 鲑鱼',
    category: 'seafood',
    calories: 206,
    protein: 22.1,
    fat: 12.35,
    carbs: 0,
  ),
  // FDC 172688
  (
    name: '全麦面包',
    keywords: '面包 吐司 全麦',
    category: 'grain',
    calories: 252,
    protein: 12.45,
    fat: 3.5,
    carbs: 42.71,
  ),
  // FDC 168409
  (
    name: '黄瓜（带皮）',
    keywords: '黄瓜 青瓜 蔬菜',
    category: 'vegetable',
    calories: 15,
    protein: 0.65,
    fat: 0.11,
    carbs: 3.63,
  ),
  // FDC 169737
  (
    name: '意面（熟）',
    keywords: '意大利面 意面 面条',
    category: 'grain',
    calories: 158,
    protein: 5.8,
    fat: 0.93,
    carbs: 30.86,
  ),
  // FDC 170457
  (
    name: '番茄（生）',
    keywords: '番茄 西红柿 蔬菜',
    category: 'vegetable',
    calories: 18,
    protein: 0.88,
    fat: 0.2,
    carbs: 3.89,
  ),
];

Future<FoodNutritionPreset?> showFoodNutritionPresets(BuildContext context) =>
    showDialog<FoodNutritionPreset>(
      context: context,
      builder: (_) => const _FoodNutritionPicker(),
    );

class _FoodNutritionPicker extends StatefulWidget {
  const _FoodNutritionPicker();

  @override
  State<_FoodNutritionPicker> createState() => _FoodNutritionPickerState();
}

class _FoodNutritionPickerState extends State<_FoodNutritionPicker> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final terms = query.trim().toLowerCase().split(RegExp(r'\s+'));
    final results = foodNutritionPresets.where((food) {
      final text = '${food.name} ${food.keywords}';
      return terms.every(text.contains);
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '常见食品营养预设',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭预设',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  '选用后带入名称和营养值，保留已填写的有效重量。数据为 USDA 每 100 g 参考值。',
                  style: TextStyle(fontSize: 12, color: nutritionMuted),
                ),
              ),
              TextField(
                decoration: const InputDecoration(
                  labelText: '搜索食物',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) => setState(() => query = value),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: SizedBox(
                  height: 292,
                  child: results.isEmpty
                      ? const Center(child: Text('没有找到匹配的食品'))
                      : ListView.builder(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: results.length,
                          itemBuilder: (context, index) {
                            final food = results[index];
                            return ListTile(
                              leading: FoodPresetImage(
                                category: food.category,
                                name: food.name,
                                size: 32,
                              ),
                              contentPadding: EdgeInsets.zero,
                              title: Text(food.name),
                              subtitle: Text(
                                '${food.calories.toStringAsFixed(0)} kcal / 100 g',
                              ),
                              trailing: const Icon(
                                Icons.chevron_right,
                                size: 20,
                              ),
                              onTap: () => Navigator.pop(context, food),
                            );
                          },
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
