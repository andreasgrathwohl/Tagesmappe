"""Schulanfragen in der Verwaltung: ansehen, annehmen, ablehnen, Löschfrist und Schalter (FR-18.9)."""

import html
import re
from contextlib import closing
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from test_admin_feedback import post
from test_admin_overview import enable_factor, log_in
from test_school_requests import BILLING, CONTENT, FORM, KEY

from frontstage_service.admin.templating import mail_link
from frontstage_service.db import open_connection
from frontstage_service.invoices.models import LineItem, OrderContent
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.main import create_app
from frontstage_service.school_requests.models import MAX_OPEN_REQUESTS, accepted_school_id
from frontstage_service.school_requests.repository import SchoolRequestRepository
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository

REQUESTS = "/admin/requests"
SCHOOLS = "/admin/schools"
SETTINGS = "/admin/settings"
SWITCH = "/admin/settings/requests"
SECTION = "/admin/settings#h-requests"
PREVIEW = f"{SWITCH}/privacy"
FIRST_SCHOOL = "Mit der ersten Schule erscheint"
TODAY = date(2027, 1, 1)
NAME = CONTENT.school_name
GET_PATHS = [
    "/admin/requests",
    "/admin/requests/{request_id}",
    "/admin/requests/{request_id}/accept",
    "/admin/requests/{request_id}/reject",
]
POST_PATHS = [
    "/admin/requests/{request_id}/accept",
    "/admin/requests/{request_id}/reject",
    "/admin/requests/{request_id}/contact",
]
SWITCH_POSTS = ["/admin/settings/requests/open", "/admin/settings/requests/close"]


@pytest.fixture
def settings(settings):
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
def requests(client, clock) -> SchoolRequestRepository:
    return SchoolRequestRepository(client.app.state.connection, clock, client.app.state.cipher)


@pytest.fixture
def schools(client, clock) -> SchoolRepository:
    return SchoolRepository(client.app.state.connection, clock, client.app.state.cipher)


@pytest.fixture
def invoices(client, clock) -> InvoiceRepository:
    return InvoiceRepository(client.app.state.connection, clock, client.app.state.cipher)


def add(requests, **changes) -> UUID:
    request_id = uuid4()
    assert requests.add(request_id, replace(CONTENT, **changes))
    return request_id


def order_content(**changes) -> OrderContent:
    content = OrderContent(
        (LineItem("Jahreslizenz", Decimal(40), Decimal("5")),), Decimal(0), 40, TODAY, date(2027, 7, 31), ""
    )
    return replace(content, **changes)


def raw(client, path: str, status: int = 200) -> str:
    r = client.get(path)
    assert r.status_code == status, r.headers.get("location")
    assert r.headers["cache-control"] == "no-store"
    return r.text


def page(client, path: str, status: int = 200) -> str:
    return " ".join(html.unescape(raw(client, path, status)).split())


def leads_to(response, location: str) -> None:
    assert response.status_code == 303, response.text
    assert response.headers["location"] == location


def travel(client, clock, day: date) -> None:
    """An diesem Tag neu angemeldet: Eine Sitzung gilt nur wenige Stunden."""
    clock.now = datetime(day.year, day.month, day.day, 9, tzinfo=UTC)
    client.app.state.connection.execute("DELETE FROM second_factor")
    log_in(client)
    enable_factor(client.app, clock)


def snapshot(client) -> list[tuple]:
    db = client.app.state.connection
    tables = ("school_requests", "school_request_settings", "schools", "billing_parties", "orders")
    return [tuple(row) for table in tables for row in db.execute(f"SELECT * FROM {table} ORDER BY id")]  # noqa: S608


def damage(client, request_id: UUID) -> None:
    client.app.state.connection.execute(
        "UPDATE school_requests SET content = 'fsv1:AAAA' WHERE id = ?", (str(request_id),)
    )


# --- Der ganze Weg ---


def test_from_the_form_to_an_order_with_40_codes(admin, requests, schools):
    r = post(admin, f"{SWITCH}/open", confirm="on")
    leads_to(r, "/admin/settings?saved=requests_on")
    form = admin.get("/schule/anfrage/").text
    request_id = re.search(r'name="request_id" value="([^"]+)"', form).group(1)
    r = admin.post("/schule/anfrage/", data={"request_id": request_id, **FORM})
    leads_to(r, "/schule/anfrage/gesendet/")

    overview = page(admin, "/admin/")
    assert f'<a href="{REQUESTS}">1 Anfrage von Schulen</a> <span>Noch nicht bearbeitet.</span>' in overview
    assert f'href="{REQUESTS}/{request_id}"' in page(admin, REQUESTS)
    detail = page(admin, f"{REQUESTS}/{request_id}")
    assert NAME in detail and f'href="{REQUESTS}/{request_id}/accept">Schule anlegen' in detail
    confirm = page(admin, f"{REQUESTS}/{request_id}/accept")
    assert "<dt>Lehrkräfte</dt>" in detail
    assert ">Lehrkräfte</th>" in page(admin, REQUESTS)
    consent = "<dt>Rechnung per E-Mail</dt><dd>In Ordnung</dd>"
    assert consent in detail and consent in confirm
    for text in (
        NAME,
        "Max Mustermann",
        "Schulträger Musterstadt",
        "Angefragt: 40 Codes",
        "kontakt@example.com",
    ):
        assert text in confirm
    assert "gibt es schon" not in confirm

    r = post(admin, f"{REQUESTS}/{request_id}/accept")
    school = f"{SCHOOLS}/{accepted_school_id(UUID(request_id))}"
    leads_to(r, f"{school}?saved=accepted")
    assert requests.count() == 0
    text = page(admin, f"{school}?saved=accepted")
    new_order = f"{school}/orders/new?seats=40"
    assert f'Angelegt. Nächster Schritt: <a href="{new_order}">Rechnung erstellen</a>' in text
    form = raw(admin, new_order)
    assert re.search(r'<input id="seats"[^>]* value="40"', form)
    fields = dict(
        re.findall(r'<input (?:type="hidden" )?(?:id="\w+" )?name="(\w+)"[^>]* value="([^"]*)"', form)
    )
    assert fields["seats"] == "40"
    r = post(admin, f"{school}/orders/new", **{k: v for k, v in fields.items() if k != "csrf_token"})
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/orders/")
    assert "40 Codes" in page(admin, school)


@pytest.mark.parametrize("seats", ["", "abc", "-1", "99999", "4 0", '"><b>', "٤٠"])
def test_unusable_seats_in_the_address_are_ignored(admin, schools, seats):
    school = schools.create_school(SchoolContent("Musterschule"))
    text = admin.get(f"{SCHOOLS}/{school.id}/orders/new", params={"seats": seats}).text
    assert re.search(r'<input id="seats"[^>]* value=""', text)


def test_without_address_the_next_step_is_the_billing_party(admin, requests, schools):
    only_tick = add(requests, billing=BillingContent(name="", accepts_electronic=True))
    detail = page(admin, f"{REQUESTS}/{only_tick}")
    assert "noch keinen Empfänger genannt. Rechnung per E-Mail ist in Ordnung." in detail
    assert "Wird nicht angelegt" in page(admin, f"{REQUESTS}/{only_tick}/accept")
    location = post(admin, f"{REQUESTS}/{only_tick}/accept").headers["location"]
    school = location.split("?")[0]
    assert f'Nächster Schritt: <a href="{school}/billing">Rechnungsempfänger festlegen</a>' in page(
        admin, location
    )
    assert schools.list_billing_parties() == []
    without = add(requests, billing=None)
    assert "noch keinen Empfänger genannt.</p>" in page(admin, f"{REQUESTS}/{without}")


def test_seats_come_only_from_requests(admin, schools, requests):
    by_hand = schools.create_school(SchoolContent("Musterschule", note="Angefragt: 40 Codes"))
    schools.create_assigned_billing_party(by_hand.id, BILLING)
    assert "?seats=" not in page(admin, f"{SCHOOLS}/{by_hand.id}")
    changed = schools.get_school(requests.accept(add(requests)))
    schools.update_school(changed.id, replace(changed.content, note="Von Hand geändert"))
    assert "?seats=" not in page(admin, f"{SCHOOLS}/{changed.id}")


# --- Annehmen und Ablehnen ---


def test_second_click_leads_to_the_created_school(admin, requests, schools):
    request_id = add(requests)
    first, second = (post(admin, f"{REQUESTS}/{request_id}/accept") for _ in range(2))
    assert first.status_code == 303
    leads_to(second, first.headers["location"])
    already = first.headers["location"].replace("saved=accepted", "saved=already_accepted")
    assert len(schools.list_schools()) == len(schools.list_billing_parties()) == 1
    # Auch eine noch offene Seite der Anfrage führt dorthin, statt sie als abgelehnt zu melden
    for path in GET_PATHS[1:]:
        leads_to(admin.get(path.format(request_id=request_id)), already)
    leads_to(post(admin, f"{REQUESTS}/{request_id}/reject"), already)
    leads_to(post(admin, f"{REQUESTS}/{request_id}/contact"), already)
    text = page(admin, already)
    assert "Diese Anfrage ist schon angenommen. Das ist die Schule daraus." in text
    assert "Angelegt." not in text and "Nächster Schritt" not in text
    schools.delete_school(schools.list_schools()[0].id)
    assert "Diese Anfrage gibt es nicht mehr" in html.unescape(
        post(admin, f"{REQUESTS}/{request_id}/accept").text
    )


@pytest.mark.parametrize("step", ["accept", "reject"])
def test_click_in_between(admin, requests, schools, monkeypatch, step):
    """Zwischen Lesen und Schreiben war der andere Klick schneller."""
    request_id = add(requests)
    name = {"accept": "accept", "reject": "delete"}[step]
    accept, original = SchoolRequestRepository.accept, getattr(SchoolRequestRepository, name)

    def late(self, key):
        accept(self, key)
        return original(self, key)

    monkeypatch.setattr(SchoolRequestRepository, name, late)
    r = post(admin, f"{REQUESTS}/{request_id}/{step}")
    saved = {"accept": "accepted", "reject": "already_accepted"}[step]
    leads_to(r, f"{SCHOOLS}/{accepted_school_id(request_id)}?saved={saved}")
    assert len(schools.list_schools()) == 1


def test_reject_needs_confirmation_and_deletes(admin, requests, schools):
    request_id = add(requests)
    text = page(admin, f"{REQUESTS}/{request_id}/reject")
    assert NAME in text and "endgültig gelöscht" in text
    assert requests.count() == 1
    leads_to(post(admin, f"{REQUESTS}/{request_id}/reject"), f"{REQUESTS}?rejected=1")
    assert requests.count() == 0 and schools.list_schools() == []
    assert "Die Anfrage ist abgelehnt und gelöscht." in page(admin, f"{REQUESTS}?rejected=1")
    again = post(admin, f"{REQUESTS}/{request_id}/reject")
    assert again.status_code == 404
    assert "schon abgelehnt" in again.text and f'href="{REQUESTS}"' in again.text


def test_damaged_request_can_only_be_rejected(admin, requests, schools):
    request_id = add(requests)
    damage(admin, request_id)
    assert "nicht lesbar" in page(admin, REQUESTS)
    text = page(admin, f"{REQUESTS}/{request_id}")
    assert "beschädigt" in text and "Ablehnen …" in text
    assert "/accept" not in text and "Heute Kontakt gehabt" not in text
    here = f"{REQUESTS}/{request_id}"
    leads_to(admin.get(f"{here}/accept"), here)
    leads_to(post(admin, f"{here}/accept"), here)
    leads_to(post(admin, f"{here}/contact"), here)
    assert requests.count() == 1 and schools.list_schools() == []
    assert page(admin, f"{here}/reject")
    leads_to(post(admin, f"{here}/reject"), f"{REQUESTS}?rejected=1")
    assert requests.count() == 0


def test_same_names_are_named_with_links(admin, requests, schools):
    first = add(requests)
    second = add(requests, school_name=f"  {NAME.upper()} ")
    unrelated = add(requests, school_name="Musterschule Nord")
    assert page(admin, REQUESTS).count("Name mehrfach") == 2
    assert f'href="{REQUESTS}/{second}"' in page(admin, f"{REQUESTS}/{first}")
    assert "diesem Namen" not in page(admin, f"{REQUESTS}/{unrelated}")
    school = schools.create_school(SchoolContent(NAME.lower(), city="Musterdorf"))
    schools.set_archived(school.id, True)
    party = schools.create_billing_party(replace(BILLING, name=" Schulträger  MUSTERSTADT"))
    text = page(admin, f"{REQUESTS}/{first}/accept")
    for target in (f"{SCHOOLS}/{school.id}", f"/admin/billing/{party.id}/edit", f"{REQUESTS}/{second}"):
        assert f'href="{target}"' in text
    assert "(archiviert)" in text
    assert "gibt es" not in page(admin, f"{REQUESTS}/{unrelated}/accept").split("Rechnungsempfänger")[0]


def test_contact_moves_the_deadline(admin, requests, clock):
    request_id = add(requests)
    travel(admin, clock, date(2027, 2, 10))
    leads_to(post(admin, f"{REQUESTS}/{request_id}/contact"), f"{REQUESTS}/{request_id}?saved=contact")
    assert requests.get(request_id).last_contact_on == date(2027, 2, 10)
    assert "10.08.2027" in page(admin, f"{REQUESTS}/{request_id}?saved=contact")


def test_list_is_oldest_first_and_names_the_end(admin, requests, clock):
    add(requests, school_name="Zweig-Schule")
    travel(admin, clock, date(2027, 6, 1))  # 30 Tage vor dem 1. Juli
    add(requests, school_name="Ahorn-Schule")
    text = page(admin, REQUESTS)
    assert text.index("Zweig-Schule") < text.index("Ahorn-Schule")
    assert text.count("gespeichert bis 01.07.2027") == 1 and text.count(">offen<") == 1


# --- Fremde Eingaben ---


def test_foreign_text_is_escaped_everywhere(admin, requests, schools):
    evil = "<script>alert(1)</script>\"'><img src=x>"
    billing = replace(BILLING, name=evil, street=evil)
    request_id = add(requests, school_name=evil, city=evil, contact_name=evil, message=evil, billing=billing)
    add(requests, school_name=evil)
    paths = [path.format(request_id=request_id) for path in GET_PATHS]
    for path in paths:
        text = raw(admin, path)
        assert "<script>alert" not in text and "<img src=x" not in text
    location = post(admin, paths[2]).headers["location"]
    assert "script" not in location and "alert" not in location
    for path in (location, f"{location.split('?')[0]}/delete", SCHOOLS, "/admin/"):
        text = raw(admin, path)
        assert "<script>alert" not in text and "<img src=x" not in text


def test_mail_address_cannot_add_subject_or_recipients(admin, requests):
    address = "a?subject=x&cc=b%40c+'@example.com"
    assert mail_link(address) == "mailto:a%3Fsubject%3Dx%26cc%3Db%2540c%2B%27@example.com"
    for refused in ("", "kein", "a@example.com,b@example.com", "a@example.com\nBcc: b", "a@b@example.com"):
        assert mail_link(refused) == ""
    request_id = add(requests, contact_email=address)
    assert f'href="{mail_link(address)}"' in raw(admin, f"{REQUESTS}/{request_id}")
    plain = add(requests, contact_email="kaputt")
    assert "mailto:" not in raw(admin, f"{REQUESTS}/{plain}")


# --- Zugang ---


def test_path_lists_are_complete(client):
    paths = client.app.openapi()["paths"]
    found = {path: methods for path, methods in paths.items() if path.startswith(REQUESTS)}
    assert {path for path, methods in found.items() if "get" in methods} == set(GET_PATHS)
    assert {path for path, methods in found.items() if "post" in methods} == set(POST_PATHS)
    assert {path for path in paths if path.startswith(SWITCH)} == {*SWITCH_POSTS, f"{SWITCH}/privacy"}


@pytest.mark.parametrize("path", [*GET_PATHS, SETTINGS, f"{SWITCH}/privacy"])
def test_pages_need_session_and_change_nothing(client, clock, requests, path):
    target = path.format(request_id=add(requests))
    r = client.get(target)
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    log_in(client)
    enable_factor(client.app, clock)
    before = snapshot(client)
    raw(client, target)
    assert snapshot(client) == before


@pytest.mark.parametrize("path", [*POST_PATHS, *SWITCH_POSTS])
def test_posts_need_session_and_csrf(client, clock, requests, path):
    target = path.format(request_id=add(requests))
    requests.set_open(path.endswith("close"))
    before = snapshot(client)
    assert client.post(target, data={"confirm": "on"}).status_code == 403
    token = re.search(r'name="csrf_token" value="([^"]+)"', client.get("/admin/login").text).group(1)
    r = client.post(target, data={"csrf_token": token, "confirm": "on"})
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    log_in(client)
    enable_factor(client.app, clock)
    for data in ({"confirm": "on"}, {"confirm": "on", "csrf_token": "falsch"}):
        assert client.post(target, data=data).status_code == 403
    assert snapshot(client) == before


def test_without_second_factor(admin_without_factor, requests, schools):
    client = admin_without_factor
    leads_to(client.get(REQUESTS), SETTINGS)
    # Vorhandenes bleibt sichtbar und löschbar, angelegt wird nichts
    request_id = add(requests)
    here = f"{REQUESTS}/{request_id}"
    text = page(client, here)
    assert "Schule anlegen</a>" not in text and "zweite Faktor" in text
    leads_to(client.get(f"{here}/accept"), SETTINGS)
    leads_to(post(client, f"{here}/accept"), SETTINGS)
    assert schools.list_schools() == []
    leads_to(post(client, f"{here}/reject"), f"{REQUESTS}?rejected=1")
    assert "Die Anfrage ist abgelehnt und gelöscht." in page(client, f"{REQUESTS}?rejected=1")
    leads_to(client.get(REQUESTS), SETTINGS)
    requests.set_open(True)
    assert f'href="{REQUESTS}"' in page(client, SCHOOLS)
    assert "Keine Anfrage." in page(client, REQUESTS)


def test_without_data_key(settings, clock):
    app = create_app(replace(settings, data_key=None), clock=clock)
    with TestClient(app, base_url="https://testserver", follow_redirects=False) as client:
        log_in(client)
        leads_to(client.get(REQUESTS), SCHOOLS)
        leads_to(client.get(f"{REQUESTS}/{uuid4()}"), SCHOOLS)
        section = page(client, SETTINGS).split('id="h-requests"')[1]
        assert "DATA_KEY" in section and f"{SWITCH}/open" not in section
        # Lesen lässt sich der Text schon, bevor etwas eingerichtet ist
        assert f'href="{PREVIEW}"' in section
        assert "Bestellt deine Schule bei uns" in page(client, PREVIEW)
        for path in SWITCH_POSTS:
            leads_to(post(client, path, confirm="on"), SECTION)


@pytest.mark.parametrize("unknown", ["00000000-0000-4000-8000-000000000000", "keine-kennung"])
def test_unknown_request_is_404(admin, unknown):
    for path in GET_PATHS[1:]:
        assert admin.get(path.format(request_id=unknown)).status_code == 404
    for path in POST_PATHS:
        r = post(admin, path.format(request_id=unknown))
        assert r.status_code == 404 and "Zu den Anfragen" in r.text


# --- Übersicht und Zähler ---


def test_counter_and_links(admin, requests):
    assert "badge" not in page(admin, "/admin/") and REQUESTS not in page(admin, SCHOOLS)
    add(requests)
    assert '<span class="badge">1<span class="visually-hidden"> Anfrage</span></span>' in page(
        admin, "/admin/"
    )
    add(requests, school_name="Musterschule Nord")
    text = page(admin, SCHOOLS)
    assert '<span class="badge">2<span class="visually-hidden"> Anfragen</span></span>' in text
    assert f'<a href="{REQUESTS}">Anfragen (2)</a>' in text


def test_requests_come_first_in_the_overview(admin, requests, schools, invoices):
    add(requests)
    add(requests)
    school = schools.create_school(SchoolContent("Musterschule Nord"))
    invoices.confirm(invoices.create_order(school.id, order_content()).id)
    text = page(admin, "/admin/").split('id="h-todo"')[1]
    assert text.index("2 Anfragen von Schulen") < text.index("1 Auftrag ohne gültige Rechnung")


def test_full_storage_is_reported(admin, requests, monkeypatch):
    add(requests)
    full = "Weitere Schulen werden gerade abgewiesen"
    for count, shown in ((MAX_OPEN_REQUESTS - 1, False), (MAX_OPEN_REQUESTS, True)):
        monkeypatch.setattr(SchoolRequestRepository, "count", lambda _self, count=count: count)
        assert (full in page(admin, "/admin/")) == shown
    monkeypatch.setattr("frontstage_service.admin.routes_school_requests.MAX_OPEN_REQUESTS", 1)
    assert full in page(admin, REQUESTS)


# --- Angenommen, aber ohne Bestellung ---


def accepted(requests, schools, contact: date = TODAY):
    request_id = add(requests)
    requests.touch(request_id, contact)
    return schools.get_school(requests.accept(request_id))


TASK = "Daten löschen oder Kontakt eintragen"


@pytest.mark.parametrize(
    ("today", "label"),
    [
        (date(2027, 5, 31), None),
        (date(2027, 6, 1), "bald löschen"),
        (date(2027, 7, 1), "bald löschen"),
        (date(2027, 7, 2), "überfällig"),
    ],
)
def test_notice_on_the_border_days(admin, requests, schools, clock, today, label):
    # Kontakt am 1. Januar: Die Frist endet am 1. Juli
    school = accepted(requests, schools)
    travel(admin, clock, today)
    overview, detail = page(admin, "/admin/"), page(admin, f"{SCHOOLS}/{school.id}")
    assert (TASK in overview) == ("Heute Kontakt gehabt" in detail) == (label is not None)
    assert overview.count(f'href="{SCHOOLS}/{school.id}"') == 1  # nicht zusätzlich „Noch keine Lizenz“
    if label:
        assert f">{label}</span>" in overview and "01.07.2027" in overview
        assert "Schulträger Musterstadt" in detail.split('id="h-license"')[0]


@pytest.mark.parametrize("archived", [False, True])
def test_contact_with_an_accepted_school_moves_the_notice(admin, requests, schools, clock, archived):
    school = accepted(requests, schools, date(2026, 6, 1))
    schools.set_archived(school.id, archived)
    assert TASK in page(admin, "/admin/")
    leads_to(post(admin, f"{SCHOOLS}/{school.id}/contact"), f"{SCHOOLS}/{school.id}?saved=contact")
    assert schools.get_school(school.id).request_contact_on == TODAY
    assert TASK not in page(admin, "/admin/")
    text = page(admin, f"{SCHOOLS}/{school.id}?saved=contact")
    assert "Gespeichert: heute Kontakt gehabt." in text and "Heute Kontakt gehabt" not in text


@pytest.mark.parametrize(
    ("step", "shown"),
    [("draft", True), ("declined", True), ("confirmed", False), ("license", False), ("by_hand", False)],
)
def test_only_a_real_order_ends_the_notice(admin, requests, schools, invoices, step, shown):
    school = accepted(requests, schools, date(2026, 6, 1))
    if step == "license":
        schools.set_license(school.id, SchoolLicense(40, TODAY, date(2027, 7, 31)))
    elif step == "by_hand":
        schools.delete_school(school.id)
        school = schools.create_school(SchoolContent("Musterschule"))
    else:
        order = invoices.create_order(school.id, order_content())
        if step == "confirmed":
            invoices.confirm(order.id)
        elif step == "declined":
            invoices.decline(order.id)
    assert (TASK in page(admin, "/admin/")) == shown
    before = schools.get_school(school.id).request_contact_on
    post(admin, f"{SCHOOLS}/{school.id}/contact")
    assert (schools.get_school(school.id).request_contact_on != before) == shown


def test_an_issued_document_counts_as_order(admin, requests, schools, settings):
    school = accepted(requests, schools, date(2026, 6, 1))
    with closing(open_connection(settings.data_dir)) as db:
        order_id = str(uuid4())
        db.execute(
            "INSERT INTO orders (id, school_id, status, content, created_at, updated_at)"
            " VALUES (?, ?, 'declined', 'x', '2026-06-01T00:00:00Z', '2026-06-01T00:00:00Z')",
            (order_id, str(school.id)),
        )
        assert school.id in requests.unordered_schools()
        db.execute(
            "INSERT INTO invoices VALUES (?, 'RE-1', 'invoice', ?, ?, NULL, '2026-06-01', NULL, 'standard',"
            " 0, 0, 0, 'x', x'', x'', '', '', '2099-01-01', '')",
            (str(uuid4()), order_id, str(school.id)),
        )
    assert requests.unordered_schools() == {}


# --- Löschen samt Empfänger ---


def test_deleting_offers_the_billing_party(admin, requests, schools):
    school = accepted(requests, schools)
    text = page(admin, f"{SCHOOLS}/{school.id}/delete")
    assert f'name="delete_party" type="checkbox" value="{school.billing_party_id}" checked' in text
    assert "Auch den Rechnungsempfänger Schulträger Musterstadt löschen" in text
    r = post(admin, f"{SCHOOLS}/{school.id}/delete", delete_party=str(school.billing_party_id))
    leads_to(r, f"{SCHOOLS}?deleted=with_party")
    assert schools.list_schools() == [] and schools.list_billing_parties() == []
    assert requests.has_data() is False
    assert "ihr Rechnungsempfänger wurden gelöscht" in page(admin, f"{SCHOOLS}?deleted=with_party")


def test_party_stays_without_tick(admin, requests, schools):
    requests.set_open(False)
    school = accepted(requests, schools)
    leads_to(post(admin, f"{SCHOOLS}/{school.id}/delete"), f"{SCHOOLS}?deleted=1")
    (party,) = schools.list_billing_parties()
    assert requests.has_data() is True
    schools.delete_billing_party(party.id)
    assert requests.has_data() is False


def test_shared_party_is_not_offered_and_survives(admin, requests, schools):
    school = accepted(requests, schools)
    other = schools.create_school(SchoolContent("Musterschule Nord"))
    schools.set_billing_party(other.id, school.billing_party_id)
    text = page(admin, f"{SCHOOLS}/{school.id}/delete")
    assert "delete_party" not in text and f'href="{SCHOOLS}/{other.id}"' in text
    # Die Zuordnung kam erst nach dem Öffnen der Seite dazu
    r = post(admin, f"{SCHOOLS}/{school.id}/delete", delete_party=str(school.billing_party_id))
    leads_to(r, f"{SCHOOLS}?deleted=party_kept")
    assert schools.get_school(other.id).billing_party_id == school.billing_party_id
    kept = page(admin, f"{SCHOOLS}?deleted=party_kept")
    assert "Ihr Rechnungsempfänger bleibt gespeichert; du findest ihn unter Rechnungsempfänger." in kept


def test_party_deleted_in_between_is_not_called_kept(admin, requests, schools):
    school = accepted(requests, schools)
    party_id = school.billing_party_id
    schools.set_billing_party(school.id, None)
    schools.delete_billing_party(party_id)
    r = post(admin, f"{SCHOOLS}/{school.id}/delete", delete_party=str(party_id))
    leads_to(r, f"{SCHOOLS}?deleted=1")


def test_older_party_is_offered_without_tick_and_without_origin(admin, requests, schools, clock):
    by_hand = schools.create_billing_party(replace(BILLING, name="Förderverein Musterstadt"))
    clock.now += timedelta(seconds=1)
    school = accepted(requests, schools, date(2026, 6, 1))
    schools.set_billing_party(school.id, by_hand.id)
    text = page(admin, f"{SCHOOLS}/{school.id}/delete")
    assert f'name="delete_party" type="checkbox" value="{by_hand.id}" aria-describedby' in text
    assert "Er gehört zu keiner anderen Schule." in text and "mit der Anfrage" not in text
    notice = page(admin, f"{SCHOOLS}/{school.id}").split('id="h-license"')[0]
    assert "Heute Kontakt gehabt" in notice and "Förderverein" not in notice


# --- Übrig gebliebene Empfänger ---

LEFTOVER = "Löschen oder einer Schule zuordnen."


@pytest.mark.parametrize("way", ["reassigned", "school_deleted"])
def test_leftover_party_is_a_task_until_it_is_gone(admin, requests, schools, way):
    requests.set_open(True)
    school = accepted(requests, schools)
    party_id = school.billing_party_id
    assert LEFTOVER not in page(admin, "/admin/")
    if way == "reassigned":
        schools.create_assigned_billing_party(school.id, BILLING)
    else:
        post(admin, f"{SCHOOLS}/{school.id}/delete")
    requests.set_open(False)  # zählt weiter: Das Formular war eingeschaltet
    text = page(admin, "/admin/")
    assert '<a href="/admin/billing">1 Rechnungsempfänger ohne Schule</a>' in text and LEFTOVER in text
    assert requests.has_data() is True
    assert post(admin, f"/admin/billing/{party_id}/delete").status_code == 303
    assert LEFTOVER not in page(admin, "/admin/")


def test_leftovers_need_the_form_and_never_include_used_parties(admin, requests, schools, invoices):
    schools.create_billing_party(BILLING)
    assert LEFTOVER not in page(admin, "/admin/")  # Formular nie eingeschaltet
    requests.set_open(True)
    ordered = accepted(requests, schools)
    invoices.confirm(invoices.create_order(ordered.id, order_content()).id)
    schools.set_archived(ordered.id, True)
    assert "1 Rechnungsempfänger ohne Schule" in page(admin, "/admin/")
    schools.create_billing_party(BILLING)
    assert "2 Rechnungsempfänger ohne Schule" in page(admin, "/admin/")


def test_party_of_other_schools_is_never_offered(admin, requests, schools, invoices):
    by_hand = schools.create_school(SchoolContent("Musterschule"))
    schools.create_assigned_billing_party(by_hand.id, BILLING)
    ordered = accepted(requests, schools)
    invoices.confirm(invoices.create_order(ordered.id, order_content()).id)
    for school in (by_hand, ordered):
        text = page(admin, f"{SCHOOLS}/{school.id}/delete")
        assert "delete_party" not in text and "Der Rechnungsempfänger bleibt gespeichert." in text
        party_id = str(schools.get_school(school.id).billing_party_id)
        r = post(admin, f"{SCHOOLS}/{school.id}/delete", delete_party=party_id, confirm="on")
        leads_to(r, f"{SCHOOLS}?deleted=party_kept")
    assert len(schools.list_billing_parties()) == 2


# --- Schalter ---


def test_switching_on_needs_the_tick(admin, requests):
    section = page(admin, SETTINGS).split('id="h-requests"')[1]
    assert "Ausgeschaltet" in section and "Ich habe den Datenschutz-Text gelesen" in section
    assert section.index(f"{SWITCH}/privacy") < section.index('type="checkbox"')
    for data in ({}, {"confirm": "1"}):
        r = post(admin, f"{SWITCH}/open", **data)
        assert r.status_code == 422
        assert 'id="requests-confirm-error"' in r.text and 'aria-invalid="true"' in r.text
        assert requests.is_open() is False
    leads_to(post(admin, f"{SWITCH}/open", confirm="on"), "/admin/settings?saved=requests_on")
    assert requests.is_open() is True
    assert "Anfragen sind eingeschaltet." in page(admin, f"{SETTINGS}?saved=requests_on")
    # Zweiter Klick ohne Häkchen: schon eingeschaltet, keine Fehlermeldung
    assert post(admin, f"{SWITCH}/open").status_code == 303


def test_switching_on_needs_the_second_factor(admin_without_factor, requests):
    section = page(admin_without_factor, SETTINGS).split('id="h-requests"')[1]
    assert "zweite Faktor" in section and f"{SWITCH}/open" not in section
    assert f'href="{PREVIEW}"' in section
    leads_to(post(admin_without_factor, f"{SWITCH}/open", confirm="on"), SECTION)
    assert requests.is_open() is False


@pytest.mark.parametrize(
    ("count", "text"),
    [
        (0, "Gespeicherte Anfragen gibt es gerade nicht."),
        (1, "Die gespeicherte Anfrage bleibt hier"),
        (2, "Die 2 gespeicherten Anfragen bleiben hier"),
    ],
)
def test_switching_off_says_what_happens_to_stored_requests(admin, requests, count, text):
    requests.set_open(True)
    for _ in range(count):
        add(requests)
    section = page(admin, SETTINGS).split('id="h-requests"')[1]
    assert text in section and 'type="checkbox"' not in section
    r = post(admin, f"{SWITCH}/close")
    leads_to(r, "/admin/settings?saved=requests_off")
    assert requests.is_open() is False and requests.count() == count


def test_missing_second_factor_is_named_while_the_form_is_open(admin_without_factor, requests, clock):
    client = admin_without_factor
    warning = "Der zweite Faktor ist aus: Anfragen kommen weiter an, du kannst sie aber nicht annehmen."
    before = "Anfragen von Schulen kommen dann weiter an, du kannst sie aber nicht mehr annehmen."
    assert warning not in page(client, SETTINGS)
    requests.set_open(True)
    assert warning in page(client, SETTINGS)
    enable_factor(client.app, clock)
    text = page(client, SETTINGS)
    assert warning not in text and before in text.split('id="h-disable"')[1]
    requests.set_open(False)
    assert before not in page(client, SETTINGS)


def test_remaining_data_keeps_the_privacy_section(admin, requests, schools):
    stays = "Der Abschnitt zu Anfragen bleibt auf der Datenschutz-Seite"
    requests.set_open(True)
    assert stays not in page(admin, SETTINGS)
    school = accepted(requests, schools)
    text = page(admin, SETTINGS)
    assert stays in text and "Gespeicherte Anfragen gibt es gerade nicht." in text
    schools.delete_school(school.id, party_id=school.billing_party_id)
    assert stays not in page(admin, SETTINGS)


def test_switching_off_works_without_second_factor(admin_without_factor, requests):
    requests.set_open(True)
    post(admin_without_factor, f"{SWITCH}/close")
    assert requests.is_open() is False


def test_closing_twice_leaves_no_trace_of_an_open_form(admin, client):
    leads_to(post(admin, f"{SWITCH}/close"), SECTION)
    assert client.app.state.connection.execute("SELECT * FROM school_request_settings").fetchall() == []


def test_preview_shows_every_section_inside_the_admin_policy(admin, requests):
    r = admin.get(f"{SWITCH}/privacy")
    text = r.text
    for part in (
        "Stellst du eine Anfrage für deine Schule",
        "Bestellt deine Schule bei uns",
        "Wir sichern unsere",
    ):
        assert part in text
    assert "DATA_KEY" not in text and "BACKUP_DIR" not in text
    assert "<template" not in text and "style=" not in text and "<style" not in text
    assert text.count("<main") == text.count("<h1") == text.count("</html>") == 1
    assert "style-src 'self'" in r.headers["content-security-policy"]
    # Die Seite selbst ändert sich erst mit dem Schalter
    assert "Stellst du eine Anfrage" not in admin.get("/datenschutz/").text


def test_preview_says_when_a_section_is_public(admin):
    text = page(admin, PREVIEW)
    assert "zu Bestellungen, sobald eine Schule, ein Rechnungsempfänger, ein Auftrag oder ein Beleg" in text
    assert "Zurück zu den Einstellungen" in text


def test_first_school_points_to_the_privacy_text(admin, requests, schools):
    """Mit ihr wird der Abschnitt zu Bestellungen öffentlich."""
    request_id = add(requests)
    paths = (f"{SCHOOLS}/new", f"{REQUESTS}/{request_id}/accept")
    assert "Bestellt deine Schule bei uns" not in admin.get("/datenschutz/").text
    for path in paths:
        text = page(admin, path)
        assert FIRST_SCHOOL in text and f'href="{PREVIEW}"' in text
    failed = post(admin, f"{SCHOOLS}/new", name="")
    assert failed.status_code == 422 and FIRST_SCHOOL in failed.text
    school = schools.create_school(SchoolContent("Musterschule"))
    assert "Bestellt deine Schule bei uns" in admin.get("/datenschutz/").text
    for path in (*paths, f"{SCHOOLS}/{school.id}/edit"):
        assert FIRST_SCHOOL not in page(admin, path)


def test_logs_name_no_content(admin, requests, caplog):
    caplog.set_level("DEBUG")
    request_id = add(requests)
    post(admin, f"{REQUESTS}/{request_id}/accept")
    post(admin, f"{REQUESTS}/{add(requests)}/reject")
    damage(admin, add(requests))
    page(admin, REQUESTS)
    for value in ("Zitronenfalter", "Mustermann", "kontakt@", "Musterweg"):
        assert value not in caplog.text
