"""Rechnungen in der Datenbank: lückenlose Nummern, eingefroren, verschlüsselt, mit Protokoll."""

import json
import logging
import random
import sqlite3
import threading
import time
from collections.abc import Callable, Iterator
from contextlib import closing
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

import pytest

from frontstage_service import db as database
from frontstage_service.crypto import ContentCipher, invoice_context, order_context, school_context
from frontstage_service.db import DATABASE_NAME, open_connection
from frontstage_service.deps import get_invoice_repository
from frontstage_service.invoices.models import (
    InvoiceDocument,
    InvoiceKind,
    LicenseGrant,
    LicensePreview,
    LineItem,
    OrderContent,
    OrderStatus,
    RenderedInvoice,
    Seller,
    TaxMode,
    extended_license,
    license_fingerprint,
)
from frontstage_service.invoices.pricing import DEFAULT_MINIMUM, DEFAULT_TIERS, PriceTier
from frontstage_service.invoices.repository import (
    AlreadyCancelled,
    DamagedInvoice,
    DamagedOrder,
    InvoiceRepository,
    OrderChanged,
    OrderLocked,
    PaymentTooLow,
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
    lines=(
        LineItem("Jahreslizenz Zitronenfalter", D(5), D("9.90")),
        LineItem("Zuschlag", D(1), D("49.50"), is_surcharge=True),
    ),
    discount_percent=D("2.5"),
    seats=5,
    starts_on=date(2027, 1, 15),
    ends_on=END,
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


def test_every_step_counts_the_revision(repo, school):
    order = repo.create_order(school.id, CONTENT)
    seen = [order.revision]
    seen.append(repo.update_order(order.id, CONTENT).revision)
    seen.append(repo.quote(order.id, END, lambda number: b"x").revision)
    seen.append(repo.confirm(order.id).revision)
    repo.cancel((invoice := repo.issue(order.id, renderer())).id, cancel_renderer(invoice))
    seen.append(repo.get_order(order.id).revision)
    seen.append(repo.decline(order.id).revision)
    assert seen == sorted(set(seen))


def test_old_revision_changes_nothing(repo, connection, school):
    order = repo.create_order(school.id, CONTENT)
    old = order.revision
    repo.update_order(order.id, replace(CONTENT, seats=400))
    before = dump(connection)
    for step in (
        lambda: repo.update_order(order.id, CONTENT, revision=old),
        lambda: repo.quote(order.id, END, lambda number: b"x", revision=old),
        lambda: repo.confirm(order.id, revision=old),
        lambda: repo.decline(order.id, revision=old),
        lambda: repo.delete_order(order.id, revision=old),
    ):
        with pytest.raises(OrderChanged):
            step()
    assert dump(connection) == before


def test_another_license_than_shown_changes_nothing(repo, connection, schools, school):
    order = repo.create_order(school.id, CONTENT)
    shown = license_fingerprint(None, repo.license_after_confirm(order.id))
    schools.set_license(school.id, RUNNING)
    before = dump(connection)
    for step in (repo.confirm, repo.decline):
        with pytest.raises(OrderChanged):
            step(order.id, license_seen=shown)
    assert dump(connection) == before
    repo.confirm(order.id, license_seen=license_fingerprint(RUNNING, repo.license_after_confirm(order.id)))
    after = schools.get_school(school.id).license
    repo.decline(order.id, license_seen=license_fingerprint(after, repo.license_after_decline(order.id)))
    assert schools.get_school(school.id).license == RUNNING


def test_same_id_creates_one_order(repo, school):
    order_id = uuid4()
    first = repo.create_order(school.id, CONTENT, order_id)
    assert repo.create_order(school.id, replace(CONTENT, seats=9), order_id) == first
    with pytest.raises(sqlite3.IntegrityError):
        repo.create_order(uuid4(), CONTENT)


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
    for step in (repo.confirm, repo.decline, repo.delete_order, repo.delete_expired):
        with pytest.raises(LookupError):
            step(uuid4())
    with pytest.raises(LookupError):
        repo.invoice_file(uuid4(), "pdf")
    for step in (repo.issue, repo.cancel):
        with pytest.raises(LookupError):
            step(uuid4(), renderer())
    assert repo.get_invoice(uuid4()) is None


# --- Lizenz beim Annehmen ---


def test_confirm_enters_a_new_license(repo, schools, school):
    order = repo.create_order(school.id, CONTENT)
    expected = SchoolLicense(5, date(2027, 1, 15), END)
    assert repo.license_after_confirm(order.id) == LicensePreview(expected, edited_by_hand=False)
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


def reconfirm(repo, order_id, content, *, by_hand=False) -> None:
    """Ändern und erneut annehmen; die Vorschau muss dasselbe sagen."""
    order = repo.update_order(order_id, content)
    preview = repo.license_after_confirm(order_id)
    assert preview.edited_by_hand is by_hand
    repo.confirm(order_id)
    assert repo._schools.get_school(order.school_id).license == preview.license


def decline(repo, order_id) -> None:
    """Zurücknehmen; die Vorschau muss dasselbe sagen."""
    if repo.get_order(order_id).status == OrderStatus.declined:
        repo.update_order(order_id, repo.get_order(order_id).content)
    preview = repo.license_after_decline(order_id)
    order = repo.decline(order_id)
    assert repo._schools.get_school(order.school_id).license == preview.license


def term(seats: int, ends_on: date, starts_on: date = CONTENT.starts_on) -> SchoolLicense:
    return SchoolLicense(seats, starts_on, ends_on)


def stored_grants(repo, school) -> list[LicenseGrant]:
    return [grant for _, grant in repo._grants(school.id).values()]


@pytest.mark.parametrize(
    ("first", "between"), [("renewal", term(10, NEXT_END)), ("addition", term(40, NEXT_END))]
)
def test_declined_renewal_returns_to_the_paid_license(repo, schools, school, first, between):
    issued(repo, school, replace(CONTENT, seats=30))
    orders = {
        "renewal": confirmed(repo, school, RENEWAL),
        "addition": confirmed(repo, school, replace(RENEWAL, seats=10)),
    }
    assert schools.get_school(school.id).license == term(50, NEXT_END)
    decline(repo, orders.pop(first).id)
    assert schools.get_school(school.id).license == between
    decline(repo, orders.popitem()[1].id)
    assert schools.get_school(school.id).license == term(30, END)


@pytest.mark.parametrize(
    ("renewal_first", "between"), [(False, term(40, NEXT_END, RENEWAL.starts_on)), (True, term(5, END))]
)
def test_nothing_is_left_when_every_order_is_declined(repo, schools, school, renewal_first, between):
    orders = [confirmed(repo, school), confirmed(repo, school, RENEWAL)]
    if renewal_first:
        orders.reverse()
    decline(repo, orders[0].id)
    assert schools.get_school(school.id).license == between
    decline(repo, orders[1].id)
    assert schools.get_school(school.id).license is None


def test_corrected_note_leaves_a_newer_license_alone(repo, schools, school):
    invoice = issued(repo, school)
    confirmed(repo, school, RENEWAL)
    repo.cancel(invoice.id, cancel_renderer(invoice))
    before = stored_grants(repo, school)
    for note in ("Berichtigt", "Noch einmal"):
        reconfirm(repo, invoice.order_id, replace(CONTENT, note=note))
        assert schools.get_school(school.id).license == term(40, NEXT_END)
    assert stored_grants(repo, school) == before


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


def test_changed_order_in_the_middle_is_replayed(repo, schools, school):
    confirmed(repo, school)
    middle = confirmed(repo, school, replace(CONTENT, seats=10))
    confirmed(repo, school, replace(CONTENT, seats=20))
    reconfirm(repo, middle.id, replace(CONTENT, seats=3))
    assert schools.get_school(school.id).license == term(28, END)
    assert [(g.position, g.before, g.after) for g in stored_grants(repo, school)] == [
        (1, None, term(5, END)),
        (2, term(5, END), term(8, END)),
        (3, term(8, END), term(28, END)),
    ]
    reconfirm(repo, middle.id, replace(RENEWAL, seats=3))  # verlängert; der dritte Auftrag endet früher
    assert schools.get_school(school.id).license == term(23, NEXT_END)


def test_changed_start_of_the_only_order(repo, schools, school):
    order = confirmed(repo, school)
    start = date(2027, 2, 1)
    reconfirm(repo, order.id, replace(CONTENT, starts_on=start))
    assert schools.get_school(school.id).license == term(5, END, start)


def test_earlier_end_never_shortens_the_license(repo, schools, school):
    running = replace(RUNNING, ends_on=NEXT_END)
    schools.set_license(school.id, running)
    order = confirmed(repo, school)
    assert schools.get_school(school.id).license == replace(running, seats=45)
    confirmed(repo, school, replace(CONTENT, seats=10))
    reconfirm(repo, order.id, replace(CONTENT, seats=7))
    assert schools.get_school(school.id).license == replace(running, seats=57)


def test_replay_uses_the_day_of_confirmation(repo, schools, school, clock):
    first = confirmed(repo, school)
    confirmed(repo, school, RENEWAL)
    clock.now = datetime(2027, 9, 1, tzinfo=UTC)  # die erste Lizenz wäre heute schon vorbei
    reconfirm(repo, first.id, replace(CONTENT, seats=6))
    assert schools.get_school(school.id).license == term(40, NEXT_END)


# Auch eine Lizenz, die zufällig so aussieht wie das Ergebnis der Aufträge, bleibt von Hand gesetzt
@pytest.mark.parametrize("by_hand", [term(3, END), term(7, END), term(60, NEXT_END)])
@pytest.mark.parametrize("count", [1, 2])
def test_license_edited_by_hand_is_never_touched(repo, schools, school, by_hand, count):
    orders = [confirmed(repo, school) for _ in range(count)]
    schools.set_license(school.id, by_hand)
    reconfirm(repo, orders[0].id, replace(CONTENT, seats=7), by_hand=True)
    assert schools.get_school(school.id).license == by_hand
    for order in reversed(orders):
        decline(repo, order.id)
        assert schools.get_school(school.id).license == by_hand
        assert actions(repo)[-1] == ("order_declined", str(order.id))


def test_hand_edit_equal_to_an_earlier_state_survives(repo, schools, school):
    first, second = confirmed(repo, school), confirmed(repo, school)
    schools.set_license(school.id, term(5, END))
    for order in (second, first):
        decline(repo, order.id)
        assert schools.get_school(school.id).license == term(5, END)


def test_hand_edit_between_two_orders_is_the_base_of_the_later_one(repo, schools, school):
    first = confirmed(repo, school)
    schools.set_license(school.id, term(100, END))
    later = confirmed(repo, school)
    reconfirm(repo, first.id, replace(CONTENT, seats=7), by_hand=True)
    assert schools.get_school(school.id).license == term(105, END)
    reconfirm(repo, later.id, replace(CONTENT, seats=6))
    assert schools.get_school(school.id).license == term(106, END)
    decline(repo, later.id)
    assert schools.get_school(school.id).license == term(100, END)
    decline(repo, first.id)
    assert schools.get_school(school.id).license == term(100, END)


@pytest.mark.parametrize("cancelled", [False, True])
def test_decline_takes_the_codes_back_once(repo, schools, school, cancelled):
    schools.set_license(school.id, RUNNING)
    order = confirmed(repo, school)
    if cancelled:
        invoice = repo.issue(order.id, renderer())
        repo.cancel(invoice.id, cancel_renderer(invoice))
    decline(repo, order.id)
    assert schools.get_school(school.id).license == RUNNING
    assert actions(repo)[-2:] == [("order_declined", str(order.id)), ("license_withdrawn", str(order.id))]
    decline(repo, order.id)
    assert schools.get_school(school.id).license == RUNNING
    assert actions(repo)[-1] == ("order_declined", str(order.id))


def test_damaged_order_in_the_chain_stops_everything(repo, connection, school):
    first, second = confirmed(repo, school), confirmed(repo, school)
    repo.update_order(first.id, replace(CONTENT, seats=7))
    connection.execute("UPDATE orders SET content = 'fsv1:AAAA' WHERE id = ?", (str(second.id),))
    before = dump(connection)
    for step in (repo.confirm, repo.decline, repo.license_after_confirm):
        with pytest.raises(DamagedOrder):
            step(first.id)
    assert dump(connection) == before


def test_orders_of_other_schools_are_not_replayed(repo, schools, school):
    other = schools.create_school(SchoolContent(name="Andere Musterschule"))
    order = confirmed(repo, school)
    confirmed(repo, other, replace(CONTENT, seats=10))
    decline(repo, order.id)
    assert schools.get_school(school.id).license is None
    assert schools.get_school(other.id).license == term(10, END)


@pytest.mark.parametrize("seed", range(25))
def test_any_sequence_equals_a_fresh_replay(repo, schools, school, clock, seed):
    rng = random.Random(seed)  # noqa: S311
    ends = [END, NEXT_END, date(2029, 7, 31)]
    orders = []
    granted = {}  # Kennung -> (Inhalt, Tag der ersten Annahme), in der Reihenfolge der Annahme

    def content() -> OrderContent:
        start = date(2027, 1, 1) + timedelta(days=rng.randrange(200))
        return replace(CONTENT, seats=rng.randrange(6), starts_on=start, ends_on=rng.choice(ends))

    for _ in range(25):
        clock.now += timedelta(days=rng.randrange(40))
        day = clock.now.date()
        action = rng.choice(["new", "change", "change", "edit", "decline"]) if orders else "new"
        if action == "new":
            orders.append(repo.create_order(school.id, content()).id)
        order_id = orders[-1] if action == "new" else rng.choice(orders)
        if action == "decline":
            decline(repo, order_id)
            granted.pop(order_id, None)
        elif action == "edit":
            repo.update_order(order_id, content())  # noch nicht angenommen: zählt nicht
        else:
            changed = content()
            reconfirm(repo, order_id, changed)
            granted[order_id] = (changed, granted.get(order_id, (None, day))[1])
        expected = None
        for terms, confirmed_on in granted.values():
            expected = extended_license(expected, terms, confirmed_on)
        assert schools.get_school(school.id).license == expected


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
    assert repo.invoice_file(invoice.id, "pdf") == b"%PDF Haselmaus RE-2027-0001"
    assert repo.invoice_file(invoice.id, "xml") == b"<xml>Haselmaus</xml>"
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


def surcharge(quantity: int, amount: str) -> tuple[LineItem, ...]:
    return (CONTENT.lines[0], LineItem("Umbenannt", D(quantity), D(amount), is_surcharge=True))


def test_billed_counts_only_valid_invoices_of_the_period(repo, schools, school):
    """Angerechnet wird nach Rabatt (2,5 %): 48,26 €, −48,26 € und 12,03 €."""
    other = schools.create_school(SchoolContent(name="Andere Musterschule"))
    first = issued(repo, school)
    issued(repo, school, replace(CONTENT, seats=10, lines=surcharge(-1, "49.50")))
    issued(repo, school, replace(CONTENT, seats=3, lines=surcharge(1, "12.34")))
    issued(repo, school, replace(CONTENT, ends_on=date(2028, 7, 31)))
    issued(repo, other)
    confirmed(repo, school)
    assert repo.billed(school.id, END) == (18, D("12.03"))
    repo.cancel(first.id, cancel_renderer(first))
    assert repo.billed(school.id, END) == (13, D("-36.23"))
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
            repo.invoice_file(invoice.id, "xml")
        assert repo.invoice_file(invoice.id, "pdf")
    assert repo.invoice_file(other.id, "xml")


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


def test_payment_with_the_same_id_is_recorded_once(repo, connection, school):
    invoice, other = issued(repo, school), issued(repo, school)
    entry = uuid4()
    first = repo.add_payment(invoice.id, D("10.00"), date(2027, 1, 20), entry)
    assert repo.add_payment(invoice.id, D("99.00"), date(2027, 1, 21), entry) == first
    assert (
        repo.payments(invoice.id) == [first] and actions(repo).count(("payment_added", invoice.number)) == 1
    )
    assert repo.add_payment(other.id, D("10.00"), date(2027, 1, 20), entry) != first
    with pytest.raises(sqlite3.IntegrityError, match="unveränderbar"):
        connection.execute(
            "INSERT OR REPLACE INTO payments (invoice_id, entry_id, cents, received_on, created_at)"
            " SELECT invoice_id, entry_id, 1, received_on, created_at FROM payments"
        )


def test_payments_never_fall_below_zero(repo, school):
    invoice = issued(repo, school)
    repo.add_payment(invoice.id, D("10.00"), date(2027, 1, 20))
    with pytest.raises(PaymentTooLow):
        repo.add_payment(invoice.id, D("-10.01"), date(2027, 1, 20))
    repo.add_payment(invoice.id, D("-10.00"), date(2027, 1, 20))
    assert repo.get_invoice(invoice.id).paid == 0


def test_cancellation_takes_no_payment(repo, school):
    invoice = issued(repo, school)
    storno = repo.cancel(invoice.id, cancel_renderer(invoice))
    with pytest.raises(ValueError, match="Stornorechnung"):
        repo.add_payment(storno.id, D(1), date(2027, 1, 20))


def test_issue_checks_the_revision_seen(repo, school):
    order = confirmed(repo, school)
    with pytest.raises(OrderChanged):
        repo.issue(order.id, renderer(), revision=order.revision - 1)
    assert repo.issue(order.id, renderer(), revision=order.revision).number == "RE-2027-0001"


def test_open_amounts(repo, school):
    invoice = issued(repo, school)
    repo.add_payment(invoice.id, D("6.52"), date(2027, 1, 20))
    partly = repo.get_invoice(invoice.id)
    assert (partly.open_amount, partly.overpaid, partly.to_refund) == (D("90.00"), 0, 0)
    repo.add_payment(invoice.id, D("91.00"), date(2027, 1, 20))
    over = repo.get_invoice(invoice.id)
    assert (over.open_amount, over.overpaid, over.to_refund) == (0, D("1.00"), 0)
    storno = repo.cancel(invoice.id, cancel_renderer(invoice))
    gone = repo.get_invoice(invoice.id)
    assert (gone.open_amount, gone.overpaid, gone.to_refund) == (0, 0, D("97.52"))
    assert (storno.open_amount, storno.overpaid, storno.to_refund) == (0, 0, 0)


# --- Aufbewahrung ---


def test_delete_after_retention(repo, connection, school):
    kept = issued(repo, school)
    old = add_expired(connection, kept, "RE-2012-0001", issued_on="2012-05-01")
    add_expired(connection, kept, "ST-2012-0001", kind="cancellation", cancels_id=old, issued_on="2012-06-01")
    repo.add_payment(old, D("10.00"), date(2012, 5, 2))
    repo.add_payment(old, D("-10.00"), date(2012, 6, 2))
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


def test_expired_order_leaves_later_ones_and_the_license(repo, clock, schools, school):
    today = clock.now
    clock.now = datetime(2012, 5, 1, tzinfo=UTC)
    oldest = issued(repo, school)
    clock.now = today
    middle = confirmed(repo, school, replace(CONTENT, seats=10))
    clock.now = datetime(2012, 6, 1, tzinfo=UTC)
    old = repo.issue(middle.id, renderer(replace(CONTENT, seats=10)))
    clock.now = today
    last = confirmed(repo, school, replace(CONTENT, seats=20))
    for invoice in (old, oldest):
        grants = stored_grants(repo, school)
        repo.delete_expired(invoice.id)
        assert [grant for grant in grants if grant in stored_grants(repo, school)] == stored_grants(
            repo, school
        )
        assert len(stored_grants(repo, school)) == len(grants) - 1
        assert schools.get_school(school.id).license == term(35, END)
    reconfirm(repo, last.id, replace(CONTENT, seats=21))
    assert schools.get_school(school.id).license == term(36, END)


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
        # Von Hand: Das heutige Repository setzt das heutige Schema voraus
        school_id = uuid4()
        sealed = ContentCipher(KEY).encrypt_text('{"name": "Musterschule"}', school_context(school_id))
        connection.execute(
            "INSERT INTO schools (id, content, created_at, updated_at) VALUES (?, ?, 'x', 'x')",
            (str(school_id), sealed),
        )
    query = "SELECT type, name, sql FROM sqlite_master ORDER BY type, name"
    with closing(database.connect(old)) as migrated, closing(database.connect(new)) as fresh:
        assert migrated.execute("PRAGMA user_version").fetchone()[0] == 7
        assert [tuple(r) for r in migrated.execute(query)] == [tuple(r) for r in fresh.execute(query)]
        cipher = ContentCipher(KEY)
        (stored,) = SchoolRepository(migrated, clock, cipher).list_schools()
        assert (stored.id, stored.content) == (school_id, SchoolContent(name="Musterschule"))
        assert issued(InvoiceRepository(migrated, clock, cipher), stored).number == "RE-2027-0001"


def test_dependency_needs_data_key(settings, clock, connection):
    def request(cipher):
        state = SimpleNamespace(settings=settings, clock=clock, cipher=cipher)
        return SimpleNamespace(app=SimpleNamespace(state=state))

    assert list(get_invoice_repository(request(None))) == [None]
    provider = get_invoice_repository(request(ContentCipher(KEY)))
    assert next(provider).list_invoices() == []
    provider.close()


# --- Codes gelten, Rechnung fehlt ---


def test_orders_with_codes_but_no_invoice_are_found_in_every_state(repo, connection, school):
    """Geprüft wird nach jedem Schritt; ``granted`` muss immer zum verschlüsselten Eintrag passen."""
    order = repo.create_order(school.id, CONTENT)

    def check(expected: bool) -> None:
        row = connection.execute("SELECT * FROM orders WHERE id = ?", (str(order.id),)).fetchone()
        assert (
            bool(row["granted"]) == (repo._order_data(row)[1] is not None) == repo.get_order(order.id).granted
        )
        found = [entry.id for entry in repo.unissued_orders()]
        assert found == [order.id] * expected and repo.count_unissued_orders() == expected

    def issue_and_cancel(content) -> None:
        invoice = repo.issue(order.id, renderer(content))
        check(False)
        repo.cancel(invoice.id, cancel_renderer(invoice))
        check(True)

    check(False)
    repo.quote(order.id, END, lambda number: b"x")
    check(False)
    repo.confirm(order.id)
    check(True)
    issue_and_cancel(CONTENT)
    changed = replace(CONTENT, seats=6)
    repo.update_order(order.id, changed)  # Entwurf, die Codes gelten weiter
    check(True)
    with pytest.raises(OrderLocked):
        repo.issue(order.id, renderer(changed))
    repo.quote(order.id, END, lambda number: b"x")
    check(True)
    repo.confirm(order.id)
    check(True)
    issue_and_cancel(changed)
    repo.decline(order.id)
    check(False)
    repo.update_order(order.id, CONTENT)
    check(False)
    repo.confirm(order.id)
    check(True)
    repo.update_order(order.id, changed)
    repo.decline(order.id)
    check(False)


def test_later_orders_keep_their_mark_when_an_earlier_one_goes(repo, school):
    first, second = confirmed(repo, school), confirmed(repo, school)
    repo.decline(first.id)
    assert [entry.id for entry in repo.unissued_orders()] == [second.id]


def test_repaired_order_with_valid_codes_stays_visible(repo, connection, schools, school):
    """Mit dem beschädigten Inhalt ging der Eintrag verloren, die Codes gelten trotzdem."""
    order = confirmed(repo, school)
    connection.execute("UPDATE orders SET content = 'fsv1:AAAA'")
    assert repo.count_unissued_orders() == 1
    repo.update_order(order.id, CONTENT)
    assert repo.count_unissued_orders() == 1 and schools.get_school(school.id).license.seats == 5
    assert not repo.can_delete_order(order.id)
    repo.decline(order.id)
    assert repo.count_unissued_orders() == 0


def test_refunds_due(repo, school):
    invoice = issued(repo, school)
    repo.add_payment(invoice.id, D("50"), date(2027, 1, 15))
    assert repo.refunds_due() == (0, D("0.00"))
    repo.cancel(invoice.id, cancel_renderer(invoice))
    assert repo.refunds_due() == (1, D("50.00"))
    repo.add_payment(invoice.id, D("-20"), date(2027, 1, 15))
    assert repo.refunds_due() == (1, D("30.00"))
    repo.add_payment(invoice.id, D("-30"), date(2027, 1, 15))
    assert repo.refunds_due() == (0, D("0.00"))
