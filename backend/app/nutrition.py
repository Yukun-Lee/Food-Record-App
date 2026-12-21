METRICS = ('calories', 'protein', 'fat', 'carbs')


def calorie_total(items):
    return round(sum(item['calories'] for item in items), 2)


def nutrition_totals(items):
    """Unknown macros remain unknown rather than being counted as zero."""
    result = {}
    for nutrient in METRICS[1:]:
        values = [item.get(nutrient) for item in items]
        result['total_' + nutrient] = None if any(value is None for value in values) else round(sum(values), 2)
        result['missing_' + nutrient + '_count'] = sum(value is None for value in values)
    return result
