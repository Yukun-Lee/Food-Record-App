"""Calendar-based aggregates; absent entries never mean zero intake."""
import calendar
from collections import Counter, defaultdict
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo
from sqlmodel import select
from .models import Meal, Food
from . import water
from .goals import targets_by_day
from .nutrition import METRICS, calorie_total, nutrition_totals

MEAL_TYPES = ('早餐', '午餐', '晚餐', '加餐')


def today_local():
    return datetime.now(ZoneInfo('Asia/Shanghai')).date()


def bounds(period, anchor):
    if period == 'day':
        return anchor, anchor
    if period == 'week':
        start = anchor - timedelta(days=anchor.weekday())
        return start, start + timedelta(days=6)
    if period == 'month':
        return anchor.replace(day=1), anchor.replace(day=calendar.monthrange(anchor.year, anchor.month)[1])
    return date(anchor.year, 1, 1), date(anchor.year, 12, 31)


def aggregate(session, user_id, period, anchor, *, today=None):
    start, end = bounds(period, anchor)
    today = today or today_local()
    meals = session.exec(select(Meal).where(Meal.user_id == user_id, Meal.day >= start, Meal.day <= end, Meal.day <= today)).all()
    rows = session.exec(select(Meal.day, Meal.meal_type, Food).join(Food, Food.meal_id == Meal.id).where(Meal.user_id == user_id, Meal.day >= start, Meal.day <= end, Meal.day <= today)).all()
    foods_by_day = defaultdict(list)
    foods_by_type = defaultdict(list)
    for day, meal_type, food in rows:
        item = food.model_dump()
        foods_by_day[day].append(item)
        foods_by_type[meal_type].append(item)
    day_counts = Counter(m.day for m in meals)
    days = sorted(day_counts)
    targets = targets_by_day(session, user_id, start, min(end, today))

    def values(items):
        totals = nutrition_totals(items)
        return {'calories': calorie_total(items), **{k: totals['total_' + k] for k in METRICS[1:]}}

    daily = {d: values(foods_by_day[d]) for d in days}
    points = []
    day_total = None
    if period == 'day':
        day_total = {'values': daily.get(anchor, dict.fromkeys(METRICS)),
                     'targets': targets.get(anchor), 'meal_count': day_counts[anchor],
                     'is_future': anchor > today}
        for kind in MEAL_TYPES:
            count = sum(m.meal_type == kind for m in meals)
            items = foods_by_type[kind]
            v = values(items) if count else dict.fromkeys(METRICS)
            points.append({'key': kind, 'label': kind, 'values': v, 'meal_count': count, 'recorded_day_count': int(count > 0), 'valid_day_count': {k: int(count > 0 and v[k] is not None) for k in METRICS}, 'is_future': anchor > today})
    elif period in ('week', 'month'):
        for i in range((end-start).days+1):
            d = start + timedelta(days=i)
            v = daily.get(d, dict.fromkeys(METRICS))
            points.append({'key': d.isoformat(), 'label': str(d.day) if period == 'month' else '一二三四五六日'[d.weekday()], 'values': v, 'meal_count': day_counts[d], 'recorded_day_count': int(d in daily), 'valid_day_count': {k: int(d in daily and v[k] is not None) for k in METRICS}, 'is_future': d > today, 'targets': targets.get(d)})
    else:
        for month in range(1,13):
            month_days = [d for d in days if d.month == month]
            valid = {k: [daily[d][k] for d in month_days if daily[d][k] is not None] for k in METRICS}
            v = {k: round(sum(a)/len(a),2) if a else None for k,a in valid.items()}
            comparison = {}
            for metric in METRICS:
                paired = [d for d in month_days if d in targets and daily[d][metric] is not None]
                if paired:
                    comparison[metric] = {
                        'actual': sum(daily[d][metric] for d in paired) / len(paired),
                        'target': sum(targets[d][metric] for d in paired) / len(paired),
                        'days': len(paired),
                    }
            points.append({'key': f'{anchor.year}-{month:02}', 'label': f'{month}月', 'values': v, 'meal_count': sum(day_counts[d] for d in month_days), 'recorded_day_count': len(month_days), 'valid_day_count': {k: len(valid[k]) for k in METRICS}, 'is_future': date(anchor.year,month,1) > today, 'goal_comparison': comparison})
    result = {'period': period, 'anchor': anchor, 'start': start, 'end': end, 'today': today, 'aggregation': 'recorded_day_average' if period == 'year' else 'total', 'points': points}
    result['water_points'] = water.trend_points(session, user_id, period, start, end, today)
    if day_total is not None:
        result['day_total'] = day_total
    return result
