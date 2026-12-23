import json
from datetime import date
import httpx
import pytest
from sqlmodel import Session, select
from project.backend.tests.test_api import client, account, meal
from project.backend.app import trends, vision
from project.backend.app.models import Analysis

@pytest.fixture(autouse=True)
def fixed_today(monkeypatch):
    monkeypatch.setattr(trends, 'today_local', lambda: date(2026,12,13))

def put(client, headers, day, *, kcal=100, protein=10, fat=0, carbs=20, kind='午餐'):
    b=meal(kcal); b.update(day=day, meal_type=kind)
    b['items'][0].update(protein=protein,fat=fat,carbs=carbs)
    r=client.post('/meals',headers=headers,json=b)
    assert r.status_code==201, r.text
    return r.json()

def get(client, headers, period, anchor):
    r=client.get('/trends',headers=headers,params={'period':period,'anchor':anchor})
    assert r.status_code==200,r.text
    return r.json()

def test_day_sums_same_meal_type_and_does_not_invent_meals(client):
    h=account(client)
    put(client,h,'2026-12-09',kcal=100,kind='晚餐')
    put(client,h,'2026-12-09',kcal=50,kind='晚餐',protein=None)
    p=get(client,h,'day','2026-12-09')['points']
    assert [x['key'] for x in p]==['早餐','午餐','晚餐','加餐']
    assert p[2]['meal_count']==2 and p[2]['values']=={'calories':150,'protein':None,'fat':0,'carbs':40}
    assert p[0]['values']['calories'] is None

def test_week_monday_cross_year_missing_zero_and_isolation(client):
    h=account(client); other=account(client,'bobby')
    put(client,h,'2025-12-31',kcal=0,protein=0,carbs=0)
    put(client,other,'2025-12-31',kcal=999)
    data=get(client,h,'week','2026-01-01')
    assert (data['start'],data['end'])==('2025-12-29','2026-01-04')
    assert len(data['points'])==7
    p=data['points'][2]
    assert p['values']['calories']==0 and p['valid_day_count']['calories']==1
    assert data['points'][3]['values']['calories'] is None

def test_leap_month_and_future_days(client):
    h=account(client)
    assert len(get(client,h,'month','2024-02-02')['points'])==29
    assert len(get(client,h,'month','2025-02-02')['points'])==28
    put(client,h,'2026-12-14')
    p=get(client,h,'month','2026-12-13')['points']
    assert p[12]['is_future'] is False
    assert p[13]['is_future'] is True and p[13]['values']['calories'] is None
    assert all(x['is_future'] for x in get(client,h,'day','2026-12-14')['points'])

def test_year_averages_daily_totals_only_and_counts_valid_nutrients(client):
    h=account(client)
    put(client,h,'2026-01-01',kcal=100,protein=10)
    put(client,h,'2026-01-01',kcal=300,protein=30,kind='晚餐')
    put(client,h,'2026-01-02',kcal=0,protein=None)
    put(client,h,'2026-01-03',kcal=200,protein=20)
    data=get(client,h,'year','2026-12-13'); p=data['points'][0]
    assert data['aggregation']=='recorded_day_average'
    assert p['values']=={'calories':200,'protein':30,'fat':0,'carbs':26.67}
    assert p['recorded_day_count']==3 and p['valid_day_count']['protein']==2
    assert p['meal_count']==4
    assert data['points'][1]['values']['calories'] is None

def test_edit_move_delete_immediately_updates_trends(client):
    h=account(client)
    m=put(client,h,'2026-01-01')
    body={**m,'day':'2026-02-02'}
    body['items'][0]['calories']=222
    assert client.put('/meals/'+str(m['id']),headers=h,json=body).status_code==200
    p=get(client,h,'year','2026-12-13')['points']
    assert p[0]['values']['calories'] is None and p[1]['values']['calories']==222
    assert client.delete('/meals/'+str(m['id']),headers=h).status_code==204
    assert get(client,h,'year','2026-12-13')['points'][1]['recorded_day_count']==0

def test_trends_validation_and_auth(client):
    assert client.get('/trends').status_code==401
    h=account(client)
    assert client.get('/trends?period=all',headers=h).status_code==422
    assert client.get('/trends?anchor=bad',headers=h).status_code==422


def goal_body(day, calories):
    return {'effective_day': day, 'calories': calories, 'protein': 100, 'fat': 65, 'carbs': 250}


def test_goal_settings_validate_and_survive_restart(tmp_path, monkeypatch):
    from fastapi.testclient import TestClient
    from project.backend.app.main import create_app
    from sqlalchemy import text

    data_dir = str(tmp_path)
    initial_app = create_app(data_dir)
    with TestClient(initial_app) as first:
        headers = account(first)
        put(first, headers, '2026-12-09', kcal=175)
    # An existing installation has meals and users, but no goal table yet.
    with initial_app.state.engine.begin() as db:
        db.execute(text('DROP TABLE nutritiongoal'))
        db.execute(text('DROP TABLE watergoal'))
        db.execute(text('DROP TABLE waterserving'))
        db.execute(text('DROP TABLE waterdrink'))

    today = date(2026, 12, 13)
    with TestClient(create_app(data_dir)) as upgraded:
        assert upgraded.get('/goals').status_code == 401
        assert upgraded.put('/goals', json=goal_body(today.isoformat(), 2000)).status_code == 401
        assert upgraded.get('/goals', headers=headers).json() == {
            'today': today.isoformat(), 'goal': None, 'water_goal_ml': None,
        }
        assert upgraded.get('/summary?day=2026-12-09', headers=headers).json()['total_calories'] == 175
        assert upgraded.put('/goals', headers=headers, json=goal_body(today.isoformat(), 2000)).status_code == 200
        assert upgraded.put('/goals', headers=headers, json=goal_body(today.isoformat(), 1800)).status_code == 200
        for invalid in (0, -1, True, '2000'):
            assert upgraded.put('/goals', headers=headers, json=goal_body(today.isoformat(), invalid)).status_code == 422
        other = account(upgraded, 'another')
        assert upgraded.get('/goals', headers=other).json()['goal'] is None

    monkeypatch.setattr(trends, 'today_local', lambda: date(2026, 12, 14))
    with TestClient(create_app(data_dir)) as restarted:
        saved = restarted.get('/goals', headers=headers).json()['goal']
        assert saved['effective_day'] == today.isoformat()
        assert saved['targets']['calories'] == 1800
        assert restarted.put('/goals', headers=headers, json=goal_body(today.isoformat(), 2100)).status_code == 409
        assert restarted.get('/goals', headers=headers).json()['goal'] == saved


def test_goal_history_matches_day_week_month_and_year(client, monkeypatch):
    headers = account(client)
    today = date(2026, 12, 10)
    monkeypatch.setattr(trends, 'today_local', lambda: today)
    put(client, headers, '2026-12-08', kcal=1400)
    assert client.put('/goals', headers=headers, json=goal_body('2026-12-10', 1600)).status_code == 200
    put(client, headers, '2026-12-10', kcal=600, kind='午餐')
    put(client, headers, '2026-12-10', kcal=600, kind='晚餐')
    today = date(2026, 12, 12)
    assert client.put('/goals', headers=headers, json=goal_body('2026-12-12', 2000)).status_code == 200
    put(client, headers, '2026-12-12', kcal=1800, protein=None)
    put(client, headers, '2026-12-13', kcal=0, fat=0)
    put(client, headers, '2026-12-14', kcal=300)
    today = date(2026, 12, 13)

    past = client.get('/summary?day=2026-12-08', headers=headers).json()
    assert past['targets'] is None and past['total_calories'] == 1400
    summary = client.get('/summary?day=2026-12-10', headers=headers).json()
    same_day = get(client, headers, 'day', '2026-12-10')
    assert summary['targets'] == same_day['day_total']['targets']
    assert same_day['day_total']['values']['calories'] == 1200
    assert same_day['day_total']['targets']['calories'] == 1600
    assert [p['values']['calories'] for p in same_day['points']] == [None, 600, 600, None]
    week = get(client, headers, 'week', '2026-12-10')['points']
    assert week[1]['targets'] is None
    assert week[4]['targets']['calories'] == 1600 and week[4]['values']['calories'] is None
    assert week[5]['targets']['calories'] == 2000 and week[5]['values']['protein'] is None
    assert week[6]['values']['calories'] == 0
    month = get(client, headers, 'month', '2026-12-13')['points']
    assert month[13]['is_future'] and month[13]['targets'] is None
    december = get(client, headers, 'year', '2026-12-13')['points'][11]
    assert december['values']['calories'] == 1100
    assert december['goal_comparison']['calories'] == {'actual': 1000, 'target': 5600 / 3, 'days': 3}
    assert december['goal_comparison']['protein'] == {'actual': 15, 'target': 100, 'days': 2}


@pytest.mark.parametrize('mode,expected',[('success',200),('nonfood',422),('malformed',502),('timeout',504),('error',502)])
def test_text_estimate_contract_no_implicit_save(client,monkeypatch,mode,expected):
    monkeypatch.setenv('DASHSCOPE_API_KEY','test-key-not-real')
    original=httpx.AsyncClient
    def handler(req):
        payload=json.loads(req.content)
        assert isinstance(payload['messages'][1]['content'],str)
        assert payload['messages'][1]['content']=='150克米饭，半个鸡蛋，没喝牛奶'
        assert 'image_url' not in req.content.decode()
        if mode=='timeout': raise httpx.ReadTimeout('test')
        if mode=='error': return httpx.Response(429,json={})
        content={'is_food':mode!='nonfood','items':meal()['items'] if mode!='nonfood' else [],'note':'测试替身'}
        return httpx.Response(200,json={'choices':[{'message':{'content':'invalid' if mode=='malformed' else json.dumps(content)}}]})
    monkeypatch.setattr(vision.httpx,'AsyncClient',lambda **kw:original(transport=httpx.MockTransport(handler),**kw))
    h=account(client)
    r=client.post('/estimates/text',headers=h,json={'text':'150克米饭，半个鸡蛋，没喝牛奶'})
    assert r.status_code==expected,r.text
    if mode=='success':
        assert r.json()['source']=='text' and r.json()['estimated'] is True
        assert 'id' not in r.json()
    assert client.get('/meals',headers=h).json()==[]
    with Session(client.app.state.engine) as s: assert s.exec(select(Analysis)).all()==[]

def test_text_input_validation_missing_key_and_auth(client,monkeypatch):
    assert client.post('/estimates/text',json={'text':'米饭'}).status_code==401
    h=account(client)
    for value in ['', ' \n ', '饭'*1001]:
        assert client.post('/estimates/text',headers=h,json={'text':value}).status_code==422
    monkeypatch.delenv('DASHSCOPE_API_KEY',raising=False)
    assert client.post('/estimates/text',headers=h,json={'text':'米饭'}).status_code==503
