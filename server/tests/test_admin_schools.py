"""Schulen, Rechnungsempfänger und Lizenzen in der Verwaltung (FR-18.5)."""

import html
import logging
import re
from collections.abc import Iterator
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from test_admin_feedback import post
from test_admin_overview import enable_factor, log_in

from frontstage_service.db import DATABASE_NAME
from frontstage_service.main import create_app
from frontstage_service.repository import UNREADABLE
from frontstage_service.schools.forms import (
    MAX_EMAIL,
    MAX_LINE,
    MAX_NOTE,
    parse_agreement,
    parse_billing,
    parse_license,
    parse_school,
)
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import Settings

KEY = bytes(range(32))
LIST = "/admin/schools"
BILLING = "/admin/billing"
SETTINGS = "/admin/settings"
TERM = SchoolLicense(40, date(2026, 8, 1), date(2027, 7, 31))
SCHOOL_POST_PATHS = [
    "/admin/schools/new",
    "/admin/schools/{school_id}/edit",
    "/admin/schools/{school_id}/license",
    "/admin/schools/{school_id}/billing",
    "/admin/schools/{school_id}/agreement",
    "/admin/schools/{school_id}/block",
    "/admin/schools/{school_id}/unblock",
    "/admin/schools/{school_id}/archive",
    "/admin/schools/{school_id}/restore",
    "/admin/schools/{school_id}/contact",
    "/admin/schools/{school_id}/delete",
    "/admin/schools/{school_id}/orders/new",
    "/admin/billing/{party_id}/edit",
    "/admin/billing/{party_id}/delete",
]
SCHOOL_GET_PATHS = [
    "/admin/schools",
    "/admin/schools/new",
    "/admin/schools/{school_id}",
    "/admin/schools/{school_id}/edit",
    "/admin/schools/{school_id}/license",
    "/admin/schools/{school_id}/billing",
    "/admin/schools/{school_id}/agreement",
    "/admin/schools/{school_id}/block",
    "/admin/schools/{school_id}/delete",
    "/admin/schools/{school_id}/orders/new",
    "/admin/billing",
    "/admin/billing/{party_id}/edit",
    "/admin/billing/{party_id}/delete",
]
CHANGING_PATHS = [path for path in SCHOOL_POST_PATHS if path != "/admin/schools/new"]


@pytest.fixture
def settings(settings: Settings) -> Settings:
    return replace(settings, data_key=KEY)


@pytest.fixture
def admin_without_factor(client, clock) -> TestClient:
    clock.now = datetime(2027, 1, 1, 9, 0, tzinfo=UTC)
    return log_in(client)


@pytest.fixture
def admin(admin_without_factor, clock) -> TestClient:
    enable_factor(admin_without_factor.app, clock)
    return admin_without_factor


@pytest.fixture
def admin_without_key(settings, clock) -> Iterator[TestClient]:
    app = create_app(replace(settings, data_key=None), clock=clock)
    with TestClient(app, base_url="https://testserver", follow_redirects=False) as client:
        yield log_in(client)


@pytest.fixture
def repo(client, clock) -> SchoolRepository:
    return SchoolRepository(client.app.state.connection, clock, client.app.state.cipher)


@pytest.fixture
def school(repo):
    return repo.create_school(SchoolContent(name="Musterschule", city="Musterstadt", state="BW"))


@pytest.fixture
def party(repo, school):
    created = repo.create_billing_party(BillingContent(name="Schulträger Musterstadt", **ADDRESS))
    repo.set_billing_party(school.id, created.id)
    return created


ADDRESS = {"street": "Musterweg 1", "postcode": "12345", "city": "Musterstadt"}


def page(client, path: str, status: int = 200) -> str:
    r = client.get(path)
    assert r.status_code == status, r.headers.get("location")
    assert r.headers["cache-control"] == "no-store"
    return html.unescape(r.text)


def saved_at(response) -> str:
    """Pfad der Detailseite, auf die der Erfolg führt."""
    assert response.status_code == 303, response.text
    return response.headers["location"].split("?")[0]


def rows(client) -> list[tuple]:
    db = client.app.state.connection
    return [
        tuple(row)
        for table in ("schools", "billing_parties")
        for row in db.execute(f"SELECT * FROM {table} ORDER BY id")  # noqa: S608
    ]


def damage(client, table: str, row_id: UUID) -> None:
    client.app.state.connection.execute(
        f"UPDATE {table} SET content = 'fsv1:AAAA' WHERE id = ?",  # noqa: S608
        (str(row_id),),
    )


def value_of(text: str, field: str) -> str:
    return re.search(rf'<input id="{field}"[^>]* value="([^"]*)"', text).group(1)


# --- Zugang ---


def test_create_requires_second_factor(admin_without_factor):
    client = admin_without_factor
    r = client.get(f"{LIST}/new")
    assert r.status_code == 303 and r.headers["location"] == SETTINGS
    r = post(client, f"{LIST}/new", name="Musterschule")
    assert r.status_code == 303 and r.headers["location"] == SETTINGS
    assert rows(client) == []
    text = page(client, LIST)
    assert "Noch keine Schule." in text and f'href="{SETTINGS}"' in text
    assert "Schule anlegen" not in text


@pytest.mark.parametrize("path", [p for p in SCHOOL_GET_PATHS if p != LIST])
def test_without_factor_and_schools_pages_lead_to_settings(admin_without_factor, path):
    target = path.format(school_id=uuid4(), party_id=uuid4())
    r = admin_without_factor.get(target)
    assert r.status_code == 303 and r.headers["location"] == SETTINGS


@pytest.mark.parametrize("path", SCHOOL_POST_PATHS)
def test_without_factor_and_schools_posts_lead_to_settings(admin_without_factor, path):
    r = post(admin_without_factor, path.format(school_id=uuid4(), party_id=uuid4()))
    assert r.status_code == 303 and r.headers["location"] == SETTINGS


def test_factor_switched_off_later_allows_changes_but_no_new_records(
    admin_without_factor, repo, school, party
):
    client = admin_without_factor
    detail = f"{LIST}/{school.id}"
    assert "Musterschule" in page(client, LIST) and "Schule anlegen" not in page(client, LIST)
    assert "Musterschule" in page(client, detail)
    assert saved_at(post(client, f"{detail}/edit", name="Musterschule Nord")) == detail
    assert saved_at(post(client, f"{detail}/billing", action="assign", party_id="none")) == detail
    assert repo.get_school(school.id).billing_party_id is None
    text = page(client, f"{detail}/billing")
    assert "Schulträger Musterstadt" in text and 'value="create"' not in text and SETTINGS in text
    before = rows(client)
    r = post(client, f"{detail}/billing", action="create", name="Neu", **ADDRESS)
    assert r.headers["location"] == SETTINGS
    assert post(client, f"{LIST}/new", name="Neu").headers["location"] == SETTINGS
    assert rows(client) == before


def test_archived_school_counts_as_existing(admin_without_factor, repo, school):
    repo.set_archived(school.id, True)
    assert "Musterschule" in page(admin_without_factor, f"{LIST}/{school.id}")


def test_without_data_key_page_explains(admin_without_key):
    text = page(admin_without_key, LIST)
    assert "DATA_KEY" in text and "Schule anlegen" not in text
    assert admin_without_key.get(f"{LIST}/new").headers["location"] == LIST
    assert post(admin_without_key, f"{LIST}/new", name="Musterschule").headers["location"] == LIST
    assert admin_without_key.get(f"{LIST}/{uuid4()}").headers["location"] == LIST
    assert rows(admin_without_key) == []


def test_path_lists_are_complete(client):
    # Neue Routen gehören in die Listen oben, sonst prüft niemand ihren Schutz
    paths = {
        path: methods
        for path, methods in client.app.openapi()["paths"].items()
        if path.startswith((LIST, "/admin/billing"))
    }
    assert {path for path, methods in paths.items() if "post" in methods} == set(SCHOOL_POST_PATHS)
    assert {path for path, methods in paths.items() if "get" in methods} == set(SCHOOL_GET_PATHS)
    assert {method for methods in paths.values() for method in methods} == {"get", "post"}


@pytest.mark.parametrize("path", SCHOOL_POST_PATHS)
def test_posts_need_session_and_csrf(client, clock, repo, school, party, path):
    enable_factor(client.app, clock)
    target = path.format(school_id=school.id, party_id=party.id)
    data = {"name": "Geändert", **ADDRESS, "street": "Anders", "action": "assign", "party_id": "none"}
    before = rows(client)
    assert client.post(target, data=data).status_code == 403
    token = re.search(r'name="csrf_token" value="([^"]+)"', client.get("/admin/login").text).group(1)
    r = client.post(target, data={**data, "csrf_token": token})
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    client.app.state.connection.execute("DELETE FROM second_factor")
    log_in(client)
    enable_factor(client.app, clock)
    assert client.post(target, data=data).status_code == 403
    assert client.post(target, data={**data, "csrf_token": "falsch"}).status_code == 403
    assert rows(client) == before


@pytest.mark.parametrize("path", SCHOOL_GET_PATHS)
def test_pages_need_session_and_change_nothing(client, clock, school, party, path):
    target = path.format(school_id=school.id, party_id=party.id)
    r = client.get(target)
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    log_in(client)
    enable_factor(client.app, clock)
    before = rows(client)
    page(client, target)
    assert rows(client) == before


@pytest.mark.parametrize("unknown", ["00000000-0000-4000-8000-000000000000", "keine-kennung"])
def test_unknown_school_is_404(admin, school, unknown):
    before = rows(admin)
    for path in SCHOOL_GET_PATHS:
        if "{" in path:
            assert admin.get(path.format(school_id=unknown, party_id=unknown)).status_code == 404, path
    for path in CHANGING_PATHS:
        r = post(admin, path.format(school_id=unknown, party_id=unknown), name="Neu", street="Neu")
        assert r.status_code == 404, path
    r = post(admin, f"{LIST}/{school.id}/billing", action="assign", party_id=unknown)
    assert r.status_code == 404
    assert rows(admin) == before


# --- Schule ---


def test_create_edit_and_show(admin, repo):
    assert "Noch keine Schule." in page(admin, LIST) and f'href="{LIST}/new"' in page(admin, LIST)
    r = post(
        admin,
        f"{LIST}/new",
        name="  Musterschule ",
        city="Musterstadt",
        state="BW",
        contact_name="Ansprechperson",
        contact_email="schule@example.com",
        note=" Zeile eins\r\nZeile zwei ",
    )
    detail = saved_at(r)
    (created,) = repo.list_schools()
    assert detail == f"{LIST}/{created.id}"
    assert created.content == SchoolContent(
        "Musterschule", "Musterstadt", "BW", "Ansprechperson", "schule@example.com", "Zeile eins\nZeile zwei"
    )
    text = page(admin, detail)
    for shown in ("Musterschule", "Musterstadt", "Baden-Württemberg", "schule@example.com", "keine Lizenz"):
        assert shown in text
    form = page(admin, f"{detail}/edit")
    assert value_of(form, "name") == "Musterschule" and '<option value="BW" selected>' in form
    assert saved_at(post(admin, f"{detail}/edit", name="Musterschule Süd")) == detail
    assert repo.get_school(created.id).content == SchoolContent("Musterschule Süd")
    assert f'<a href="{detail}">Musterschule Süd</a>' in page(admin, LIST)


def test_errors_keep_input(admin):
    r = post(admin, f"{LIST}/new", name="", city="Musterstadt", contact_email="falsch")
    assert r.status_code == 422 and 'value="Musterstadt"' in r.text
    assert r.text.count('aria-invalid="true"') == 2
    # Zusammenfassung mit Sprunglinks, Meldung am Feld verknüpft
    for field in ("name", "contact_email"):
        assert f'<a href="#{field}">' in r.text
        assert f'id="{field}-error"' in r.text
        assert re.search(rf'id="{field}"[^>]*aria-describedby="[^"]*{field}-error', r.text)
    assert "<title>Fehler: " in r.text
    assert rows(admin) == []


def test_edit_errors_keep_the_stored_school(admin, repo, school):
    r = post(admin, f"{LIST}/{school.id}/edit", name="", city="Neustadt", state="BW")
    assert r.status_code == 422 and 'value="Neustadt"' in r.text and "Bitte ausfüllen." in r.text
    assert repo.get_school(school.id) == school


def test_input_is_escaped(admin):
    evil = "<script>x</script>"
    detail = saved_at(post(admin, f"{LIST}/new", name=evil, note=evil))
    for path in (
        LIST,
        detail,
        f"{detail}/edit",
        f"{detail}/license",
        f"{detail}/billing",
        f"{detail}/delete",
    ):
        text = admin.get(path).text
        assert "&lt;script&gt;x" in text and evil not in text


def test_navigation_marks_schools(admin):
    text = page(admin, LIST)
    assert f'<a href="{LIST}" aria-current="page">Schulen</a>' in text
    assert text.index(">Übersicht</a>") < text.index(">Schulen</a>") < text.index(">Rückmeldungen</a>")


@pytest.mark.parametrize(
    ("form", "field"),
    [
        ({"name": " \r\n "}, "name"),
        ({"name": UNREADABLE}, "name"),
        ({"name": "x" * 201}, "name"),
        ({"name": "x", "city": "x" * 201}, "city"),
        ({"name": "x", "contact_name": "x" * 201}, "contact_name"),
        ({"name": "x", "note": "x" * 5001}, "note"),
        ({"name": "x", "state": "XX"}, "state"),
        ({"name": "x", "contact_email": "a@b@example.com"}, "contact_email"),
        ({"name": "x", "contact_email": "a b@example.com"}, "contact_email"),
        ({"name": "x", "contact_email": "a@example"}, "contact_email"),
        ({"name": "x", "contact_email": "@example.com"}, "contact_email"),
        ({"name": "x", "contact_email": "a@example."}, "contact_email"),
    ],
)
def test_school_rules(form, field):
    content, errors = parse_school(form)
    assert content is None and list(errors) == [field]


def test_school_limits_count_normalized_text():
    content, errors = parse_school({"name": " " + "x" * 200 + " ", "note": "\r\n".join("x" * 2500) + "\r\n"})
    assert not errors and len(content.name) == 200 and len(content.note) == 4999


def test_fields_carry_the_limits_of_the_rules(admin, school):
    def limits(path: str) -> dict[str, int]:
        found = re.findall(r'<(?:input|textarea) id="(\w+)"[^>]* maxlength="(\d+)"', page(admin, path))
        return {field: int(limit) for field, limit in found}

    assert limits(f"{LIST}/new") == {
        "name": MAX_LINE,
        "city": MAX_LINE,
        "contact_name": MAX_LINE,
        "contact_email": MAX_EMAIL,
        "note": MAX_NOTE,
    }
    assert limits(f"{LIST}/{school.id}/billing") == {
        "name": MAX_LINE,
        "street": MAX_LINE,
        "postcode": MAX_LINE,
        "city": MAX_LINE,
        "address_extra": MAX_LINE,
        "email": MAX_EMAIL,
        "order_reference": MAX_LINE,
        "route_id": MAX_LINE,
    }
    assert "starts_on" not in limits(f"{LIST}/{school.id}/license")  # Datumsfelder kennen kein maxlength


def test_long_names_wrap_in_the_tables(admin, repo, school, party):
    css = admin.get("/admin/static/admin.css").text
    assert re.search(r"\.data \.wrap \{[^}]*overflow-wrap: anywhere", css)
    assert re.search(r"\.what[^{]*\{[^}]*overflow-wrap: anywhere", css)
    assert re.search(r'<td class="wrap"><a [^>]*>Musterschule</a>', page(admin, LIST))
    assert re.search(
        r'<td role="cell" class="wrap"><a [^>]*>Schulträger Musterstadt</a>', page(admin, BILLING)
    )
    repo.set_license(school.id, SchoolLicense(40, date(2026, 8, 1), date(2027, 1, 15)))
    assert re.search(r'<p class="what"><a [^>]*>Musterschule</a>', page(admin, "/admin/"))


# --- Lizenz ---


def test_license_defaults(admin, school):
    text = page(admin, f"{LIST}/{school.id}/license")
    assert value_of(text, "starts_on") == "2027-01-01" and value_of(text, "ends_on") == "2027-07-31"
    assert value_of(text, "seats") == ""


def test_license_is_saved_and_shown(admin, repo, school):
    detail = f"{LIST}/{school.id}"
    r = post(admin, f"{detail}/license", seats="40", starts_on="2027-01-01", ends_on="2027-07-31")
    assert saved_at(r) == detail
    assert repo.get_school(school.id).license == SchoolLicense(40, date(2027, 1, 1), date(2027, 7, 31))
    assert "40 Codes" in page(admin, detail) and "gültig bis 31.07.2027" in page(admin, detail)
    cells = re.findall(r"<td[^>]*>(.*?)</td>", page(admin, LIST), re.S)
    plain = [re.sub(r"<[^>]+>", "", cell).strip() for cell in cells]
    assert plain[1:] == ["Musterstadt", "40", "gültig bis 31.07.2027"]
    assert 'class="state state-active"' in cells[-1]
    form = page(admin, f"{detail}/license")
    assert (value_of(form, "seats"), value_of(form, "starts_on")) == ("40", "2027-01-01")


def test_license_end_before_start_is_rejected(admin, repo, school):
    r = post(admin, f"{LIST}/{school.id}/license", seats="40", starts_on="2027-02-01", ends_on="2027-01-31")
    assert r.status_code == 422 and 'value="2027-01-31"' in r.text
    assert r.text.count('aria-invalid="true"') == 1 and 'id="ends_on-error"' in r.text
    assert repo.get_school(school.id).license is None


@pytest.mark.parametrize("seats", ["", "1001"])
def test_end_before_start_is_reported_next_to_wrong_seats(seats):
    parsed, errors = parse_license({"seats": seats, "starts_on": "2027-02-01", "ends_on": "2027-01-31"})
    assert parsed is None and list(errors) == ["seats", "ends_on"]
    assert "vor dem Beginn" in errors["ends_on"]


def test_order_of_days_is_only_judged_when_both_are_valid():
    for starts_on, ends_on, field in (
        ("2027-02-01", "2019-01-31", "ends_on"),
        ("2101-02-01", "2027-01-31", "starts_on"),
        ("", "2027-01-31", "starts_on"),
    ):
        _, errors = parse_license({"seats": "1", "starts_on": starts_on, "ends_on": ends_on})
        assert list(errors) == [field] and "vor dem Beginn" not in errors[field]


@pytest.mark.parametrize("seats", ["", "0", "1001", "-1", "1_000", "+5", "4.5", "٤٠", "²", "9" * 5000])
def test_seats_rejected(seats):
    parsed, errors = parse_license({"seats": seats, "starts_on": "2027-01-01", "ends_on": "2027-07-31"})
    assert parsed is None and list(errors) == ["seats"]


@pytest.mark.parametrize("seats", ["1", " 1000 "])
def test_seats_accepted(seats):
    parsed, errors = parse_license({"seats": seats, "starts_on": "2027-01-01", "ends_on": "2027-01-01"})
    assert not errors and parsed.seats == int(seats)


@pytest.mark.parametrize(
    "day",
    ["", "20270101", "2027-W01-1", "01.01.2027", "2027-02-30", "2019-12-31", "2101-01-01", "٢٠٢٧-01-01"],
)
def test_days_rejected(day):
    parsed, errors = parse_license({"seats": "1", "starts_on": day, "ends_on": "2100-12-31"})
    assert parsed is None and list(errors) == ["starts_on"]


@pytest.mark.parametrize(
    ("term", "expected"),
    [
        (None, "keine Lizenz"),
        ((date(2027, 2, 1), date(2027, 7, 31)), "beginnt am 01.02.2027"),
        ((date(2026, 8, 1), date(2027, 1, 1)), "gültig bis 01.01.2027"),
        ((date(2026, 8, 1), date(2026, 12, 31)), "Nachlauf bis 30.01.2027"),
        ((date(2026, 8, 1), date(2026, 12, 1)), "abgelaufen am 01.12.2026"),
    ],
)
def test_states_are_written_out(admin, repo, school, term, expected):
    if term:
        repo.set_license(school.id, SchoolLicense(40, *term))
    assert expected in page(admin, LIST) and expected in page(admin, f"{LIST}/{school.id}")


# --- Rechnungsempfänger ---


def test_billing_party_shared_by_two_schools(admin, repo, school):
    second = repo.create_school(SchoolContent(name="Musterschule Zwei"))
    first_page, second_page = f"{LIST}/{school.id}", f"{LIST}/{second.id}"
    r = post(
        admin,
        f"{first_page}/billing",
        action="create",
        name="Schulträger Musterstadt",
        **ADDRESS,
        address_extra="Amt für Schulen",
        email="rechnung@example.com",
        order_reference="B-1",
        route_id="04011000-12345-03",
        accepts_electronic="on",
    )
    assert saved_at(r) == first_page
    (party,) = repo.list_billing_parties()
    assert party.content == BillingContent(
        "Schulträger Musterstadt",
        "Musterweg 1",
        "12345",
        "Musterstadt",
        "Amt für Schulen",
        "rechnung@example.com",
        "B-1",
        "04011000-12345-03",
        True,
    )
    assert f'<option value="{party.id}"' in page(admin, f"{second_page}/billing")
    assert (
        saved_at(post(admin, f"{second_page}/billing", action="assign", party_id=str(party.id)))
        == second_page
    )

    edit = f"/admin/billing/{party.id}/edit"
    text = page(admin, f"{edit}?school={second.id}")
    assert "Musterschule</a>" in text and "Musterschule Zwei</a>" in text
    assert re.search(r'id="accepts_electronic"[^>]* checked', text)
    r = post(
        admin,
        edit,
        school=str(second.id),
        name="Schulträger Musterstadt",
        **{**ADDRESS, "street": "Neuer Platz 5"},
    )
    assert saved_at(r) == second_page
    assert repo.get_billing_party(party.id).content.accepts_electronic is False
    for detail in (first_page, second_page):
        assert "Neuer Platz 5" in page(admin, detail) and "Musterweg 1" not in page(admin, detail)


def test_billing_edit_names_archived_schools_and_ignores_foreign_return(admin, repo, school, party):
    other = repo.create_school(SchoolContent(name="Andere Musterschule"))
    repo.set_archived(school.id, True)
    edit = f"/admin/billing/{party.id}/edit"
    text = page(admin, f"{edit}?school={other.id}")
    assert "Musterschule</a> (archiviert)" in text and "Andere Musterschule" not in text
    for wanted in (str(other.id), "//evil.example.com", ""):
        r = post(admin, edit, school=wanted, name="Schulträger Musterstadt", **ADDRESS)
        assert saved_at(r) == BILLING


def test_billing_party_without_school_returns_to_the_list(admin, repo, school, party):
    repo.set_billing_party(school.id, None)
    edit = f"/admin/billing/{party.id}/edit"
    assert "Keine Schule" in page(admin, edit)
    assert saved_at(post(admin, edit, name="Schulträger Musterstadt", **ADDRESS)) == BILLING
    assert "Gespeichert: Rechnungsempfänger." in page(admin, f"{BILLING}?saved=billing")


def test_billing_party_can_be_detached(admin, repo, school, party):
    path = f"{LIST}/{school.id}/billing"
    assert f'<option value="{party.id}" selected>' in page(admin, path)
    assert post(admin, path, action="assign").status_code == 404
    assert repo.get_school(school.id).billing_party_id == party.id
    saved_at(post(admin, path, action="assign", party_id="none"))
    assert repo.get_school(school.id).billing_party_id is None
    assert repo.get_billing_party(party.id) == party


def test_unknown_billing_action_changes_nothing(admin, school, party):
    before = rows(admin)
    assert post(admin, f"{LIST}/{school.id}/billing", party_id="none").status_code == 400
    assert rows(admin) == before


def test_billing_errors_keep_input(admin, repo, school, party):
    for path, extra in (
        (f"{LIST}/{school.id}/billing", {"action": "create"}),
        (f"/admin/billing/{party.id}/edit", {"school": str(school.id)}),
    ):
        data = {"name": "Neu", **ADDRESS, "street": " ", "route_id": "1-12", "accepts_electronic": "on"}
        r = post(admin, path, **data, **extra)
        assert r.status_code == 422 and 'value="Neu"' in r.text and 'value="1-12"' in r.text
        assert r.text.count('aria-invalid="true"') == 2
        assert re.search(r'id="accepts_electronic"[^>]* checked', r.text)
    assert repo.list_billing_parties() == [party]


@pytest.mark.parametrize("route_id", ["04011000-12345-03", ""])
def test_route_id_accepted(route_id):
    content, errors = parse_billing({"name": "x", **ADDRESS, "route_id": route_id})
    assert not errors and content.route_id == route_id


@pytest.mark.parametrize("route_id", ["1-12", "04011000", "04011000-ü-03"])
def test_route_id_rejected(route_id):
    content, errors = parse_billing({"name": "x", **ADDRESS, "route_id": route_id})
    assert content is None and list(errors) == ["route_id"]
    assert errors["route_id"] == "Bitte eine Leitweg-ID wie 04011000-12345-03 eintragen."


@pytest.mark.parametrize("route_id", ["04011000-12345-04", "99-12"])
def test_route_id_with_wrong_check_digit_is_rejected(route_id):
    content, errors = parse_billing({"name": "x", **ADDRESS, "route_id": route_id})
    assert content is None and errors == {"route_id": "Die Prüfziffer der Leitweg-ID stimmt nicht."}


@pytest.mark.parametrize("postcode", ["1234", "123456", "1234a", "١٢٣٤٥"])
def test_postcode_needs_five_digits(postcode):
    content, errors = parse_billing({"name": "x", **ADDRESS, "postcode": postcode})
    assert content is None and errors == {"postcode": "Bitte fünf Ziffern eintragen."}


def test_billing_rules():
    content, errors = parse_billing(
        {"name": "", "address_extra": "x" * 201, "email": "falsch", "order_reference": "x" * 201}
    )
    assert content is None
    assert set(errors) == {"name", "street", "postcode", "city", "address_extra", "email", "order_reference"}
    assert set(parse_billing({})[1]) == {"name", "street", "postcode", "city"}


def test_billing_list_names_address_and_schools(admin, repo, school, party):
    assert f'href="{BILLING}">Rechnungsempfänger</a>' in page(admin, LIST)
    archived = repo.create_school(SchoolContent(name="Alte Musterschule"))
    repo.set_billing_party(archived.id, party.id)
    repo.set_archived(archived.id, True)
    unused = repo.create_billing_party(
        BillingContent(name="Förderverein", street="Musterplatz 3", city="Ort")
    )
    text = page(admin, BILLING)
    unused_row, used_row = re.findall(r'<tr role="row">.*?</tr>', text, re.S)[1:]
    assert "Förderverein" in unused_row and "keiner Schule zugeordnet" in unused_row
    assert "Musterplatz 3" in unused_row and "Ort" not in unused_row
    assert f'<a href="{LIST}/{school.id}">Musterschule</a>' in used_row
    assert f'<a href="{LIST}/{archived.id}">Alte Musterschule</a> (archiviert)' in used_row
    assert "keiner Schule" not in used_row
    for row, entry in ((unused_row, unused), (used_row, party)):
        assert f'href="{BILLING}/{entry.id}/edit"' in row and f'href="{BILLING}/{entry.id}/delete"' in row


def test_empty_billing_list_says_so(admin):
    assert "Noch kein Rechnungsempfänger." in page(admin, BILLING)


def test_unused_billing_party_can_be_deleted(admin, repo, school, party):
    repo.set_billing_party(school.id, None)
    other = repo.create_billing_party(BillingContent(name="Förderverein", street="Musterplatz 3"))
    text = page(admin, f"{BILLING}/{party.id}/delete")
    assert "Schulträger Musterstadt" in text and "Endgültig löschen" in text
    assert repo.get_billing_party(party.id) == party
    r = post(admin, f"{BILLING}/{party.id}/delete")
    assert saved_at(r) == BILLING
    assert "Der Rechnungsempfänger wurde gelöscht." in page(admin, r.headers["location"])
    assert repo.list_billing_parties() == [other]
    assert repo.get_school(school.id) is not None


@pytest.mark.parametrize("archived", [False, True])
def test_used_billing_party_cannot_be_deleted(admin, repo, school, party, archived):
    repo.set_archived(school.id, archived)
    path = f"{BILLING}/{party.id}/delete"
    text = page(admin, path)
    assert f'<a href="{LIST}/{school.id}">Musterschule</a>' in text and "Endgültig löschen" not in text
    before = rows(admin)
    r = post(admin, path)
    assert r.status_code == 409 and r.headers["cache-control"] == "no-store"
    assert f"{LIST}/{school.id}" in r.text and "Endgültig löschen" not in html.unescape(r.text)
    assert rows(admin) == before


def test_billing_party_assigned_after_the_confirmation_page_stays(admin, repo, school, party):
    repo.set_billing_party(school.id, None)
    path = f"{BILLING}/{party.id}/delete"
    assert "Endgültig löschen" in page(admin, path)
    repo.set_billing_party(school.id, party.id)
    r = post(admin, path)
    assert r.status_code == 409 and 'role="alert"' in r.text and "nicht gelöscht" in html.unescape(r.text)
    assert repo.get_billing_party(party.id) == party


def test_left_over_billing_party_is_deletable_without_factor(admin_without_factor, repo, school, party):
    client = admin_without_factor
    repo.delete_school(school.id)
    assert f'href="{BILLING}"' in page(client, LIST)
    text = page(client, BILLING)
    assert "Schulträger Musterstadt" in text and f"{BILLING}/{party.id}/delete" in text
    # Ändern bleibt bei der allgemeinen Regel, darum auch kein Link dorthin
    assert f"{BILLING}/{party.id}/edit" not in text
    assert client.get(f"{BILLING}/{party.id}/edit").headers["location"] == SETTINGS
    assert "Endgültig löschen" in page(client, f"{BILLING}/{party.id}/delete")
    r = post(client, f"{BILLING}/{party.id}/delete")
    assert saved_at(r) == LIST  # die leere Liste wäre ohne Faktor nicht mehr erreichbar
    text = page(client, r.headers["location"])
    assert "Der Rechnungsempfänger wurde gelöscht." in text and f'href="{BILLING}"' not in text
    assert rows(client) == []


def test_damaged_billing_party_can_be_deleted(admin, repo, school, party):
    repo.set_billing_party(school.id, None)
    damage(admin, "billing_parties", party.id)
    assert UNREADABLE in page(admin, BILLING) and UNREADABLE in page(admin, f"{BILLING}/{party.id}/delete")
    saved_at(post(admin, f"{BILLING}/{party.id}/delete"))
    assert repo.list_billing_parties() == []


def test_billing_party_is_not_kept_when_the_school_vanishes(admin, repo, school, monkeypatch):
    original = SchoolRepository.get_school

    def deleted_right_after(self, school_id):
        found = original(self, school_id)
        self.delete_school(school_id)
        return found

    monkeypatch.setattr(SchoolRepository, "get_school", deleted_right_after)
    r = post(admin, f"{LIST}/{school.id}/billing", action="create", name="Neu", **ADDRESS)
    assert r.status_code == 404
    assert rows(admin) == []


def test_assigning_a_vanished_billing_party_is_404(admin, repo, school, party, monkeypatch):
    repo.set_billing_party(school.id, None)
    original = SchoolRepository.get_billing_party

    def deleted_right_after(self, party_id):
        found = original(self, party_id)
        self.delete_billing_party(party_id)
        return found

    monkeypatch.setattr(SchoolRepository, "get_billing_party", deleted_right_after)
    r = post(admin, f"{LIST}/{school.id}/billing", action="assign", party_id=str(party.id))
    assert r.status_code == 404
    assert repo.get_school(school.id).billing_party_id is None


# --- Vertrag, Sperre, Archiv, Löschen ---


def test_agreement_can_be_set_and_cleared(admin, repo, school):
    detail = f"{LIST}/{school.id}"
    assert saved_at(post(admin, f"{detail}/agreement", agreement_on="2027-01-01")) == detail
    assert repo.get_school(school.id).agreement_on == date(2027, 1, 1)
    assert value_of(page(admin, f"{detail}/agreement"), "agreement_on") == "2027-01-01"
    assert "01.01.2027" in page(admin, detail)
    r = post(admin, f"{detail}/agreement", agreement_on="2027-01-02")
    assert r.status_code == 422 and 'id="agreement_on-error"' in r.text and 'value="2027-01-02"' in r.text
    assert repo.get_school(school.id).agreement_on == date(2027, 1, 1)
    saved_at(post(admin, f"{detail}/agreement", agreement_on=""))
    assert repo.get_school(school.id).agreement_on is None


def test_agreement_today_follows_berlin(client, repo, school, clock):
    clock.now = datetime(2027, 1, 1, 23, 30, tzinfo=UTC)
    log_in(client)
    saved_at(post(client, f"{LIST}/{school.id}/agreement", agreement_on="2027-01-02"))
    assert parse_agreement({"agreement_on": "2019-01-01"}, date(2027, 1, 1))[1]


def test_block_shows_state_and_can_be_undone(admin, repo, school):
    repo.set_license(school.id, TERM)
    detail = f"{LIST}/{school.id}"
    consequence = (
        "Alle Lehrkräfte dieser Schule verlieren die bezahlten Funktionen, "
        "sobald die Schul-App ausgeliefert ist."
    )
    for path in (detail, f"{detail}/block"):
        assert consequence in " ".join(page(admin, path).split())
    assert repo.get_school(school.id).blocked_at is None  # die Bestätigungsseite sperrt nicht
    assert saved_at(post(admin, f"{detail}/block")) == detail
    for path in (LIST, detail):
        assert "gesperrt" in page(admin, path) and "gültig bis" not in page(admin, path)
    assert f'action="{detail}/unblock"' in page(admin, detail)
    undo = '<button type="submit" class="link-button">Rückgängig</button>'
    assert undo in page(admin, f"{detail}?saved=block") and undo not in page(admin, f"{detail}?saved=school")
    saved_at(post(admin, f"{detail}/unblock"))
    for path in (LIST, detail):
        assert "gültig bis 31.07.2027" in page(admin, path) and "gesperrt" not in page(admin, path)


def test_archive_and_restore(admin, repo, school):
    detail = f"{LIST}/{school.id}"
    repo.set_blocked(school.id, True)
    saved_at(post(admin, f"{detail}/archive"))
    assert "Musterschule" not in page(admin, LIST) and "Keine aktive Schule." in page(admin, LIST)
    assert "Musterschule" in page(admin, f"{LIST}?archived=1")
    text = page(admin, detail)
    assert "Diese Schule ist archiviert." in text and "Wiederherstellen" in text
    saved_at(post(admin, f"{detail}/restore"))
    assert repo.get_school(school.id).archived_at is None
    assert repo.get_school(school.id).blocked_at is not None
    assert "Diese Schule ist archiviert." not in page(admin, detail)
    assert "Keine archivierte Schule." in page(admin, f"{LIST}?archived=1")


def test_delete_needs_confirmation(admin, repo, school, party):
    detail = f"{LIST}/{school.id}"
    text = page(admin, f"{detail}/delete")
    assert "Musterschule" in text and "Endgültig löschen" in text
    assert repo.get_school(school.id) is not None
    assert saved_at(post(admin, f"{detail}/delete")) == LIST
    assert repo.get_school(school.id) is None
    assert repo.get_billing_party(party.id) == party
    assert admin.get(detail).status_code == 404


# --- Beschädigte Datensätze ---


def test_damaged_school_never_saves_the_placeholder(admin, repo, school):
    detail = f"{LIST}/{school.id}"
    damage(admin, "schools", school.id)
    assert UNREADABLE in page(admin, LIST) and UNREADABLE in page(admin, detail)
    text = page(admin, f"{detail}/edit")
    assert value_of(text, "name") == "" and "ersetzt" in text
    before = rows(admin)
    r = post(admin, f"{detail}/edit", name="")
    assert r.status_code == 422 and "ersetzt" in r.text and rows(admin) == before
    # Alles neben dem Inhalt geht weiter
    saved_at(post(admin, f"{detail}/license", seats="5", starts_on="2027-01-01", ends_on="2027-07-31"))
    for action in ("block", "unblock", "archive", "restore"):
        saved_at(post(admin, f"{detail}/{action}"))
    assert repo.get_school(school.id).damaged
    saved_at(post(admin, f"{detail}/edit", name="Musterschule"))
    assert repo.get_school(school.id).content == SchoolContent("Musterschule")
    damage(admin, "schools", school.id)
    assert saved_at(post(admin, f"{detail}/delete", confirm="on")) == LIST


def test_damaged_billing_party_never_saves_the_placeholder(admin, repo, school, party):
    damage(admin, "billing_parties", party.id)
    assert UNREADABLE in page(admin, f"{LIST}/{school.id}")
    edit = f"/admin/billing/{party.id}/edit"
    text = page(admin, edit)
    assert value_of(text, "name") == "" and "ersetzt" in text
    assert post(admin, edit, name=UNREADABLE, **ADDRESS).status_code == 422
    saved_at(post(admin, edit, name="Schulträger Musterstadt", **ADDRESS))
    assert repo.get_billing_party(party.id).content.street == "Musterweg 1"


# --- Datenschutz und Abnahme ---


def test_school_names_never_reach_the_log(admin, caplog):
    caplog.set_level(logging.DEBUG)
    secret = {"name": "Geheimschule", "city": "Geheimstadt", "note": "Geheimnotiz"}
    r = post(admin, f"{LIST}/new", **secret)
    detail = saved_at(r)
    locations = [r.headers["location"]]
    post(admin, f"{LIST}/new", **{**secret, "contact_email": "falsch"})
    for path, data in (
        ("edit", secret),
        ("billing", {"action": "create", "name": "Geheimträger", **ADDRESS, "street": "Geheimweg 1"}),
        ("delete", {}),
    ):
        admin.get(f"{detail}/{path}")
        locations.append(post(admin, f"{detail}/{path}", **data).headers["location"])
    assert "/admin/schools" in caplog.text  # Gegenprobe: es wurde mitgeschrieben
    assert "geheim" not in caplog.text.lower()
    assert "geheim" not in " ".join(locations).lower()


def test_deleting_a_billing_party_leaves_no_name_in_log_or_url(admin, repo, caplog):
    caplog.set_level(logging.DEBUG)
    party = repo.create_billing_party(BillingContent(name="Geheimträger", street="Geheimweg 1"))
    admin.get(BILLING)
    admin.get(f"{BILLING}/{party.id}/delete")
    r = post(admin, f"{BILLING}/{party.id}/delete")
    assert saved_at(r) == LIST
    assert BILLING in caplog.text  # Gegenprobe: es wurde mitgeschrieben
    assert "geheim" not in (caplog.text + r.headers["location"]).lower()


def test_ak_195(admin, repo, settings):
    first = saved_at(post(admin, f"{LIST}/new", name="Musterschule"))
    second = saved_at(post(admin, f"{LIST}/new", name="Musterschule Zwei"))
    saved_at(post(admin, f"{first}/billing", action="create", name="Schulträger Musterstadt", **ADDRESS))
    (party,) = repo.list_billing_parties()
    saved_at(post(admin, f"{second}/billing", action="assign", party_id=str(party.id)))
    form = page(admin, f"{first}/license")
    term = {field: value_of(form, field) for field in ("starts_on", "ends_on")}
    saved_at(post(admin, f"{first}/license", seats="40", **term))
    assert "gültig bis 31.07.2027" in page(admin, first)
    saved_at(
        post(
            admin,
            f"/admin/billing/{party.id}/edit",
            name="Schulträger Musterstadt",
            **{**ADDRESS, "street": "Neuer Platz 5"},
        )
    )
    for detail in (first, second):
        assert "Neuer Platz 5" in page(admin, detail)
    saved_at(post(admin, f"{first}/block"))
    assert "gesperrt" in page(admin, first)
    saved_at(post(admin, f"{first}/unblock"))
    assert "gültig bis 31.07.2027" in page(admin, first)
    stored = b"".join(p.read_bytes() for p in settings.data_dir.glob(f"{DATABASE_NAME}*"))
    for plain in ("Musterschule", "Schulträger", "Musterweg", "Neuer Platz"):
        assert plain.encode() not in stored


def test_deleted_data_leaves_no_trace_on_disk(admin, repo, settings):
    created = repo.create_school(SchoolContent(name="Musterschule West"))
    party = repo.create_billing_party(BillingContent(name="Schulträger West", street="Musterweg 2"))
    db = admin.app.state.connection
    sealed = [
        db.execute("SELECT content FROM schools WHERE id = ?", (str(created.id),)).fetchone()[0],
        db.execute("SELECT content FROM billing_parties WHERE id = ?", (str(party.id),)).fetchone()[0],
    ]

    def on_disk() -> bytes:
        return b"".join(path.read_bytes() for path in settings.data_dir.glob("frontstage.sqlite3*"))

    assert all(value.encode() in on_disk() for value in sealed)
    saved_at(post(admin, f"{LIST}/{created.id}/delete"))
    saved_at(post(admin, f"{BILLING}/{party.id}/delete"))
    assert not any(value.encode() in on_disk() for value in sealed)


def test_list_filters_by_state_and_text(admin, repo, clock):
    for number in range(9):
        repo.create_school(SchoolContent(name=f"Schule {number}", city="Musterstadt"))
    assert 'name="state"' not in page(admin, LIST)  # kurze Liste ohne Filter
    blocked = repo.create_school(SchoolContent(name="Schule Gesperrt", city="Beispielheim"))
    repo.set_blocked(blocked.id, True)
    text = page(admin, LIST)
    assert 'name="state"' in text and "10 Schulen" in text
    for query in ("state=blocked", "q=beispielHEIM", "q=gesperrt&state=blocked"):
        text = page(admin, f"{LIST}?{query}")
        assert "1 Schule ·" in text and "Schule Gesperrt" in text and "Schule 3" not in text
    text = page(admin, f"{LIST}?state=active")
    assert "Keine Schule für diese Filter." in text and "Filter zurücksetzen" in text
    assert "Schule 3" in page(admin, f"{LIST}?state=bogus")


def test_deleting_a_licensed_school_needs_the_tick(admin, repo, school):
    today = date.today()
    repo.set_license(school.id, SchoolLicense(40, today - timedelta(days=400), today + timedelta(days=400)))
    path = f"{LIST}/{school.id}/delete"
    text = page(admin, path)
    assert "40 Codes" in text and "Stattdessen archivieren" in text and 'name="confirm"' in text
    assert post(admin, path).status_code == 422
    assert repo.get_school(school.id) is not None
    assert post(admin, path, confirm="on").status_code == 303
    assert repo.get_school(school.id) is None


def test_errors_are_pages_with_a_way_back(admin, client, school):
    for path, target in (
        (f"{LIST}/00000000-0000-4000-8000-000000000000", LIST),
        (f"{BILLING}/kaputt/edit", BILLING),
        ("/admin/gibt-es-nicht", "/admin/"),
    ):
        r = admin.get(path)
        assert r.status_code == 404 and r.headers["content-type"].startswith("text/html"), path
        assert "Nicht gefunden" in r.text and f'class="button primary" href="{target}"' in r.text
        assert "Not Found" not in r.text
    r = admin.post(f"{LIST}/{school.id}/edit", data={"name": "Neu"})
    assert r.status_code == 403 and "wurde nicht gespeichert" in r.text
    assert admin.get("/admin/static/fehlt.css").headers["content-type"].startswith("application/json")
    assert admin.get("/api/fehlt").status_code == 404


def test_expired_session_says_that_the_input_is_lost(admin, school, clock):
    token = re.search(r'name="csrf_token" value="([^"]+)"', admin.get(f"{LIST}/{school.id}/edit").text).group(
        1
    )
    clock.now += timedelta(hours=9)
    r = admin.post(f"{LIST}/{school.id}/edit", data={"name": "Neu", "csrf_token": token})
    assert r.status_code == 303
    assert r.headers["location"] == f"/admin/login?next=%2Fadmin%2Fschools%2F{school.id}&lost=1"
    assert "Deine letzte Eingabe wurde nicht gespeichert" in admin.get(r.headers["location"]).text
