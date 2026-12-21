import sqlite3
import time
from sqlalchemy import inspect, text


def upgrade_nutrition(engine, root):
    columns = {column['name'] for column in inspect(engine).get_columns('food')}
    definitions = {'protein': 'FLOAT', 'fat': 'FLOAT', 'carbs': 'FLOAT', 'category': "VARCHAR DEFAULT 'other'", 'source_index': 'INTEGER'}
    missing = [name for name in definitions if name not in columns]
    if not missing:
        return
    # SQLite backup makes a consistent copy without deleting existing records.
    with sqlite3.connect(str(root / 'diet.db')) as source:
        with sqlite3.connect(str(root / ('diet-before-nutrition-' + str(time.time_ns()) + '.sqlite3'))) as target:
            source.backup(target)
    with engine.begin() as connection:
        for name in missing:
            connection.execute(text('ALTER TABLE food ADD COLUMN ' + name + ' ' + definitions[name]))
