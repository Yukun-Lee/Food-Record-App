import hashlib
import io
import json
import os
import secrets
import time
import uuid
import warnings
from contextlib import asynccontextmanager
from datetime import date
from pathlib import Path
from typing import Optional, Literal
from dotenv import load_dotenv
from fastapi import FastAPI, Depends, HTTPException, UploadFile, File, Query
from fastapi.responses import FileResponse
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from starlette.concurrency import run_in_threadpool
from PIL import Image, ImageOps, UnidentifiedImageError
from pwdlib import PasswordHash
from sqlalchemy.exc import IntegrityError
from sqlmodel import SQLModel, Session, select, create_engine
from .models import User, LoginSession, Meal, Food, Analysis, Credentials, MealInput, TextEstimateInput, NutritionGoalInput
from .models import WaterDrinkInput, WaterGoalInput, WaterServingInput
from . import vision, trends, goals, water
from .stickers import food_sticker
from .nutrition import calorie_total, nutrition_totals
from .migrations import upgrade_nutrition

load_dotenv(Path(__file__).resolve().parents[1] / '.env')
password_hash = PasswordHash.recommended()
dummy_hash = password_hash.hash('not-a-real-user-password')
bearer = HTTPBearer(auto_error=False)


def create_app(data_dir: Optional[str] = None):
    root = Path(data_dir or os.getenv('DATA_DIR', './data')).resolve()
    root.mkdir(parents=True, exist_ok=True)
    images = root / 'images'
    images.mkdir(exist_ok=True)
    engine = create_engine('sqlite:///' + str(root / 'diet.db'), connect_args={'check_same_thread': False})

    @asynccontextmanager
    async def lifespan(app):
        SQLModel.metadata.create_all(engine)
        upgrade_nutrition(engine, root)
        yield

    app = FastAPI(title='食记 API', version='0.4.0', lifespan=lifespan)
    app.state.engine = engine

    def db():
        with Session(engine) as session:
            yield session

    def identity(credentials: Optional[HTTPAuthorizationCredentials] = Depends(bearer), session: Session = Depends(db)):
        if not credentials:
            raise HTTPException(401, '请先登录')
        key = hashlib.sha256(credentials.credentials.encode()).hexdigest()
        login = session.get(LoginSession, key)
        if not login or login.expires_at <= int(time.time()):
            raise HTTPException(401, '登录已失效，请重新登录')
        user = session.get(User, login.user_id)
        if not user:
            raise HTTPException(401, '账号不存在')
        return user

    def owned_meal(meal_id, user, session):
        meal = session.get(Meal, meal_id)
        if not meal or meal.user_id != user.id:
            raise HTTPException(404, '记录不存在')
        return meal

    def check_analysis(analysis_id, user, session):
        if analysis_id:
            record = session.get(Analysis, analysis_id)
            if not record or record.user_id != user.id:
                raise HTTPException(404, '识别记录不存在')

    def meal_json(meal, session):
        foods = session.exec(select(Food).where(Food.meal_id == meal.id).order_by(Food.id)).all()
        items = [x.model_dump(exclude={'meal_id', 'id'}) for x in foods]
        return {**meal.model_dump(exclude={'user_id'}), 'items': items,
                'total_calories': calorie_total(items), **nutrition_totals(items)}

    def add_foods(meal_id, items, session):
        for food in items:
            session.add(Food(meal_id=meal_id, **food.model_dump()))

    @app.get('/health')
    def health():
        return {'status': 'ok', 'ai_configured': bool(os.getenv('DASHSCOPE_API_KEY', '').strip())}

    @app.post('/auth/register', status_code=201)
    def register(body: Credentials, session: Session = Depends(db)):
        user = User(username=body.username.lower(), password_hash=password_hash.hash(body.password))
        session.add(user)
        try:
            session.commit()
        except IntegrityError:
            session.rollback()
            raise HTTPException(409, '用户名已存在')
        return {'username': user.username}

    @app.post('/auth/login')
    def login(body: Credentials, session: Session = Depends(db)):
        user = session.exec(select(User).where(User.username == body.username.lower())).first()
        valid = password_hash.verify(body.password, user.password_hash if user else dummy_hash)
        if not user or not valid:
            raise HTTPException(401, '用户名或密码错误')
        token = secrets.token_urlsafe(32)
        expires = int(time.time()) + int(os.getenv('SESSION_HOURS', '24')) * 3600
        session.add(LoginSession(token_hash=hashlib.sha256(token.encode()).hexdigest(), user_id=user.id, expires_at=expires))
        session.commit()
        return {'access_token': token, 'token_type': 'bearer', 'expires_at': expires, 'username': user.username}

    @app.get('/auth/me')
    def me(user: User = Depends(identity)):
        return {'username': user.username}

    @app.post('/auth/logout', status_code=204)
    def logout(user: User = Depends(identity), credentials: HTTPAuthorizationCredentials = Depends(bearer), session: Session = Depends(db)):
        session.delete(session.get(LoginSession, hashlib.sha256(credentials.credentials.encode()).hexdigest()))
        session.commit()

    @app.post('/analyses', status_code=201)
    async def analyze(file: UploadFile = File(...), user: User = Depends(identity), session: Session = Depends(db)):
        raw = await file.read(8 * 1024 * 1024 + 1)
        if len(raw) > 8 * 1024 * 1024:
            raise HTTPException(413, '照片不能超过 8 MB')
        try:
            with warnings.catch_warnings():
                warnings.simplefilter('error', Image.DecompressionBombWarning)
                image = Image.open(io.BytesIO(raw))
                if image.format not in ('JPEG', 'PNG', 'WEBP'):
                    raise ValueError()
                image = ImageOps.exif_transpose(image).convert('RGB')
                image.thumbnail((1600, 1600))
                output = io.BytesIO()
                image.save(output, format='JPEG', quality=85)
                normalized = output.getvalue()
        except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError, Image.DecompressionBombWarning):
            raise HTTPException(422, '请上传有效的 JPG、PNG 或 WebP 图片')
        result = await vision.estimate(normalized)
        analysis_id = str(uuid.uuid4())
        name = analysis_id + '.jpg'
        (images / name).write_bytes(normalized)
        payload = result.model_dump()
        sticker = await run_in_threadpool(food_sticker, Image.open(io.BytesIO(normalized)))
        payload['sticker_available'] = sticker is not None
        if sticker is not None:
            sticker.save(images / (analysis_id + '-meal.png'))
        record = Analysis(id=analysis_id, user_id=user.id, image_name=name, items_json=json.dumps(payload, ensure_ascii=False))
        session.add(record)
        session.commit()
        return {'id': analysis_id, **payload, 'estimated': True}

    @app.post('/estimates/text')
    async def estimate_text(body: TextEstimateInput, user: User = Depends(identity)):
        result = await vision.estimate_text(body.text.strip())
        return {**result.model_dump(), 'source': 'text', 'estimated': True}

    @app.get('/trends')
    def trend(period: Literal['day','week','month','year'] = 'week', anchor: Optional[date] = None, user: User = Depends(identity), session: Session = Depends(db)):
        today = trends.today_local()
        return trends.aggregate(session, user.id, period, anchor or today, today=today)

    @app.get('/goals')
    def current_goal(user: User = Depends(identity), session: Session = Depends(db)):
        today = trends.today_local()
        goal = goals.effective_goal(session, user.id, today)
        water_goal = water.current_goal(session, user.id, today)
        return {'today': today, 'goal': {
            'effective_day': goal.effective_day, 'targets': goals.targets(goal),
        } if goal else None, 'water_goal_ml': water_goal.target_ml if water_goal else None}

    @app.put('/goals')
    def update_goal(body: NutritionGoalInput, user: User = Depends(identity), session: Session = Depends(db)):
        today = trends.today_local()
        if body.effective_day != today:
            raise HTTPException(409, '日期已变更，请核对后再次保存')
        return {'today': today, 'goal': goals.save_goal(session, user.id, body)}

    @app.put('/water/goal')
    def update_water_goal(body: WaterGoalInput, user: User = Depends(identity), session: Session = Depends(db)):
        today = trends.today_local()
        if body.effective_day != today:
            raise HTTPException(409, '日期已变更，请核对后再次保存')
        water.save_goal(session, user.id, today, body.target_ml)
        return {'target_ml': body.target_ml}

    @app.put('/water/serving')
    def update_water_serving(body: WaterServingInput, user: User = Depends(identity), session: Session = Depends(db)):
        water.save_serving(session, user.id, body.amount_ml)
        return {'serving_ml': body.amount_ml}

    @app.post('/water/drinks', status_code=201)
    def record_drink(body: WaterDrinkInput, user: User = Depends(identity), session: Session = Depends(db)):
        if body.day > trends.today_local():
            raise HTTPException(422, '请选择今天或历史日期')
        return water.record(session, user.id, body)

    @app.get('/analyses/{analysis_id}/image')
    def image(analysis_id: str, user: User = Depends(identity), session: Session = Depends(db)):
        check_analysis(analysis_id, user, session)
        record = session.get(Analysis, analysis_id)
        return FileResponse(images / record.image_name, media_type='image/jpeg')

    @app.get('/analyses/{analysis_id}/sticker')
    def sticker_image(analysis_id: str, user: User = Depends(identity), session: Session = Depends(db)):
        check_analysis(analysis_id, user, session)
        path = images / (analysis_id + '-meal.png')
        if not path.exists():
            raise HTTPException(404, '本餐贴纸尚未生成，可查看原图')
        return FileResponse(path, media_type='image/png')

    @app.post('/meals', status_code=201)
    def create_meal(body: MealInput, user: User = Depends(identity), session: Session = Depends(db)):
        check_analysis(body.analysis_id, user, session)
        meal = Meal(user_id=user.id, **body.model_dump(exclude={'items'}))
        session.add(meal)
        session.flush()
        add_foods(meal.id, body.items, session)
        session.commit()
        return meal_json(meal, session)

    @app.get('/meals')
    def list_meals(day: Optional[date] = None, offset: int = Query(0, ge=0), limit: int = Query(100, ge=1, le=200), user: User = Depends(identity), session: Session = Depends(db)):
        query = select(Meal).where(Meal.user_id == user.id)
        if day:
            query = query.where(Meal.day == day)
        return [meal_json(x, session) for x in session.exec(query.order_by(Meal.day.desc(), Meal.id.desc()).offset(offset).limit(limit)).all()]

    @app.get('/meals/recorded-days', response_model=list[date])
    def recorded_meal_days(month: date, user: User = Depends(identity), session: Session = Depends(db)):
        first, last = trends.bounds('month', month)
        statement = (
            select(Meal.day)
            .where(Meal.user_id == user.id, Meal.day >= first, Meal.day <= last)
            .distinct()
            .order_by(Meal.day)
        )
        return session.exec(statement).all()

    @app.get('/meals/{meal_id}')
    def detail(meal_id: int, user: User = Depends(identity), session: Session = Depends(db)):
        return meal_json(owned_meal(meal_id, user, session), session)

    @app.put('/meals/{meal_id}')
    def update(meal_id: int, body: MealInput, user: User = Depends(identity), session: Session = Depends(db)):
        meal = owned_meal(meal_id, user, session)
        check_analysis(body.analysis_id, user, session)
        for field, value in body.model_dump(exclude={'items'}).items():
            setattr(meal, field, value)
        for food in session.exec(select(Food).where(Food.meal_id == meal.id)).all():
            session.delete(food)
        session.flush()
        add_foods(meal.id, body.items, session)
        session.add(meal)
        session.commit()
        return meal_json(meal, session)

    @app.delete('/meals/{meal_id}', status_code=204)
    def delete(meal_id: int, user: User = Depends(identity), session: Session = Depends(db)):
        meal = owned_meal(meal_id, user, session)
        for food in session.exec(select(Food).where(Food.meal_id == meal.id)).all():
            session.delete(food)
        session.delete(meal)
        session.commit()

    @app.get('/summary')
    def summary(day: date, user: User = Depends(identity), session: Session = Depends(db)):
        today = trends.today_local()
        meals = session.exec(select(Meal).where(Meal.user_id == user.id, Meal.day == day)).all()
        records = [meal_json(x, session) for x in meals]
        items = [item for record in records for item in record['items']]
        goal = goals.effective_goal(session, user.id, day) if day <= today else None
        return {'day': day, 'meal_count': len(records), 'total_calories': calorie_total(items),
                **nutrition_totals(items), 'targets': goals.targets(goal),
                'water': water.status(session, user.id, day), 'is_future': day > today}

    return app


app = create_app()
