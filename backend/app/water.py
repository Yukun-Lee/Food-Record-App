"""Account-scoped drink logs, serving preferences and dated water goals."""
from datetime import date, timedelta

from sqlalchemy import func
from sqlalchemy.dialects.sqlite import insert
from sqlmodel import select

from .models import WaterDrink, WaterGoal, WaterServing

DEFAULT_SERVING_ML = 500


def current_goal(session, user_id, day):
    return session.exec(
        select(WaterGoal)
        .where(WaterGoal.user_id == user_id, WaterGoal.effective_day <= day)
        .order_by(WaterGoal.effective_day.desc())
        .limit(1)
    ).first()


def totals(session, user_id, first, last):
    return {
        day: (int(amount), count)
        for day, amount, count in session.exec(
            select(WaterDrink.day, func.sum(WaterDrink.amount_ml), func.count())
            .where(
                WaterDrink.user_id == user_id,
                WaterDrink.day >= first,
                WaterDrink.day <= last,
            )
            .group_by(WaterDrink.day)
        )
    }


def status(session, user_id, day):
    serving = session.get(WaterServing, user_id)
    goal = current_goal(session, user_id, day)
    return {
        'total_ml': totals(session, user_id, day, day).get(day, (0, 0))[0],
        'goal_ml': goal.target_ml if goal else None,
        'serving_ml': serving.amount_ml if serving else DEFAULT_SERVING_ML,
    }


def save_serving(session, user_id, amount_ml):
    statement = insert(WaterServing).values(user_id=user_id, amount_ml=amount_ml)
    session.execute(statement.on_conflict_do_update(
        index_elements=[WaterServing.user_id], set_={'amount_ml': amount_ml}
    ))
    session.commit()


def save_goal(session, user_id, day, target_ml):
    statement = insert(WaterGoal).values(
        user_id=user_id, effective_day=day, target_ml=target_ml
    )
    session.execute(statement.on_conflict_do_update(
        index_elements=[WaterGoal.user_id, WaterGoal.effective_day],
        set_={'target_ml': target_ml},
    ))
    session.commit()


def record(session, user_id, body):
    statement = insert(WaterDrink).values(user_id=user_id, **body.model_dump())
    session.execute(statement.on_conflict_do_nothing(
        index_elements=[WaterDrink.user_id, WaterDrink.request_id]
    ))
    session.commit()
    return status(session, user_id, body.day)


def daily_targets(session, user_id, first, last):
    if first > last:
        return {}
    previous = current_goal(session, user_id, first)
    active = previous.target_ml if previous else None
    changes = {
        goal.effective_day: goal.target_ml
        for goal in session.exec(select(WaterGoal).where(
            WaterGoal.user_id == user_id,
            WaterGoal.effective_day > first,
            WaterGoal.effective_day <= last,
        ))
    }
    result = {}
    for offset in range((last - first).days + 1):
        day = first + timedelta(days=offset)
        active = changes.get(day, active)
        if active is not None:
            result[day] = active
    return result


def trend_points(session, user_id, period, first, last, today):
    recorded = totals(session, user_id, first, min(last, today))
    targets = daily_targets(session, user_id, first, min(last, today))
    if period == 'year':
        by_month = {}
        for day, (amount, _) in recorded.items():
            by_month.setdefault(day.month, []).append((day, amount))
        points = []
        for month in range(1, 13):
            days = by_month.get(month, [])
            paired = [(amount, targets[day]) for day, amount in days if day in targets]
            comparison = {
                'water': {
                    'actual': sum(amount for amount, _ in paired) / len(paired),
                    'target': sum(target for _, target in paired) / len(paired),
                    'days': len(paired),
                }
            } if paired else {}
            points.append({
                'key': f'{first.year}-{month:02}', 'label': f'{month}月',
                'values': {'water': round(sum(amount for _, amount in days) / len(days), 2) if days else None},
                'recorded_day_count': len(days), 'goal_comparison': comparison,
                'is_future': date(first.year, month, 1) > today,
            })
        return points

    points = []
    for offset in range((last - first).days + 1):
        day = first + timedelta(days=offset)
        amount, count = recorded.get(day, (None, 0))
        label = '当日' if period == 'day' else (
            str(day.day) if period == 'month' else '一二三四五六日'[day.weekday()]
        )
        points.append({
            'key': day.isoformat(), 'label': label,
            'values': {'water': amount}, 'targets': {'water': targets.get(day)},
            'water_count': count, 'is_future': day > today,
        })
    return points
