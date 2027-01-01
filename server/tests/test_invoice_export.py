"""Ausfuhr der Rechnungen als CSV und ZIP (FR-18.8)."""
# ruff: noqa: F811 – die Fixtures kommen aus test_admin_invoices

import csv
import hashlib
import io
import zipfile
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal

import pytest
from test_admin_invoices import (  # noqa: F401
    KEY,
    LIST,
    RECIPIENT,
    admin,
    admin_without_factor,
    cancel,
    invoice,
    issue,
    order,
    pay,
    repo,
    school,
    schools,
    sessions_never_end,
)
from test_admin_orders import led_to, page, plain, primary
from test_invoice_repository import CONTENT

from frontstage_service.invoices.models import TaxMode
from frontstage_service.settings import Settings

D = Decimal
EXPORT = f"{LIST}/export"
YEAR = "from=2027-01-01&to=2027-12-31"
HEADER = "Nummer;Datum;Art;Empfänger;Netto;Steuer;Brutto;Fällig;Bezahlt;Letzter Eingang;Bezug"


@pytest.fixture
def settings(settings: Settings) -> Settings:
    return replace(settings, data_key=KEY)


def rows(content: bytes) -> list[dict[str, str]]:
    return list(csv.DictReader(io.StringIO(content.decode("utf-8-sig"), newline=""), delimiter=";"))


def test_list_leads_to_the_export(admin, invoice):
    assert f'href="{EXPORT}"' in page(admin, LIST)
    text = page(admin, EXPORT)
    assert 'value="2027-01-01"' in text and primary(text) == ["ZIP mit allen Belegen"]


def test_csv(admin, repo, schools, school, order, invoice, clock):
    led_to(pay(admin, invoice, "6,52"))
    clock.now += timedelta(days=1)
    led_to(pay(admin, invoice, "20", "2027-01-02"))
    led_to(pay(admin, invoice, "-1"))
    led_to(cancel(admin, invoice))
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, name='=HYPERLINK("x");Müller'))
    other = repo.get_invoice(issue(admin, order))
    r = admin.get(f"{EXPORT}?{YEAR}&format=csv")
    assert r.status_code == 200 and r.headers["cache-control"] == "no-store"
    assert r.headers["content-type"] == "text/csv; charset=utf-8"
    assert 'filename="rechnungen-2027-01-01-bis-2027-12-31.csv"' in r.headers["content-disposition"]
    assert r.content.startswith(b"\xef\xbb\xbf" + HEADER.encode() + b"\r\n")
    assert r.content.count(b"\n") == r.content.count(b"\r\n") == 4
    first, storno, second = rows(r.content)
    assert first == {
        "Nummer": "RE-2027-0001",
        "Datum": "01.01.2027",
        "Art": "Rechnung",
        "Empfänger": "Schulträger Musterstadt",
        "Netto": "96,52",
        "Steuer": "0,00",
        "Brutto": "96,52",
        "Fällig": "31.01.2027",
        "Bezahlt": "25,52",
        "Letzter Eingang": "02.01.2027",
        "Bezug": "ST-2027-0001",
    }
    assert (storno["Nummer"], storno["Art"], storno["Bezug"]) == (
        "ST-2027-0001",
        "Stornorechnung",
        "RE-2027-0001",
    )
    # Beträge bleiben Zahlen, auch mit Minus; entschärft wird nur Text
    assert (storno["Brutto"], storno["Fällig"], storno["Letzter Eingang"]) == ("-96,52", "", "")
    assert second["Nummer"] == other.number and second["Empfänger"] == '\'=HYPERLINK("x");Müller'


def test_last_receipt_is_empty_when_nothing_remains_paid(admin, invoice):
    led_to(pay(admin, invoice, "20"))
    led_to(pay(admin, invoice, "-20"))
    (row,) = rows(admin.get(f"{EXPORT}?{YEAR}&format=csv").content)
    assert (row["Bezahlt"], row["Letzter Eingang"]) == ("0,00", "")


def test_csv_with_tax_and_thousands(admin, repo, school):
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    lines = (replace(CONTENT.lines[0], quantity=D(1), unit_price=D("12345.60")),)
    content = replace(CONTENT, lines=lines, discount_percent=D(0))
    issue(admin, repo.confirm(repo.create_order(school.id, content).id))
    (row,) = rows(admin.get(f"{EXPORT}?{YEAR}&format=csv").content)
    assert (row["Netto"], row["Steuer"], row["Brutto"]) == ("12345,60", "2345,66", "14691,26")


def test_zip_holds_everything_as_issued(admin, repo, invoice):
    led_to(cancel(admin, invoice))
    r = admin.get(f"{EXPORT}?{YEAR}&format=zip")
    assert r.headers["content-type"] == "application/zip" and r.headers["cache-control"] == "no-store"
    assert 'filename="rechnungen-2027-01-01-bis-2027-12-31.zip"' in r.headers["content-disposition"]
    assert int(r.headers["content-length"]) == len(r.content)
    with zipfile.ZipFile(io.BytesIO(r.content)) as archive:
        assert archive.testzip() is None
        files = {name: archive.read(name) for name in archive.namelist()}
    sums = files.pop("SHA256SUMS").decode()
    assert set(files) == {
        "rechnungen.csv",
        *(f"{number}.{kind}" for number in ("RE-2027-0001", "ST-2027-0001") for kind in ("pdf", "xml")),
    }
    assert sorted(sums.splitlines()) == sorted(
        f"{hashlib.sha256(content).hexdigest()}  {name}" for name, content in files.items()
    )
    for entry in repo.list_invoices():
        assert files[f"{entry.number}.pdf"] == repo.invoice_file(entry.id, "pdf")
        assert files[f"{entry.number}.xml"] == repo.invoice_file(entry.id, "xml")
    assert files["rechnungen.csv"] == admin.get(f"{EXPORT}?{YEAR}&format=csv").content


def test_range_uses_the_invoice_date_in_berlin(admin, repo, school, clock):
    clock.now = datetime(2027, 1, 31, 23, 30, tzinfo=UTC)  # in Berlin schon der 1. Februar
    admin.app.state.backup_runner.succeeded(clock.now)
    issue(admin, repo.confirm(repo.create_order(school.id, CONTENT).id))
    january = admin.get(f"{EXPORT}?from=2027-01-01&to=2027-01-31&format=csv")
    assert "keine Rechnung" in plain(january.text) and january.headers["content-type"].startswith("text/html")
    assert len(rows(admin.get(f"{EXPORT}?from=2027-02-01&to=2027-02-01&format=csv").content)) == 1


@pytest.mark.parametrize("kind", ["csv", "zip"])
@pytest.mark.parametrize(
    ("query", "field"),
    [
        ("from=2027-13-01&to=2027-12-31", "from"),
        ("from=&to=2027-12-31", "from"),
        ("from=2027-01-01&to=morgen", "to"),
        ("from=2027-02-01&to=2027-01-31", "to"),
        ("from=2027-01-01", "to"),
    ],
)
def test_wrong_range_is_explained(admin, invoice, query, field, kind):
    r = admin.get(f"{EXPORT}?{query}&format={kind}")
    assert r.status_code == 422 and f'id="{field}-error"' in r.text


def test_unknown_format_shows_the_form(admin, invoice):
    text = page(admin, f"{EXPORT}?{YEAR}&format=exe")
    assert 'value="2027-12-31"' in text


@pytest.mark.parametrize("damage", ["content = 'fsv1:AAAA'", "pdf_sha256 = 'x'", "xml = x'00'"])
def test_damaged_invoice_is_named_and_nothing_is_exported(admin, repo, school, invoice, damage):
    intact = repo.get_invoice(issue(admin, repo.confirm(repo.create_order(school.id, CONTENT).id)))
    db = admin.app.state.connection
    db.execute("DROP TRIGGER invoices_no_update")
    db.execute(f"UPDATE invoices SET {damage} WHERE id = ?", (str(invoice.id),))  # noqa: S608
    r = admin.get(f"{EXPORT}?{YEAR}&format=zip")
    assert r.status_code == 409 and r.headers["content-type"].startswith("text/html")
    assert "RE-2027-0001" in plain(r.text) and "beschädigt" in r.text and intact.number not in r.text


def test_export_changes_nothing_and_closes_its_file(admin, invoice, monkeypatch):
    from frontstage_service.admin import routes_invoices

    opened = []
    original = routes_invoices.SpooledTemporaryFile

    def remember(*args, **kwargs):
        opened.append(original(*args, **kwargs))
        return opened[-1]

    monkeypatch.setattr(routes_invoices, "SpooledTemporaryFile", remember)
    before = list(admin.app.state.connection.iterdump())
    assert admin.get(f"{EXPORT}?{YEAR}&format=zip").status_code == 200
    assert list(admin.app.state.connection.iterdump()) == before
    assert len(opened) == 1 and opened[0].closed
