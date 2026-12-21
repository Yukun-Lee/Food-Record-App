/// Local device time determines the initial meal; users can override it.
String defaultMealType(DateTime now) {
  if (now.hour >= 5 && now.hour < 11) return '早餐';
  if (now.hour >= 11 && now.hour < 15) return '午餐';
  if (now.hour >= 17 && now.hour < 22) return '晚餐';
  return '加餐';
}
