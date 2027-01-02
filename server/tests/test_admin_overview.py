"""Übersicht als Startseite der Verwaltung und der Umzug der Liste nach ``/admin/feedback`` (FR-18.6)."""

import html
import re
from collections.abc import Iterator
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta

import pytest
from fastapi.testclient import TestClient
from test_admin_feedback import seed, token_of
from test_second_factor import PASSWORD, totp

from frontstage_service.main import create_app
from frontstage_service.models import FeedbackStatus
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.second_factor import SecondFactor, new_secret
from frontstage_service.settings import Settings

KEY = bytes(range(32))
TODAY = date(2026, 12, 31)
NOTHING = "Nichts zu erledigen."


@pytest.fixture
def settings(settings: Settings) -> Settings:
    return replace(settings, data_key=KEY)


def log_in(client) -> TestClient:
    token = re.search(r'name="csrf_token" value="([^"]+)"', client.get("/admin/login").text).group(1)
    r = client.post("/admin/login", data={"password": PASSWORD, "csrf_token": token})
    assert r.status_code == 303 and r.headers["location"] == "/admin/"
    return client


@pytest.fixture
def admin(client, clock) -> TestClient:
    clock.now = datetime(2026, 12, 31, 9, 0, tzinfo=UTC)
    return log_in(client)


@pytest.fixture
def admin_without_key(settings, clock) -> Iterator[TestClient]:
    app = create_app(replace(settings, data_key=None), clock=clock)
    with TestClient(app, base_url="https://testserver", follow_redirects=False) as client:
        yield log_in(client)


@pytest.fixture
def repo(client, clock) -> SchoolRepository:
    return SchoolRepository(client.app.state.connection, clock, client.app.state.cipher)


def school(repo, name: str, ends_in: int | None = None):
    created = repo.create_school(SchoolContent(name=name))
    if ends_in is not None:
        ends_on = TODAY + timedelta(days=ends_in)
        repo.set_license(created.id, SchoolLicense(40, ends_on - timedelta(days=364), ends_on))
    return created


def complete(repo, created):
    """Empfänger und Vertrag eintragen: Danach zählt nur noch die Lizenz."""
    repo.create_assigned_billing_party(created.id, BillingContent("Schulträger", "Musterweg 1"))
    repo.set_agreement(created.id, date(2026, 8, 1))
    return created


def enable_factor(app, clock) -> None:
    secret = new_secret()
    factor = SecondFactor(app.state.connection, clock, app.state.cipher, app.state.settings.session_secret)
    assert factor.enable(secret, totp(secret, clock))


def overview(client) -> str:
    r = client.get("/admin/")
    assert r.status_code == 200
    assert r.headers["cache-control"] == "no-store"
    return html.unescape(r.text)


def test_overview_lists_open_work(admin, repo, clock):
    due = school(repo, "Schule Dreissig", 30)
    school(repo, "Schule Einunddreissig", 31)
    school(repo, "Schule Heute", 0)
    school(repo, "Schule Nachlauf", -30)
    school(repo, "Schule Vorbei", -31)
    school(repo, "Schule Ohne")
    clock_now = clock.now
    seed(admin.app, clock, "idea", "Idee eins")
    seed(admin.app, clock, "issue", "Hinweis zwei")
    done = seed(admin.app, clock, "issue", "Hinweis drei")
    admin.app.state.repository.set_status(done.id, FeedbackStatus.done)
    clock.now = clock_now

    text = overview(admin)
    assert f'<a href="/admin/schools/{due.id}">Schule Dreissig</a>' in text
    assert "Schule Dreissig</a> <span>Lizenz endet am 30.01.2027" in text
    assert "Schule Heute</a> <span>Lizenz endet am 31.12.2026" in text
    assert "Schule Nachlauf</a> <span>Lizenz abgelaufen am 01.12.2026" in text
    assert "Nachlauf bis 31.12.2026" in text
    # Abgelaufen bleibt stehen, bis verlängert oder archiviert ist; danach folgt, wo Angaben fehlen
    assert "Schule Vorbei</a> <span>Lizenz abgelaufen am 30.11.2026" in text
    assert "Schule Ohne</a> <span>Noch keine Lizenz" in text
    missing = "Es fehlt: Rechnungsempfänger und Vertrag zur Auftragsverarbeitung"
    assert f"Schule Einunddreissig</a> <span>{missing}" in text
    assert text.index("Schule Vorbei") < text.index("Schule Nachlauf")
    assert text.index("Schule Dreissig") < text.index("Schule Einunddreissig") < text.index("Schule Ohne")
    # Dringendste zuerst
    assert text.index("Schule Nachlauf") < text.index("Schule Heute") < text.index("Schule Dreissig")
    assert '<a href="/admin/feedback?status=new">2 neue Rückmeldungen</a>' in text
    assert NOTHING not in text


def test_single_new_feedback_uses_singular(admin, clock):
    now = clock.now
    seed(admin.app, clock, "idea", "Idee eins")
    clock.now = now
    assert '<a href="/admin/feedback?status=new">1 neue Rückmeldung</a>' in overview(admin)


def test_deleted_feedback_is_not_counted(admin, clock):
    now = clock.now
    record = seed(admin.app, clock, "idea", "Idee eins")
    clock.now = now
    token = token_of(admin.get("/admin/").text)
    assert admin.post(f"/admin/feedback/{record.id}/delete", data={"csrf_token": token}).status_code == 303
    assert "neue Rückmeldung" not in overview(admin)


def test_ak_197(client, clock, repo):
    clock.now = datetime(2027, 1, 1, 9, 0, tzinfo=UTC)
    for name, ends_on in (("Schule Januar", date(2027, 1, 31)), ("Schule Februar", date(2027, 2, 1))):
        created = repo.create_school(SchoolContent(name=name))
        repo.set_license(created.id, SchoolLicense(10, date(2026, 8, 1), ends_on))
        complete(repo, created)
    blocked = repo.create_school(SchoolContent(name="Schule Gesperrt"))
    repo.set_license(blocked.id, SchoolLicense(10, date(2026, 8, 1), date(2027, 1, 15)))
    repo.set_blocked(blocked.id, True)
    for text in ("Neue Idee A", "Neue Idee B"):
        seed(client.app, clock, "idea", text)
    clock.now = datetime(2027, 1, 1, 9, 0, tzinfo=UTC)
    log_in(client)

    page = overview(client)
    assert "Schule Januar</a> <span>Lizenz endet am 31.01.2027" in page
    assert "Schule Februar" not in page and "Schule Gesperrt" not in page
    assert "2 neue Rückmeldungen" in page
    listed = client.get("/admin/feedback?status=new").text
    assert "2 Rückmeldungen" in listed and "Neue Idee A" in listed and "Neue Idee B" in listed


def test_overview_follows_the_day_in_berlin(admin, repo, clock):
    created = repo.create_school(SchoolContent(name="Musterschule"))
    repo.set_license(created.id, SchoolLicense(10, date(2026, 8, 1), date(2026, 12, 31)))
    clock.now = datetime(2026, 12, 31, 22, 59, tzinfo=UTC)
    log_in(admin)  # die Sitzung vom Morgen ist abgelaufen
    assert "Musterschule</a> <span>Lizenz endet am 31.12.2026" in overview(admin)
    clock.now = datetime(2026, 12, 31, 23, 30, tzinfo=UTC)  # in Berlin schon Neujahr
    assert "Musterschule</a> <span>Lizenz abgelaufen am 31.12.2026" in overview(admin)


def test_archived_and_blocked_schools_are_not_listed(admin, repo):
    repo.set_archived(school(repo, "Schule Archiv", 5).id, True)
    repo.set_blocked(school(repo, "Schule Gesperrt", -5).id, True)
    text = overview(admin)
    assert "Schule Archiv" not in text and "Schule Gesperrt" not in text


def test_damaged_school_is_listed_with_placeholder(admin, repo):
    damaged = school(repo, "Schule Kaputt", 5)
    admin.app.state.connection.execute(
        "UPDATE schools SET content = 'fsv1:AAAA' WHERE id = ?", (str(damaged.id),)
    )
    name = repo.get_school(damaged.id).content.name
    assert f"{name}</a> <span>Lizenz endet am 05.01.2027" in overview(admin)


def test_empty_overview_says_so(admin, clock):
    enable_factor(admin.app, clock)
    text = overview(admin)
    assert NOTHING in text
    assert "zweite Faktor" not in text and "DATA_KEY" not in text


def test_overview_asks_for_second_factor(admin):
    text = overview(admin)
    # Ein Schritt statt zwei: Mit dem Konto entsteht der zweite Faktor
    assert "Der zweite Faktor wird dabei gleich eingerichtet. Vor der ersten Schule nötig." in text
    assert 'href="/admin/settings/accounts/first">Erstes Konto anlegen</a>' in text
    assert "Zweiten Faktor einrichten" not in text
    assert NOTHING not in text


def test_navigation_marks_overview(admin):
    text = overview(admin)
    assert '<a href="/admin/" aria-current="page">Übersicht</a>' in text
    assert '<a href="/admin/feedback">Rückmeldungen</a>' in text
    assert '<a href="/admin/schools">Schulen</a>' in text
    listed = admin.get("/admin/feedback").text
    assert '<a href="/admin/">Übersicht</a>' in listed
    assert '<a href="/admin/feedback" aria-current="page">Rückmeldungen</a>' in listed


def test_old_filter_links_redirect(admin):
    r = admin.get("/admin/?status=new&page=2")
    assert r.status_code == 303 and r.headers["location"] == "/admin/feedback?status=new&page=2"


@pytest.mark.parametrize(
    "query", ["kind=idea", "since=2026-01-01", "until=2026-01-01", "deleted=ABC123", "kind=&status="]
)
def test_every_list_parameter_redirects_unchanged(admin, query):
    r = admin.get(f"/admin/?{query}")
    assert r.status_code == 303 and r.headers["location"] == f"/admin/feedback?{query}"


def test_redirect_target_stays_fixed(admin):
    r = admin.get("/admin/?page=%2F%2Fevil.example.com")
    assert r.headers["location"] == "/admin/feedback?page=%2F%2Fevil.example.com"
    assert admin.get("/admin/?next=https://evil.example.com").status_code == 200


def test_overview_requires_login(client):
    r = client.get("/admin/")
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")


def test_overview_works_without_data_key(admin_without_key, clock):
    seed(admin_without_key.app, clock, "idea", "Idee eins")
    text = overview(admin_without_key)
    assert "1 neue Rückmeldung" in text
    assert "Schulen und der zweite Faktor brauchen den DATA_KEY." in text
    assert 'href="/admin/settings">Einstellungen ansehen</a>' in text
    assert "noch nicht eingerichtet" not in text and NOTHING not in text


def test_quiet_overview_names_the_next_end_or_the_first_step(admin, clock, repo):
    enable_factor(admin.app, clock)
    assert "Erste Schule anlegen" in overview(admin)
    complete(repo, school(repo, "Schule Spaet", 90))
    early = complete(repo, school(repo, "Schule Frueh", 60))
    text = overview(admin)
    assert NOTHING in text and "Erste Schule anlegen" not in text
    assert f'<a href="/admin/schools/{early.id}">Schule Frueh</a>' in text and "Schule Spaet" not in text


def test_navigation_counts_new_feedback(admin, clock):
    assert 'class="badge"' not in admin.get("/admin/schools").text
    now = clock.now
    seed(admin.app, clock, "idea", "Idee eins")
    clock.now = now
    assert (
        '<span class="badge">1<span class="visually-hidden"> neu</span></span>'
        in admin.get("/admin/schools").text
    )
