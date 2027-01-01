"""Seite „Nutzung“ der Verwaltung (FR-18.4)."""

from uuid import uuid4

import pytest

from frontstage_service.db import open_connection
from frontstage_service.models import UsageIn
from frontstage_service.usage_repository import UsageRepository

PASSWORD = "richtiges-passwort"


def seed(settings, clock, devices: int, *, platform="ipad", week="2026-W46", **counts: str) -> None:
    connection = open_connection(settings.data_dir)
    named = {name.replace("_", "."): band for name, band in counts.items()} or {"section.today": "1-2"}
    try:
        for _ in range(devices):
            UsageRepository(connection, clock).add(
                UsageIn.model_validate(
                    {
                        "schema": 1,
                        "batch": str(uuid4()),
                        "week": week,
                        "platform": platform,
                        "appVersion": "0.2.0",
                        "counts": named,
                    }
                )
            )
    finally:
        connection.close()


@pytest.fixture
def admin(client):
    from test_admin_feedback import token_of

    token = token_of(client.get("/admin/login").text)
    response = client.post("/admin/login", data={"csrf_token": token, "password": PASSWORD})
    assert response.status_code == 303
    return client


@pytest.mark.parametrize("path", ["/admin/usage", "/admin/usage/export.csv"])
def test_requires_login(client, path):
    response = client.get(path)
    assert response.status_code == 303
    assert response.headers["location"].startswith("/admin/login")


def test_empty_state_and_navigation(admin):
    page = admin.get("/admin/usage")
    assert page.status_code == 200
    assert page.headers["cache-control"] == "no-store"
    assert "Noch keine Nutzungsdaten" in page.text
    assert '<a href="/admin/usage" aria-current="page">Nutzung</a>' in page.text
    listed = admin.get("/admin/feedback").text
    assert '<a href="/admin/feedback" aria-current="page">Rückmeldungen</a>' in listed


def test_shows_shares_without_inline_styles(admin, settings, clock):
    seed(settings, clock, 6, section_today="10+", board_open="1-2")
    seed(settings, clock, 6, section_today="10+")
    seed(settings, clock, 3, section_seatingPlans="1-2", setup_material="1-2")
    seed(settings, clock, 5, section_coursePlan="1-2")
    text = admin.get("/admin/usage").text
    assert "<strong>20 Geräte</strong>" in text
    assert "60 %" in text  # Heute
    assert "30 %" in text  # Tafel
    assert "zu wenige Geräte" in text  # Sitzpläne
    assert "vorläufig" in text
    assert "style=" not in text


def test_too_few_devices(admin, settings, clock):
    seed(settings, clock, 4)
    text = admin.get("/admin/usage").text
    assert "weniger als 5 Geräte" in text
    assert "4 Geräte" not in text


@pytest.mark.parametrize("query", ["week=quatsch&segment=quatsch", "week=2020-W01", "week=&segment="])
def test_invalid_selection_falls_back(admin, settings, clock, query):
    seed(settings, clock, 5)
    response = admin.get(f"/admin/usage?{query}")
    assert response.status_code == 200
    assert "<strong>5 Geräte</strong>" in response.text


def test_default_is_last_finished_week(admin, settings, clock):
    seed(settings, clock, 5, week="2026-W46")
    seed(settings, clock, 7, week="2026-W47")
    assert "<strong>5 Geräte</strong>" in admin.get("/admin/usage").text
    assert "<strong>7 Geräte</strong>" in admin.get("/admin/usage?week=2026-W47").text


def test_htmx_gets_the_fragment(admin, settings, clock):
    seed(settings, clock, 5)
    text = admin.get("/admin/usage", headers={"HX-Request": "true"}).text
    assert "<html" not in text
    assert "<strong>5 Geräte</strong>" in text


def test_csv_hides_the_same(admin, settings, clock):
    seed(settings, clock, 5, section_today="1-2")
    seed(settings, clock, 2, section_today="1-2", board_open="1-2")
    response = admin.get("/admin/usage/export.csv")
    assert response.headers["content-disposition"].endswith('nutzung-2026-11-16.csv"')
    lines = response.content.decode("utf-8-sig").splitlines()
    assert "2026-W46;iPad und Mac;7;Bereiche;Heute;höchstens 4 fehlen" in lines
    assert "2026-W46;iPad und Mac;7;Funktionen;Tafel;zu wenige Geräte" in lines
    assert "2026-W45;iPad und Mac;zu wenige Geräte;Bereiche;Heute;zu wenige Geräte" in lines
