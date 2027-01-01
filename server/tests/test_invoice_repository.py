"""Rechnungen in der Datenbank: lückenlose Nummern, eingefroren, verschlüsselt, mit Protokoll."""

import json
import logging
import sqlite3
import threading
import time
from collections.abc import Callable, Iterator
from contextlib import closing
from dataclasses import replace
from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

import pytest

from frontstage_service import db as database
from frontstage_service.crypto import ContentCipher, invoice_context, order_context
from frontstage_service.db import DATABASE_NAME, open_connection
from frontstage_service.deps import get_invoice_repository
from frontstage_service.invoices.models import (
    InvoiceDocument,
    InvoiceKind,
    LineItem,
    OrderContent,
    OrderStatus,
    RenderedInvoice,
    Seller,
    TaxMode,
)
from frontstage_service.invoices.pricing import DEFAULT_MINIMUM, DEFAULT_TIERS, PriceTier
from frontstage_service.invoices.repository import (
    AlreadyCancelled,
    DamagedInvoice,
    DamagedOrder,
    InvoiceRepository,
    OrderLocked,
    TaxModeLocked,
)
from frontstage_service.main import create_app
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import SettingsError

D = Decimal
KEY = bytes(range(32))
OTHER_KEY = bytes(range(1, 33))
END = date(2027, 7, 31)

SELLER = Seller(
    name="Max Mustermann",
    street="Musterweg 1",
    postcode="12345",
    city="Musterstadt",
    contact="Max Mustermann",
    phone="+49 30 1234567",
    email="rechnung@example.com",
    tax_number="12/345/67890",
    vat_id="",
    iban="DE02120300000000202051",
    bank="Musterbank",
)
RECIPIENT = BillingContent(
    name="Schulträger Haselmaus", street="Musterweg 2", postcode="12345", city="Musterstadt"
)
CONTENT = OrderContent(
    lines=(LineItem("Jahreslizenz Zitronenfalter", D(5), D("9.90")), LineItem("Zuschlag", D(1), D("49.50"))),
    discount_percent=D("2.5"),
    seats=5,
    starts_on=date(2027, 1, 15),
    ends_on=END,
    surcharge=D("49.50"),
    note="Hinweis",
)


@pytest.fixture
def clock(clock):
    clock.now = datetime(2027, 1, 15, 9, 0, tzinfo=UTC)
    return clock


@pytest.fixture
def data_dir(settings) -> Path:
    return settings.data_dir


@pytest.fixture
def connection(data_dir) -> Iterator[sqlite3.Connection]:
    connection = database.connect(data_dir)
    yield connection
    connection.close()


@pytest.fixture
def repo(connection, clock) -> InvoiceRepository:
    return InvoiceRepository(connection, clock, ContentCipher(KEY))


@pytest.fixture
def schools(connection, clock) -> SchoolRepository:
    return SchoolRepository(connection, clock, ContentCipher(KEY))


@pytest.fixture
def school(schools):
    return schools.create_school(SchoolContent(name="Musterschule"))


def renderer(content=CONTENT, mode=TaxMode.small_business) -> Callable[[str, date], RenderedInvoice]:
    def render(number: str, day: date) -> RenderedInvoice:
        document = InvoiceDocument(
            kind=InvoiceKind.invoice,
            number=number,
            issued_on=day,
            due_on=date(2027, 2, 14),
            seller=SELLER,
            recipient=RECIPIENT,
            customer_number="K-1",
            content=content,
            tax_mode=mode,
        )
        return RenderedInvoice(document, b"%PDF Haselmaus " + number.encode(), b"<xml>Haselmaus</xml>")

    return render


def cancel_renderer(invoice) -> Callable[[str, date], RenderedInvoice]:
    return lambda number, day: RenderedInvoice(
        invoice.document.cancelled_by(number, day), b"%PDF Storno", b"<storno/>"
    )


def confirmed(repo, school, content=CONTENT):
    return repo.confirm(repo.create_order(school.id, content).id)


def issued(repo, school, content=CONTENT):
    return repo.issue(confirmed(repo, school, content).id, renderer(content))


def actions(repo) -> list[tuple[str, str]]:
    return [(entry.action, entry.subject) for entry in reversed(repo.list_log(100))]


def dump(connection) -> list[str]:
    return list(connection.iterdump())


def add_expired(connection, source, number: str, **changes) -> str:
    """Kopie einer Rechnung mit abgelaufener Frist; der Auftrag bleibt derselbe."""
    row = dict(connection.execute("SELECT * FROM invoices WHERE id = ?", (str(source.id),)).fetchone())
    row |= {"id": str(uuid4()), "number": number, "retention_until": "2020-12-31"} | changes
    plain = ContentCipher(KEY).decrypt_text(row["content"], invoice_context(source.id, "content"))
    row["content"] = ContentCipher(KEY).encrypt_text(plain, invoice_context(row["id"], "content"))
    marks = ", ".join("?" * len(row))
    connection.execute(
        f"INSERT INTO invoices ({', '.join(row)}) VALUES ({marks})",  # noqa: S608
        tuple(row.values()),
    )
    return row["id"]


# --- Einstellungen ---


def test_settings_start_with_defaults(repo):
    assert repo.get_seller() is None
    assert repo.get_pricing() == (DEFAULT_TIERS, DEFAULT_MINIMUM)
    assert repo.get_due_days() == 30
    assert repo.tax_mode_on(date(2027, 1, 1)) == TaxMode.small_business
    assert repo.external_revenue(2027) == D("0.00")


def test_settings_round_trip_and_are_logged(repo):
    tiers = (PriceTier(5, D("10.00")), PriceTier(None, D("8.50")))
    repo.set_seller(SELLER)
    repo.set_pricing(tiers, D("50.00"))
    repo.set_due_days(14)
    repo.set_external_revenue(2027, D("1234.56"))
    repo.set_external_revenue(2027, D("1234.57"))
    assert repo.get_seller() == SELLER
    assert repo.get_pricing() == (tiers, D("50.00"))
    assert repo.get_due_days() == 14
    assert repo.external_revenue(2027) == D("1234.57") and repo.external_revenue(2026) == 0
    assert actions(repo) == [
        ("seller_changed", "billing_settings"),
        ("pricing_changed", "billing_settings"),
        ("due_days_changed", "billing_settings"),
        ("external_revenue_changed", "2027"),
        ("external_revenue_changed", "2027"),
    ]


def test_damaged_settings_do_not_block(repo, connection):
    repo.set_seller(SELLER)
    connection.execute("UPDATE billing_settings SET seller = 'fsv1:AAAA', pricing = 'fsv1:AAAA'")
    assert repo.get_seller() is None
    assert repo.get_pricing() == (DEFAULT_TIERS, DEFAULT_MINIMUM)


def test_tax_mode_follows_the_day_and_locks_with_an_invoice(repo, connection, school):
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.small_business)  # noch ohne Rechnung änderbar
    repo.add_tax_mode(date(2028, 1, 1), TaxMode.standard)
    assert repo.tax_mode_on(date(2027, 12, 31)) == TaxMode.small_business
    assert repo.tax_mode_on(date(2028, 1, 1)) == TaxMode.standard
    issued(repo, school)
    for statement in (
        "UPDATE tax_modes SET mode = 'standard' WHERE valid_from = '2027-01-01'",
        "DELETE FROM tax_modes WHERE valid_from = '2027-01-01'",
        "INSERT OR REPLACE INTO tax_modes VALUES ('2027-01-01', 'standard')",
        "INSERT OR REPLACE INTO tax_modes (rowid, valid_from, mode)"
        " SELECT rowid, '2099-01-01', 'standard' FROM tax_modes WHERE valid_from = '2027-01-01'",
        "INSERT INTO tax_modes VALUES ('2026-06-01', 'standard')",
        "INSERT INTO tax_modes VALUES ('2027-01-15', 'standard')",
        "UPDATE tax_modes SET valid_from = '2027-01-10' WHERE valid_from = '2028-01-01'",
        "UPDATE OR REPLACE tax_modes SET rowid = (SELECT MIN(rowid) FROM tax_modes)"
        " WHERE valid_from = '2028-01-01'",
    ):
        with pytest.raises(sqlite3.IntegrityError):
            connection.execute(statement)
    before = dump(connection)
    for day in (date(2026, 6, 1), date(2027, 1, 1), date(2027, 1, 15)):
        with pytest.raises(TaxModeLocked, match="15.01.2027"):
            repo.add_tax_mode(day, TaxMode.standard)
    assert dump(connection) == before
    repo.add_tax_mode(date(2028, 1, 1), TaxMode.small_business)
    assert repo.list_tax_modes() == [
        (date(2027, 1, 1), TaxMode.small_business),
        (date(2028, 1, 1), TaxMode.small_business),
    ]
    repo.add_tax_mode(date(2027, 1, 16), TaxMode.standard)
    assert repo.tax_mode_on(date(2027, 1, 16)) == TaxMode.standard


# --- Auftrag ---


def test_order_round_trip(repo, school):
    order = repo.create_order(school.id, CONTENT)
    assert (order.status, order.content, order.school_id) == (OrderStatus.draft, CONTENT, school.id)
    assert repo.get_order(order.id) == order and repo.get_order(uuid4()) is None
    assert repo.list_orders() == [order] == repo.list_orders(school.id)
    assert repo.list_orders(uuid4()) == []
    changed = replace(CONTENT, note="Anders")
    assert repo.update_order(order.id, changed).content == changed
    repo.delete_order(order.id)
    assert repo.list_orders() == []


def test_quote_gets_a_new_number_after_a_change(repo, school):
    order = repo.create_order(school.id, CONTENT)
    quoted = repo.quote(order.id, date(2027, 2, 15), lambda number: number.encode())
    assert (quoted.status, quoted.quote_number) == (OrderStatus.quoted, "AN-2027-0001")
    assert (quoted.quoted_on, quoted.quote_valid_until) == (date(2027, 1, 15), date(2027, 2, 15))
    assert quoted.quote_tax_mode == TaxMode.small_business
    assert repo.quote_file(order.id) == b"AN-2027-0001"
    with pytest.raises(OrderLocked):
        repo.quote(order.id, date(2027, 2, 15), lambda number: b"")
    assert repo.update_order(order.id, CONTENT).status == OrderStatus.draft
    with pytest.raises(OrderLocked):  # das Angebot ist schon draußen
        repo.delete_order(order.id)
    assert repo.quote(order.id, END, lambda number: number.encode()).quote_number == "AN-2027-0002"
    assert repo.decline(order.id).status == OrderStatus.declined
    for step in (repo.confirm, repo.decline, repo.delete_order):
        with pytest.raises(OrderLocked):
            step(order.id)


def test_failed_quote_changes_nothing(repo, connection, school):
    order = repo.create_order(school.id, CONTENT)
    before = dump(connection)

    def fail(number: str) -> bytes:
        raise ValueError("Zeichen fehlt")

    with pytest.raises(ValueError, match="Zeichen fehlt"):
        repo.quote(order.id, END, fail)
    assert dump(connection) == before
    assert repo.quote(order.id, END, lambda number: b"x").quote_number == "AN-2027-0001"


def test_damaged_order_is_listed_but_goes_no_further(repo, connection, school):
    order = repo.create_order(school.id, CONTENT)
    connection.execute("UPDATE orders SET content = 'fsv1:AAAA'")
    (listed,) = repo.list_orders()
    assert listed.damaged and listed.content is None
    with pytest.raises(DamagedOrder):
        repo.confirm(order.id)
    assert repo.get_order(order.id).status == OrderStatus.draft
    assert repo.update_order(order.id, CONTENT).content == CONTENT


def test_damaged_quote_is_reported(repo, connection, school):
    order = repo.create_order(school.id, CONTENT)
    assert repo.quote_file(order.id) is None
    repo.quote(order.id, END, lambda number: b"x")
    connection.execute("UPDATE orders SET quote_pdf = x'00'")
    with pytest.raises(DamagedOrder):
        repo.quote_file(order.id)


def test_unknown_ids(repo):
    for step in (repo.confirm, repo.decline, repo.delete_order, repo.delete_expired, repo.invoice_files):
        with pytest.raises(LookupError):
            step(uuid4())
    for step in (repo.issue, repo.cancel):
        with pytest.raises(LookupError):
            step(uuid4(), renderer())
    assert repo.get_invoice(uuid4()) is None


# --- Lizenz beim Annehmen ---


def test_confirm_enters_a_new_license(repo, schools, school):
    order = repo.create_order(school.id, CONTENT)
    expected = SchoolLicense(5, date(2027, 1, 15), END)
    assert repo.license_after_confirm(order.id) == expected
    assert schools.get_school(school.id).license is None
    order = repo.confirm(order.id)
    assert (order.status, order.confirmed_on) == (OrderStatus.confirmed, date(2027, 1, 15))
    assert schools.get_school(school.id).license == expected
    with pytest.raises(OrderLocked):
        repo.confirm(order.id)
    assert schools.get_school(school.id).license == expected


def test_additional_codes_are_added_once_to_the_running_license(repo, schools, school):
    schools.set_license(school.id, SchoolLicense(40, date(2026, 9, 1), END))
    order = confirmed(repo, school)
    assert schools.get_school(school.id).license == SchoolLicense(45, date(2026, 9, 1), END)
    # Ändern und erneut annehmen zählt die Codes des Auftrags nicht doppelt
    order = repo.update_order(order.id, replace(CONTENT, seats=7))
    assert (order.status, order.confirmed_on) == (OrderStatus.draft, None)
    with pytest.raises(OrderLocked):
        repo.delete_order(order.id)
    repo.confirm(order.id)
    assert schools.get_school(school.id).license.seats == 47


def test_renewal_keeps_the_start(repo, schools, school):
    schools.set_license(school.id, SchoolLicense(40, date(2026, 9, 1), END))
    confirmed(repo, school, replace(CONTENT, seats=30, starts_on=date(2027, 8, 1), ends_on=date(2028, 7, 31)))
    assert schools.get_school(school.id).license == SchoolLicense(30, date(2026, 9, 1), date(2028, 7, 31))


def test_ended_license_is_replaced_and_a_coming_one_starts_earlier(repo, schools, school):
    schools.set_license(school.id, SchoolLicense(40, date(2025, 9, 1), date(2026, 7, 31)))
    confirmed(repo, school)
    assert schools.get_school(school.id).license == SchoolLicense(5, date(2027, 1, 15), END)
    schools.set_license(school.id, SchoolLicense(40, date(2027, 2, 1), END))
    confirmed(repo, school)
    assert schools.get_school(school.id).license == SchoolLicense(45, date(2027, 1, 15), END)


def test_order_without_codes_leaves_the_license_alone(repo, schools, school):
    confirmed(repo, school, replace(CONTENT, seats=0))
    assert schools.get_school(school.id).license is None


NEXT_END = date(2028, 7, 31)
RENEWAL = replace(CONTENT, seats=40, starts_on=date(2027, 8, 1), ends_on=NEXT_END)
RUNNING = SchoolLicense(40, date(2026, 9, 1), END)


def reconfirm(repo, order_id, content) -> None:
    """Ändern und erneut annehmen; die Vorschau muss dasselbe sagen."""
    order = repo.update_order(order_id, content)
    expected = repo.license_after_confirm(order_id)
    repo.confirm(order_id)
    assert repo._schools.get_school(order.school_id).license == expected


def test_corrected_note_leaves_a_newer_license_alone(repo, schools, school):
    invoice = issued(repo, school)
    confirmed(repo, school, RENEWAL)
    repo.cancel(invoice.id, cancel_renderer(invoice))
    for note in ("Berichtigt", "Noch einmal"):
        reconfirm(repo, invoice.order_id, replace(CONTENT, note=note))
        assert schools.get_school(school.id).license == SchoolLicense(40, date(2027, 1, 15), NEXT_END)


def test_corrected_end_restores_the_running_license(repo, schools, school):
    schools.set_license(school.id, RUNNING)
    order = confirmed(repo, school, replace(CONTENT, ends_on=NEXT_END))
    assert schools.get_school(school.id).license == SchoolLicense(5, RUNNING.starts_on, NEXT_END)
    reconfirm(repo, order.id, CONTENT)
    assert schools.get_school(school.id).license == replace(RUNNING, seats=45)
    reconfirm(repo, order.id, replace(CONTENT, seats=0))
    assert schools.get_school(school.id).license == RUNNING
    reconfirm(repo, order.id, CONTENT)
    assert schools.get_school(school.id).license == replace(RUNNING, seats=45)


@pytest.mark.parametrize(
    ("changes", "expected"),
    [
        ({"seats": 7}, SchoolLicense(17, date(2027, 1, 15), END)),
        ({"seats": 2}, SchoolLicense(12, date(2027, 1, 15), END)),
        ({"seats": 7, "ends_on": NEXT_END}, SchoolLicense(15, date(2027, 1, 15), END)),
    ],
)
def test_changed_order_after_a_later_one(repo, schools, school, changes, expected):
    order = confirmed(repo, school)
    confirmed(repo, school, replace(CONTENT, seats=10))
    reconfirm(repo, order.id, replace(CONTENT, **changes))
    assert schools.get_school(school.id).license == expected
    repo.update_order(order.id, CONTENT)
    repo.decline(order.id)  # die zehn Codes des anderen Auftrags bleiben
    assert schools.get_school(school.id).license == SchoolLicense(10, date(2027, 1, 15), END)


def test_changed_order_leaves_a_renewal_alone(repo, schools, school):
    order = confirmed(repo, school)
    confirmed(repo, school, RENEWAL)
    renewed = schools.get_school(school.id).license
    for content in (replace(CONTENT, seats=7), replace(CONTENT, ends_on=NEXT_END)):
        reconfirm(repo, order.id, content)
        assert schools.get_school(school.id).license == renewed


def test_earlier_end_never_shortens_the_license(repo, schools, school):
    running = replace(RUNNING, ends_on=NEXT_END)
    schools.set_license(school.id, running)
    order = repo.create_order(school.id, CONTENT)
    assert repo.license_after_confirm(order.id) == replace(running, seats=45)
    repo.confirm(order.id)
    assert schools.get_school(school.id).license == replace(running, seats=45)
    confirmed(repo, school, replace(CONTENT, seats=10))
    reconfirm(repo, order.id, replace(CONTENT, seats=7))
    assert schools.get_school(school.id).license == replace(running, seats=57)


@pytest.mark.parametrize("cancelled", [False, True])
@pytest.mark.parametrize(
    ("before", "later", "expected"),
    [
        (None, None, None),
        (RUNNING, None, RUNNING),
        (RUNNING, replace(CONTENT, seats=10), replace(RUNNING, seats=50)),
        (None, RENEWAL, SchoolLicense(40, date(2027, 1, 15), NEXT_END)),
        # von Hand auf weniger gesetzt, als der Auftrag eingetragen hat
        (None, SchoolLicense(3, date(2027, 1, 15), END), None),
    ],
)
def test_decline_takes_the_codes_back(repo, schools, school, cancelled, before, later, expected):
    if before:
        schools.set_license(school.id, before)
    order = confirmed(repo, school)
    if cancelled:
        invoice = repo.issue(order.id, renderer())
    if isinstance(later, SchoolLicense):
        schools.set_license(school.id, later)
    elif later:
        confirmed(repo, school, later)
    if cancelled:
        repo.cancel(invoice.id, cancel_renderer(invoice))
    repo.update_order(order.id, CONTENT)
    repo.decline(order.id)
    assert schools.get_school(school.id).license == expected
    assert actions(repo)[-2:] == [("order_declined", str(order.id)), ("license_withdrawn", str(order.id))]
    # Die Codes sind zurück: Erneutes Ablehnen nimmt nichts mehr weg, erneutes Annehmen zählt neu
    repo.update_order(order.id, CONTENT)
    repo.decline(order.id)
    assert schools.get_school(school.id).license == expected
    assert actions(repo)[-1] == ("order_declined", str(order.id))


def test_decline_without_confirmation_keeps_the_license(repo, schools, school):
    schools.set_license(school.id, RUNNING)
    repo.decline(repo.create_order(school.id, CONTENT).id)
    assert schools.get_school(school.id).license == RUNNING


def test_damaged_order_cannot_be_declined(repo, connection, school):
    order = confirmed(repo, school)
    repo.update_order(order.id, CONTENT)
    connection.execute("UPDATE orders SET content = 'fsv1:AAAA'")
    before = dump(connection)
    with pytest.raises(DamagedOrder):
        repo.decline(order.id)
    assert dump(connection) == before


def test_impossible_license_rolls_back_the_confirmation(repo, connection, schools, school):
    schools.set_license(school.id, SchoolLicense(1000, date(2026, 9, 1), END))
    order = repo.create_order(school.id, CONTENT)
    before = dump(connection)
    with pytest.raises(sqlite3.IntegrityError):
        repo.confirm(order.id)
    assert dump(connection) == before


# --- Ausstellen ---


def test_issue_freezes_everything(repo, school):
    order = confirmed(repo, school)
    invoice = repo.issue(order.id, renderer())
    assert (invoice.number, invoice.kind) == ("RE-2027-0001", InvoiceKind.invoice)
    assert (invoice.issued_on, invoice.due_on) == (date(2027, 1, 15), date(2027, 2, 14))
    assert (invoice.net, invoice.tax, invoice.gross) == (D("96.52"), D("0.00"), D("96.52"))
    assert invoice.retention_until == date(2035, 12, 31)
    assert invoice.document == renderer()("RE-2027-0001", date(2027, 1, 15)).document
    assert repo.get_invoice(invoice.id) == invoice == repo.find_invoice_for_order(order.id)
    assert repo.invoice_files(invoice.id) == (b"%PDF Haselmaus RE-2027-0001", b"<xml>Haselmaus</xml>")
    assert repo.get_order(order.id).status == OrderStatus.invoiced
    assert issued(repo, school).number == "RE-2027-0002"
    assert actions(repo) == [
        ("order_confirmed", str(order.id)),
        ("invoice_issued", "RE-2027-0001"),
        ("order_confirmed", str(repo.list_orders()[0].id)),
        ("invoice_issued", "RE-2027-0002"),
    ]


def test_standard_tax_is_stored_in_cents(repo, connection, school):
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    order = confirmed(repo, school)
    invoice = repo.issue(order.id, renderer(mode=TaxMode.standard))
    assert (invoice.net, invoice.tax, invoice.gross) == (D("96.52"), D("18.34"), D("114.86"))
    row = connection.execute("SELECT net_cents, tax_cents, gross_cents, tax_mode FROM invoices").fetchone()
    assert tuple(row) == (9652, 1834, 11486, "standard")


def test_only_confirmed_orders_can_be_issued(repo, school):
    order = repo.create_order(school.id, CONTENT)
    with pytest.raises(OrderLocked):
        repo.issue(order.id, renderer())
    repo.confirm(order.id)
    repo.issue(order.id, renderer())
    with pytest.raises(OrderLocked):
        repo.issue(order.id, renderer())
    for step in (repo.confirm, repo.decline, repo.delete_order):
        with pytest.raises(OrderLocked):
            step(order.id)
    with pytest.raises(OrderLocked):
        repo.update_order(order.id, CONTENT)
    assert len(repo.list_invoices()) == 1


def test_failed_rendering_rolls_everything_back(repo, connection, school):
    order = confirmed(repo, school)
    before = dump(connection)

    def fail(number: str, day: date) -> RenderedInvoice:
        assert number == "RE-2027-0001"
        raise ValueError("Zeichen fehlt")

    with pytest.raises(ValueError, match="Zeichen fehlt"):
        repo.issue(order.id, fail)
    assert dump(connection) == before
    assert repo.issue(order.id, renderer()).number == "RE-2027-0001"


@pytest.mark.parametrize(
    "changes",
    [
        {"number": "RE-2027-0009"},
        {"issued_on": date(2027, 1, 16)},
        {"kind": InvoiceKind.cancellation},
        {"content": replace(CONTENT, note="Veraltet")},
        {"tax_mode": TaxMode.standard},
    ],
)
def test_document_must_fit_the_order(repo, connection, school, changes):
    order = confirmed(repo, school)
    before = dump(connection)

    def render(number: str, day: date) -> RenderedInvoice:
        rendered = renderer()(number, day)
        return replace(rendered, document=replace(rendered.document, **changes))

    with pytest.raises(ValueError, match="passt nicht"):
        repo.issue(order.id, render)
    assert dump(connection) == before


def test_year_changes_at_midnight_in_berlin(repo, clock, school):
    clock.now = datetime(2026, 12, 31, 22, 30, tzinfo=UTC)
    assert issued(repo, school).number == "RE-2026-0001"
    clock.now = datetime(2026, 12, 31, 23, 30, tzinfo=UTC)
    invoice = issued(repo, school)
    assert (invoice.number, invoice.issued_on) == ("RE-2027-0001", date(2027, 1, 1))
    assert [entry.number for entry in repo.list_invoices(2026)] == ["RE-2026-0001"]
    assert [entry.number for entry in repo.list_invoices()] == ["RE-2027-0001", "RE-2026-0001"]


def issue_at_once(data_dir, clock, order_ids) -> list[str]:
    """Je Auftrag ein Thread mit eigener Verbindung; liefert Nummern oder den Namen des Fehlers."""
    barrier = threading.Barrier(len(order_ids))
    results = []

    def slow(number: str, day: date) -> RenderedInvoice:
        time.sleep(0.1)
        return renderer()(number, day)

    def work(order_id) -> None:
        with closing(open_connection(data_dir)) as own:
            barrier.wait(5)
            try:
                result = InvoiceRepository(own, clock, ContentCipher(KEY)).issue(order_id, slow).number
            except Exception as error:  # noqa: BLE001
                result = type(error).__name__
            results.append(result)

    threads = [threading.Thread(target=work, args=(order_id,)) for order_id in order_ids]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    return sorted(results)


def test_two_orders_at_once_get_consecutive_numbers(repo, data_dir, clock, school):
    orders = [confirmed(repo, school).id for _ in range(2)]
    assert issue_at_once(data_dir, clock, orders) == ["RE-2027-0001", "RE-2027-0002"]


def test_same_order_at_once_yields_one_invoice(repo, data_dir, clock, school):
    order = confirmed(repo, school)
    assert issue_at_once(data_dir, clock, [order.id] * 2) == ["OrderLocked", "RE-2027-0001"]
    assert len(repo.list_invoices()) == 1
    assert issued(repo, school).number == "RE-2027-0002"


# --- Storno ---


def test_cancel_reopens_the_order(repo, schools, school):
    invoice = issued(repo, school)
    term = schools.get_school(school.id).license
    cancellation = repo.cancel(invoice.id, cancel_renderer(invoice))
    assert (cancellation.number, cancellation.kind) == ("ST-2027-0001", InvoiceKind.cancellation)
    assert (cancellation.cancels_id, cancellation.due_on) == (invoice.id, None)
    assert cancellation.gross + invoice.gross == 0 and cancellation.gross < 0
    assert repo.get_invoice(invoice.id).cancelled_by_id == cancellation.id
    assert repo.get_order(invoice.order_id).status == OrderStatus.confirmed
    assert repo.find_invoice_for_order(invoice.order_id) is None
    assert schools.get_school(school.id).license == term
    with pytest.raises(AlreadyCancelled):
        repo.cancel(invoice.id, cancel_renderer(invoice))
    with pytest.raises(ValueError, match="Stornorechnung"):
        repo.cancel(cancellation.id, cancel_renderer(cancellation))
    assert actions(repo)[-2:] == [
        ("cancellation_issued", "ST-2027-0001"),
        ("invoice_cancelled", "RE-2027-0001"),
    ]
    assert [entry.action for entry in repo.list_log(10, subject="RE-2027-0001")] == [
        "invoice_cancelled",
        "invoice_issued",
    ]
    changed = replace(CONTENT, seats=6)
    repo.update_order(invoice.order_id, changed)
    repo.confirm(invoice.order_id)
    again = repo.issue(invoice.order_id, renderer(changed))
    assert again.number == "RE-2027-0002"
    assert repo.find_invoice_for_order(invoice.order_id) == again
    assert schools.get_school(school.id).license.seats == 6


def test_failed_cancellation_rolls_everything_back(repo, connection, school):
    invoice = issued(repo, school)
    before = dump(connection)

    def fail(number: str, day: date) -> RenderedInvoice:
        raise ValueError("Zeichen fehlt")

    with pytest.raises(ValueError, match="Zeichen fehlt"):
        repo.cancel(invoice.id, fail)
    with pytest.raises(ValueError, match="passt nicht"):
        repo.cancel(invoice.id, renderer())
    assert dump(connection) == before
    assert repo.cancel(invoice.id, cancel_renderer(invoice)).number == "ST-2027-0001"


def test_billed_counts_only_valid_invoices_of_the_period(repo, schools, school):
    other = schools.create_school(SchoolContent(name="Andere Musterschule"))
    first = issued(repo, school)
    issued(repo, school, replace(CONTENT, seats=10, surcharge=D("-49.50")))
    issued(repo, school, replace(CONTENT, seats=3, surcharge=D("12.34")))
    issued(repo, school, replace(CONTENT, ends_on=date(2028, 7, 31)))
    issued(repo, other)
    confirmed(repo, school)
    assert repo.billed(school.id, END) == (18, D("12.34"))
    repo.cancel(first.id, cancel_renderer(first))
    assert repo.billed(school.id, END) == (13, D("-37.16"))
    assert repo.billed(uuid4(), END) == (0, D("0.00"))


# --- Unveränderbar ---


@pytest.mark.parametrize(
    "statement",
    [
        "UPDATE invoices SET gross_cents = 1",
        "DELETE FROM invoices",
        "INSERT OR REPLACE INTO invoices SELECT * FROM invoices",
        "UPDATE payments SET cents = 1",
        "DELETE FROM payments",
        "INSERT OR REPLACE INTO payments SELECT * FROM payments",
        "UPDATE audit_log SET action = 'x'",
        "DELETE FROM audit_log",
        "INSERT OR REPLACE INTO audit_log SELECT * FROM audit_log",
        "DELETE FROM orders",
    ],
)
def test_database_refuses_changes(repo, connection, school, statement):
    invoice = issued(repo, school)
    repo.add_payment(invoice.id, D("10.00"), date(2027, 1, 20))
    before = dump(connection)
    with pytest.raises(sqlite3.IntegrityError):
        connection.execute(statement)
    assert dump(connection) == before


@pytest.mark.parametrize("key", ["rowid", "id", "number"])
def test_unpaid_invoice_cannot_be_replaced(repo, connection, school, key):
    """Ohne Zahlung hält kein Fremdschlüssel die Zeile fest; auch die versteckte Zeilennummer zählt."""
    issued(repo, school)
    row = dict(connection.execute("SELECT rowid, * FROM invoices").fetchone())
    row |= {"rowid": 99, "id": "neu", "number": "RE-2027-0099"} | {key: row[key]}
    before = dump(connection)
    marks = ", ".join("?" * len(row))
    with pytest.raises(sqlite3.IntegrityError, match="unveränderbar"):
        connection.execute(
            f"INSERT OR REPLACE INTO invoices ({', '.join(row)}) VALUES ({marks})",  # noqa: S608
            tuple(row.values()),
        )
    assert dump(connection) == before


def test_changed_file_is_reported(repo, connection, school):
    invoice, other = issued(repo, school), issued(repo, school)
    connection.execute("DROP TRIGGER invoices_no_update")
    cipher = ContentCipher(KEY)
    context = invoice_context(invoice.id, "xml")
    foreign = connection.execute("SELECT xml FROM invoices WHERE id = ?", (str(other.id),)).fetchone()[0]
    swapped = connection.execute("SELECT pdf FROM invoices WHERE id = ?", (str(invoice.id),)).fetchone()[0]
    for value in (b"kaputt", foreign, swapped, cipher.encrypt(b"<xml>Anderes</xml>", context)):
        connection.execute("UPDATE invoices SET xml = ? WHERE id = ?", (value, str(invoice.id)))
        with pytest.raises(DamagedInvoice):
            repo.invoice_files(invoice.id)
    assert repo.invoice_files(other.id)


def test_damaged_content_is_listed_but_not_counted_silently(repo, connection, school):
    invoice = issued(repo, school)
    connection.execute("DROP TRIGGER invoices_no_update")
    connection.execute("UPDATE invoices SET content = 'fsv1:AAAA'")
    (listed,) = repo.list_invoices()
    assert listed.damaged and listed.number == invoice.number and listed.gross == invoice.gross
    with pytest.raises(DamagedInvoice):
        repo.billed(school.id, END)
    with pytest.raises(DamagedInvoice):
        repo.cancel(invoice.id, cancel_renderer(invoice))


# --- Zahlungen ---


def test_payments_only_add_up(repo, school):
    invoice = issued(repo, school)
    repo.add_payment(invoice.id, D("50.00"), date(2027, 1, 20))
    repo.add_payment(invoice.id, D("-50.00"), date(2027, 1, 20))
    repo.add_payment(invoice.id, D("46.52"), date(2027, 12, 31))
    repo.add_payment(invoice.id, D("50.00"), date(2028, 1, 1))
    assert [(p.amount, p.received_on) for p in repo.payments(invoice.id)] == [
        (D("50.00"), date(2027, 1, 20)),
        (D("-50.00"), date(2027, 1, 20)),
        (D("46.52"), date(2027, 12, 31)),
        (D("50.00"), date(2028, 1, 1)),
    ]
    assert repo.get_invoice(invoice.id).paid == D("96.52")
    assert (repo.received_in(2027), repo.received_in(2028)) == (D("46.52"), D("50.00"))
    assert repo.received_in(2029) == 0
    assert actions(repo)[-1] == ("payment_added", "RE-2027-0001")
    with pytest.raises(sqlite3.IntegrityError):
        repo.add_payment(invoice.id, D(0), date(2027, 1, 20))
    with pytest.raises(LookupError):
        repo.add_payment(uuid4(), D(1), date(2027, 1, 20))
    assert len(repo.payments(invoice.id)) == 4


# --- Aufbewahrung ---


def test_delete_after_retention(repo, connection, school):
    kept = issued(repo, school)
    old = add_expired(connection, kept, "RE-2012-0001", issued_on="2012-05-01")
    storno = add_expired(
        connection, kept, "ST-2012-0001", kind="cancellation", cancels_id=old, issued_on="2012-06-01"
    )
    repo.add_payment(old, D("10.00"), date(2012, 5, 2))
    repo.add_payment(storno, D("-10.00"), date(2012, 6, 2))
    (expired,) = repo.expired(date(2027, 1, 15))  # das Storno geht mit seiner Rechnung
    assert str(expired.id) == old
    repo.delete_expired(expired.id)
    assert [invoice.id for invoice in repo.list_invoices()] == [kept.id]
    assert repo.payments(expired.id) == []
    assert repo.get_order(kept.order_id).status == OrderStatus.invoiced
    assert actions(repo)[-2:] == [("invoice_deleted", "ST-2012-0001"), ("invoice_deleted", "RE-2012-0001")]


def test_retention_is_enforced_by_the_database(repo, connection, school):
    invoice = issued(repo, school)
    repo.add_payment(invoice.id, D("10.00"), date(2027, 1, 20))
    before = dump(connection)
    assert repo.expired(date(2035, 12, 31)) == []
    assert [entry.id for entry in repo.expired(date(2036, 1, 1))] == [invoice.id]
    with pytest.raises(sqlite3.IntegrityError):
        repo.delete_expired(invoice.id)
    assert dump(connection) == before


def test_invoice_waits_for_its_later_cancellation(repo, connection, school):
    kept = issued(repo, school)
    old = add_expired(connection, kept, "RE-2012-0001")
    storno = add_expired(
        connection, kept, "ST-2099-0001", kind="cancellation", cancels_id=old, retention_until="2999-12-31"
    )
    before = dump(connection)
    assert repo.expired(date(2027, 1, 15)) == []
    for invoice_id in (old, storno):
        with pytest.raises(sqlite3.IntegrityError):
            repo.delete_expired(invoice_id)
    assert dump(connection) == before


@pytest.mark.parametrize("cancelled", [False, True])
def test_order_goes_with_its_last_invoice(repo, clock, schools, school, cancelled):
    order = confirmed(repo, school)
    clock.now = datetime(2012, 5, 1, tzinfo=UTC)  # Frist bis 2020, auch nach der Uhr der Datenbank vorbei
    invoice = repo.issue(order.id, renderer())
    if cancelled:
        repo.cancel(invoice.id, cancel_renderer(invoice))
    repo.delete_expired(invoice.id)
    assert repo.list_invoices() == [] and repo.get_order(order.id) is None
    assert actions(repo)[-2:] == [("invoice_deleted", "RE-2012-0001"), ("order_deleted", str(order.id))]
    schools.delete_school(school.id)


# --- Schule löschen ---


def test_school_without_invoice_goes_with_its_orders(repo, schools, school):
    other = schools.create_school(SchoolContent(name="Andere Musterschule"))
    kept = repo.create_order(other.id, CONTENT)
    confirmed(repo, school)
    schools.delete_school(school.id)
    assert schools.get_school(school.id) is None
    assert repo.list_orders() == [kept]


def test_school_with_invoice_stays_completely(repo, connection, schools, school):
    issued(repo, school)
    repo.create_order(school.id, CONTENT)
    before = dump(connection)
    with pytest.raises(sqlite3.IntegrityError):
        schools.delete_school(school.id)
    assert dump(connection) == before and not connection.in_transaction


# --- Verschlüsselung und Start ---


def test_nothing_readable_on_disk_or_in_logs(repo, schools, school, data_dir, caplog):
    caplog.set_level(logging.DEBUG)
    repo.set_seller(SELLER)
    repo.set_pricing(DEFAULT_TIERS, DEFAULT_MINIMUM)
    order = repo.create_order(school.id, CONTENT)
    repo.quote(order.id, END, lambda number: b"%PDF Haselmaus")
    repo.confirm(order.id)
    invoice = repo.issue(order.id, renderer())
    repo.cancel(invoice.id, cancel_renderer(invoice))
    raw = b"".join(path.read_bytes() for path in data_dir.glob(f"{DATABASE_NAME}*"))
    for word in ("Haselmaus", "Zitronenfalter", "Mustermann", "Musterweg", "DE0212", "example.com", "%PDF"):
        assert word.encode() not in raw
        assert word not in caplog.text
    assert b"RE-2027-0001" in raw


@pytest.mark.parametrize("data_key", [None, OTHER_KEY])
@pytest.mark.parametrize("part", ["seller", "pricing", "order", "quote_pdf", "invoice", "pdf", "xml"])
def test_start_refused_for_every_sealed_column(settings, repo, connection, schools, school, data_key, part):
    if part == "seller":
        repo.set_seller(SELLER)
    elif part == "pricing":
        repo.set_pricing(DEFAULT_TIERS, DEFAULT_MINIMUM)
    else:
        order = confirmed(repo, school)
        if part == "quote_pdf":
            value = ContentCipher(KEY).encrypt(b"x", order_context(order.id, "quote_pdf"))
            connection.execute("UPDATE orders SET quote_pdf = ?", (value,))
        if part in ("invoice", "pdf", "xml"):
            repo.issue(order.id, renderer())
            connection.execute("DROP TRIGGER invoices_no_update")
    # Alles andere unlesbar machen: Nur der eine Wert darf den Schlüssel noch bestätigen
    connection.execute("UPDATE schools SET content = 'fsv1:AAAA'")
    if part != "order":
        connection.execute("UPDATE orders SET content = 'fsv1:AAAA'")
    for column, kept, broken in (
        ("content", "invoice", "fsv1:AAAA"),
        ("pdf", "pdf", b"x"),
        ("xml", "xml", b"x"),
    ):
        if part in ("invoice", "pdf", "xml") and part != kept:
            connection.execute(f"UPDATE invoices SET {column} = ?", (broken,))  # noqa: S608
    with pytest.raises(SettingsError, match="DATA_KEY"):
        create_app(replace(settings, data_key=data_key))
    create_app(replace(settings, data_key=KEY)).state.connection.close()


def test_unknown_keys_are_ignored(repo, connection, school):
    order = repo.create_order(school.id, CONTENT)
    cipher, context = ContentCipher(KEY), order_context(order.id, "content")
    (value,) = connection.execute("SELECT content FROM orders").fetchone()
    data = json.loads(cipher.decrypt_text(value, context))
    data["order"]["spaeter"] = 1
    connection.execute("UPDATE orders SET content = ?", (cipher.encrypt_text(json.dumps(data), context),))
    assert repo.get_order(order.id).content == CONTENT


def test_migration_from_version_4_equals_a_fresh_database(tmp_path, clock):
    old, new = tmp_path / "alt", tmp_path / "neu"
    old.mkdir()
    with closing(sqlite3.connect(old / DATABASE_NAME, isolation_level=None)) as connection:
        for version, script in enumerate(database._MIGRATIONS[:4], start=1):
            connection.executescript(f"BEGIN;\n{script}\nPRAGMA user_version = {version};\nCOMMIT;")
        connection.row_factory = sqlite3.Row
        schools = SchoolRepository(connection, clock, ContentCipher(KEY))
        stored = schools.create_school(SchoolContent(name="Musterschule"))
    query = "SELECT type, name, sql FROM sqlite_master ORDER BY type, name"
    with closing(database.connect(old)) as migrated, closing(database.connect(new)) as fresh:
        assert migrated.execute("PRAGMA user_version").fetchone()[0] == 5
        assert [tuple(r) for r in migrated.execute(query)] == [tuple(r) for r in fresh.execute(query)]
        cipher = ContentCipher(KEY)
        assert SchoolRepository(migrated, clock, cipher).list_schools() == [stored]
        assert issued(InvoiceRepository(migrated, clock, cipher), stored).number == "RE-2027-0001"


def test_dependency_needs_data_key(settings, clock, connection):
    def request(cipher):
        state = SimpleNamespace(settings=settings, clock=clock, cipher=cipher)
        return SimpleNamespace(app=SimpleNamespace(state=state))

    assert list(get_invoice_repository(request(None))) == [None]
    provider = get_invoice_repository(request(ContentCipher(KEY)))
    assert next(provider).list_invoices() == []
    provider.close()
