class FoodArt {
  final String key, sheet;
  final int cell;
  final bool illustrative;
  const FoodArt(this.key, this.sheet, this.cell, {this.illustrative = false});
}

const foodSheets = <String, List<String>>{
  'vegetables': [
    'pumpkin',
    'broccoli',
    'carrot',
    'corn',
    'potato',
    'tomato',
    'cucumber',
    'cabbage',
    'lettuce'
  ],
  'proteins': [
    'chicken_dice',
    'chicken_breast',
    'chicken_leg',
    'pork',
    'beef',
    'fish_fillet',
    'fish',
    'shrimp',
    'whole_shrimp'
  ],
  'staples': [
    'rice',
    'noodles',
    'bread',
    'mantou',
    'dumpling',
    'baozi',
    'oatmeal',
    'sweet_potato',
    'purple_potato'
  ],
  'fruit': [
    'apple',
    'banana',
    'orange',
    'grapes',
    'strawberry',
    'watermelon',
    'pear',
    'tofu',
    'dried_tofu'
  ],
  'basics': [
    'boiled_egg',
    'fried_egg',
    'scrambled_egg',
    'milk',
    'yogurt',
    'soy_milk',
    'tea',
    'coffee',
    'water'
  ],
  'dishes': [
    'kung_pao',
    'tomato_egg',
    'fried_rice',
    'pork_congee',
    'fried_chicken',
    'fries',
    'burger',
    'pizza',
    'salad'
  ],
};

// Specific prepared dishes and shapes precede broad ingredient aliases.
const _rules = <String, String>{
  '宫保鸡丁|宫爆鸡丁': 'kung_pao',
  '(番茄|西红柿)炒(鸡)?蛋|炒蛋.*(番茄|西红柿)': 'tomato_egg',
  '蛋炒饭|炒米饭|炒饭': 'fried_rice',
  '皮蛋.*粥|瘦肉粥': 'pork_congee',
  '炸鸡|鸡米花|鸡排': 'fried_chicken',
  '薯条': 'fries',
  '汉堡': 'burger',
  '披萨|比萨': 'pizza',
  '沙拉|沙律': 'salad',
  '午餐肉|火腿|培根': 'luncheon',
  '紫薯': 'purple_potato',
  '红薯|地瓜|番薯': 'sweet_potato',
  '面包|吐司|三明治': 'bread',
  '馒头|花卷': 'mantou',
  '饺|馄饨': 'dumpling',
  '包子|小笼包|叉烧包': 'baozi',
  '燕麦|麦片': 'oatmeal',
  r'面条|拉面|米线|粉丝|意面|炒面|汤面|牛肉面|鸡蛋面|拌面|面$': 'noodles',
  '米饭|白饭|盖饭|鸡肉饭|牛肉饭|饭团|寿司|粥': 'rice',
  '鸡胸|鸡柳': 'chicken_breast',
  '鸡丁|鸡肉丁|鸡块': 'chicken_dice',
  '鸡腿|鸡翅': 'chicken_leg',
  '虾仁|虾肉|去壳虾': 'shrimp',
  '大虾|鲜虾|基围虾|龙虾|虾': 'whole_shrimp',
  '鱼片|鱼肉|鳕鱼|三文鱼|巴沙鱼': 'fish_fillet',
  '整鱼|鲫鱼|鲈鱼|鲤鱼|鱼': 'fish',
  '牛肉|牛腩|牛排|牛柳': 'beef',
  '猪肉|里脊|五花肉|排骨|肉丝|肉片': 'pork',
  '豆干|香干': 'dried_tofu',
  '豆腐': 'tofu',
  '水煮蛋|煮鸡蛋|白煮蛋|茶叶蛋|卤蛋': 'boiled_egg',
  '煎蛋|荷包蛋|太阳蛋': 'fried_egg',
  '炒蛋|炒鸡蛋': 'scrambled_egg',
  '鸡蛋|鸭蛋|蛋': 'boiled_egg',
  '鸡肉|鸡': 'chicken_dice',
  '西[兰蓝]花': 'broccoli',
  '南瓜': 'pumpkin',
  '胡萝卜|红萝卜': 'carrot',
  '玉米': 'corn',
  '土豆|马铃薯': 'potato',
  '番茄|西红柿': 'tomato',
  '黄瓜|青瓜': 'cucumber',
  '白菜|娃娃菜|卷心菜|包菜': 'cabbage',
  '生菜|青菜|油麦菜|菠菜|小白菜|蔬菜': 'lettuce',
  '苹果': 'apple',
  '香蕉': 'banana',
  '橙|橘|柑': 'orange',
  '葡萄|提子': 'grapes',
  '草莓': 'strawberry',
  '西瓜': 'watermelon',
  '梨': 'pear',
  '酸奶|优酪乳': 'yogurt',
  '豆浆|豆奶': 'soy_milk',
  '牛奶|纯奶|鲜奶': 'milk',
  '咖啡|拿铁|美式': 'coffee',
  '奶茶|绿茶|红茶|乌龙|茶': 'tea',
  '白水|白开水|饮用水|矿泉水|纯净水|苏打水': 'water',
};

FoodArt _art(String key, bool illustrative) {
  if (key == 'luncheon') {
    return FoodArt(key, 'luncheon-meat', 0, illustrative: illustrative);
  }
  for (final sheet in foodSheets.entries) {
    final index = sheet.value.indexOf(key);
    if (index >= 0) {
      return FoodArt(key, sheet.key, index, illustrative: illustrative);
    }
  }
  return const FoodArt('generic', 'food-atlas', 8, illustrative: true);
}

FoodArt matchFood(String name, [String category = 'other']) {
  final clean =
      name.toLowerCase().replaceAll(RegExp(r'\s+'), '').replaceAll('鱼香', '');
  for (final entry in _rules.entries) {
    if (RegExp(entry.key).hasMatch(clean)) {
      final dish = foodSheets['dishes']!.contains(entry.value);
      final ingredientGroups = <String>{};
      for (final rule in _rules.entries) {
        if (RegExp(rule.key).hasMatch(clean) &&
            !foodSheets['dishes']!.contains(rule.value)) {
          ingredientGroups.add(rule.value);
        }
      }
      // Overlapping shape aliases describe one ingredient, not a mixed dish.
      if (ingredientGroups.contains('chicken_breast') ||
          ingredientGroups.contains('chicken_leg')) {
        ingredientGroups.remove('chicken_dice');
      }
      if (ingredientGroups.contains('shrimp')) {
        ingredientGroups.remove('whole_shrimp');
      }
      if (ingredientGroups.contains('fish_fillet')) {
        ingredientGroups.remove('fish');
      }
      if (ingredientGroups.contains('fried_egg') ||
          ingredientGroups.contains('scrambled_egg')) {
        ingredientGroups.remove('boiled_egg');
      }
      if (RegExp('洋葱|青椒|木耳|香菇|蘑菇|茄子|莲藕|豆角|芹菜|辣椒').hasMatch(clean)) {
        ingredientGroups.add('other_vegetable');
      }
      final mixed = ingredientGroups.length > 1 ||
          RegExp('咖喱|鱼香|烩|炖|煲|炒|拌|三明治|寿司|饭团|鸡翅|龙虾|奶茶|火腿|培根|鳕鱼|三文鱼|鱼丸|肉丸|拿铁')
              .hasMatch(name);
      return _art(
          entry.value,
          !dish &&
              mixed &&
              !(entry.value == 'scrambled_egg' &&
                  ingredientGroups.length == 1));
    }
  }
  final fallback = {
    'grain': 'rice',
    'meat': 'chicken_dice',
    'seafood': 'fish_fillet',
    'egg': 'boiled_egg',
    'vegetable': 'lettuce',
    'fruit': 'apple',
    'drink': 'water'
  }[category];
  return _art(fallback ?? 'generic', true);
}
