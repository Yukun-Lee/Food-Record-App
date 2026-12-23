from datetime import date

from project.backend.app import trends
from project.backend.tests.test_api import account, client


def test_water_serving_goal_history_isolation_and_retry(client, monkeypatch):
    today = date(2026, 12, 21)
    monkeypatch.setattr(trends, 'today_local', lambda: today)
    alice, bob = account(client), account(client, 'bobby')

    def status(headers, day='2026-12-21'):
        return client.get(f'/summary?day={day}', headers=headers).json()['water']

    assert status(alice) == {'total_ml': 0, 'goal_ml': None, 'serving_ml': 500}
    client.put('/water/serving', headers=alice, json={'amount_ml': 350}).raise_for_status()
    client.put('/water/goal', headers=alice, json={
        'effective_day': '2026-12-21', 'target_ml': 1800,
    }).raise_for_status()
    drink = {'day': '2026-12-21', 'amount_ml': 350, 'request_id': 'same-click'}
    for _ in range(2):
        assert client.post('/water/drinks', headers=alice, json=drink).json()['total_ml'] == 350
    assert status(alice) == {'total_ml': 350, 'goal_ml': 1800, 'serving_ml': 350}
    assert status(bob) == {'total_ml': 0, 'goal_ml': None, 'serving_ml': 500}
    assert client.post('/water/drinks', headers=alice, json={**drink, 'day': '2026-12-22'}).status_code == 422

    today = date(2026, 12, 22)
    client.put('/water/goal', headers=alice, json={
        'effective_day': '2026-12-22', 'target_ml': 2000,
    }).raise_for_status()
    client.post('/water/drinks', headers=alice, json={
        'day': '2026-12-22', 'amount_ml': 500, 'request_id': 'another-click',
    }).raise_for_status()
    assert status(alice)['goal_ml'] == 1800
    assert status(alice, '2026-12-22')['goal_ml'] == 2000
    assert client.get('/goals', headers=alice).json()['water_goal_ml'] == 2000

    def points(period):
        return client.get(f'/trends?period={period}&anchor=2026-12-22', headers=alice).json()['water_points']

    daily, = points('day')
    assert daily['values']['water'] == 500 and daily['water_count'] == 1
    for period in ('week', 'month'):
        matching = {p['key']: p for p in points(period)}
        assert matching['2026-12-21']['values']['water'] == 350
        assert matching['2026-12-21']['targets']['water'] == 1800
        assert matching['2026-12-23']['values']['water'] is None
    december = points('year')[-1]
    assert december['values']['water'] == 425
    assert december['goal_comparison']['water'] == {'actual': 425, 'target': 1900, 'days': 2}
