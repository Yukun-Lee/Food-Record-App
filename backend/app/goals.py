from datetime import timedelta

from sqlalchemy.dialects.sqlite import insert
from sqlmodel import select

from .models import NutritionGoal
from .nutrition import METRICS


def targets(goal):
    return {metric: getattr(goal, metric) for metric in METRICS} if goal else None


def effective_goal(session, user_id, day):
    return session.exec(
        select(NutritionGoal).where(
            NutritionGoal.user_id == user_id, NutritionGoal.effective_day <= day
        ).order_by(NutritionGoal.effective_day.desc()).limit(1)
    ).first()


def targets_by_day(session, user_id, start, end):
    if start > end:
        return {}
    active = targets(effective_goal(session, user_id, start))
    revisions = session.exec(select(NutritionGoal).where(
        NutritionGoal.user_id == user_id,
        NutritionGoal.effective_day > start,
        NutritionGoal.effective_day <= end,
    )).all()
    changes = {revision.effective_day: targets(revision) for revision in revisions}
    result = {}
    for offset in range((end - start).days + 1):
        day = start + timedelta(days=offset)
        active = changes.get(day, active)
        if active is not None:
            result[day] = active
    return result


def save_goal(session, user_id, body):
    fields = body.model_dump()
    statement = insert(NutritionGoal).values(user_id=user_id, **fields)
    session.connection().execute(statement.on_conflict_do_update(
        index_elements=[NutritionGoal.user_id, NutritionGoal.effective_day],
        set_={metric: fields[metric] for metric in METRICS},
    ))
    session.commit()
    return {'effective_day': body.effective_day, 'targets': targets(body)}
