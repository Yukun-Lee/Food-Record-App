import io
import time
from datetime import date
import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlmodel import Session, select
from project.backend.app.main import create_app
from project.backend.app.models import LoginSession, VisionResult
from project.backend.app import vision


@pytest.fixture
def client(tmp_path):
    with TestClient(create_app(str(tmp_path))) as c:
        yield c


def account(client, name='alice'):
    body = {'username': name, 'password': 'Test-password-123'}
    assert client.post('/auth/register', json=body).status_code == 201
    response = client.post('/auth/login', json=body)
    assert response.status_code == 200
    return {'Authorization': 'Bearer ' + response.json()['access_token']}


def meal(calories=174):
    return {'day': '2026-12-09', 'meal_type': '午餐', 'items': [{'name': '米饭', 'grams': 150, 'calories': calories}]}


def image_bytes():
    out = io.BytesIO()
    Image.new('RGB', (20, 20), 'white').save(out, format='PNG')
    return out.getvalue()


def test_auth_validation_logout_and_expiry(client):
    assert client.get('/meals').status_code == 401
    assert client.post('/auth/register', json={'username': 'a', 'password': '123'}).status_code == 422
    headers = account(client)
    assert client.post('/auth/register', json={'username': 'ALICE', 'password': 'abcdefgh'}).status_code == 409
    assert client.post('/auth/login', json={'username': 'alice', 'password': 'wrong123'}).status_code == 401
    assert client.get('/auth/me', headers=headers).json() == {'username': 'alice'}
    assert client.post('/auth/logout', headers=headers).status_code == 204
    assert client.get('/auth/me', headers=headers).status_code == 401
    token = client.post('/auth/login', json={'username': 'alice', 'password': 'Test-password-123'}).json()['access_token']
    with Session(client.app.state.engine) as session:
        login = session.exec(select(LoginSession)).first()
        login.expires_at = int(time.time()) - 1
        session.add(login)
        session.commit()
    assert client.get('/meals', headers={'Authorization': 'Bearer ' + token}).status_code == 401


def test_record_edit_delete_summary_and_isolation(client):
    alice, bob = account(client), account(client, 'bobby')
    response = client.post('/meals', headers=alice, json=meal())
    assert response.status_code == 201
    record = response.json()
    mid = record['id']
    assert client.get('/summary?day=2026-12-09', headers=alice).json()['total_calories'] == 174
    assert client.get('/meals', headers=bob).json() == []
    for method in ('get', 'put', 'delete'):
        kwargs = {'json': meal()} if method == 'put' else {}
        assert getattr(client, method)(f'/meals/{mid}', headers=bob, **kwargs).status_code == 404
    assert client.get('/summary?day=2026-12-09', headers=bob).json()['total_calories'] == 0
    changed = meal(200.5)
    changed['items'].append({'name': '鸡蛋', 'grams': 50, 'calories': 70})
    assert client.put(f'/meals/{mid}', headers=alice, json=changed).json()['total_calories'] == 270.5
    assert client.get('/meals?day=2026-12-10', headers=alice).json() == []
    assert client.get('/meals?day=2026-12-09', headers=alice).json()[0]['total_calories'] == 270.5
    assert client.delete(f'/meals/{mid}', headers=alice).status_code == 204
    assert client.get('/summary?day=2026-12-09', headers=alice).json()['total_calories'] == 0


@pytest.mark.parametrize('field,value', [('grams', 0), ('grams', -1), ('calories', -1), ('name', ''), ('name', '   ')])
def test_invalid_food_is_not_saved(client, field, value):
    headers = account(client)
    body = meal()
    body['items'][0][field] = value
    assert client.post('/meals', headers=headers, json=body).status_code == 422
    assert client.get('/meals', headers=headers).json() == []


def test_empty_and_invalid_date(client):
    headers = account(client)
    body = meal()
    body['items'] = []
    assert client.post('/meals', headers=headers, json=body).status_code == 422
    assert client.get('/summary?day=bad-date', headers=headers).status_code == 422
    assert client.get('/meals?limit=999999', headers=headers).status_code == 422


def test_recorded_meal_days_follow_moves_deletes_and_account(client):
    query = '/meals/recorded-days?month=2026-12-19'
    assert client.get(query).status_code == 401
    alice, bob = account(client), account(client, 'bobby')
    first = client.post('/meals', headers=alice, json=meal()).json()['id']
    duplicate = client.post('/meals', headers=alice, json=meal()).json()['id']
    later = {**meal(), 'day': '2026-12-31'}
    client.post('/meals', headers=alice, json=later).raise_for_status()
    client.post('/meals', headers=bob, json={**meal(), 'day': '2026-12-11'}).raise_for_status()

    assert client.get(query, headers=alice).json() == ['2026-12-09', '2026-12-31']
    assert client.get(query, headers=bob).json() == ['2026-12-11']
    moved = {**meal(), 'day': '2027-01-01'}
    client.put(f'/meals/{first}', headers=alice, json=moved).raise_for_status()
    assert client.get(query, headers=alice).json() == ['2026-12-09', '2026-12-31']
    assert client.get('/meals/recorded-days?month=2027-01-01', headers=alice).json() == ['2027-01-01']
    assert client.delete(f'/meals/{duplicate}', headers=alice).status_code == 204
    assert client.get(query, headers=alice).json() == ['2026-12-31']
    assert client.get('/meals/recorded-days?month=invalid', headers=alice).status_code == 422


def test_photo_ownership_and_real_image_validation(client, monkeypatch):
    alice, bob = account(client), account(client, 'bobby')
    async def fake_estimate(image):
        return VisionResult(is_food=True, items=meal()['items'], note='测试替身，不是真实识别')
    monkeypatch.setattr(vision, 'estimate', fake_estimate)
    assert client.post('/analyses', headers=alice, files={'file': ('bad.jpg', b'bad', 'image/jpeg')}).status_code == 422
    result = client.post('/analyses', headers=alice, files={'file': ('meal.png', image_bytes(), 'image/png')})
    assert result.status_code == 201
    aid = result.json()['id']
    assert client.get(f'/analyses/{aid}/image', headers=alice).status_code == 200
    assert client.get(f'/analyses/{aid}/image', headers=bob).status_code == 404
    body = {**meal(), 'analysis_id': aid}
    assert client.post('/meals', headers=bob, json=body).status_code == 404
    assert client.post('/meals', headers=alice, json=body).status_code == 201


def test_missing_key_does_not_fake_ai(client, monkeypatch):
    monkeypatch.delenv('DASHSCOPE_API_KEY', raising=False)
    headers = account(client)
    assert client.get('/health').json()['ai_configured'] is False
    result = client.post('/analyses', headers=headers, files={'file': ('meal.png', image_bytes(), 'image/png')})
    assert result.status_code == 503
    assert '密钥' in result.json()['detail']


def test_persistence_across_app_restart(tmp_path):
    with TestClient(create_app(str(tmp_path))) as client:
        headers = account(client)
        client.post('/meals', headers=headers, json=meal())
    with TestClient(create_app(str(tmp_path))) as client:
        assert client.get('/meals', headers=headers).json()[0]['total_calories'] == 174

@pytest.mark.parametrize('mode,expected', [('success', 201), ('nonfood', 422), ('malformed', 502), ('service_error', 502), ('timeout', 504)])
def test_ai_service_contract(client, monkeypatch, mode, expected):
    import httpx
    monkeypatch.setenv('DASHSCOPE_API_KEY', 'test-only-not-a-real-key')
    async_client = httpx.AsyncClient
    def handler(request):
        if mode == 'timeout':
            raise httpx.ReadTimeout('test timeout')
        if mode == 'service_error':
            return httpx.Response(429, json={'error': 'test rate limit'})
        content = {'is_food': True, 'items': meal()['items'], 'note': '测试响应'}
        if mode == 'nonfood':
            content = {'is_food': False, 'items': [], 'note': '非食品'}
        import json
        text = 'not-json' if mode == 'malformed' else json.dumps(content)
        return httpx.Response(200, json={'choices': [{'message': {'content': text}}]})
    monkeypatch.setattr(vision.httpx, 'AsyncClient', lambda **kwargs: async_client(transport=httpx.MockTransport(handler), **kwargs))
    headers = account(client)
    response = client.post('/analyses', headers=headers, files={'file': ('meal.png', image_bytes(), 'image/png')})
    assert response.status_code == expected


def test_missing_record_cannot_be_read_changed_or_deleted(client):
    headers = account(client)
    assert client.get('/meals/999999', headers=headers).status_code == 404
    assert client.put('/meals/999999', headers=headers, json=meal()).status_code == 404
    assert client.delete('/meals/999999', headers=headers).status_code == 404


def test_macros_roundtrip_summary_and_unknown_legacy(client):
    headers = account(client)
    body = meal()
    body['items'][0].update(protein=3.9, fat=0.5, carbs=38)
    response = client.post('/meals', headers=headers, json=body)
    assert response.status_code == 201
    assert response.json()['total_protein'] == 3.9
    assert response.json()['items'][0]['carbs'] == 38
    summary = client.get('/summary?day=2026-12-09', headers=headers).json()
    assert (summary['total_protein'], summary['total_fat'], summary['total_carbs']) == (3.9, 0.5, 38)
    body['items'][0]['protein'] = 6
    assert client.put('/meals/' + str(response.json()['id']), headers=headers, json=body).json()['total_protein'] == 6
    assert client.post('/meals', headers=headers, json=meal()).status_code == 201
    summary = client.get('/summary?day=2026-12-09', headers=headers).json()
    assert summary['total_protein'] is None
    assert summary['missing_protein_count'] == 1
    assert summary['total_calories'] == 348


def test_negative_macros_rejected(client):
    headers = account(client)
    for nutrient in ['protein', 'fat', 'carbs']:
        body = meal()
        body['items'][0][nutrient] = -1
        assert client.post('/meals', headers=headers, json=body).status_code == 422


def test_existing_database_migration_preserves_food(tmp_path):
    import sqlite3
    from project.backend.app.models import Food
    with sqlite3.connect(str(tmp_path / 'diet.db')) as db:
        db.execute('CREATE TABLE food (id INTEGER PRIMARY KEY, meal_id INTEGER NOT NULL, name VARCHAR NOT NULL, grams FLOAT NOT NULL, calories FLOAT NOT NULL)')
        db.execute("INSERT INTO food VALUES (1, 1, '米饭', 150, 174)")
    for _ in range(2):
        with TestClient(create_app(str(tmp_path))) as client:
            with Session(client.app.state.engine) as session:
                food = session.get(Food, 1)
                assert food.name == '米饭' and food.calories == 174
                assert food.protein is None and food.fat is None and food.carbs is None
    assert len(list(tmp_path.glob('diet-before-nutrition-*.sqlite3'))) == 1


def test_whole_meal_sticker_transparency_and_failure(monkeypatch):
    from project.backend.app import stickers
    from PIL import ImageDraw
    image = Image.new('RGB', (200,200), 'blue')
    ImageDraw.Draw(image).ellipse((40,40,160,160), fill='red')
    mask = Image.new('L', image.size)
    ImageDraw.Draw(mask).ellipse((40,40,160,160), fill=255)
    monkeypatch.setattr(stickers, 'foreground_mask', lambda image: mask)
    sticker = stickers.food_sticker(image)
    assert sticker is not None and sticker.mode == 'RGBA'
    assert sticker.getpixel((0,0))[3] == 0
    assert sticker.getpixel((sticker.width//2, sticker.height//2))[:3] == (255,0,0)
    assert sticker.getchannel('A').getextrema() == (0,255)
    monkeypatch.setattr(stickers, 'foreground_mask', lambda image: None)
    assert stickers.food_sticker(image) is None
    monkeypatch.setattr(stickers, 'foreground_mask', lambda image: Image.new('L', image.size, 255))
    assert stickers.food_sticker(image) is None


def test_whole_meal_sticker_is_private_and_shared_by_items(client, monkeypatch):
    import project.backend.app.main as main
    alice, bob = account(client), account(client, 'bobby')
    async def estimate(image):
        return VisionResult(is_food=True, items=[{**meal()['items'][0], 'category': 'grain'}])
    monkeypatch.setattr(vision, 'estimate', estimate)
    monkeypatch.setattr(main, 'food_sticker', lambda image: Image.new('RGBA', (20,20), 'white'))
    result = client.post('/analyses', headers=alice, files={'file': ('meal.png', image_bytes(), 'image/png')}).json()
    aid = result['id']
    assert result['sticker_available'] is True
    assert 'bbox' not in result['items'][0]
    path = f'/analyses/{aid}/sticker'
    assert client.get(path, headers=alice).headers['content-type'] == 'image/png'
    assert client.get(path, headers=bob).status_code == 404
    assert client.get(path).status_code == 401
    body = {**meal(), 'analysis_id': aid, 'items': [*meal()['items'], result['items'][0]]}
    saved = client.post('/meals', headers=alice, json=body)
    assert saved.status_code == 201
    assert saved.json()['items'][1]['category'] == 'grain'
    assert client.get('/analyses/missing/sticker', headers=alice).status_code == 404
