"""Annahme der Nutzungsdaten (FR-18.3, ADR-0029). Uhr der Tests: Montag, 2026-11-16, also 2026-W47."""

import json
import logging
import sqlite3
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, date, datetime, timedelta
from uuid import uuid4

import pytest

from frontstage_service.db import DATABASE_NAME, open_connection
from frontstage_service.models import UsageIn
from frontstage_service.usage_metrics import iso_week, shifted, week_monday
from frontstage_service.usage_repository import UsageRepository

KEY = "test-app-key-" + "x" * 20


def usage_json(**overrides) -> dict:
    data = {
        "schema": 1,
        "batch": str(uuid4()),
        "week": "2026-W46",
        "platform": "ipad",
        "appVersion": "0.2.0",
        "counts": {"section.today": "10+", "workTime.pause": "1-2"},
    }
    data.update(overrides)
    return data


def post_usage(client, body=None, key=KEY, raw=None):
    content = raw if raw is not None else json.dumps(body if body is not None else usage_json())
    headers = {"Content-Type": "application/json", "X-Frontstage-App-Key": key}
    return client.post("/api/v1/usage", content=content, headers=headers)


def rows(settings, table: str) -> list[tuple]:
    connection = sqlite3.connect(settings.data_dir / DATABASE_NAME)
    try:
        return connection.execute(f"SELECT * FROM {table}").fetchall()  # noqa: S608
    finally:
        connection.close()


def test_counts_are_summed(client, settings):
    assert post_usage(client).status_code == 204
    assert post_usage(client, usage_json(counts={"section.today": "10+"})).status_code == 204
    assert rows(settings, "usage_totals") == [
        ("2026-W46", "ipad", "section.today", "10+", 2),
        ("2026-W46", "ipad", "workTime.pause", "1-2", 1),
    ]
    assert rows(settings, "usage_versions") == [("2026-W46", "ipad", "0.2.0", 2)]


def test_repeated_batch_counts_once(client, settings):
    body = usage_json()
    assert [post_usage(client, body).status_code for _ in range(2)] == [204, 204]
    assert rows(settings, "usage_versions") == [("2026-W46", "ipad", "0.2.0", 1)]


def test_simultaneous_repeats_count_once(client, settings, clock):
    usage = UsageIn.model_validate(usage_json())

    def add(_: int) -> bool:
        connection = open_connection(settings.data_dir)
        try:
            return UsageRepository(connection, clock).add(usage)
        finally:
            connection.close()

    with ThreadPoolExecutor(8) as pool:
        assert sorted(pool.map(add, range(8))) == [False] * 7 + [True]
    assert rows(settings, "usage_versions") == [("2026-W46", "ipad", "0.2.0", 1)]


def test_batch_is_never_stored_in_clear(client, settings):
    body = usage_json()
    post_usage(client, body)
    stored = str([rows(settings, t) for t in ("usage_totals", "usage_versions", "usage_batches")])
    assert body["batch"] not in stored
    assert body["batch"].replace("-", "") not in stored


def test_unknown_metric_is_dropped_and_the_rest_counted(client, settings, caplog):
    caplog.set_level(logging.DEBUG)
    body = usage_json(counts={"section.today": "3-9", "future.feature": "1-2"})
    assert post_usage(client, body).status_code == 204
    assert rows(settings, "usage_totals") == [("2026-W46", "ipad", "section.today", "3-9", 1)]
    assert "future.feature" not in caplog.text


@pytest.mark.parametrize(
    "overrides",
    [
        {"name": "Max"},
        {"schema": 2},
        {"batch": "kein-uuid"},
        {"platform": "watch"},
        {"appVersion": "0.2.0 (Max)"},
        {"counts": {}},
        {"counts": {"section.today": "7"}},
        {"counts": {"Klasse 8b": "1-2"}},
        {"counts": {"a" * 65: "1-2"}},
        {"week": "2026-46"},
        {"week": "2027-W53"},
        {"week": "2026-W4\u0666"},
        {"week": "2026-W48"},  # Zukunft
        {"week": "2026-W44"},  # drei Wochen alt
    ],
)
def test_invalid_is_rejected_and_not_stored(client, settings, overrides):
    assert post_usage(client, usage_json(**overrides)).status_code == 422
    assert rows(settings, "usage_versions") == []
    assert rows(settings, "usage_batches") == []


@pytest.mark.parametrize("raw", ["", "[]", "{", "null", '"text"'])
def test_broken_json_is_rejected(client, raw):
    assert post_usage(client, raw=raw).status_code == 422


@pytest.mark.parametrize("week", ["2026-W45", "2026-W46", "2026-W47"])
def test_accepted_weeks(client, week):
    assert post_usage(client, usage_json(week=week)).status_code == 204


def test_key_length_and_size(client):
    assert post_usage(client, key="falsch").status_code == 401
    assert post_usage(client, raw=" " * 8_193).status_code == 413

    def chunks():
        yield json.dumps(usage_json()).encode()

    response = client.post("/api/v1/usage", content=chunks(), headers={"X-Frontstage-App-Key": KEY})
    assert response.status_code == 411


def test_limit_does_not_touch_feedback(client, clock):
    for index in range(60):
        clock.now += timedelta(seconds=4)
        assert post_usage(client).status_code == 204, index
    blocked = post_usage(client)
    assert blocked.status_code == 429
    assert int(blocked.headers["Retry-After"]) > 0
    feedback = {
        "clientDraftId": str(uuid4()),
        "kind": "idea",
        "text": "Text",
        "topic": None,
        "appVersion": "0.2.0",
        "deviceInfo": None,
    }
    sent = client.post(
        "/api/v1/feedback",
        files=[("feedback", (None, json.dumps(feedback), "application/json"))],
        headers={"X-Frontstage-App-Key": KEY},
    )
    assert sent.status_code == 201


def test_purge_removes_batches_and_old_totals(client, settings, clock):
    post_usage(client)
    clock.now = datetime(2026, 12, 7, 9, tzinfo=UTC)  # genau 21 Tage
    client.app.state.run_purge()
    assert len(rows(settings, "usage_batches")) == 1
    clock.now += timedelta(days=1)
    client.app.state.run_purge()
    assert rows(settings, "usage_batches") == []
    assert len(rows(settings, "usage_totals")) == 2
    clock.now = datetime(2027, 11, 15, 9, tzinfo=UTC)  # 365 Tage davor liegt in 2026-W46
    client.app.state.run_purge()
    assert len(rows(settings, "usage_totals")) == 2
    clock.now += timedelta(days=7)
    client.app.state.run_purge()
    assert rows(settings, "usage_totals") == []
    assert rows(settings, "usage_versions") == []


def test_weeks_around_new_year():
    assert iso_week(date(2027, 1, 1)) == "2026-W53"
    assert shifted("2026-W53", 1) == "2027-W01"
    assert week_monday("2027-W01") == date(2027, 1, 4)
    assert "2026-W53" < "2027-W01"
