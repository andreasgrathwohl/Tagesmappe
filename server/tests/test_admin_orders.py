"""Aufträge und Einstellungen zu Rechnungen in der Verwaltung (FR-18.8)."""

import html
import logging
import re
from collections.abc import Iterator
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from test_admin_feedback import post
from test_admin_overview import enable_factor, log_in
from test_admin_schools import value_of
from test_invoice_repository import CONTENT, SELLER, cancel_renderer, renderer

from frontstage_service.admin import routes_orders
from frontstage_service.invoices.forms import (
    MAX_LINES,
    parse_due_days,
    parse_new_order,
    parse_order,
    parse_pricing,
    parse_revenue,
    parse_seller,
    parse_tax_mode,
)
from frontstage_service.invoices.models import LineItem, OrderStatus, TaxMode, license_fingerprint
from frontstage_service.invoices.pricing import DEFAULT_MINIMUM, DEFAULT_TIERS, PriceTier
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.main import create_app
from frontstage_service.schools.forms import parse_billing
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import Settings

D = Decimal
KEY = bytes(range(32))
SETTINGS = "/admin/settings"
BILLING = "/admin/settings/billing"
SCHOOLS = "/admin/schools"
ORDERS = "/admin/orders"
END = date(2027, 7, 31)
ADDRESS = {"street": "Musterweg 1", "postcode": "12345", "city": "Musterstadt"}
TERM = {"seats": "5", "starts_on": "2027-01-01", "ends_on": "2027-07-31"}
ORDER_FORM = {**TERM, "item_1": "Jahreslizenz", "quantity_1": "5", "unit_1": "C62", "price_1": "9,90"}
SELLER_FORM = {
    "name": "Max Mustermann",
    **ADDRESS,
    "contact": "Max Mustermann",
    "phone": "+49 30 1234567",
    "email": "rechnung@example.com",
    "tax_number": "12/345/67890",
    "vat_id": "",
    "iban": "DE02 1203 0000 0000 2020 51",
    "bank": "Musterbank",
}
GET_PATHS = [
    f"{ORDERS}/{{order_id}}",
    f"{ORDERS}/{{order_id}}/edit",
    f"{ORDERS}/{{order_id}}/quote",
    f"{ORDERS}/{{order_id}}/confirm",
    f"{ORDERS}/{{order_id}}/decline",
    f"{ORDERS}/{{order_id}}/issue",
    f"{ORDERS}/{{order_id}}/delete",
    f"{ORDERS}/{{order_id}}/draft.pdf",
    f"{ORDERS}/{{order_id}}/quote.pdf",
    BILLING,
    f"{BILLING}/seller",
    f"{BILLING}/tax-mode",
    f"{BILLING}/pricing",
    f"{BILLING}/due-days",
    f"{BILLING}/revenue/{{year}}",
]
STEPS = ("/edit", "/quote", "/confirm", "/decline", "/delete", "/issue")
POST_PATHS = [path for path in GET_PATHS if path.endswith(STEPS)] + [
    path for path in GET_PATHS if path.startswith(f"{BILLING}/")
]
NEW_ORDER = f"{SCHOOLS}/{{school_id}}/orders/new"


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
def schools(client, clock) -> SchoolRepository:
    return SchoolRepository(client.app.state.connection, clock, client.app.state.cipher)


@pytest.fixture
def repo(client, clock) -> InvoiceRepository:
    return InvoiceRepository(client.app.state.connection, clock, client.app.state.cipher)


@pytest.fixture
def school(schools):
    """Mit Empfänger, damit die Hauptaktionen frei sind."""
    created = schools.create_school(SchoolContent(name="Musterschule"))
    schools.create_assigned_billing_party(created.id, BillingContent("Schulträger Musterstadt", **ADDRESS))
    return schools.get_school(created.id)


@pytest.fixture
def order(repo, school):
    return repo.create_order(school.id, CONTENT)


def page(client, path: str, status: int = 200) -> str:
    r = client.get(path)
    assert r.status_code == status, r.headers.get("location")
    assert r.headers["cache-control"] == "no-store"
    return html.unescape(r.text)


def plain(text: str) -> str:
    """Sichtbarer Text ohne Auszeichnung, Leerraum vereinheitlicht."""
    return " ".join(html.unescape(re.sub(r"<[^>]+>", " ", text)).split())


def led_to(response) -> str:
    assert response.status_code == 303, response.text
    return response.headers["location"].split("?")[0]


def create(client, school, **data) -> UUID:
    r = post(client, NEW_ORDER.format(school_id=school.id), **{**TERM, **data})
    match = re.fullmatch(rf"{ORDERS}/([0-9a-f-]{{36}})/edit", led_to(r))
    assert match, r.headers["location"]
    return UUID(match.group(1))


def form_of(text: str) -> dict[str, str]:
    """Was der Browser aus dem Formular abschicken würde."""
    form = {
        name: html.unescape(value)
        for tag, name, value in re.findall(r'(<input id="\w+" name="(\w+)"[^>]* value="([^"]*)"[^>]*>)', text)
        if 'type="checkbox"' not in tag or " checked" in tag
    }
    for name, body in re.findall(r'<select id="\w+" name="(\w+)".*?>(.*?)</select>', text, re.S):
        chosen = re.search(r'<option value="(\w*)" selected', body) or re.search(r'value="(\w*)"', body)
        form[name] = chosen.group(1)
    for name, body in re.findall(r'<textarea id="\w+" name="(\w+)"[^>]*>(.*?)</textarea>', text, re.S):
        form[name] = html.unescape(body)
    return form | hidden_of(text)


def hidden_of(text: str) -> dict[str, str]:
    hidden = dict(re.findall(r'<input type="hidden" name="(\w+)" value="([^"]*)">', text))
    hidden.pop("csrf_token", None)
    return hidden


def submit(client, path: str, **data):
    """Seite öffnen und abschicken; von ihren Feldern nur der Stand, auf dem sie beruht."""
    hidden = hidden_of(client.get(path).text)
    return post(client, path, **{k: v for k, v in hidden.items() if k in ("version", "license_seen")} | data)


def state_of(client) -> list[tuple]:
    db = client.app.state.connection
    tables = (
        "schools",
        "orders",
        "invoices",
        "billing_settings",
        "tax_modes",
        "external_revenue",
        "audit_log",
    )
    return [tuple(row) for table in tables for row in db.execute(f"SELECT * FROM {table}")]  # noqa: S608


def damage(client, order_id: UUID) -> None:
    client.app.state.connection.execute(
        "UPDATE orders SET content = 'fsv1:AAAA' WHERE id = ?", (str(order_id),)
    )


def primary(text: str) -> list[str]:
    return re.findall(r'<(?:a|button) [^>]*class="(?:button )?primary"[^>]*>([^<]+)<', text)


# --- Zugang ---


def targets(order, school) -> dict[str, object]:
    return {"order_id": order.id, "school_id": school.id, "year": 2026}


def test_path_lists_are_complete(client):
    paths = {
        path: set(methods)
        for path, methods in client.app.openapi()["paths"].items()
        if path.startswith((ORDERS, BILLING))
    }
    assert {path for path, methods in paths.items() if "get" in methods} == set(GET_PATHS)
    assert {path for path, methods in paths.items() if "post" in methods} == set(POST_PATHS)


@pytest.mark.parametrize("path", [*GET_PATHS, NEW_ORDER])
def test_without_factor_and_schools_everything_leads_to_settings(admin_without_factor, path):
    target = path.format(order_id=uuid4(), school_id=uuid4(), year=2027)
    assert led_to(admin_without_factor.get(target)) == SETTINGS
    if path in POST_PATHS:
        assert led_to(post(admin_without_factor, target)) == SETTINGS


def test_new_orders_need_the_second_factor(admin_without_factor, school, order):
    path = NEW_ORDER.format(school_id=school.id)
    before = state_of(admin_without_factor)
    assert led_to(admin_without_factor.get(path)) == SETTINGS
    assert led_to(post(admin_without_factor, path, **TERM)) == SETTINGS
    assert state_of(admin_without_factor) == before
    assert path not in page(admin_without_factor, f"{SCHOOLS}/{school.id}")
    page(admin_without_factor, f"{ORDERS}/{order.id}")


def test_without_data_key_pages_lead_to_the_explanation(admin_without_key):
    assert led_to(admin_without_key.get(BILLING)) == SCHOOLS
    assert led_to(admin_without_key.get(f"{ORDERS}/{uuid4()}")) == SCHOOLS


@pytest.mark.parametrize("path", [*POST_PATHS, NEW_ORDER])
def test_posts_need_session_and_csrf(client, clock, school, order, path):
    enable_factor(client.app, clock)
    target = path.format(**targets(order, school))
    before = state_of(client)
    assert client.post(target, data=ORDER_FORM).status_code == 403
    token = re.search(r'name="csrf_token" value="([^"]+)"', client.get("/admin/login").text).group(1)
    r = client.post(target, data={**ORDER_FORM, "csrf_token": token})
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    client.app.state.connection.execute("DELETE FROM second_factor")
    log_in(client)
    enable_factor(client.app, clock)
    assert client.post(target, data=ORDER_FORM).status_code == 403
    assert client.post(target, data={**ORDER_FORM, "csrf_token": "falsch"}).status_code == 403
    assert state_of(client) == before


@pytest.mark.parametrize("path", [*GET_PATHS, NEW_ORDER])
def test_get_needs_session_and_never_changes(client, clock, repo, school, order, path):
    repo.set_seller(SELLER)
    target = path.format(**targets(order, school))
    assert client.get(target).headers["location"].startswith("/admin/login")
    log_in(client)
    enable_factor(client.app, clock)
    before = state_of(client)
    r = client.get(target)
    if path.endswith("/issue"):  # erst nach dem Annehmen (test_admin_invoices.py)
        assert r.headers["location"] == f"{ORDERS}/{order.id}?stale=1"
    else:
        # quote.pdf gibt es noch nicht
        assert r.status_code == (404 if path.endswith("quote.pdf") else 200)
        assert r.headers["cache-control"] == "no-store"
    assert "style=" not in r.text or path.endswith(".pdf")
    assert state_of(client) == before


@pytest.mark.parametrize("unknown", [str(UUID(int=1)), "keine-kennung"])
def test_unknown_order_is_404(admin, unknown):
    for path in GET_PATHS:
        if "{order_id}" in path:
            target = path.format(order_id=unknown)
            assert admin.get(target).status_code == 404, path
            if path in POST_PATHS:
                assert post(admin, target, **ORDER_FORM).status_code == 404, path
    assert "Auftrag nicht gefunden." in page(admin, f"{ORDERS}/{unknown}", 404) or unknown == "keine-kennung"
    for year in ("2019", "2028", "abc"):
        assert admin.get(f"{BILLING}/revenue/{year}").status_code in (404, 422)


# --- Neuer Auftrag ---


def test_new_order_defaults_to_next_july_or_the_running_license(admin, schools, school):
    path = NEW_ORDER.format(school_id=school.id)
    text = page(admin, path)
    assert (value_of(text, "starts_on"), value_of(text, "ends_on")) == ("2027-01-01", "2027-07-31")
    schools.set_license(school.id, SchoolLicense(5, date(2026, 8, 1), date(2027, 9, 30)))
    assert value_of(page(admin, path), "ends_on") == "2027-09-30"
    # Abgelaufen, im Nachlauf: ein Ende in der Vergangenheit wäre keine Vorgabe
    schools.set_license(school.id, SchoolLicense(5, date(2026, 1, 1), date(2026, 12, 31)))
    assert value_of(page(admin, path), "ends_on") == "2027-07-31"


def test_suggestion_for_forty_codes(admin, repo, school):
    order_id = create(admin, school, seats="40")
    text = page(admin, f"{ORDERS}/{order_id}/edit")
    form = form_of(text)
    assert [form[f"quantity_{n}"] for n in (1, 2, 3, 4)] == ["10", "20", "10", ""]
    assert [form[f"price_{n}"] for n in (1, 2, 3)] == ["9,90", "7,90", "5,90"]
    assert "316,00 €" in text
    stored = repo.get_order(order_id)
    assert stored.status == OrderStatus.draft and len(stored.content.lines) == 3
    assert "316,00 €" in page(admin, f"{ORDERS}/{order_id}")


@pytest.mark.parametrize("seats", ["", "0", "1001", "4,5"])
def test_new_order_needs_codes(admin, repo, school, seats):
    r = post(admin, NEW_ORDER.format(school_id=school.id), **{**TERM, "seats": seats})
    assert r.status_code == 422 and 'id="seats-error"' in r.text and 'value="2027-07-31"' in r.text
    assert "<title>Fehler: " in r.text and repo.list_orders() == []


def invoice(repo, school, content):
    order = repo.create_order(school.id, content)
    repo.confirm(order.id)
    return repo.issue(order.id, renderer(content))


def test_reorder_within_the_minimum_is_free(admin, repo, school):
    first = create(admin, school)
    repo.confirm(first)
    repo.issue(first, renderer(repo.get_order(first).content))
    second = create(admin, school)
    for path in (f"{ORDERS}/{second}/edit", f"{ORDERS}/{second}"):
        text = page(admin, path)
        assert "0,00 €" in text
        assert "Diese Codes sind durch den Mindestbetrag schon bezahlt." in text
    content = repo.get_order(second).content
    assert content.surcharge == D("-49.50") and content.lines[-1].quantity == -1
    # Unverändert gespeichert bleibt alles, auch die Anrechnung
    saved = submit(admin, f"{ORDERS}/{second}/edit", **form_of(page(admin, f"{ORDERS}/{second}/edit")))
    assert led_to(saved) == f"{ORDERS}/{second}" and repo.get_order(second).content == content


def test_open_order_for_the_period_is_mentioned(admin, repo, school, order):
    path = NEW_ORDER.format(school_id=school.id)
    assert f'href="{ORDERS}/{order.id}"' in page(admin, path) and "Mindestbetrag" in page(admin, path)
    repo.decline(order.id)
    assert f'href="{ORDERS}/{order.id}"' not in page(admin, path)


def test_open_order_for_another_chosen_period_asks_once(admin, repo, school):
    other = repo.create_order(school.id, replace(CONTENT, ends_on=date(2027, 12, 31)))
    path = NEW_ORDER.format(school_id=school.id)
    text = page(admin, path)
    assert f"{ORDERS}/{other.id}" not in text
    form = {**form_of(text), "seats": "5", "ends_on": "2027-12-31", "seen_end": "2027-07-31"}
    r = post(admin, path, **form)
    assert r.status_code == 200 and f"{ORDERS}/{other.id}" in r.text and len(repo.list_orders()) == 1
    assert 'name="seen_end" value="2027-12-31"' in r.text
    led_to(post(admin, path, **{**form, "seen_end": "2027-12-31"}))
    assert len(repo.list_orders()) == 2


def test_damaged_invoice_stops_the_suggestion(admin, repo, school):
    created = invoice(repo, school, CONTENT)
    db = admin.app.state.connection
    db.execute("DROP TRIGGER invoices_no_update")
    db.execute("UPDATE invoices SET content = 'fsv1:AAAA' WHERE id = ?", (str(created.id),))
    r = post(admin, NEW_ORDER.format(school_id=school.id), **TERM)
    assert r.status_code == 409 and "nicht lesbar" in r.text and len(repo.list_orders()) == 1


def test_submitting_a_new_order_twice_creates_one(admin, repo, school):
    path = NEW_ORDER.format(school_id=school.id)
    form = {**form_of(page(admin, path)), "seats": "5"}
    assert led_to(post(admin, path, **form)) == led_to(post(admin, path, **form))
    assert len(repo.list_orders()) == 1
    # Zurück und andere Angaben: nichts still verschlucken
    r = post(admin, path, **{**form, "seats": "60"})
    assert r.status_code == 200 and "offenen Auftrag" in r.text and len(repo.list_orders()) == 1
    assert value_of(r.text, "seats") == "60"
    led_to(post(admin, path, **form_of(r.text)))
    assert len(repo.list_orders()) == 2


def test_order_id_of_another_school_is_not_used(admin, repo, schools, order):
    other = schools.create_school(SchoolContent(name="Andere Musterschule"))
    form = {**TERM, "seen_end": "2027-07-31", "order_id": str(order.id)}
    r = post(admin, NEW_ORDER.format(school_id=other.id), **form)
    assert r.status_code == 200 and len(repo.list_orders()) == 1


def test_unquoted_draft_can_be_deleted(admin, repo, school, order):
    path = f"{ORDERS}/{order.id}"
    assert f'href="{path}/delete"' in page(admin, path)
    assert "endgültig" in page(admin, f"{path}/delete")
    r = submit(admin, f"{path}/delete")
    assert led_to(r) == f"{SCHOOLS}/{school.id}"
    assert "Entwurf ist gelöscht" in page(admin, r.headers["location"])
    assert repo.list_orders() == [] and admin.get(path).status_code == 404


def test_other_orders_cannot_be_deleted(admin, repo, school):
    quoted, granted = (repo.create_order(school.id, CONTENT).id for _ in range(2))
    repo.quote(quoted, date(2027, 2, 1), lambda number: b"%PDF")
    repo.update_order(quoted, CONTENT)
    repo.confirm(granted)
    repo.update_order(granted, CONTENT)
    for order_id in (quoted, granted):
        path = f"{ORDERS}/{order_id}"
        assert f'href="{path}/delete"' not in page(admin, path)
        assert led_to(admin.get(f"{path}/delete")) == path
        version = str(repo.get_order(order_id).revision)
        assert led_to(post(admin, f"{path}/delete", version=version)) == path
    assert len(repo.list_orders()) == 2


def test_order_deleted_meanwhile_is_not_found(admin, repo, order, monkeypatch):
    form = form_of(page(admin, f"{ORDERS}/{order.id}/confirm"))
    original = InvoiceRepository.confirm

    def overtaken(self, *args, **kwargs):
        repo.delete_order(order.id)
        return original(self, *args, **kwargs)

    monkeypatch.setattr(InvoiceRepository, "confirm", overtaken)
    r = post(admin, f"{ORDERS}/{order.id}/confirm", **form)
    assert led_to(r) == f"{ORDERS}/{order.id}" and admin.get(r.headers["location"]).status_code == 404


# --- Formular ---


def test_changed_price_survives_an_error(admin, repo, order):
    path = f"{ORDERS}/{order.id}/edit"
    form = {**form_of(page(admin, path)), "price_1": "8,75", "quantity_2": "1.000,00"}
    r = post(admin, path, **form)
    assert r.status_code == 422 and 'id="quantity_2-error"' in r.text and '<a href="#quantity_2">' in r.text
    assert value_of(r.text, "price_1") == "8,75" and value_of(r.text, "quantity_2") == "1.000,00"
    assert "Position 2, Menge" in plain(r.text)
    assert repo.get_order(order.id) == order


def test_edit_saves_lines_discount_and_note(admin, repo, order):
    path = f"{ORDERS}/{order.id}/edit"
    form = {
        **TERM,
        "seats": "7",
        "item_2": "Einführung",
        "description_2": "Erste Zeile\r\nZweite Zeile",
        "quantity_2": "1.5",
        "unit_2": "HUR",
        "price_2": "80",
        "discount_percent": "10,5",
        "order_note": "Vielen Dank",
    }
    assert led_to(submit(admin, path, **form)) == f"{ORDERS}/{order.id}"
    content = repo.get_order(order.id).content
    assert content.lines == (LineItem("Einführung", D("1.5"), D("80"), "HUR", "Erste Zeile\nZweite Zeile"),)
    assert (content.seats, content.discount_percent, content.note) == (7, D("10.5"), "Vielen Dank")
    assert content.surcharge == 0
    text = plain(page(admin, f"{ORDERS}/{order.id}"))
    for shown in ("120,00 €", "−12,60 €", "107,40 €", "1,5 Stunde", "Vielen Dank"):
        assert shown in text, shown


@pytest.mark.parametrize(
    ("changes", "field"),
    [
        ({"price_1": "1.000,00"}, "price_1"),
        ({"price_1": "1.000"}, "price_1"),
        ({"price_1": "-1"}, "price_1"),
        ({"price_1": "9,999"}, "price_1"),
        ({"price_1": "100000"}, "price_1"),
        ({"price_1": "1e3"}, "price_1"),
        ({"price_1": "٣"}, "price_1"),
        ({"price_1": ""}, "price_1"),
        ({"quantity_1": "0"}, "quantity_1"),
        ({"quantity_1": "1.000"}, "quantity_1"),
        ({"quantity_1": "10000"}, "quantity_1"),
        ({"quantity_1": "1,2345"}, "quantity_1"),
        ({"quantity_1": "9999", "price_1": "99999"}, "price_1"),
        ({"quantity_1": "-5"}, "quantity_1"),
        ({"item_1": ""}, "item_1"),
        ({"item_1": "", "quantity_1": "", "price_1": ""}, "item_1"),
        ({"unit_1": "XXX"}, "unit_1"),
        ({"discount_percent": "101"}, "discount_percent"),
        ({"item_1": "Lizenz → neu"}, "item_1"),
        ({"description_1": "Toll 😀"}, "description_1"),
        ({"order_note": "Grüße 😀"}, "order_note"),
        ({"description_1": "x" * 501}, "description_1"),
        ({"ends_on": "2026-12-31"}, "ends_on"),
        ({"seats": "0"}, "seats"),
    ],
)
def test_order_rules(changes, field):
    content, errors = parse_order({**ORDER_FORM, **changes})
    assert content is None and list(errors) == [field]


@pytest.mark.parametrize(
    ("entered", "expected"),
    [("9,90", "9.90"), ("9.90", "9.90"), ("9", "9"), (" 0,5 ", "0.5"), ("99999,99", "99999.99")],
)
def test_prices_take_comma_and_point(entered, expected):
    content, errors = parse_order({**ORDER_FORM, "quantity_1": "1", "price_1": entered})
    assert not errors and content.lines[0].unit_price == D(expected)


def test_quantities():
    for entered, expected in (("0.125", "0.125"), ("9999,999", "9999.999"), ("1,000", "1")):
        content, errors = parse_order({**ORDER_FORM, "quantity_1": entered})
        assert not errors and content.lines[0].quantity == D(expected)
    form = {**ORDER_FORM, "item_2": "Anrechnung", "quantity_2": "−1", "unit_2": "LS", "price_2": "10"}
    content, errors = parse_order(form)
    assert not errors and content.lines[1].quantity == -1


def test_message_names_the_character():
    _, errors = parse_order({**ORDER_FORM, "item_1": "Lizenz → neu"})
    assert "„→“" in errors["item_1"]


@pytest.mark.parametrize(("char", "shown"), [("\u3164", "„U+3164“"), ("\u2800", "„U+2800“"), ("→", "„→“")])
def test_message_names_what_cannot_be_seen(char, shown):
    _, errors = parse_order({**ORDER_FORM, "item_1": f"Lizenz {char} neu"})
    assert shown in errors["item_1"]


def test_minus_zero_is_zero():
    content, errors = parse_order({**ORDER_FORM, "price_1": "-0", "discount_percent": "-0,00"})
    assert not errors
    assert not content.lines[0].unit_price.is_signed() and not content.discount_percent.is_signed()
    assert not parse_revenue({"amount": "-0"})[0].is_signed()


def test_invisible_characters_disappear():
    form = {
        **ORDER_FORM,
        "item_1": "Li\u200bzenz\ufe0f \x0bJahr\u00ad",
        "description_1": "Zeile eins\x0bZeile zwei\x0c",
        "order_note": "u\u0308ber uns\ufeff",
    }
    content, errors = parse_order(form)
    assert not errors
    assert " ".join(content.lines[0].name.split()) == "Lizenz Jahr"
    assert content.lines[0].description == "Zeile eins\nZeile zwei" and content.note == "über uns"


def test_billing_form_checks_characters():
    content, errors = parse_billing({"name": "Träger 😀", **ADDRESS})
    assert content is None and "„😀“" in errors["name"]
    content, errors = parse_billing({"name": "Trä\u200bger", **ADDRESS})
    assert not errors and content.name == "Träger"


def test_maximum_order_fits_the_body_limit_and_the_pdf(admin, repo, order):
    repo.set_seller(SELLER)
    form = {**TERM, "order_note": "ß" * 1000}
    for n in range(1, MAX_LINES + 1):
        form |= {f"item_{n}": "ß" * 200, f"description_{n}": "€" * 500, f"unit_{n}": "HUR"}
        form |= {f"quantity_{n}": "10", f"price_{n}": "99999,99"}
    led_to(submit(admin, f"{ORDERS}/{order.id}/edit", **form))
    r = admin.get(f"{ORDERS}/{order.id}/draft.pdf")
    assert r.status_code == 200 and r.content.startswith(b"%PDF")


def test_suggest_again_fills_the_form_without_saving(admin, repo, order):
    path = f"{ORDERS}/{order.id}/edit"
    form = {**form_of(page(admin, path)), "seats": "40", "action": "suggest"}
    r = post(admin, path, **form)
    assert r.status_code == 200 and "noch nicht gespeichert" in r.text
    assert form_of(r.text)["quantity_2"] == "20" and form_of(r.text)["seats"] == "40"
    assert repo.get_order(order.id) == order
    assert post(admin, path, **{**form, "seats": "x"}).status_code == 422


def test_input_is_escaped(admin, order):
    evil = "<script>x</script>"
    form = {**ORDER_FORM, "item_1": evil, "description_1": evil, "order_note": evil}
    led_to(submit(admin, f"{ORDERS}/{order.id}/edit", **form))
    for path in (f"{ORDERS}/{order.id}", f"{ORDERS}/{order.id}/edit"):
        assert evil not in admin.get(path).text and "&lt;script&gt;" in admin.get(path).text


# --- Zustände ---


def test_one_primary_action_per_state(admin, repo, school, order):
    repo.set_seller(SELLER)
    path = f"{ORDERS}/{order.id}"
    text = page(admin, path)
    assert primary(text) == ["Auftrag annehmen"] and "Angebot erstellen" in text
    repo.quote(order.id, date(2027, 2, 1), lambda number: b"%PDF")
    text = page(admin, path)
    assert primary(text) == ["Auftrag annehmen"] and ">Abgelehnt<" in text
    assert "Angebot erstellen" not in text and "AN-2027-0001" in text
    repo.confirm(order.id)
    text = page(admin, path)
    assert primary(text) == ["Rechnung ausstellen"] and f'href="{path}/issue"' in text
    created = repo.issue(order.id, renderer())
    text = page(admin, path)
    assert primary(text) == ["Rechnung ansehen"] and f'href="/admin/invoices/{created.id}"' in text
    assert f'href="{path}/edit"' not in text


def test_declined_order_has_no_primary_action(admin, repo, order):
    repo.decline(order.id)
    text = page(admin, f"{ORDERS}/{order.id}")
    assert primary(text) == [] and "Abgelehnt" in text and f'href="{ORDERS}/{order.id}/edit"' in text


def test_without_recipient_the_primary_action_leads_there(admin, repo, schools, school, order):
    schools.set_billing_party(school.id, None)
    path = f"{ORDERS}/{order.id}"
    for _ in range(2):
        text = page(admin, path)
        assert primary(text) == ["Empfänger festlegen"]
        assert f'href="{SCHOOLS}/{school.id}/billing"' in text
        assert led_to(admin.get(f"{path}/confirm")) == path
        assert led_to(submit(admin, f"{path}/confirm")) == path
        if repo.get_order(order.id).status == OrderStatus.draft:
            repo.confirm(order.id)
    assert admin.get(f"{path}/draft.pdf").status_code == 200


def test_steps_that_no_longer_fit_lead_back(admin, repo, order):
    repo.set_seller(SELLER)
    path = f"{ORDERS}/{order.id}"
    repo.confirm(order.id)
    repo.issue(order.id, renderer())
    before = state_of(admin)
    for step in ("edit", "quote", "confirm", "decline", "delete"):
        assert led_to(admin.get(f"{path}/{step}")) == path
        r = submit(admin, f"{path}/{step}", **ORDER_FORM, valid_until="2027-02-01")
        assert led_to(r) == path
    assert state_of(admin) == before
    assert "inzwischen" in page(admin, r.headers["location"])


# --- Veraltete Seiten ---


def test_old_edit_form_saves_nothing_and_keeps_the_input(admin, repo, order):
    path = f"{ORDERS}/{order.id}/edit"
    form = {**form_of(page(admin, path)), "price_1": "8,75"}
    repo.confirm(order.id)
    confirmed = repo.get_order(order.id)
    r = post(admin, path, **form)
    assert r.status_code == 409 and "inzwischen geändert" in r.text and "Angenommen" in r.text
    assert value_of(r.text, "price_1") == "8,75" and repo.get_order(order.id) == confirmed
    # Wer den neuen Stand gesehen hat, darf ihn ersetzen
    led_to(post(admin, path, **form_of(r.text)))
    assert repo.get_order(order.id).status == OrderStatus.draft
    assert repo.get_order(order.id).content.lines[0].unit_price == D("8.75")


def test_saving_twice_is_no_conflict(admin, repo, order):
    path = f"{ORDERS}/{order.id}/edit"
    form = {**form_of(page(admin, path)), "price_1": "8,75"}
    for _ in range(2):
        assert led_to(post(admin, path, **form)) == f"{ORDERS}/{order.id}"


def test_edit_notices_a_change_inside_the_transaction(admin, repo, order, monkeypatch):
    path = f"{ORDERS}/{order.id}/edit"
    form = {**form_of(page(admin, path)), "price_1": "8,75"}
    original = InvoiceRepository.update_order

    def overtaken(self, *args, **kwargs):
        monkeypatch.setattr(InvoiceRepository, "update_order", original)
        repo.confirm(order.id)
        return self.update_order(*args, **kwargs)

    monkeypatch.setattr(InvoiceRepository, "update_order", overtaken)
    r = post(admin, path, **form)
    assert r.status_code == 409 and "inzwischen geändert" in r.text
    assert repo.get_order(order.id).status == OrderStatus.confirmed


@pytest.mark.parametrize("step", ["quote", "confirm", "decline", "delete"])
@pytest.mark.parametrize("version", ["shown", "", "x", "9" * 5000])
def test_old_pages_do_nothing(admin, repo, order, step, version):
    repo.set_seller(SELLER)
    path = f"{ORDERS}/{order.id}"
    form = form_of(page(admin, f"{path}/{step}")) | ({} if version == "shown" else {"version": version})
    if version == "shown":
        repo.update_order(order.id, replace(CONTENT, seats=400))
    before = state_of(admin)
    r = post(admin, f"{path}/{step}", **form)
    assert led_to(r) == path and "inzwischen" in page(admin, r.headers["location"])
    assert state_of(admin) == before


@pytest.mark.parametrize("step", ["confirm", "decline"])
def test_changed_license_is_shown_again_before_it_counts(admin, repo, schools, school, order, step):
    if step == "decline":
        repo.confirm(order.id)
    path = f"{ORDERS}/{order.id}"
    form = form_of(page(admin, f"{path}/{step}"))
    repo.confirm(repo.create_order(school.id, replace(CONTENT, seats=40)).id)
    before = state_of(admin)
    r = post(admin, f"{path}/{step}", **form)
    assert led_to(r) == path and "Lizenz" in page(admin, r.headers["location"])
    assert state_of(admin) == before
    led_to(submit(admin, f"{path}/{step}"))
    assert schools.get_school(school.id).license.seats == (45 if step == "confirm" else 40)


# --- Codes und Positionen ---


@pytest.mark.parametrize("change", [{"seats": "60"}, {"starts_on": "2027-02-01"}, {"ends_on": "2027-08-31"}])
def test_changed_terms_need_a_word_about_the_lines(admin, repo, school, change):
    order_id = create(admin, school, seats="40")
    path = f"{ORDERS}/{order_id}/edit"
    before = repo.get_order(order_id)
    # Ein anderer Text an der Position ändert den Betrag nicht
    form = {**form_of(page(admin, path)), **change, "item_1": "Andere Bezeichnung"}
    r = post(admin, path, **form)
    assert r.status_code == 422 and repo.get_order(order_id) == before
    assert "Positionen neu vorschlagen" in r.text and "Positionen so lassen" in r.text
    assert 'href="#keep_lines"' in r.text and "Nachbestellung" in r.text
    terms = re.search(r'id="keep_lines" name="keep_lines" type="checkbox" value="([^"]+)"', r.text).group(1)
    # Die Zusage gilt nur für genau diese Angaben
    assert post(admin, path, **{**form, "seats": "61", "keep_lines": terms}).status_code == 422
    led_to(post(admin, path, **form, keep_lines=terms))
    assert repo.get_order(order_id).content.lines[0].name == "Andere Bezeichnung"
    # Danach gilt es als entschieden
    led_to(post(admin, path, **form_of(page(admin, path)) | {"order_note": "Hinweis"}))


def test_suggested_lines_count_as_an_answer(admin, repo, school):
    order_id = create(admin, school, seats="40")
    path = f"{ORDERS}/{order_id}/edit"
    form = {**form_of(page(admin, path)), "starts_on": "2027-02-01", "action": "suggest"}
    suggested = form_of(post(admin, path, **form).text)
    led_to(post(admin, path, **suggested))
    assert repo.get_order(order_id).content.starts_on == date(2027, 2, 1)


@pytest.mark.parametrize("change", [{"seats": "80"}, {"ends_on": "2027-08-31"}, {"seats": "40"}])
def test_terms_changed_after_a_suggestion_ask_again(admin, repo, school, change):
    """Vorgeschlagen für 60 Codes; gespeichert sind 40."""
    order_id = create(admin, school, seats="40")
    path = f"{ORDERS}/{order_id}/edit"
    before = repo.get_order(order_id)
    form = form_of(page(admin, path)) | {"seats": "60"}
    form = form_of(post(admin, path, **form, action="suggest").text) | change
    r = post(admin, path, **form)
    assert r.status_code == 422 and "Positionen so lassen" in r.text
    # Ohne Antwort noch einmal abgeschickt: dieselbe Frage
    again = form_of(r.text)
    r = post(admin, path, **again)
    assert r.status_code == 422 and repo.get_order(order_id) == before
    # Auch ein anderer Fehler dazwischen räumt sie nicht weg
    broken = form_of(post(admin, path, **again | {"price_1": "x"}).text) | {"price_1": "9,90"}
    assert post(admin, path, **broken).status_code == 422
    terms = re.search(r'id="keep_lines"[^>]* value="([^"]+)"', r.text).group(1)
    led_to(post(admin, path, **again, keep_lines=terms))
    assert repo.get_order(order_id).content.seats == int(change.get("seats", 60))


@pytest.mark.parametrize("forged", ["", "x", "40 2027-01-01 2027-07-31"])
def test_forged_lines_for_is_no_answer(admin, repo, school, forged):
    order_id = create(admin, school, seats="40")
    path = f"{ORDERS}/{order_id}/edit"
    form = form_of(page(admin, path)) | {"seats": "60", "lines_for": forged}
    assert post(admin, path, **form).status_code == 422 and repo.get_order(order_id).content.seats == 40


def test_repair_with_outdated_suggestion_asks_too(admin, repo, order):
    damage(admin, order.id)
    path = f"{ORDERS}/{order.id}/edit"
    form = form_of(page(admin, path)) | {"seats": "60"}
    form = form_of(post(admin, path, **form, action="suggest").text)
    assert post(admin, path, **form | {"seats": "80"}).status_code == 422
    led_to(post(admin, path, **form))


def test_an_old_answer_does_not_survive_a_suggestion(admin, repo, school):
    order_id = create(admin, school, seats="40")
    path = f"{ORDERS}/{order_id}/edit"
    form = form_of(page(admin, path)) | {"seats": "60"}
    r = post(admin, path, **form)
    terms = re.search(r'id="keep_lines"[^>]* value="([^"]+)"', r.text).group(1)
    form |= {"seats": "80", "keep_lines": terms, "action": "suggest"}
    form = form_of(post(admin, path, **form).text) | {"seats": "60"}
    assert post(admin, path, **form).status_code == 422


def test_confirm_shows_the_total(admin, repo, school):
    order_id = create(admin, school, seats="40")
    assert "Gesamtbetrag: 316,00 €" in plain(page(admin, f"{ORDERS}/{order_id}/confirm"))
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    assert "Gesamtbetrag: 376,04 €" in plain(page(admin, f"{ORDERS}/{order_id}/confirm"))


# --- Zuschlag bis zum Mindestbetrag ---


def reordered(admin, repo, school, **changes):
    """Fünf Codes berechnet, mit ``changes`` im Formular; dann fünf weitere vorgeschlagen."""
    first = create(admin, school)
    path = f"{ORDERS}/{first}/edit"
    led_to(post(admin, path, **form_of(page(admin, path)) | changes))
    repo.confirm(first)
    repo.issue(first, renderer(repo.get_order(first).content))
    return repo.get_order(create(admin, school)).content


def test_renamed_surcharge_is_still_credited(admin, repo, school):
    content = reordered(admin, repo, school, item_2="Pauschale")
    assert sum(line.net for line in content.lines) == 0 and content.surcharge == D("-49.50")


@pytest.mark.parametrize(
    ("discount", "credited"), [("10", "44.55"), ("100", "0"), ("33,33", "33.00"), ("", "49.50")]
)
def test_only_the_paid_surcharge_is_credited(admin, repo, school, discount, credited):
    content = reordered(admin, repo, school, discount_percent=discount)
    assert content.surcharge == -D(credited)


def test_emptied_row_is_no_surcharge_any_more(admin, repo, school):
    order_id = create(admin, school)
    path = f"{ORDERS}/{order_id}/edit"
    form = form_of(page(admin, path))
    assert form["surcharge_2"] == "on"
    form |= {"item_2": "", "quantity_2": "", "price_2": "", "price_1": "x"}
    again = form_of(post(admin, path, **form).text)
    assert "surcharge_2" not in again
    again |= {"price_1": "9,90", "item_2": "Beratung", "quantity_2": "1", "price_2": "10"}
    led_to(post(admin, path, **again))
    assert repo.get_order(order_id).content.surcharge == 0


def test_surcharge_mark_is_checked():
    form = {**ORDER_FORM, "surcharge_1": "on"}
    assert parse_order(form)[0].surcharge == D("49.50")
    assert list(parse_order({**form, "surcharge_1": "ja"})[1]) == ["item_1"]


# --- Angebot und Vorschau ---


def test_quote_is_issued_and_downloaded(admin, repo, order):
    repo.set_seller(SELLER)
    path = f"{ORDERS}/{order.id}"
    assert value_of(page(admin, f"{path}/quote"), "valid_until") == "2027-01-31"
    assert led_to(submit(admin, f"{path}/quote", valid_until="2027-02-15")) == path
    assert repo.get_order(order.id).quote_valid_until == date(2027, 2, 15)
    r = admin.get(f"{path}/quote.pdf")
    assert r.status_code == 200 and r.content.startswith(b"%PDF")
    assert r.headers["content-type"] == "application/pdf" and r.headers["cache-control"] == "no-store"
    assert r.headers["content-disposition"] == 'attachment; filename="AN-2027-0001.pdf"'
    assert r.headers["x-content-type-options"] == "nosniff"

    form = {**form_of(page(admin, f"{path}/edit")), "price_1": "8"}
    assert led_to(submit(admin, f"{path}/edit", **form)) == path
    assert repo.get_order(order.id).status == OrderStatus.draft
    text = page(admin, path)
    assert "Entwurf" in text and "AN-2027-0001" in text and "geändert" in text


def test_saving_without_change_keeps_the_quote(admin, repo, school):
    order_id = create(admin, school)
    repo.quote(order_id, date(2027, 2, 1), lambda number: b"%PDF")
    path = f"{ORDERS}/{order_id}/edit"
    text = page(admin, path)
    assert "wieder ein Entwurf" in text
    led_to(post(admin, path, **form_of(text)))
    assert repo.get_order(order_id).status == OrderStatus.quoted


def test_confirmed_order_is_withdrawn_directly(admin, repo, schools, school):
    order_id = create(admin, school)
    repo.confirm(order_id)
    path = f"{ORDERS}/{order_id}"
    text = page(admin, path)
    assert "Auftrag zurücknehmen …" in text and f'href="{path}/decline"' in text
    text = plain(page(admin, f"{path}/decline"))
    assert "Auftrag zurücknehmen?" in text and "ablehnen" not in text and "Codes 5 –" in text
    r = submit(admin, f"{path}/decline")
    assert led_to(r) == path and "zurückgenommen" in page(admin, r.headers["location"])
    assert repo.get_order(order_id).status == OrderStatus.declined
    assert schools.get_school(school.id).license is None


def test_withdrawal_after_a_cancelled_invoice(admin, repo, school):
    issued = invoice(repo, school, CONTENT)
    path = f"{ORDERS}/{issued.order_id}"
    assert "zurücknehmen" not in page(admin, path)
    repo.cancel(issued.id, cancel_renderer(issued))
    assert "Auftrag zurücknehmen …" in page(admin, path)
    led_to(submit(admin, f"{path}/decline"))
    assert repo.get_order(issued.order_id).status == OrderStatus.declined


def test_unchanged_save_keeps_a_confirmed_order(admin, repo, order):
    repo.confirm(order.id)
    path = f"{ORDERS}/{order.id}/edit"
    led_to(post(admin, path, **form_of(page(admin, path))))
    assert repo.get_order(order.id).status == OrderStatus.confirmed


def test_unchanged_save_reopens_when_the_quoted_tax_mode_is_outdated(admin, repo, order):
    repo.quote(order.id, date(2027, 2, 1), lambda number: b"%PDF")
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    path = f"{ORDERS}/{order.id}/edit"
    led_to(post(admin, path, **form_of(page(admin, path))))
    assert repo.get_order(order.id).status == OrderStatus.draft


@pytest.mark.parametrize("day", ["", "2026-12-31", "2028-01-02"])
def test_quote_needs_a_sensible_day(admin, repo, order, day):
    repo.set_seller(SELLER)
    r = submit(admin, f"{ORDERS}/{order.id}/quote", valid_until=day)
    assert r.status_code == 422 and 'id="valid_until-error"' in r.text
    assert repo.get_order(order.id) == order


def test_quote_without_seller_explains(admin, repo, order):
    path = f"{ORDERS}/{order.id}/quote"
    text = page(admin, path)
    assert f'href="{BILLING}/seller"' in text and primary(text) == []
    assert submit(admin, path, valid_until="2027-02-01").status_code == 409
    assert repo.get_order(order.id) == order


def test_unprintable_stored_text_becomes_a_message(admin, repo, schools, school, order, caplog):
    caplog.set_level(logging.DEBUG)
    repo.set_seller(SELLER)
    party = schools.get_billing_party(school.billing_party_id)
    schools.update_billing_party(party.id, replace(party.content, name="Haselmaus 😀"))
    r = submit(admin, f"{ORDERS}/{order.id}/quote", valid_until="2027-02-01")
    assert r.status_code == 409 and "😀" in r.text and "Rechnungsempfänger" in r.text
    assert repo.get_order(order.id) == order and repo.list_log(5)[0].action != "quote_issued"
    assert admin.get(f"{ORDERS}/{order.id}/draft.pdf").status_code == 200
    assert "😀" not in caplog.text and "Haselmaus" not in caplog.text


def test_failing_preview_becomes_a_message(admin, order, monkeypatch, caplog):
    def broken(*_):
        raise ValueError("geheimer Text")

    monkeypatch.setattr(routes_orders, "draft_pdf", broken)
    r = admin.get(f"{ORDERS}/{order.id}/draft.pdf")
    assert r.status_code == 409 and "Vorschau" in r.text and "geheimer Text" not in r.text
    assert "geheimer Text" not in caplog.text


@pytest.mark.parametrize(
    ("target", "name", "error", "shown"),
    [
        (routes_orders, "quote_pdf", ValueError, "Prüfe Absender"),
        (routes_orders, "quote_pdf", RuntimeError, "Es wurde nichts gespeichert"),
        (InvoiceRepository, "quote", ValueError, "Es wurde nichts gespeichert"),
    ],
)
def test_failing_quote_names_only_what_it_knows(
    admin, repo, order, monkeypatch, caplog, target, name, error, shown
):
    def broken(*_, **__):
        raise error("geheimer Text")

    repo.set_seller(SELLER)
    monkeypatch.setattr(target, name, broken)
    r = submit(admin, f"{ORDERS}/{order.id}/quote", valid_until="2027-02-01")
    assert r.status_code == 409 and shown in r.text and "geheimer Text" not in r.text
    assert error.__name__ in caplog.text and str(order.id) in caplog.text
    assert "geheimer Text" not in caplog.text and repo.get_order(order.id) == order


def test_draft_preview_downloads_without_seller(admin, order):
    r = admin.get(f"{ORDERS}/{order.id}/draft.pdf")
    assert r.status_code == 200 and r.content.startswith(b"%PDF") and r.headers["cache-control"] == "no-store"
    assert r.headers["content-disposition"] == 'attachment; filename="Entwurf-2027-01-01.pdf"'


def test_damaged_quote_file_becomes_a_message(admin, repo, order):
    repo.quote(order.id, date(2027, 2, 1), lambda number: b"%PDF")
    admin.app.state.connection.execute("UPDATE orders SET quote_pdf = x'00'")
    r = admin.get(f"{ORDERS}/{order.id}/quote.pdf")
    assert r.status_code == 409 and "nicht lesbar" in r.text


# --- Annehmen und Ablehnen ---


def test_confirm_shows_and_enters_the_license(admin, repo, schools, school):
    schools.set_license(school.id, SchoolLicense(40, date(2026, 8, 1), END))
    order_id = repo.create_order(school.id, CONTENT).id
    path = f"{ORDERS}/{order_id}/confirm"
    text = plain(page(admin, path))
    assert "Codes 40 45" in text and "Ende 31.07.2027 31.07.2027" in text
    assert "Beginn 01.08.2026 01.08.2026" in text
    assert repo.get_order(order_id).status == OrderStatus.draft
    shown = hidden_of(admin.get(path).text)
    assert led_to(post(admin, path, **shown)) == f"{ORDERS}/{order_id}"
    assert repo.get_order(order_id).status == OrderStatus.confirmed
    assert schools.get_school(school.id).license == SchoolLicense(45, date(2026, 8, 1), END)
    # Doppelklick
    assert led_to(post(admin, path, **shown)) == f"{ORDERS}/{order_id}"
    assert schools.get_school(school.id).license.seats == 45


def test_confirm_names_a_start_in_the_future(admin, repo, school):
    content = replace(CONTENT, starts_on=date(2027, 8, 1), ends_on=date(2028, 7, 31))
    text = page(admin, f"{ORDERS}/{repo.create_order(school.id, content).id}/confirm")
    assert "beginnt erst am 01.08.2027" in text and "keine Lizenz" in text


RENEWAL = {"starts_on": date(2027, 8, 1), "ends_on": date(2028, 7, 31)}


def test_confirm_warns_when_a_later_start_already_cuts_the_codes(admin, repo, schools, school):
    schools.set_license(school.id, SchoolLicense(40, date(2026, 8, 1), END))
    path = f"{ORDERS}/{repo.create_order(school.id, replace(CONTENT, seats=10, **RENEWAL)).id}/confirm"
    text = page(admin, path)
    for part in (
        "Die neue Zahl gilt ab sofort, nicht erst ab 01.08.2027.",
        "Statt 40 Codes hat die Schule dann nur noch 10 Codes.",
        "Nimm den Auftrag erst am 01.08.2027 an",
    ):
        assert part in plain(text)
    # Nur ein Hinweis
    assert primary(text) == ["Auftrag annehmen"]
    led_to(submit(admin, path))
    assert schools.get_school(school.id).license.seats == 10


def test_confirm_names_the_day_when_the_cut_license_has_not_begun(admin, repo, schools, school):
    schools.set_license(school.id, SchoolLicense(40, date(2027, 2, 1), END))
    order = repo.create_order(school.id, replace(CONTENT, seats=10, **RENEWAL))
    text = plain(page(admin, f"{ORDERS}/{order.id}/confirm"))
    assert "Die neue Zahl gilt ab 01.02.2027, nicht erst ab 01.08.2027." in text


@pytest.mark.parametrize(
    ("running", "changes"),
    [
        ((40, date(2026, 8, 1), END), {"seats": 40, **RENEWAL}),  # gleich viele
        ((40, date(2026, 8, 1), END), {"seats": 41, **RENEWAL}),
        ((40, date(2026, 8, 1), END), {"seats": 10, "starts_on": date(2027, 2, 1)}),  # kommt dazu
        (
            (40, date(2026, 8, 1), END),
            {"seats": 10, "starts_on": date(2027, 1, 1), "ends_on": date(2028, 7, 31)},
        ),
        ((40, date(2026, 1, 1), date(2026, 12, 31)), {"seats": 10, **RENEWAL}),  # vorbei, gilt erst dann
        (None, {"seats": 10, **RENEWAL}),
    ],
)
def test_confirm_does_not_warn_without_a_cut(admin, repo, schools, school, running, changes):
    if running:
        schools.set_license(school.id, SchoolLicense(*running))
    order = repo.create_order(school.id, replace(CONTENT, **changes))
    assert "Die neue Zahl gilt" not in plain(page(admin, f"{ORDERS}/{order.id}/confirm"))


def test_confirm_says_when_the_license_stays(admin, repo, schools, school, order):
    repo.confirm(order.id)
    schools.set_license(school.id, SchoolLicense(3, date(2027, 1, 1), END))
    repo.update_order(order.id, replace(CONTENT, seats=10))
    text = page(admin, f"{ORDERS}/{order.id}/confirm")
    assert "ändert sich nicht" in text and "von Hand" in text
    assert f'href="{SCHOOLS}/{school.id}/license"' in text
    # Unverändert erneut annehmen: kein Vermerk „von Hand“, aber weniger Codes als im Auftrag
    repo.update_order(order.id, CONTENT)
    text = page(admin, f"{ORDERS}/{order.id}/confirm")
    assert (
        "ändert sich nicht" in text and "3 Codes" in text and f'href="{SCHOOLS}/{school.id}/license"' in text
    )


def test_confirm_says_why_the_license_stays(admin, repo, schools, school, order):
    path = f"{ORDERS}/{order.id}/confirm"
    repo.confirm(order.id)
    repo.update_order(order.id, replace(CONTENT, note="Anders"))
    text = page(admin, path)
    assert "schon eingetragen" in text and "von Hand" not in text
    repo.confirm(repo.create_order(school.id, replace(CONTENT, seats=9, ends_on=date(2028, 7, 31))).id)
    repo.update_order(order.id, replace(CONTENT, seats=7))
    text = page(admin, path)
    assert "später angenommener Auftrag" in text and "schon eingetragen" not in text
    schools.set_license(school.id, SchoolLicense(3, date(2027, 1, 1), END))
    text = page(admin, path)
    assert "von Hand" in text and "später angenommener Auftrag" not in text


@pytest.mark.parametrize("later", [False, True])
def test_confirm_blames_no_later_order_without_reason(admin, repo, schools, school, order, later):
    """Ein anderer Beginn ändert eine laufende Lizenz nie, ob danach noch ein Auftrag kam oder nicht."""
    schools.set_license(school.id, SchoolLicense(40, date(2026, 8, 1), END))
    repo.confirm(order.id)
    if later:
        repo.confirm(repo.create_order(school.id, CONTENT).id)
    repo.update_order(order.id, replace(CONTENT, starts_on=date(2027, 2, 1)))
    text = page(admin, f"{ORDERS}/{order.id}/confirm")
    assert "ändert sich nicht" in text and "derselben Lizenz" in text
    assert "später angenommener Auftrag" not in text and "schon eingetragen" not in text


def test_withdrawn_order_names_its_acceptance_as_history(admin, repo, order):
    path = f"{ORDERS}/{order.id}"
    repo.confirm(order.id)
    assert "Angenommen am 01.01.2027" in plain(page(admin, path))
    repo.decline(order.id)
    text = plain(page(admin, path))
    assert "War angenommen am 01.01.2027" in text and "Angenommen am" not in text


def test_order_page_marks_the_surcharge_line(admin, repo, order):
    text = plain(page(admin, f"{ORDERS}/{order.id}"))
    assert text.count("Zählt zum Mindestbetrag") == 1
    assert text.index("Zuschlag") < text.index("Zählt zum Mindestbetrag")


def test_confirm_names_a_different_end(admin, repo, schools, school):
    schools.set_license(school.id, SchoolLicense(40, date(2026, 8, 1), date(2027, 12, 31)))
    text = page(admin, f"{ORDERS}/{repo.create_order(school.id, CONTENT).id}/confirm")
    assert "endet am 31.12.2027" in text and f'href="{SCHOOLS}/{school.id}/license"' in text


def test_too_many_codes_on_confirm(admin, repo, schools, school, order):
    schools.set_license(school.id, SchoolLicense(998, date(2026, 8, 1), END))
    path = f"{ORDERS}/{order.id}/confirm"
    before = state_of(admin)
    text = page(admin, path)
    assert "1000 Codes" in text and primary(text) == []
    # Die Seite bietet den Schritt nicht an; trotzdem abgeschickt, ändert er nichts
    seen = license_fingerprint(schools.get_school(school.id).license, repo.license_after_confirm(order.id))
    r = post(admin, path, version=str(repo.get_order(order.id).revision), license_seen=seen)
    assert r.status_code == 409 and "1000 Codes" in r.text
    assert state_of(admin) == before


def test_too_many_codes_on_decline(admin, repo, schools, school):
    """Fällt die Verlängerung weg, zählen ihre Nachbestellungen zur früheren Lizenz und sprengen sie."""
    next_year = {"starts_on": date(2027, 8, 1), "ends_on": date(2028, 7, 31)}
    big = repo.create_order(school.id, replace(CONTENT, seats=900, ends_on=date(2028, 7, 31)))
    repo.confirm(big.id)
    renewal = repo.create_order(school.id, replace(CONTENT, seats=10, ends_on=date(2028, 12, 31)))
    repo.confirm(renewal.id)
    more = repo.create_order(school.id, replace(CONTENT, seats=200, **next_year))
    repo.confirm(more.id)
    repo.update_order(renewal.id, replace(CONTENT, seats=11, ends_on=date(2028, 12, 31)))
    before = state_of(admin)
    path = f"{ORDERS}/{renewal.id}/decline"
    assert "1000 Codes" in page(admin, path)
    # Die Seite bietet den Schritt nicht an; trotzdem abgeschickt, ändert er nichts
    seen = license_fingerprint(schools.get_school(school.id).license, repo.license_after_decline(renewal.id))
    r = post(admin, path, version=str(repo.get_order(renewal.id).revision), license_seen=seen)
    assert r.status_code == 409 and "1000 Codes" in r.text
    assert state_of(admin) == before


def test_decline_shows_what_happens_to_the_codes(admin, repo, schools, school, order):
    path = f"{ORDERS}/{order.id}/decline"
    assert "Die Lizenz bleibt, wie sie ist." in page(admin, path)
    repo.confirm(order.id)
    repo.update_order(order.id, replace(CONTENT, seats=6))
    text = plain(page(admin, path))
    assert "Codes 5 –" in text and "keine Lizenz" in text
    assert schools.get_school(school.id).license is not None
    assert led_to(submit(admin, path)) == f"{ORDERS}/{order.id}"
    assert schools.get_school(school.id).license is None


def test_decline_after_a_hand_edit_says_so(admin, repo, schools, school, order):
    repo.confirm(order.id)
    schools.set_license(school.id, SchoolLicense(3, date(2027, 1, 1), END))
    repo.update_order(order.id, replace(CONTENT, seats=6))
    text = page(admin, f"{ORDERS}/{order.id}/decline")
    assert "von Hand" in text and f'href="{SCHOOLS}/{school.id}/license"' in text


def test_damaged_order_is_named_and_can_be_repaired(admin, repo, school, order):
    broken = repo.create_order(school.id, CONTENT)
    damage(admin, broken.id)
    for method, step in (("get", "confirm"), ("post", "confirm")):
        path = f"{ORDERS}/{order.id}/{step}"
        r = admin.get(path) if method == "get" else submit(admin, path, version="0")
        assert r.status_code == 409 and f'href="{ORDERS}/{broken.id}"' in r.text and "beschädigt" in r.text
    text = page(admin, f"{ORDERS}/{broken.id}")
    assert "beschädigt" in text and f'href="{ORDERS}/{broken.id}/edit"' in text
    for path in ("draft.pdf", "quote", "decline"):
        r = admin.get(f"{ORDERS}/{broken.id}/{path}")
        assert r.status_code == 409 and "beschädigt" in r.text, path
    assert "beschädigt" in page(admin, f"{SCHOOLS}/{school.id}")
    page(admin, f"{ORDERS}/{broken.id}/edit")
    r = submit(admin, f"{ORDERS}/{broken.id}/edit", **ORDER_FORM)
    assert led_to(r) == f"{ORDERS}/{broken.id}"
    text = page(admin, r.headers["location"])
    # Er war nie angenommen, also ist an der Lizenz nichts zu prüfen
    assert "Der Auftrag ist neu eingetragen." in text and LOST not in plain(text)
    assert LOST not in plain(page(admin, f"{ORDERS}/{order.id}/confirm"))


LOST = "Dieser Auftrag war schon angenommen, aber sein Eintrag in der Lizenz ist verloren gegangen."


@pytest.mark.parametrize("quoted", [False, True])
def test_repaired_order_with_lost_entry_asks_to_check_the_license(
    admin, repo, schools, school, order, quoted
):
    """Annehmen zählte doppelt, Ablehnen ließe die Codes stehen: Beides sagen alle drei Seiten vorher."""
    path = f"{ORDERS}/{order.id}"
    repo.confirm(order.id)
    damage(admin, order.id)
    page(admin, f"{path}/edit")
    assert led_to(submit(admin, f"{path}/edit", **ORDER_FORM)) == path
    if quoted:
        repo.quote(order.id, date(2027, 2, 1), lambda number: b"x")
    for step in ("", "/confirm", "/decline"):
        text = page(admin, path + step)
        assert LOST in plain(text) and "zweites Mal" in plain(text), step
        assert f'<a href="{SCHOOLS}/{school.id}/license">Lizenz ändern</a>' in text
    text = plain(page(admin, path))
    assert "Nimm ihn wieder an" not in text and "Codes gelten" not in text
    assert "Lizenz prüfen" in plain(page(admin, "/admin/invoices?state=unissued"))

    # Nach dem Annehmen gibt es wieder einen Eintrag
    led_to(submit(admin, f"{path}/confirm"))
    assert schools.get_school(school.id).license.seats == 2 * CONTENT.seats
    assert LOST not in plain(page(admin, path)) and LOST not in plain(page(admin, f"{path}/decline"))


# --- Schulseite ---


def test_school_page_lists_five_orders(admin, repo, school):
    path = f"{SCHOOLS}/{school.id}"
    assert primary(page(admin, path)) == ["Rechnung erstellen"] and "Noch kein Auftrag" in page(admin, path)
    orders = [repo.create_order(school.id, CONTENT) for _ in range(7)]
    text = page(admin, path)
    assert text.index('id="h-license"') < text.index('id="h-orders"') < text.index('id="h-billing"')
    assert [f"{ORDERS}/{order.id}" in text for order in orders] == [False] * 2 + [True] * 5
    assert "orders=all" in text
    assert all(f"{ORDERS}/{order.id}" in page(admin, f"{path}?orders=all") for order in orders)


def test_school_without_recipient_is_not_offered_an_invoice(admin, schools, school):
    schools.set_billing_party(school.id, None)
    assert "Rechnung erstellen" not in primary(page(admin, f"{SCHOOLS}/{school.id}"))


def test_billing_list_shows_the_street(admin, schools, school):
    party = schools.get_billing_party(school.billing_party_id)
    schools.update_billing_party(party.id, replace(party.content, address_extra="Amt für Schulen"))
    text = page(admin, "/admin/billing")
    assert "Musterweg 1" in text and "Amt für Schulen" not in text
    schools.update_billing_party(party.id, BillingContent("Träger", city="Musterstadt", postcode="12345"))
    assert "12345 Musterstadt" in page(admin, "/admin/billing")


# --- Einstellungen ---


def test_settings_link_to_billing(admin, admin_without_factor):
    assert f'href="{BILLING}"' in page(admin, SETTINGS)


def test_seller_round_trip_and_errors(admin, repo):
    path = f"{BILLING}/seller"
    assert "Noch kein Absender" in page(admin, BILLING)
    r = post(admin, path, **{**SELLER_FORM, "iban": "DE03 1203 0000 0000 2020 51"})
    assert r.status_code == 422 and 'id="iban-error"' in r.text and 'value="Musterbank"' in r.text
    assert repo.get_seller() is None
    assert led_to(post(admin, path, **SELLER_FORM)) == BILLING
    assert repo.get_seller() == replace(SELLER, name="Max Mustermann")
    text = page(admin, BILLING)
    assert "DE02 1203 0000 0000 2020 51" in text and "12/345/67890" in text
    assert form_of(page(admin, path))["iban"] == "DE02 1203 0000 0000 2020 51"


@pytest.mark.parametrize(
    ("changes", "field"),
    [
        ({"tax_number": ""}, "tax_number"),
        ({"tax_number": "12"}, "tax_number"),
        ({"vat_id": "DE12"}, "vat_id"),
        ({"phone": "ja"}, "phone"),
        ({"email": ""}, "email"),
        ({"postcode": "1234"}, "postcode"),
        ({"name": "Max 😀"}, "name"),
        ({"bank": ""}, "bank"),
        ({"iban": "x"}, "iban"),
    ],
)
def test_seller_rules(changes, field):
    seller, errors = parse_seller({**SELLER_FORM, **changes})
    assert seller is None and list(errors) == [field]


def test_vat_id_replaces_the_tax_number():
    seller, errors = parse_seller({**SELLER_FORM, "tax_number": "", "vat_id": "de 123 456 789"})
    assert not errors and seller.vat_id == "DE123456789"


PRICING_FORM = {
    "up_to_1": "10",
    "tier_price_1": "9,90",
    "up_to_2": "",
    "tier_price_2": "4.90",
    "minimum": "99",
}


def test_pricing_round_trip(admin, repo):
    path = f"{BILLING}/pricing"
    assert led_to(post(admin, path, **form_of(page(admin, path)))) == BILLING
    assert repo.get_pricing() == (DEFAULT_TIERS, DEFAULT_MINIMUM)
    assert led_to(post(admin, path, **PRICING_FORM)) == BILLING
    assert repo.get_pricing() == ((PriceTier(10, D("9.90")), PriceTier(None, D("4.90"))), D("99"))
    text = plain(page(admin, BILLING))
    assert "Codes 1 bis 10 9,90 €" in text and "ab Code 11 4,90 €" in text and "99,00 €" in text


@pytest.mark.parametrize(
    ("changes", "field"),
    [
        ({"up_to_2": "20"}, "up_to_2"),  # keine offene letzte Stufe
        ({"up_to_1": ""}, "up_to_1"),  # offen, aber nicht die letzte
        ({"up_to_2": "10", "tier_price_3": "3"}, "up_to_2"),  # nicht aufsteigend
        ({"up_to_2": "", "tier_price_2": "", "tier_price_3": "3"}, "up_to_2"),  # Lücke
        ({"tier_price_1": ""}, "tier_price_1"),
        ({"up_to_1": "0"}, "up_to_1"),
        ({"up_to_1": "1,5"}, "up_to_1"),
        ({"tier_price_1": "1000"}, "tier_price_1"),
        ({"minimum": "-1"}, "minimum"),
    ],
)
def test_pricing_rules(changes, field):
    parsed, errors = parse_pricing({**PRICING_FORM, **changes})
    assert parsed is None and list(errors) == [field]


def test_empty_pricing_is_rejected():
    assert list(parse_pricing({"minimum": "99"})[1]) == ["tier_price_1"]


def test_tax_mode_change_lists_open_quotes(admin, repo, school, order):
    repo.quote(order.id, date(2027, 2, 1), lambda number: b"%PDF")
    path = f"{BILLING}/tax-mode"
    assert "Rechnungen ab diesem Tag" in page(admin, path)
    assert f"{ORDERS}/{order.id}" not in page(admin, BILLING)
    r = post(admin, path, valid_from="2027-02-01", mode="standard")
    assert led_to(r) == BILLING and repo.list_tax_modes() == [(date(2027, 2, 1), TaxMode.standard)]
    text = page(admin, r.headers["location"])
    assert f'href="{ORDERS}/{order.id}"' in text and "AN-2027-0001" in text
    assert "01.02.2027" in text and "Regelbesteuerung" in text and "Kleinunternehmer" in text


def test_tax_mode_notice_separates_now_from_later(admin, repo, order):
    repo.quote(order.id, date(2027, 2, 1), lambda number: b"%PDF")
    repo.add_tax_mode(date(2027, 2, 1), TaxMode.standard)
    text = plain(page(admin, BILLING))
    assert "betroffen ab 01.02.2027" in text and "gilt schon" not in text
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    text = plain(page(admin, BILLING))
    assert "gilt schon" in text and "betroffen ab" not in text


def test_tax_mode_after_the_last_invoice_only(admin, repo, school):
    invoice(repo, school, CONTENT)
    r = post(admin, f"{BILLING}/tax-mode", valid_from="2027-01-01", mode="standard")
    assert r.status_code == 422 and 'id="valid_from-error"' in r.text
    assert "Die letzte Rechnung ist vom 01.01.2027; wähl einen Tag danach." in r.text
    assert repo.list_tax_modes() == []


def test_small_setting_forms(admin, repo):
    assert led_to(post(admin, f"{BILLING}/due-days", due_days="14")) == BILLING
    assert repo.get_due_days() == 14 and "14 Tage" in page(admin, BILLING)
    assert post(admin, f"{BILLING}/due-days", due_days="0").status_code == 422
    assert led_to(post(admin, f"{BILLING}/revenue/2026", amount="1234,5")) == BILLING
    assert repo.external_revenue(2026) == D("1234.50") and "1.234,50 €" in page(admin, BILLING)
    assert value_of(page(admin, f"{BILLING}/revenue/2026"), "amount") == "1234,50"
    assert post(admin, f"{BILLING}/revenue/2026", amount="1.234,50").status_code == 422
    assert repo.external_revenue(2026) == D("1234.50")


def test_small_parsers():
    assert parse_due_days({"due_days": "121"})[1].keys() == {"due_days"}
    assert parse_revenue({"amount": "-1"})[1].keys() == {"amount"}
    assert parse_tax_mode({"valid_from": "2027-01-01", "mode": "x"})[1].keys() == {"mode"}
    assert parse_new_order({**TERM, "ends_on": "2026-01-01"})[1].keys() == {"ends_on"}


# --- Datenhygiene ---


def test_no_names_in_location_title_or_log(admin, repo, school, caplog):
    caplog.set_level(logging.DEBUG)
    repo.set_seller(SELLER)
    order_id = create(admin, school)
    path = f"{ORDERS}/{order_id}"
    answers = [
        submit(admin, f"{path}/edit", **{**ORDER_FORM, "item_1": "Haselmaus"}),
        submit(admin, f"{path}/quote", valid_until="2027-02-01"),
        submit(admin, f"{path}/confirm"),
    ]
    for answer in answers:
        assert re.fullmatch(rf"{path}(\?\w+=\w+)?", answer.headers["location"])
    titles = [
        re.search("<title>(.*?)</title>", admin.get(p).text).group(1)
        for p in (path, f"{path}/edit", NEW_ORDER.format(school_id=school.id))
    ]
    for text in (*titles, caplog.text, " ".join(entry.subject for entry in repo.list_log(50))):
        for secret in ("Musterschule", "Schulträger", "Haselmaus", "Mustermann"):
            assert secret not in text


# --- Verlauf der Einstellungen ---


def test_settings_page_shows_its_latest_changes(admin, repo, school, order, clock):
    assert 'id="h-log"' not in page(admin, BILLING)
    repo.set_due_days(14)
    repo.add_tax_mode(date(2027, 2, 1), TaxMode.standard)
    repo.set_external_revenue(2026, D("1234.56"))
    repo.set_pricing(DEFAULT_TIERS, DEFAULT_MINIMUM)
    repo.confirm(order.id)  # gehört nicht hierher
    clock.now += timedelta(minutes=5)
    led_to(post(admin, f"{BILLING}/seller", **SELLER_FORM))
    text = page(admin, BILLING)
    log = plain(text[text.index('id="h-log"') :])
    entries = [
        "Absender geändert 01.01.2027, 10:05 Uhr",
        "Preisstaffel geändert 01.01.2027, 10:00 Uhr",
        "Umsatz außerhalb für 2026 geändert",
        "Steuerart ab 01.02.2027 eingetragen",
        "Zahlungsziel geändert",
    ]
    places = [log.index(entry) for entry in entries]
    assert places == sorted(places)
    assert "order_confirmed" not in log and "1.234,56" not in log and str(order.id) not in log


def test_settings_log_is_limited(admin, repo, school):
    for days in range(1, 31):
        repo.set_due_days(days)
    assert page(admin, BILLING).count("Zahlungsziel geändert") == 20
