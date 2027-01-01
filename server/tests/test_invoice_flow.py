"""Der ganze Weg eines Auftrags über die Seiten der Verwaltung, mit echter Sicherung (FR-18.8)."""
# ruff: noqa: F811 – die Fixtures kommen aus test_admin_invoices

import csv
import io
import time
import zipfile
from contextlib import closing
from dataclasses import replace
from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path
from uuid import UUID

import pytest
from test_admin_feedback import post
from test_admin_invoices import (  # noqa: F401
    KEY,
    LIST,
    ORDERS,
    RECIPIENT,
    SCHOOLS,
    admin,
    admin_without_factor,
    facts,
    numbers,
    pay,
    repo,
    school,
    schools,
    send,
    sessions_never_end,
)
from test_admin_orders import form_of, led_to, page, plain, submit
from test_backup import restore

from frontstage_service.crypto import ContentCipher
from frontstage_service.db import open_connection
from frontstage_service.invoices.models import OrderStatus
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.schools.models import SchoolLicense
from frontstage_service.settings import Settings

D = Decimal
END = date(2027, 7, 31)


@pytest.fixture
def folder(tmp_path) -> Path:
    path = tmp_path / "backup"
    path.mkdir()
    return path


@pytest.fixture
def settings(settings: Settings, folder) -> Settings:
    return replace(settings, data_key=KEY, backup_dir=folder)


def idle(client) -> None:
    runner = client.app.state.backup_runner
    deadline = time.monotonic() + 10
    while runner.running:
        assert time.monotonic() < deadline, "Zeit abgelaufen"
        time.sleep(0.01)


def newest_backup(client, folder: Path, target: Path, clock, monkeypatch) -> list[str]:
    """Nummern der Belege in der jüngsten Sicherung, nach dem Zurückspielen."""
    idle(client)
    assert restore(monkeypatch, sorted(folder.iterdir())[-1], target) == 0
    with closing(open_connection(target)) as restored:
        return [
            entry.number for entry in InvoiceRepository(restored, clock, ContentCipher(KEY)).list_invoices()
        ]


def table(content: bytes) -> list[dict[str, str]]:
    return list(csv.DictReader(io.StringIO(content.decode("utf-8-sig"), newline=""), delimiter=";"))


def test_the_whole_way(admin, repo, schools, school, clock, folder, tmp_path, monkeypatch):
    def overview() -> str:
        return plain(page(admin, "/admin/"))

    def received(year: int) -> str:
        return facts(page(admin, f"{LIST}?year={year}"))["Eingegangen"]

    def license():
        return schools.get_school(school.id).license

    def new_order(seats: str) -> str:
        path = f"{SCHOOLS}/{school.id}/orders/new"
        r = send(admin, path, seats=seats, starts_on="2027-01-01", ends_on="2027-07-31")
        return led_to(r).removesuffix("/edit")

    def issue(path: str):
        target = led_to(send(admin, f"{path}/issue"))
        assert target.startswith(f"{LIST}/")
        return repo.get_invoice(UUID(target.rsplit("/", 1)[1]))

    # Die Sicherung vom Start trägt noch den alten Tag der Uhr; endete sie erst jetzt, gälte sie als veraltet
    idle(admin)
    admin.app.state.backup_runner.succeeded(clock())

    # Auftrag und Annehmen: Die Codes gelten, die Rechnung fehlt
    first = new_order("40")
    assert license() is None and "ohne gültige Rechnung" not in overview()
    led_to(submit(admin, f"{first}/confirm"))
    assert license() == SchoolLicense(40, date(2027, 1, 1), END)
    assert "1 Auftrag ohne gültige Rechnung" in overview()

    # Ausstellen; die Sicherung danach enthält die Rechnung
    clock.now = datetime(2027, 1, 1, 9, 1, tzinfo=UTC)
    invoice = issue(first)
    assert (invoice.number, invoice.gross) == ("RE-2027-0001", D("316.00"))
    assert "ohne gültige Rechnung" not in overview() and "0,00 € von 25.000,00 €" in overview()
    assert newest_backup(admin, folder, tmp_path / "r1", clock, monkeypatch) == ["RE-2027-0001"]

    # Versandvermerk und Teilzahlung
    led_to(send(admin, f"{LIST}/{invoice.id}/send"))
    led_to(pay(admin, invoice, "100", "2027-01-01"))
    assert received(2027) == "100,00 €" and "100,00 € von 25.000,00 €" in overview()

    # Überfällig, Erinnerung
    clock.now = datetime(2027, 2, 10, 9, tzinfo=UTC)
    assert "1 Rechnung überfällig 216,00 € offen" in overview()
    led_to(send(admin, f"{LIST}/{invoice.id}/reminder"))
    log = plain(page(admin, f"{LIST}/{invoice.id}"))
    assert "Zahlungserinnerung als verschickt vermerkt" in log and "Als verschickt vermerkt" in log

    # Storno: Lizenz bleibt, Geld ist zu erstatten, der Auftrag wieder offen
    admin.app.state.backup_runner.request()
    idle(admin)
    led_to(send(admin, f"{LIST}/{invoice.id}/cancel"))
    assert newest_backup(admin, folder, tmp_path / "r2", clock, monkeypatch) == [
        "ST-2027-0001",
        "RE-2027-0001",
    ]
    text = overview()
    assert "überfällig" not in text and "100,00 € zu erstatten" in text
    assert "1 Auftrag ohne gültige Rechnung" in text and license().seats == 40

    # Berichtigen: auch als Entwurf bleibt er zu erledigen
    form = form_of(page(admin, f"{first}/edit")) | {"order_note": "Berichtigt"}
    led_to(post(admin, f"{first}/edit", **form))
    assert repo.get_order(UUID(first.rsplit("/", 1)[1])).status == OrderStatus.draft
    assert "1 Auftrag ohne gültige Rechnung" in overview() and license().seats == 40
    led_to(submit(admin, f"{first}/confirm"))
    assert license() == SchoolLicense(40, date(2027, 1, 1), END)
    again = issue(first)
    assert (again.number, again.gross) == ("RE-2027-0002", D("316.00"))

    # Das Geld wird verrechnet: auf der alten zurück, auf der neuen eingegangen
    led_to(pay(admin, invoice, "-100", "2027-02-10"))
    led_to(pay(admin, again, "316", "2027-02-10"))
    assert "zu erstatten" not in overview() and received(2027) == "316,00 €"

    # Nachbestellung zur Differenz, bezahlt erst im nächsten Jahr
    second = new_order("25")
    led_to(submit(admin, f"{second}/confirm"))
    assert license() == SchoolLicense(65, date(2027, 1, 1), END)
    more = issue(second)
    # Codes 41 bis 60 zu 5,90 €, 61 bis 65 zu 4,90 €
    assert more.gross == D("142.50")
    clock.now = datetime(2028, 1, 10, 9, tzinfo=UTC)
    led_to(pay(admin, more, "142,50", "2028-01-10"))
    assert (received(2027), received(2028)) == ("316,00 €", "142,50 €")
    text = overview()
    assert "142,50 € von 25.000,00 €" in text
    for part in ("überfällig", "zu erstatten", "ohne gültige Rechnung"):
        assert part not in text

    # Ausfuhr: je Jahr so viel wie auf der Umsatzseite
    every = ["RE-2027-0001", "ST-2027-0001", "RE-2027-0002", "RE-2027-0003"]
    assert sorted(numbers(page(admin, LIST))) == sorted(every)
    for year, listed, expected in ((2027, every, D("316.00")), (2028, [], D("142.50"))):
        r = admin.get(f"{LIST}/export?from={year}-01-01&to={year}-12-31&format=zip")
        assert r.status_code == 200
        with zipfile.ZipFile(io.BytesIO(r.content)) as archive:
            names = set(archive.namelist())
            invoices, payments = (table(archive.read(f"{name}.csv")) for name in ("rechnungen", "zahlungen"))
        assert [row["Nummer"] for row in invoices] == listed
        assert names == {"rechnungen.csv", "zahlungen.csv", "SHA256SUMS"} | {
            f"{number}.{kind}" for number in listed for kind in ("pdf", "xml")
        }
        assert (
            sum(D(row["Betrag"].replace(",", ".")) for row in payments) == expected == repo.received_in(year)
        )
