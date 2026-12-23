from datetime import date
from typing import List, Optional, Literal
from pydantic import BaseModel, Field as PField, ConfigDict
from sqlmodel import SQLModel, Field


class User(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    username: str = Field(index=True, unique=True)
    password_hash: str


class LoginSession(SQLModel, table=True):
    token_hash: str = Field(primary_key=True)
    user_id: int = Field(foreign_key='user.id', index=True)
    expires_at: int


class Analysis(SQLModel, table=True):
    id: str = Field(primary_key=True)
    user_id: int = Field(foreign_key='user.id', index=True)
    image_name: str
    items_json: str


class Meal(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key='user.id', index=True)
    day: date = Field(index=True)
    meal_type: str
    note: str = ''
    analysis_id: Optional[str] = Field(default=None, foreign_key='analysis.id')


class Food(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    meal_id: int = Field(foreign_key='meal.id', index=True)
    name: str
    grams: float
    calories: float
    protein: Optional[float] = None
    fat: Optional[float] = None
    carbs: Optional[float] = None
    category: str = 'other'
    source_index: Optional[int] = None


class NutritionGoal(SQLModel, table=True):
    user_id: int = Field(foreign_key='user.id', primary_key=True)
    effective_day: date = Field(primary_key=True)
    calories: float
    protein: float
    fat: float
    carbs: float


class WaterDrink(SQLModel, table=True):
    user_id: int = Field(foreign_key='user.id', primary_key=True)
    request_id: str = Field(primary_key=True)
    day: date = Field(index=True)
    amount_ml: int


class WaterGoal(SQLModel, table=True):
    user_id: int = Field(foreign_key='user.id', primary_key=True)
    effective_day: date = Field(primary_key=True)
    target_ml: int


class WaterServing(SQLModel, table=True):
    user_id: int = Field(foreign_key='user.id', primary_key=True)
    amount_ml: int


class WaterServingInput(BaseModel):
    amount_ml: int = PField(gt=0, le=10000, strict=True)


class WaterDrinkInput(WaterServingInput):
    day: date
    request_id: str = PField(min_length=1, max_length=80)


class WaterGoalInput(BaseModel):
    effective_day: date
    target_ml: int = PField(gt=0, le=50000, strict=True)


class NutritionGoalInput(BaseModel):
    model_config = ConfigDict(allow_inf_nan=False)
    effective_day: date
    calories: float = PField(gt=0, le=50000, strict=True)
    protein: float = PField(gt=0, le=10000, strict=True)
    fat: float = PField(gt=0, le=10000, strict=True)
    carbs: float = PField(gt=0, le=10000, strict=True)


class Credentials(BaseModel):
    username: str = PField(min_length=3, max_length=32, pattern=r'^[a-zA-Z0-9_]+$')
    password: str = PField(min_length=8, max_length=128)


class FoodInput(BaseModel):
    model_config = ConfigDict(allow_inf_nan=False)
    name: str = PField(min_length=1, max_length=100, pattern=r'.*\S.*')
    grams: float = PField(gt=0, le=10000)
    calories: float = PField(ge=0, le=50000)
    protein: Optional[float] = PField(default=None, ge=0, le=10000)
    fat: Optional[float] = PField(default=None, ge=0, le=10000)
    carbs: Optional[float] = PField(default=None, ge=0, le=10000)
    category: str = PField(default='other', max_length=30)
    source_index: Optional[int] = PField(default=None, ge=0, le=49)


class MealInput(BaseModel):
    day: date
    meal_type: Literal['早餐', '午餐', '晚餐', '加餐']
    note: str = PField(default='', max_length=500)
    analysis_id: Optional[str] = None
    items: List[FoodInput] = PField(min_length=1, max_length=50)


class VisionResult(BaseModel):
    model_config = ConfigDict(allow_inf_nan=False)
    is_food: bool
    items: List[FoodInput] = PField(max_length=50)
    note: str = PField(default='', max_length=1000)


class TextEstimateInput(BaseModel):
    text: str = PField(min_length=1, max_length=1000, pattern=r".*\S.*")
