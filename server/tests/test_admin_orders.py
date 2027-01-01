"""Aufträge und Einstellungen zu Rechnungen in der Verwaltung (FR-18.8)."""

import html
import logging
import re
from collections.abc import Iterator
from dataclasses import replace
from datetime import UTC, date, datetime
from decimal import Decimal
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from test_admin_feedback import post
from test_admin_overview import enable_factor, log_in
from test_admin_schools import value_of
from test_invoice_repository import CONTENT, SELLER, renderer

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
from frontstage_service.invoices.models import LineItem, OrderStatus, TaxMode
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
    f"{ORDERS}/{{order_id}}/draft.pdf",
    f"{ORDERS}/{{order_id}}/quote.pdf",
    BILLING,
    f"{BILLING}/seller",
    f"{BILLING}/tax-mode",
    f"{BILLING}/pricing",
    f"{BILLING}/due-days",
    f"{BILLING}/revenue/{{year}}",
]
POST_PATHS = [path for path in GET_PATHS if path.endswith(("/edit", "/quote", "/confirm", "/decline"))] + [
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
        for name, value in re.findall(r'<input id="\w+" name="(\w+)"[^>]* value="([^"]*)"', text)
    }
    for name, body in re.findall(r'<select id="\w+" name="(\w+)".*?>(.*?)</select>', text, re.S):
        chosen = re.search(r'<option value="(\w*)" selected', body) or re.search(r'value="(\w*)"', body)
        form[name] = chosen.group(1)
    for name, body in re.findall(r'<textarea id="\w+" name="(\w+)"[^>]*>(.*?)</textarea>', text, re.S):
        form[name] = html.unescape(body)
    return form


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
    saved = post(admin, f"{ORDERS}/{second}/edit", **form_of(page(admin, f"{ORDERS}/{second}/edit")))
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
    assert led_to(post(admin, path, **form)) == f"{ORDERS}/{order.id}"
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
    led_to(post(admin, f"{ORDERS}/{order.id}/edit", **form))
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
    led_to(post(admin, f"{ORDERS}/{order.id}/edit", **form))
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
        assert led_to(post(admin, f"{path}/confirm")) == path
        if repo.get_order(order.id).status == OrderStatus.draft:
            repo.confirm(order.id)
    assert admin.get(f"{path}/draft.pdf").status_code == 200


def test_steps_that_no_longer_fit_lead_back(admin, repo, order):
    repo.set_seller(SELLER)
    path = f"{ORDERS}/{order.id}"
    repo.confirm(order.id)
    repo.issue(order.id, renderer())
    before = state_of(admin)
    for step in ("edit", "quote", "confirm", "decline"):
        assert led_to(admin.get(f"{path}/{step}")) == path
        r = post(admin, f"{path}/{step}", **ORDER_FORM, valid_until="2027-02-01")
        assert led_to(r) == path
    assert state_of(admin) == before
    assert "inzwischen" in page(admin, r.headers["location"])


# --- Angebot und Vorschau ---


def test_quote_is_issued_and_downloaded(admin, repo, order):
    repo.set_seller(SELLER)
    path = f"{ORDERS}/{order.id}"
    assert value_of(page(admin, f"{path}/quote"), "valid_until") == "2027-01-31"
    assert led_to(post(admin, f"{path}/quote", valid_until="2027-02-15")) == path
    assert repo.get_order(order.id).quote_valid_until == date(2027, 2, 15)
    r = admin.get(f"{path}/quote.pdf")
    assert r.status_code == 200 and r.content.startswith(b"%PDF")
    assert r.headers["content-type"] == "application/pdf" and r.headers["cache-control"] == "no-store"
    assert r.headers["content-disposition"] == 'attachment; filename="AN-2027-0001.pdf"'
    assert r.headers["x-content-type-options"] == "nosniff"

    form = {**form_of(page(admin, f"{path}/edit")), "price_1": "8"}
    assert led_to(post(admin, f"{path}/edit", **form)) == path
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


def test_confirmed_order_can_be_reopened_and_declined(admin, repo, schools, school):
    """Rücktritt der Schule: auch ohne Änderung führt Speichern zurück zum Entwurf."""
    order_id = create(admin, school)
    repo.confirm(order_id)
    path = f"{ORDERS}/{order_id}"
    led_to(post(admin, f"{path}/edit", **form_of(page(admin, f"{path}/edit"))))
    assert repo.get_order(order_id).status == OrderStatus.draft
    assert led_to(post(admin, f"{path}/decline")) == path
    assert schools.get_school(school.id).license is None


@pytest.mark.parametrize("day", ["", "2026-12-31", "2028-01-02"])
def test_quote_needs_a_sensible_day(admin, repo, order, day):
    repo.set_seller(SELLER)
    r = post(admin, f"{ORDERS}/{order.id}/quote", valid_until=day)
    assert r.status_code == 422 and 'id="valid_until-error"' in r.text
    assert repo.get_order(order.id) == order


def test_quote_without_seller_explains(admin, repo, order):
    path = f"{ORDERS}/{order.id}/quote"
    text = page(admin, path)
    assert f'href="{BILLING}/seller"' in text and primary(text) == []
    assert post(admin, path, valid_until="2027-02-01").status_code == 409
    assert repo.get_order(order.id) == order


def test_unprintable_stored_text_becomes_a_message(admin, repo, schools, school, order, caplog):
    caplog.set_level(logging.DEBUG)
    repo.set_seller(SELLER)
    party = schools.get_billing_party(school.billing_party_id)
    schools.update_billing_party(party.id, replace(party.content, name="Haselmaus 😀"))
    r = post(admin, f"{ORDERS}/{order.id}/quote", valid_until="2027-02-01")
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
    assert led_to(post(admin, path)) == f"{ORDERS}/{order_id}"
    assert repo.get_order(order_id).status == OrderStatus.confirmed
    assert schools.get_school(school.id).license == SchoolLicense(45, date(2026, 8, 1), END)
    # Doppelklick
    assert led_to(post(admin, path)) == f"{ORDERS}/{order_id}"
    assert schools.get_school(school.id).license.seats == 45


def test_confirm_names_a_start_in_the_future(admin, repo, school):
    content = replace(CONTENT, starts_on=date(2027, 8, 1), ends_on=date(2028, 7, 31))
    text = page(admin, f"{ORDERS}/{repo.create_order(school.id, content).id}/confirm")
    assert "beginnt erst am 01.08.2027" in text and "keine Lizenz" in text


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
    r = post(admin, path)
    assert r.status_code == 409 and "1000 Codes" in r.text
    assert state_of(admin) == before


def test_too_many_codes_on_decline(admin, repo, school):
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
    r = post(admin, path)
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
    assert led_to(post(admin, path)) == f"{ORDERS}/{order.id}"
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
        r = admin.get(path) if method == "get" else post(admin, path)
        assert r.status_code == 409 and f'href="{ORDERS}/{broken.id}"' in r.text and "beschädigt" in r.text
    text = page(admin, f"{ORDERS}/{broken.id}")
    assert "beschädigt" in text and f'href="{ORDERS}/{broken.id}/edit"' in text
    for path in ("draft.pdf", "quote", "decline"):
        r = admin.get(f"{ORDERS}/{broken.id}/{path}")
        assert r.status_code == 409 and "beschädigt" in r.text, path
    assert "beschädigt" in page(admin, f"{SCHOOLS}/{school.id}")
    page(admin, f"{ORDERS}/{broken.id}/edit")
    r = post(admin, f"{ORDERS}/{broken.id}/edit", **ORDER_FORM)
    assert led_to(r) == f"{ORDERS}/{broken.id}"
    text = page(admin, r.headers["location"])
    assert "doppelt" in text and f'href="{SCHOOLS}/{school.id}/license"' in text
    page(admin, f"{ORDERS}/{order.id}/confirm")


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
        post(admin, f"{path}/edit", **{**ORDER_FORM, "item_1": "Haselmaus"}),
        post(admin, f"{path}/quote", valid_until="2027-02-01"),
        post(admin, f"{path}/confirm"),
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
