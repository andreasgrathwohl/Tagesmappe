"""Rechnungen in der Verwaltung: Liste, Ausstellen, Zahlung, Storno, Umsatz (FR-18.8)."""

import html
import logging
import re
import xml.etree.ElementTree as ET
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from test_admin_feedback import post
from test_admin_orders import damage, form_of, hidden_of, led_to, page, plain, primary, submit
from test_admin_overview import enable_factor, log_in
from test_invoice_repository import CONTENT, SELLER, add_expired

from frontstage_service.admin import auth, routes_invoices
from frontstage_service.crypto import ContentCipher
from frontstage_service.invoices.models import LineItem, OrderStatus, TaxMode
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import Settings

D = Decimal
KEY = bytes(range(32))
LIST = "/admin/invoices"
ORDERS = "/admin/orders"
SCHOOLS = "/admin/schools"
SETTINGS = "/admin/settings"
BILLING = "/admin/settings/billing"
NOW = datetime(2027, 1, 1, 9, 0, tzinfo=UTC)
# CONTENT: 99,00 € mit 2,5 % Rabatt
GROSS = D("96.52")
DUE = date(2027, 1, 31)
RECIPIENT = BillingContent(
    "Schulträger Musterstadt", "Musterweg 1", "12345", "Musterstadt", email="amt@example.com"
)
GET_PATHS = [
    LIST,
    f"{LIST}/{{invoice_id}}",
    f"{LIST}/{{invoice_id}}/invoice.pdf",
    f"{LIST}/{{invoice_id}}/invoice.xml",
    f"{LIST}/{{invoice_id}}/payment",
    f"{LIST}/{{invoice_id}}/cancel",
    f"{LIST}/{{invoice_id}}/delete",
    f"{LIST}/{{invoice_id}}/send",
    f"{LIST}/{{invoice_id}}/reminder",
    f"{LIST}/{{invoice_id}}/reminder.pdf",
]
EXPORT = f"{LIST}/export"
POST_PATHS = [
    path for path in GET_PATHS if path.endswith(("/payment", "/cancel", "/delete", "/send", "/reminder"))
]


@pytest.fixture
def settings(settings: Settings) -> Settings:
    return replace(settings, data_key=KEY)


@pytest.fixture(autouse=True)
def sessions_never_end(monkeypatch) -> None:
    """Hier springt die Uhr um Monate; wie lange eine Sitzung gilt, prüfen die Tests der Anmeldung."""
    monkeypatch.setattr(auth, "_is_recent", lambda *_: True)


@pytest.fixture
def admin_without_factor(client, clock) -> TestClient:
    clock.now = NOW
    return log_in(client)


@pytest.fixture
def admin(admin_without_factor, clock) -> TestClient:
    enable_factor(admin_without_factor.app, clock)
    admin_without_factor.app.state.backup_runner.succeeded(NOW)
    return admin_without_factor


@pytest.fixture
def schools(client, clock) -> SchoolRepository:
    return SchoolRepository(client.app.state.connection, clock, client.app.state.cipher)


@pytest.fixture
def repo(client, clock) -> InvoiceRepository:
    return InvoiceRepository(client.app.state.connection, clock, client.app.state.cipher)


@pytest.fixture
def school(schools, repo):
    """Mit Empfänger und Absender, damit sich ausstellen lässt."""
    repo.set_seller(SELLER)
    created = schools.create_school(SchoolContent(name="Musterschule"))
    schools.create_assigned_billing_party(created.id, RECIPIENT)
    return schools.get_school(created.id)


@pytest.fixture
def order(repo, school, clock):
    clock.now = NOW
    return repo.confirm(repo.create_order(school.id, CONTENT).id)


@pytest.fixture
def backups(client, monkeypatch) -> list[int]:
    requested: list[int] = []
    monkeypatch.setattr(client.app.state.backup_runner, "request", lambda: requested.append(1))
    return requested


def send(client, path: str, **data):
    """Seite öffnen und mit allen versteckten Feldern abschicken."""
    return post(client, path, **hidden_of(client.get(path).text) | data)


def issue(client, order) -> UUID:
    target = led_to(send(client, f"{ORDERS}/{order.id}/issue"))
    assert re.fullmatch(rf"{LIST}/[0-9a-f-]{{36}}", target), target
    return UUID(target.rsplit("/", 1)[1])


@pytest.fixture
def invoice(admin, repo, order):
    return repo.get_invoice(issue(admin, order))


def pay(client, invoice, amount: str, received_on: str = "2027-01-01"):
    return send(client, f"{LIST}/{invoice.id}/payment", amount=amount, received_on=received_on)


def cancel(client, invoice):
    return send(client, f"{LIST}/{invoice.id}/cancel")


def counts(client) -> tuple[int, ...]:
    db = client.app.state.connection
    return tuple(
        db.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]  # noqa: S608
        for table in ("invoices", "payments", "audit_log", "deliveries")
    )


def badge(text: str) -> str:
    found = re.search(r'href="/admin/invoices"[^>]*>Rechnungen <span class="badge">(.*?)</span></span>', text)
    return plain(found.group(1)) if found else ""


def numbers(text: str) -> list[str]:
    """Erste Spalte der Liste."""
    body = text[text.index("<tbody>") : text.index("</tbody>")] if "<tbody>" in text else ""
    return [plain(name) for name in re.findall(r"<td[^>]*><a [^>]*>(.*?)</a>", body)]


def facts(text: str) -> dict[str, str]:
    return {plain(k): plain(v) for k, v in re.findall(r"<dt>(.*?)</dt>\s*<dd[^>]*>(.*?)</dd>", text, re.S)}


# --- Zugang ---


def test_path_lists_are_complete(client):
    paths = {p: set(m) for p, m in client.app.openapi()["paths"].items() if p.startswith(LIST)}
    assert {path for path, methods in paths.items() if "get" in methods} == {*GET_PATHS, EXPORT}
    assert {path for path, methods in paths.items() if "post" in methods} == set(POST_PATHS)


@pytest.mark.parametrize("path", [*GET_PATHS, EXPORT])
def test_without_factor_and_schools_everything_leads_to_settings(admin_without_factor, path):
    target = path.format(invoice_id=uuid4())
    assert led_to(admin_without_factor.get(target)) == SETTINGS
    if path in POST_PATHS:
        assert led_to(post(admin_without_factor, target)) == SETTINGS


@pytest.mark.parametrize("path", [*POST_PATHS, f"{ORDERS}/{{order_id}}/issue"])
def test_posts_need_session_and_csrf(client, clock, admin, repo, school, invoice, path):
    if "/reminder" in path:
        clock.now += timedelta(days=40)  # überfällig
    other = repo.confirm(repo.create_order(school.id, CONTENT).id)
    target = path.format(invoice_id=invoice.id, order_id=other.id)
    data = hidden_of(client.get(target).text) | {"amount": "10", "received_on": "2027-01-01"}
    before = counts(client)
    assert client.post(target, data=data).status_code == 403
    assert client.post(target, data={**data, "csrf_token": "falsch"}).status_code == 403
    client.cookies.clear()
    token = re.search(r'name="csrf_token" value="([^"]+)"', client.get("/admin/login").text).group(1)
    r = client.post(target, data={**data, "csrf_token": token})
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    assert counts(client) == before


@pytest.mark.parametrize("path", [*GET_PATHS, EXPORT, f"{ORDERS}/{{order_id}}/issue"])
def test_get_needs_session_and_never_changes(client, clock, admin, repo, school, invoice, path):
    if "/reminder" in path:
        clock.now += timedelta(days=40)  # überfällig
    other = repo.confirm(repo.create_order(school.id, CONTENT).id)
    target = path.format(invoice_id=invoice.id, order_id=other.id)
    before = list(client.app.state.connection.iterdump())
    r = client.get(target)
    assert r.status_code == 200 and r.headers["cache-control"] == "no-store"
    if not path.endswith((".pdf", ".xml")):
        assert "style=" not in r.text and "<script>" not in r.text
    assert list(client.app.state.connection.iterdump()) == before
    client.cookies.clear()
    assert client.get(target).headers["location"].startswith("/admin/login")


@pytest.mark.parametrize("unknown", [str(UUID(int=1)), "keine-kennung"])
def test_unknown_invoice_is_404(admin, school, unknown):
    for path in GET_PATHS[1:]:
        target = path.format(invoice_id=unknown)
        assert admin.get(target).status_code == 404, path
        if path in POST_PATHS:
            assert post(admin, target).status_code == 404, path
    assert "Zu den Rechnungen" in page(admin, f"{LIST}/{unknown}", 404)
    assert admin.get(f"{ORDERS}/{unknown}/issue").status_code == 404


# --- Der ganze Weg ---


def test_from_school_to_paid(admin, repo, school, backups):
    r = post(
        admin, f"{SCHOOLS}/{school.id}/orders/new", seats="40", starts_on="2027-01-01", ends_on="2027-07-31"
    )
    path = led_to(r).removesuffix("/edit")
    assert led_to(submit(admin, f"{path}/confirm")) == path
    assert primary(page(admin, path)) == ["Rechnung ausstellen"]

    text = plain(page(admin, f"{path}/issue"))
    for expected in (
        "Schulträger Musterstadt",
        "316,00 €",
        "Kleinunternehmer (§ 19 UStG)",
        "01.01.2027",
        "31.01.2027",
        "Danach lässt sich nichts mehr ändern.",
    ):
        assert expected in text
    assert primary(page(admin, f"{path}/issue")) == ["Rechnung ausstellen"]

    r = send(admin, f"{path}/issue")
    target = led_to(r)
    text = page(admin, r.headers["location"])
    assert "Die Rechnung RE-2027-0001 ist ausgestellt." in text
    assert "Rechnung RE-2027-0001" in plain(text) and primary(text) == ["Als verschickt vermerken"]
    assert facts(text)["Offen"] == "316,00 €" and 'class="state state-open">Offen<' in text
    assert backups == [1]
    invoice = repo.get_invoice(UUID(target.rsplit("/", 1)[1]))
    assert invoice.due_on == DUE and invoice.gross == D("316.00")

    r = send(admin, f"{target}/send")
    assert led_to(r) == target and primary(page(admin, target)) == ["Zahlung eintragen"]

    r = pay(admin, invoice, "100,50")
    assert led_to(r) == target and "Die Zahlung ist eingetragen." in page(admin, r.headers["location"])
    text = page(admin, target)
    assert "state-partly" in text and "Teilweise bezahlt" in text and facts(text)["Offen"] == "215,50 €"
    # Der Rest steht schon im Formular
    assert 'value="215,50"' in page(admin, f"{target}/payment")

    led_to(pay(admin, invoice, "215.50"))
    text = page(admin, target)
    assert "state-paid" in text and facts(text)["Offen"] == "0,00 €"
    assert primary(text) == ["PDF herunterladen"]
    log = plain(text[text.index('id="h-log"') :])
    assert log.count("Zahlung eingetragen") == 2 and "Rechnung ausgestellt" in log
    assert "Rechnung RE-2027-0001" not in text[text.index('id="h-log"') :]


def test_order_page_leads_to_its_invoice(admin, order, invoice):
    path = f"{LIST}/{invoice.id}"
    assert f'href="{path}">Rechnung ansehen' in page(admin, f"{ORDERS}/{order.id}")
    assert led_to(admin.get(f"{ORDERS}/{order.id}/issue")) == path


# --- Ausstellen ---


def test_double_click_issues_once(admin, repo, order):
    path = f"{ORDERS}/{order.id}/issue"
    data = hidden_of(page(admin, path))
    first, second = post(admin, path, **data), post(admin, path, **data)
    assert led_to(first) == led_to(second)
    assert [invoice.number for invoice in repo.list_invoices()] == ["RE-2027-0001"]


def test_second_click_during_the_first_lands_on_the_invoice(admin, repo, order, monkeypatch):
    """Beide Anfragen haben den Auftrag noch als angenommen gelesen."""
    path = f"{ORDERS}/{order.id}/issue"
    original = InvoiceRepository.issue

    def twice(self, *args, **kwargs):
        original(self, *args, **kwargs)
        return original(self, *args, **kwargs)

    monkeypatch.setattr(InvoiceRepository, "issue", twice)
    target = led_to(send(admin, path))
    (invoice,) = repo.list_invoices()
    assert target == f"{LIST}/{invoice.id}"


def test_old_page_does_not_issue_again_after_a_cancellation(admin, repo, order):
    path = f"{ORDERS}/{order.id}/issue"
    data = hidden_of(page(admin, path))
    led_to(post(admin, path, **data))
    led_to(cancel(admin, repo.find_invoice_for_order(order.id)))
    r = post(admin, path, **data)
    assert r.headers["location"] == f"{ORDERS}/{order.id}?stale=1"
    assert len(repo.list_invoices()) == 2


CHANGES = {
    "recipient": lambda s, r, c, p: s.update_billing_party(p, replace(RECIPIENT, street="Musterweg 9")),
    "email": lambda s, r, c, p: s.update_billing_party(p, replace(RECIPIENT, email="")),
    "seller": lambda s, r, c, p: r.set_seller(replace(SELLER, iban="DE89370400440532013000")),
    "due_days": lambda s, r, c, p: r.set_due_days(14),
    "tax_mode": lambda s, r, c, p: r.add_tax_mode(date(2027, 1, 1), TaxMode.standard),
    "day": lambda s, r, c, p: setattr(c, "now", NOW + timedelta(days=1)),
    "order": lambda s, r, c, p: _change_order(r),
}


def _change_order(repo) -> None:
    (order,) = repo.list_orders()
    repo.update_order(order.id, replace(CONTENT, note="Neu"))
    repo.confirm(order.id)


@pytest.mark.parametrize("moment", ["before", "inside"])
@pytest.mark.parametrize("change", CHANGES)
def test_only_what_the_page_showed_is_issued(
    admin, repo, schools, clock, school, order, monkeypatch, change, moment
):
    path = f"{ORDERS}/{order.id}/issue"
    data = hidden_of(page(admin, path))

    original = InvoiceRepository.issue

    def apply() -> None:
        CHANGES[change](schools, repo, clock, school.billing_party_id)

    if moment == "before":
        apply()
    else:

        def changed_just_before(self, *args, **kwargs):
            apply()
            return original(self, *args, **kwargs)

        monkeypatch.setattr(InvoiceRepository, "issue", changed_just_before)
    r = post(admin, path, **data)
    assert r.headers["location"] == f"{ORDERS}/{order.id}?stale=1"
    assert repo.list_invoices() == [] and repo.get_order(order.id).status == OrderStatus.confirmed
    monkeypatch.setattr(InvoiceRepository, "issue", original)
    assert "inzwischen geändert" in page(admin, r.headers["location"])
    # Nichts verbraucht: Die nächste bekommt die erste Nummer
    assert repo.get_invoice(issue(admin, order)).number == "RE-2027-0001"


def test_forged_fields_issue_nothing(admin, repo, order):
    path = f"{ORDERS}/{order.id}/issue"
    data = hidden_of(page(admin, path))
    for wrong in ({"version": "99"}, {"version": ""}, {"invoice_seen": ""}, {"invoice_seen": "x"}):
        assert post(admin, path, **data | wrong).headers["location"].endswith("?stale=1")
    assert repo.list_invoices() == []


def refused(client, repo, order) -> str:
    """Text der gesperrten Seite, geprüft für Öffnen und Abschicken."""
    path = f"{ORDERS}/{order.id}/issue"
    text = page(client, path)
    assert primary(text) == [] and "<form method" not in text[text.index("<main") :]
    before = counts(client)
    r = post(client, path, version=str(order.revision), invoice_seen="x")
    assert r.status_code == 409 and r.headers["cache-control"] == "no-store"
    assert counts(client) == before and repo.list_invoices() == []
    return text


def test_nothing_is_issued_without_a_backup(admin, repo, order, clock, settings, tmp_path):
    runner = admin.app.state.backup_runner
    clock.now = NOW + timedelta(days=2)
    assert primary(page(admin, f"{ORDERS}/{order.id}/issue")) == ["Rechnung ausstellen"]
    clock.now += timedelta(seconds=1)
    text = refused(admin, repo, order)
    assert "Die letzte Sicherung ist älter als zwei Tage" in plain(text)
    assert f'href="{BILLING}#h-backup"' in text
    runner._last_success = None
    assert "Es ist noch keine Sicherung eingerichtet" in plain(refused(admin, repo, order))
    admin.app.state.settings = replace(settings, backup_dir=tmp_path)
    text = plain(refused(admin, repo, order))
    assert "Es gibt noch keine fertige Sicherung" in text and "eingerichtet" not in text


def test_backup_section_explains_the_setup(admin, settings, tmp_path, repo, school):
    runner = admin.app.state.backup_runner
    assert "Letzte Sicherung: 01.01.2027, 10:00 Uhr" in plain(page(admin, BILLING))
    runner._last_success = None
    text = plain(page(admin, BILLING))
    assert "BACKUP_DIR" in text and "zweiten Gerät" in text
    admin.app.state.settings = replace(settings, backup_dir=tmp_path)
    text = plain(page(admin, BILLING))
    assert "Noch keine fertige Sicherung" in text and "BACKUP_DIR" in text


def test_missing_seller_is_linked(client, clock, admin_without_factor, schools, repo):
    enable_factor(client.app, clock)
    client.app.state.backup_runner.succeeded(NOW)
    school = schools.create_school(SchoolContent(name="Musterschule"))
    schools.create_assigned_billing_party(school.id, RECIPIENT)
    order = repo.confirm(repo.create_order(school.id, CONTENT).id)
    text = refused(client, repo, order)
    assert "Der Absender fehlt" in plain(text) and f'href="{BILLING}/seller"' in text


@pytest.mark.parametrize(
    ("field", "name"),
    [
        ("name", "Name"),
        ("street", "Straße"),
        ("postcode", "PLZ"),
        ("city", "Ort"),
        ("contact", "Ansprechperson"),
        ("phone", "Telefon"),
        ("email", "E-Mail"),
        ("iban", "IBAN"),
        ("bank", "Bank"),
        ("tax_number", "Steuernummer oder USt-IdNr."),
    ],
)
def test_incomplete_seller_is_named(admin, repo, order, field, name):
    repo.set_seller(replace(SELLER, **{field: " "}))
    text = refused(admin, repo, order)
    assert f"Beim Absender fehlt: {name}" in plain(text) and f'href="{BILLING}/seller"' in text


def test_vat_id_replaces_the_tax_number(admin, repo, order):
    repo.set_seller(replace(SELLER, tax_number="", vat_id="DE123456789"))
    issue(admin, order)


@pytest.mark.parametrize(
    ("changes", "names"),
    [
        ({"street": ""}, "Straße"),
        ({"postcode": "", "city": ""}, "PLZ, Ort"),
        # Mit Zusatz ist die Anschrift nicht leer, aber trotzdem unvollständig
        ({"street": "", "address_extra": "Amt für Schulen"}, "Straße"),
    ],
)
def test_incomplete_recipient_is_named(admin, repo, schools, school, order, changes, names):
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, **changes))
    text = refused(admin, repo, order)
    assert f"Beim Rechnungsempfänger fehlt: {names}" in plain(text)
    assert f"/admin/billing/{school.billing_party_id}/edit?school={school.id}" in text


def test_everything_missing_is_listed_at_once(admin, repo, schools, school, order, clock):
    schools.set_billing_party(school.id, None)
    repo.set_seller(replace(SELLER, phone=""))
    clock.now = NOW + timedelta(days=3)
    text = refused(admin, repo, order)
    for part in (f"{SCHOOLS}/{school.id}/billing", f"{BILLING}/seller", "#h-backup"):
        assert part in text


def test_accepted_quote_with_another_tax_mode_blocks(admin, repo, school):
    created = repo.create_order(school.id, CONTENT)
    repo.quote(created.id, date(2027, 1, 31), lambda number: b"%PDF")
    order = repo.confirm(created.id)
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    text = refused(admin, repo, order)
    assert f"Das Angebot {order.quote_number} nennt eine andere Steuerart" in plain(text)
    assert f'href="{ORDERS}/{order.id}/edit"' in text


def test_invoice_without_quote_uses_the_tax_mode_of_the_day(admin, repo, order):
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    text = plain(page(admin, f"{ORDERS}/{order.id}/issue"))
    assert "Regelbesteuerung (19 % Umsatzsteuer)" in text and "114,86 €" in text
    assert repo.get_invoice(issue(admin, order)).gross == D("114.86")


@pytest.mark.parametrize("state", ["draft", "declined"])
def test_only_accepted_orders_are_issued(admin, repo, school, state):
    order = repo.create_order(school.id, CONTENT)
    if state == "declined":
        repo.decline(order.id)
    path = f"{ORDERS}/{order.id}/issue"
    assert admin.get(path).headers["location"].endswith("?stale=1")
    assert post(admin, path).headers["location"].endswith("?stale=1")


def test_damaged_order_is_explained(admin, repo, order):
    damage(admin, order.id)
    path = f"{ORDERS}/{order.id}/issue"
    assert "Zum beschädigten Auftrag" in page(admin, path, 409)
    assert post(admin, path).status_code == 409


@pytest.mark.parametrize("step", ["issue", "cancel"])
@pytest.mark.parametrize("error", [ValueError("Geheimtext"), RuntimeError("Geheimtext")])
def test_failed_document_uses_no_number(
    admin, repo, school, invoice, monkeypatch, caplog, backups, step, error
):
    def fail(*_: object) -> bytes:
        raise error

    order = repo.confirm(repo.create_order(school.id, CONTENT).id)
    path = f"{ORDERS}/{order.id}/issue" if step == "issue" else f"{LIST}/{invoice.id}/cancel"
    before = counts(admin)
    monkeypatch.setattr(routes_invoices, "invoice_pdf", fail)
    r = send(admin, path)
    assert r.status_code == 409 and 'role="alert"' in r.text and "Geheimtext" not in r.text
    assert "Geheimtext" not in caplog.text and type(error).__name__ in caplog.text
    assert counts(admin) == before and backups == []
    monkeypatch.undo()
    led_to(send(admin, path))
    numbers = {entry.number for entry in repo.list_invoices()}
    assert numbers == {"RE-2027-0001", "RE-2027-0002" if step == "issue" else "ST-2027-0001"}


@pytest.mark.parametrize("error", [ValueError("x"), RuntimeError("x")])
def test_failed_cancellation_says_what_is_left(admin, invoice, monkeypatch, error):
    def fail(*_: object) -> bytes:
        raise error

    monkeypatch.setattr(routes_invoices, "invoice_pdf", fail)
    text = plain(send(admin, f"{LIST}/{invoice.id}/cancel").text)
    assert "Die Rechnung ist nicht storniert" in text
    # Ihre Angaben sind eingefroren: Dort gibt es nichts zu prüfen
    assert "Prüfe Absender" not in text


# --- Dateien ---


def profile(xml: bytes) -> str:
    return next(
        e.text
        for e in ET.fromstring(xml).iter()  # noqa: S314 – selbst erzeugt
        if e.text and e.text.startswith("urn:cen.eu")
    )


def test_files_stay_as_issued(admin, repo, schools, school, invoice):
    path = f"{LIST}/{invoice.id}"
    pdf, xml = admin.get(f"{path}/invoice.pdf"), admin.get(f"{path}/invoice.xml")
    for r, suffix, kind in ((pdf, "pdf", "application/pdf"), (xml, "xml", "application/xml")):
        assert r.status_code == 200 and r.headers["content-type"].split(";")[0] == kind
        assert r.headers["content-disposition"] == f'attachment; filename="RE-2027-0001.{suffix}"'
        assert r.headers["cache-control"] == "no-store" and r.headers["x-content-type-options"] == "nosniff"
    assert pdf.content.startswith(b"%PDF") and "xrechnung" in profile(xml.content)
    schools.update_billing_party(school.billing_party_id, BillingContent("Anderer Träger"))
    repo.set_seller(replace(SELLER, name="Erika Musterfrau"))
    assert admin.get(f"{path}/invoice.pdf").content == pdf.content
    assert admin.get(f"{path}/invoice.xml").content == xml.content
    text = page(admin, path)
    assert "Schulträger Musterstadt" in text and "Anderer Träger" not in text


def test_route_id_puts_the_xrechnung_first(admin, repo, schools, school, order):
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, route_id="04011000-12345-03"))
    text = page(admin, f"{LIST}/{issue(admin, order)}")
    assert text.index(">XRechnung herunterladen<") < text.rindex(">PDF herunterladen<")


def test_pdf_comes_first_without_route_id(admin, invoice):
    text = page(admin, f"{LIST}/{invoice.id}")
    assert text.index(">PDF herunterladen<") < text.index(">XRechnung herunterladen<")


def test_missing_xrechnung_is_explained(admin, repo, schools, school, order):
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, email=""))
    # Vorher, solange sich die Adresse noch eintragen lässt
    assert "keine XRechnung" in plain(page(admin, f"{ORDERS}/{order.id}/issue"))
    path = f"{LIST}/{issue(admin, order)}"
    text = page(admin, path)
    assert "XRechnung herunterladen" not in text and "keine E-Mail-Adresse" in plain(text)
    assert "xrechnung" not in profile(admin.get(f"{path}/invoice.xml").content)


@pytest.mark.parametrize(("damaged", "intact"), [("pdf", "xml"), ("xml", "pdf")])
def test_damaged_file_is_explained_and_the_other_stays(admin, invoice, damaged, intact):
    db = admin.app.state.connection
    before = admin.get(f"{LIST}/{invoice.id}/invoice.{intact}").content
    db.execute("DROP TRIGGER invoices_no_update")
    db.execute(f"UPDATE invoices SET {damaged} = x'00'")  # noqa: S608
    text = plain(page(admin, f"{LIST}/{invoice.id}/invoice.{damaged}", 409))
    assert f"Die {damaged.upper()}-Datei dieses Belegs ist beschädigt" in text and "Sicherung" in text
    r = admin.get(f"{LIST}/{invoice.id}/invoice.{intact}")
    assert r.status_code == 200 and r.content == before


def test_damaged_content_keeps_number_and_amounts(admin, invoice):
    db = admin.app.state.connection
    db.execute("DROP TRIGGER invoices_no_update")
    db.execute("UPDATE invoices SET content = 'fsv1:AAAA'")
    text = page(admin, f"{LIST}/{invoice.id}")
    assert "RE-2027-0001" in text and "96,52 €" in text and "beschädigt" in text
    # Ob die Datei eine XRechnung ist, steht im beschädigten Teil
    assert "XML herunterladen" in text and "XRechnung" not in text
    assert "RE-2027-0001" in page(admin, LIST)
    text = page(admin, f"{LIST}/{invoice.id}/cancel")
    assert "beschädigt" in text and "Rechnung stornieren</button>" not in text
    assert post(admin, f"{LIST}/{invoice.id}/cancel").status_code == 409
    led_to(pay(admin, invoice, "10"))


# --- Zahlungen ---


@pytest.mark.parametrize(
    ("data", "field"),
    [
        ({"amount": "0"}, "amount"),
        ({"amount": "-0,00"}, "amount"),
        ({"amount": ""}, "amount"),
        ({"amount": "1.000"}, "amount"),
        ({"amount": "1.000,00"}, "amount"),
        ({"amount": "1,234"}, "amount"),
        ({"amount": "10000000"}, "amount"),
        ({"amount": "-0,01"}, "amount"),
        ({"received_on": "2027-01-02"}, "received_on"),
        ({"received_on": "2025-12-31"}, "received_on"),
        ({"received_on": ""}, "received_on"),
        ({"received_on": "gestern"}, "received_on"),
    ],
)
def test_wrong_payment_is_explained(admin, repo, invoice, data, field):
    values = {"amount": "10", "received_on": "2027-01-01"} | data
    r = send(admin, f"{LIST}/{invoice.id}/payment", **values)
    assert r.status_code == 422 and f'id="{field}-error"' in r.text and "<title>Fehler: " in r.text
    other = "received_on" if field == "amount" else "amount"
    assert f'value="{values[other]}"' in r.text and f'id="{other}-error"' not in r.text
    assert repo.payments(invoice.id) == []


def test_payment_from_a_year_before_is_possible(admin, repo, invoice):
    led_to(pay(admin, invoice, "10", "2026-01-01"))
    assert repo.received_in(2026) == D("10.00")


def test_payment_sent_twice_counts_once(admin, repo, invoice):
    path = f"{LIST}/{invoice.id}/payment"
    data = hidden_of(page(admin, path)) | {"amount": "10", "received_on": "2027-01-01"}
    assert led_to(post(admin, path, **data)) == led_to(post(admin, path, **data)) == f"{LIST}/{invoice.id}"
    assert [p.amount for p in repo.payments(invoice.id)] == [D("10.00")]
    # Zurückgeblättert und anderes eingetragen: erst zeigen, dann als zweite Zahlung annehmen
    r = post(admin, path, **data | {"amount": "20"})
    text = html.unescape(r.text)
    assert r.status_code == 409 and "schon 10,00 € vom 01.01.2027 eingetragen" in text
    assert 'value="20"' in text and len(repo.payments(invoice.id)) == 1
    led_to(post(admin, path, **hidden_of(text) | {"amount": "20", "received_on": "2027-01-01"}))
    # Dieselbe Zahlung noch einmal über ein neues Formular ist eine echte zweite
    led_to(pay(admin, invoice, "20"))
    assert [p.amount for p in repo.payments(invoice.id)] == [D("10.00"), D("20.00"), D("20.00")]


@pytest.mark.parametrize("entry_id", ["", "keine-kennung"])
def test_payment_without_its_id_is_not_recorded(admin, repo, invoice, entry_id):
    r = send(admin, f"{LIST}/{invoice.id}/payment", amount="10", received_on="2027-01-01", entry_id=entry_id)
    assert r.status_code == 409 and repo.payments(invoice.id) == []


def test_overpayment_is_shown(admin, invoice):
    led_to(pay(admin, invoice, "100"))
    text = page(admin, f"{LIST}/{invoice.id}")
    assert "3,48 € zu viel bezahlt" in plain(text) and facts(text)["Offen"] == "0,00 €"
    led_to(pay(admin, invoice, "-3,48"))
    text = page(admin, f"{LIST}/{invoice.id}")
    assert "zu viel" not in text and "−3,48 €" in text and "state-paid" in text


def test_correction_never_goes_below_zero(admin, repo, invoice):
    led_to(pay(admin, invoice, "10"))
    r = pay(admin, invoice, "-10,01")
    assert r.status_code == 422 and "höchstens 10,00 €" in html.unescape(r.text)
    path = f"{LIST}/{invoice.id}/payment"
    data = hidden_of(page(admin, path)) | {"amount": "-10", "received_on": "2027-01-01"}
    # Auch das zweite Abschicken führt zurück und meldet nicht etwa fehlendes Geld
    assert led_to(post(admin, path, **data)) == led_to(post(admin, path, **data))
    assert repo.get_invoice(invoice.id).paid == 0


def test_cancellation_takes_no_payment(admin, repo, invoice):
    led_to(cancel(admin, invoice))
    storno = repo.get_invoice(repo.get_invoice(invoice.id).cancelled_by_id)
    path = f"{LIST}/{storno.id}"
    assert "Zahlung eintragen" not in page(admin, path)
    assert led_to(admin.get(f"{path}/payment")) == path
    assert led_to(post(admin, f"{path}/payment", amount="1", received_on="2027-01-01")) == path
    assert repo.payments(storno.id) == []


# --- Storno ---


def test_cancel(admin, repo, school, order, invoice, backups):
    path = f"{LIST}/{invoice.id}"
    text = page(admin, f"{path}/cancel")
    assert "RE-2027-0001" in text and "96,52 €" in text and primary(text) == ["Rechnung stornieren"]
    r = cancel(admin, invoice)
    assert led_to(r) == path and backups == [1]
    text = page(admin, r.headers["location"])
    assert "ist storniert" in text and "Schule auch sperren?" in text
    assert f'href="{SCHOOLS}/{school.id}/block"' in text
    # Was als Nächstes kommt
    assert "wieder angenommen" in text
    for step in ("/edit", "/issue", "/decline"):
        assert f'href="{ORDERS}/{order.id}{step}"' in text
    assert facts(text)["Offen"] == "0,00 €" and "erstatten" not in text
    storno = repo.get_invoice(repo.get_invoice(invoice.id).cancelled_by_id)
    assert primary(text) == ["Stornorechnung ansehen"] and f'href="{LIST}/{storno.id}"' in text
    assert repo.get_order(order.id).status == OrderStatus.confirmed
    text = page(admin, f"{LIST}/{storno.id}")
    assert "Stornorechnung ST-2027-0001" in plain(text) and f'href="{path}">RE-2027-0001' in text
    assert "−96,52 €" in text and "stornieren" not in text
    xml = admin.get(f"{LIST}/{storno.id}/invoice.xml")
    assert b"RE-2027-0001" in xml.content and "xrechnung" in profile(xml.content)
    assert 'filename="ST-2027-0001.xml"' in xml.headers["content-disposition"]


def test_double_click_cancels_once(admin, repo, invoice):
    path = f"{LIST}/{invoice.id}/cancel"
    data = hidden_of(page(admin, path))
    first, second = post(admin, path, **data), post(admin, path, **data)
    assert first.headers["location"] == second.headers["location"]
    assert [entry.number for entry in repo.list_invoices()] == ["ST-2027-0001", "RE-2027-0001"]
    text = page(admin, path)
    assert "schon storniert" in text and "ST-2027-0001" in text and primary(text) == []


def test_second_cancellation_during_the_first_lands_on_it(admin, repo, invoice, monkeypatch):
    original = InvoiceRepository.cancel

    def twice(self, *args, **kwargs):
        original(self, *args, **kwargs)
        return original(self, *args, **kwargs)

    monkeypatch.setattr(InvoiceRepository, "cancel", twice)
    assert led_to(cancel(admin, invoice)) == f"{LIST}/{invoice.id}"
    assert len(repo.list_invoices()) == 2


def test_cancellation_itself_cannot_be_cancelled(admin, repo, invoice):
    led_to(cancel(admin, invoice))
    path = f"{LIST}/{repo.get_invoice(invoice.id).cancelled_by_id}/cancel"
    assert "Eine Stornorechnung lässt sich nicht stornieren." in page(admin, path)
    assert post(admin, path).status_code == 409 and len(repo.list_invoices()) == 2


def test_paid_then_cancelled_shows_the_refund(admin, repo, invoice):
    led_to(pay(admin, invoice, "96,52"))
    assert "96,52 € zu erstatten" in plain(page(admin, f"{LIST}/{invoice.id}/cancel"))
    led_to(cancel(admin, invoice))
    path = f"{LIST}/{invoice.id}"
    text = page(admin, path)
    assert "96,52 € zu erstatten" in plain(text) and primary(text) == ["Erstattung eintragen"]
    assert "96,52 € zu erstatten" in plain(page(admin, LIST))
    assert 'value="-96,52"' in page(admin, f"{path}/payment")
    led_to(pay(admin, invoice, "-96,52"))
    text = page(admin, path)
    assert "zu erstatten" not in plain(text) and primary(text) == ["Stornorechnung ansehen"]
    assert repo.received_in(2027) == 0


def test_new_invoice_after_the_cancellation_is_linked(admin, repo, order, invoice):
    led_to(cancel(admin, invoice))
    new = issue(admin, order)
    text = page(admin, f"{LIST}/{invoice.id}")
    assert f'href="{LIST}/{new}">RE-2027-0002' in text and "wieder angenommen" not in text
    assert "state-cancelled" in text


# --- Liste ---


@pytest.fixture
def several(admin, repo, schools, school, clock):
    """Überfällig, teilweise bezahlt, storniert, bezahlt und noch nicht ausgestellt."""

    def issued(day: date, paid: str = ""):
        clock.now = datetime(day.year, day.month, day.day, 9, tzinfo=UTC)
        admin.app.state.backup_runner.succeeded(clock.now)
        invoice = repo.get_invoice(issue(admin, repo.confirm(repo.create_order(school.id, CONTENT).id)))
        if paid:
            led_to(pay(admin, invoice, paid, day.isoformat()))
        return invoice

    found = {
        "paid": issued(date(2026, 12, 1), "96,52"),
        "overdue": issued(date(2026, 12, 2), "1"),
        "cancelled": issued(date(2026, 12, 3)),
        "partly": issued(date(2027, 1, 2), "1"),
        "open": issued(date(2027, 1, 3)),
    }
    led_to(cancel(admin, found["cancelled"]))
    clock.now = datetime(2027, 1, 4, 9, tzinfo=UTC)
    repo.confirm(repo.create_order(school.id, CONTENT).id)
    return found


ALL = [
    "RE-2026-0002",
    "Noch nicht ausgestellt",
    "ST-2027-0001",
    "RE-2027-0002",
    "RE-2027-0001",
    "Noch nicht ausgestellt",  # der Auftrag der stornierten Rechnung
    "RE-2026-0003",
    "RE-2026-0001",
]


def test_list_puts_overdue_first_then_newest(admin, several):
    text = page(admin, LIST)
    assert numbers(text) == ALL
    assert "Schulträger Musterstadt" in text and "95,52 €" in text and "01.01.2027" in text
    assert "8 Einträge" in plain(text)


@pytest.mark.parametrize(
    ("query", "expected"),
    [
        ("state=overdue", ["RE-2026-0002"]),
        ("state=unissued", ["Noch nicht ausgestellt"] * 2),
        ("state=open", ["RE-2027-0002"]),
        ("state=partly", ["RE-2027-0001"]),
        ("state=paid", ["RE-2026-0001"]),
        ("state=cancelled", ["RE-2026-0003"]),
        ("state=cancellation", ["ST-2027-0001"]),
        ("state=expired", []),
        ("year=2026", ["RE-2026-0002", "Noch nicht ausgestellt", "RE-2026-0003", "RE-2026-0001"]),
        ("year=2026&state=paid", ["RE-2026-0001"]),
        ("year=1999", ALL),
        ("year=abc&state=quatsch", ALL),
    ],
)
def test_list_filters(admin, several, query, expected):
    text = page(admin, f"{LIST}?{query}")
    assert numbers(text) == expected
    assert ("Filter zurücksetzen" in text) == (expected != ALL)
    if not expected:
        assert "Keine Rechnung für diese Filter." in text


def test_empty_list(admin, school):
    text = page(admin, LIST)
    assert "Noch keine Rechnung." in text and "Umsatz 2027" in text and "<table" not in text


def test_navigation_marks_invoices(admin, invoice):
    assert '<a href="/admin/invoices" aria-current="page">Rechnungen</a>' in page(admin, LIST)
    assert '<a href="/admin/invoices" aria-current="page">Rechnungen</a>' in page(
        admin, f"{LIST}/{invoice.id}"
    )


# --- Überfällig ---


def test_overdue_starts_the_day_after_in_berlin(admin, repo, invoice, clock):
    overdue = "1 Rechnung überfällig"
    clock.now = datetime(2027, 1, 31, 22, 59, tzinfo=UTC)
    assert badge(page(admin, LIST)) == "" and overdue not in page(admin, "/admin/")
    clock.now = datetime(2027, 1, 31, 23, 0, tzinfo=UTC)  # in Berlin schon der 1. Februar
    assert badge(page(admin, "/admin/feedback")) == "1 überfällig"
    text = page(admin, "/admin/")
    assert f'<a href="{LIST}?state=overdue">{overdue}</a>' in text and "96,52 € offen" in text
    assert "state-overdue" in page(admin, f"{LIST}/{invoice.id}")
    led_to(pay(admin, invoice, "96,51"))
    assert badge(page(admin, LIST)) == "1 überfällig" and "0,01 € offen" in page(admin, "/admin/")
    led_to(pay(admin, invoice, "0,01"))
    assert badge(page(admin, LIST)) == ""


def test_cancelled_is_never_overdue(admin, repo, invoice, clock):
    led_to(cancel(admin, invoice))
    clock.now = datetime(2027, 6, 1, tzinfo=UTC)
    assert badge(page(admin, LIST)) == "" and repo.overdue(date(2027, 6, 1)) == (0, D("0.00"))
    assert "überfällig" not in page(admin, "/admin/")


def test_the_counter_decrypts_nothing(admin, invoice, clock, monkeypatch):
    clock.now = datetime(2027, 3, 1, tzinfo=UTC)
    monkeypatch.setattr(ContentCipher, "decrypt_text", lambda *_: pytest.fail("nicht entschlüsseln"))
    assert badge(page(admin, "/admin/usage")) == "1 überfällig"


# --- Übersicht ---


def test_overview_names_accepted_orders_without_invoice(admin, repo, school, order):
    text = page(admin, "/admin/")
    assert f'<a href="{LIST}?state=unissued">1 Auftrag ohne gültige Rechnung</a>' in text
    repo.confirm(repo.create_order(school.id, CONTENT).id)
    assert "2 Aufträge ohne gültige Rechnung" in page(admin, "/admin/")


def test_changed_order_with_valid_codes_stays_to_do(admin, repo, schools, school, order, invoice):
    """Annehmen, ausstellen, stornieren, ändern: Die Codes gelten, also fehlt weiter eine Rechnung."""
    path = f"{ORDERS}/{order.id}"
    link = f'<a href="{LIST}?state=unissued">1 Auftrag ohne gültige Rechnung</a>'
    warning = "Seine Codes stehen schon in der Lizenz, aber es gibt keine gültige Rechnung."
    assert link not in page(admin, "/admin/") and "Noch keine gültige" not in page(admin, path)
    led_to(cancel(admin, invoice))
    assert link in page(admin, "/admin/") and facts(page(admin, path))["Rechnung"].startswith("Noch keine")
    form = form_of(page(admin, f"{path}/edit")) | {"order_note": "Anders"}
    assert led_to(post(admin, f"{path}/edit", **form)) == path
    assert repo.get_order(order.id).status == OrderStatus.draft
    assert schools.get_school(school.id).license.seats == 5

    assert link in page(admin, "/admin/")
    listed = page(admin, f"{LIST}?state=unissued")
    assert numbers(listed) == ["Noch nicht ausgestellt"] and f'href="{path}"' in listed
    assert "Entwurf Codes stehen schon in der Lizenz" in plain(listed)
    assert warning in plain(page(admin, path)) and primary(page(admin, path)) == ["Auftrag annehmen"]
    # Ausstellen bleibt gesperrt, bis er wieder angenommen ist
    assert led_to(admin.get(f"{path}/issue")) == path

    led_to(submit(admin, f"{path}/quote", valid_until="2027-02-01"))
    assert link in page(admin, "/admin/") and warning in plain(page(admin, path))
    led_to(submit(admin, f"{path}/confirm"))
    assert link in page(admin, "/admin/") and warning not in plain(page(admin, path))
    issue(admin, order)
    assert link not in page(admin, "/admin/")


@pytest.mark.parametrize("draft", [False, True])
@pytest.mark.parametrize(
    ("license", "fact", "warning", "listed"),
    [
        (
            (date(2027, 1, 1), date(2027, 7, 31)),
            "die Codes gelten schon",
            "Codes gelten weiter",
            "Codes gelten schon",
        ),
        ((date(2027, 2, 1), date(2027, 7, 31)), *["Codes stehen schon in der Lizenz"] * 3),
        ((date(2026, 1, 1), date(2026, 12, 31)), *["Codes stehen schon in der Lizenz"] * 3),
        (None, "die Schule hat keine Lizenz mehr", "Die Schule hat keine Lizenz mehr", "Keine Lizenz mehr"),
    ],
)
def test_order_without_invoice_says_what_is_true_of_its_codes(
    admin, repo, schools, school, order, license, fact, warning, listed, draft
):
    if draft:
        repo.update_order(order.id, CONTENT)
    schools.set_license(school.id, SchoolLicense(5, *license) if license else None)
    text = page(admin, f"{ORDERS}/{order.id}")
    assert fact in facts(text)["Rechnung"]
    assert (warning in plain(text[: text.index('id="h-facts"')])) == draft
    assert (listed in plain(page(admin, f"{LIST}?state=unissued"))) == draft
    if "gelten" not in fact:
        assert "Codes gelten" not in plain(text)
    # Die Übersicht fasst alle Aufträge zusammen und sagt nur, was für jeden stimmt
    overview = plain(page(admin, "/admin/"))
    assert "Schon angenommen, die Rechnung steht aus." in overview and "Codes gelten" not in overview


def test_blocked_school_has_no_valid_codes(admin, schools, school, order):
    schools.set_blocked(school.id, True)
    assert "stehen schon in der Lizenz" in facts(page(admin, f"{ORDERS}/{order.id}"))["Rechnung"]


def test_withdrawn_order_is_no_longer_to_do(admin, repo, order):
    repo.update_order(order.id, CONTENT)
    assert "ohne gültige Rechnung" in page(admin, "/admin/")
    led_to(submit(admin, f"{ORDERS}/{order.id}/decline"))
    assert "ohne gültige Rechnung" not in page(admin, "/admin/")
    assert numbers(page(admin, f"{LIST}?state=unissued")) == []
    assert "war schon angenommen" not in page(admin, f"{ORDERS}/{order.id}")


def test_overview_names_refunds_after_a_cancellation(admin, invoice):
    led_to(pay(admin, invoice, "50"))
    assert "zu erstatten" not in page(admin, "/admin/")
    led_to(cancel(admin, invoice))
    text = page(admin, "/admin/")
    assert f'<a href="{LIST}?state=cancelled">1 stornierte Rechnung mit offener Erstattung</a>' in text
    assert "50,00 € zu erstatten" in text
    led_to(pay(admin, invoice, "-50"))
    assert "zu erstatten" not in page(admin, "/admin/")


def test_overview_asks_for_the_backup_only_with_orders(admin, repo, school, clock):
    clock.now = NOW + timedelta(days=3)
    assert "Sicherung" not in page(admin, "/admin/")
    repo.create_order(school.id, CONTENT)
    text = page(admin, "/admin/")
    assert f'<a href="{BILLING}#h-backup">Die Sicherung ist veraltet</a>' in text
    admin.app.state.backup_runner._last_success = None
    assert ">Die Sicherung fehlt</a>" in page(admin, "/admin/")
    admin.app.state.backup_runner.succeeded(clock.now)
    assert "Sicherung" not in page(admin, "/admin/")


SMALL, LARGE = "25.000,00 €", "100.000,00 €"
ENDED = (
    "Nach den hinterlegten Grenzen gilt die Kleinunternehmerregelung 2027 nicht mehr. "
    "Bitte sofort mit dem Steuerberater klären."
)


@pytest.mark.parametrize(
    ("total", "near", "exceeded"),
    [
        ("19999.99", [], []),
        ("20000", [SMALL], []),
        ("25000", [SMALL], []),
        ("25000.01", [], [SMALL]),
        ("79999.99", [], [SMALL]),
        ("80000", [LARGE], [SMALL]),
        ("100000", [LARGE], [SMALL]),
        ("100000.01", [], [SMALL, LARGE]),
    ],
)
def test_every_revenue_limit_is_named(admin, repo, total, near, exceeded):
    """Die nahe große Grenze verdeckt nicht, dass die kleine schon überschritten ist."""
    repo.set_external_revenue(2027, D(total))
    overview, text = page(admin, "/admin/"), plain(page(admin, LIST))
    row = re.search(r'<li><p class="what"><a href="/admin/invoices#h-revenue">.*?</li>', overview, re.S)
    assert bool(row) == bool(near or exceeded)
    hint = plain(row.group()) if row else ""
    for limit in (SMALL, LARGE):
        assert (f"Über der Grenze von {limit}" in hint) == (limit in exceeded)
        assert (f"Mindestens 80 % der Grenze von {limit}" in hint) == (limit in near)
        assert (f"Die Grenze von {limit} ist überschritten." in text) == (limit in exceeded)
        assert (f"Mindestens 80 % der Grenze von {limit} sind erreicht." in text) == (limit in near)
    assert ("überschritten" in hint) == bool(exceeded)
    assert ("bald erreicht" in hint) == bool(near and not exceeded)
    ended = LARGE in exceeded
    for shown in (hint, text):
        assert (ENDED in shown) == ended
        assert ("Sprich mit deinem Steuerberater" in shown) == (bool(near or exceeded) and not ended)


def test_ended_rule_is_only_named_while_it_matters(admin, repo, invoice, clock):
    """Nur im laufenden Jahr und solange noch die Kleinunternehmerregelung eingetragen ist."""
    repo.set_external_revenue(2027, D("100000.01"))
    repo.add_tax_mode(date(2027, 1, 2), TaxMode.standard)
    assert ENDED in plain(page(admin, LIST))
    clock.now += timedelta(days=1)
    text = plain(page(admin, LIST))
    assert ENDED not in text and f"Die Grenze von {LARGE} ist überschritten." in text
    clock.now = datetime(2028, 1, 2, 9, tzinfo=UTC)
    assert "nicht mehr" not in plain(page(admin, f"{LIST}?year=2027"))


def test_last_years_revenue_ends_the_small_business_rule(admin, repo, clock):
    """Geprüft wird ab Neujahr in Berlin, und nur solange heute die Kleinunternehmerregelung gilt."""
    hint = f'<a href="{BILLING}/tax-mode">Steuerart für 2027 prüfen</a>'
    repo.set_external_revenue(2026, D("25000"))
    assert hint not in page(admin, "/admin/")
    repo.set_external_revenue(2026, D("25000.01"))
    clock.now = datetime(2026, 12, 31, 22, 59, tzinfo=UTC)
    assert "Steuerart für" not in page(admin, "/admin/")
    clock.now = datetime(2026, 12, 31, 23, 0, tzinfo=UTC)
    text = page(admin, "/admin/")
    assert hint in text
    for part in (
        "Umsatz 2026: 25.000,01 €",
        "Nach den hinterlegten Grenzen",
        "gilt",
        "2027 nicht mehr",
        "sofort mit dem Steuerberater klären",
    ):
        assert part in plain(text)
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    assert "Steuerart für" not in page(admin, "/admin/")


def test_revenue_hint_at_exactly_eighty_percent(admin, repo, invoice):
    led_to(pay(admin, invoice, "96,52"))
    repo.set_external_revenue(2027, D("19903.47"))
    assert "Steuerberater" not in page(admin, "/admin/")
    text = plain(page(admin, LIST))
    assert "19.999,99 € von 25.000,00 €" in text and "Keine Steuerberatung" in text
    assert "Steuerberater" not in text.replace("Keine Steuerberatung", "")
    repo.set_external_revenue(2027, D("19903.48"))
    assert "Umsatz 2027: 20.000,00 €" in plain(page(admin, "/admin/"))
    text = plain(page(admin, LIST))
    assert "20.000,00 € von 25.000,00 € (80 %)" in text and "20.000,00 € von 100.000,00 € (20 %)" in text
    assert "Sprich mit deinem Steuerberater" in text


def revenue_panel(text: str) -> str:
    found = re.search(r'<section aria-labelledby="h-revenue".*?</section>', text, re.S)
    return found.group() if found else ""


def test_overview_always_shows_this_years_revenue(admin, repo, order):
    assert revenue_panel(page(admin, "/admin/")) == ""
    invoice = repo.get_invoice(issue(admin, order))
    assert "0,00 € von 25.000,00 €" in plain(revenue_panel(page(admin, "/admin/")))
    led_to(pay(admin, invoice, "96,52"))
    repo.set_external_revenue(2027, D("3.48"))
    text = page(admin, "/admin/")
    panel = revenue_panel(text)
    for part in ("Umsatz 2027", "100,00 € von 25.000,00 € (0 %)", "100,00 € von 100.000,00 € (0 %)"):
        assert part in plain(panel)
    # Unter der Schwelle ruhig: nichts zu tun, kein Zustand, keine Warnung
    assert "state-" not in panel and "warn" not in panel and "#h-revenue" not in text
    repo.set_external_revenue(2027, D("30000"))
    text = page(admin, "/admin/")
    assert "#h-revenue" in text and "30.096,52 €" in revenue_panel(text)


def test_overview_revenue_names_no_limits_with_standard_taxation(admin, repo, invoice, clock):
    repo.add_tax_mode(date(2027, 1, 2), TaxMode.standard)
    clock.now += timedelta(days=1)
    panel = plain(revenue_panel(page(admin, "/admin/")))
    assert "Umsatz 2027" in panel and "0,00 €" in panel and "Grenze" not in panel


def test_revenue_counts_money_by_its_day(admin, repo, invoice, clock):
    """Erstattetes zählt ab der Rückzahlung nicht mehr, auch wenn die Rechnung storniert ist."""
    led_to(pay(admin, invoice, "96,52", "2026-12-31"))
    led_to(cancel(admin, invoice))
    assert facts(page(admin, LIST))["Eingegangen"] == "0,00 €"
    assert facts(page(admin, f"{LIST}?year=2026"))["Eingegangen"] == "96,52 €"
    led_to(pay(admin, invoice, "-96,52"))
    text = page(admin, LIST)
    assert facts(text)["Eingegangen"] == "−96,52 €" and "Erstattungen" in plain(text)


def test_revenue_hint_ends_with_standard_taxation(admin, repo, school):
    repo.set_external_revenue(2027, D("90000"))
    assert "Umsatz 2027" in page(admin, "/admin/")
    repo.add_tax_mode(date(2027, 1, 1), TaxMode.standard)
    assert "Umsatz 2027" not in page(admin, "/admin/")


# --- Schule mit Rechnung ---


def test_school_with_invoice_can_only_be_archived(admin, schools, school, invoice):
    path = f"{SCHOOLS}/{school.id}"
    text = page(admin, f"{path}/delete")
    assert "Endgültig löschen" not in text and "Schule archivieren" in text and "Rechnung" in text
    r = post(admin, f"{path}/delete", confirm="on")
    assert r.status_code == 409 and r.headers["cache-control"] == "no-store"
    assert schools.get_school(school.id) is not None
    led_to(post(admin, f"{path}/archive"))
    text = page(admin, f"{path}/delete")
    assert "schon archiviert" in text and "Schule archivieren" not in text


def test_invoice_issued_after_the_page_still_protects_the_school(
    admin, schools, school, invoice, monkeypatch
):
    monkeypatch.setattr(InvoiceRepository, "has_invoices", lambda *_: False)
    r = post(admin, f"{SCHOOLS}/{school.id}/delete", confirm="on")
    assert r.status_code == 409 and schools.get_school(school.id) is not None


def test_school_with_orders_only_can_be_deleted(admin, schools, school, order):
    led_to(post(admin, f"{SCHOOLS}/{school.id}/delete", confirm="on"))
    assert schools.get_school(school.id) is None


# --- Anrechnung nach einem Storno ---


def with_surcharge(amount: str):
    """3 Codes mit Zuschlag oder Anrechnung im selben Zeitraum."""
    net = D(amount)
    line = LineItem("Mindestbetrag", D(1) if net > 0 else D(-1), abs(net), is_surcharge=True)
    codes = LineItem("Jahreslizenz", D(3), D("20"))
    return replace(CONTENT, seats=3, lines=(codes, line), discount_percent=D(0))


def test_cancelled_surcharge_names_invoices_that_credit_it(admin, repo, school):
    def issued(amount: str):
        order = repo.confirm(repo.create_order(school.id, with_surcharge(amount)).id)
        return repo.get_invoice(issue(admin, order))

    paid, credit = issued("39"), issued("-19.80")
    pages = (f"{LIST}/{paid.id}", f"{ORDERS}/{paid.order_id}/decline")
    notice, link = "rechnet den Zuschlag", f'href="{LIST}/{credit.id}"'
    assert notice not in page(admin, pages[0])
    led_to(cancel(admin, paid))
    for path in pages:
        text = page(admin, path)
        assert notice in plain(text) and link in text, path
    assert notice not in page(admin, f"{LIST}/{credit.id}")

    # Auch vor dem neuen Ausstellen: Dort entscheidet sich, ob der Zuschlag wieder dabei ist
    assert notice in plain(page(admin, f"{ORDERS}/{paid.order_id}/issue"))

    # Neu ausgestellt ist der Zuschlag wieder berechnet
    again = repo.get_invoice(issue(admin, repo.get_order(paid.order_id)))
    assert notice not in page(admin, pages[0])
    led_to(cancel(admin, again))
    assert notice in plain(page(admin, pages[1]))
    # Auch nach dem Zurücknehmen bleibt es offen, bis die andere storniert ist
    led_to(submit(admin, pages[1]))
    assert notice in plain(page(admin, f"{LIST}/{again.id}"))
    led_to(cancel(admin, credit))
    assert notice not in page(admin, f"{LIST}/{again.id}")


def test_accepted_credit_without_its_surcharge_is_named(admin, repo, school):
    """Der Auftrag mit der Anrechnung ist noch nicht berechnet, wenn der Zuschlag entfällt."""
    confirmed = [
        repo.confirm(repo.create_order(school.id, with_surcharge(amount)).id) for amount in ("39", "-19.80")
    ]
    paid, credit = confirmed
    invoice = repo.get_invoice(issue(admin, paid))
    notice, edit = "Dieser Auftrag rechnet einen Zuschlag an", f'href="{ORDERS}/{credit.id}/edit"'
    pages = [f"{ORDERS}/{credit.id}{step}" for step in ("", "/issue")]
    for path in pages:
        assert notice not in plain(page(admin, path)), path
    led_to(cancel(admin, invoice))
    for path in pages:
        text = page(admin, path)
        assert notice in plain(text) and edit in text[text.index("rechnet einen Zuschlag an") :], path
    # Nur ein Hinweis
    assert primary(text) == ["Rechnung ausstellen"]
    assert notice not in plain(page(admin, f"{ORDERS}/{paid.id}/issue"))

    issue(admin, paid)
    for path in pages:
        assert notice not in plain(page(admin, path)), path
    issue(admin, credit)
    assert notice not in plain(page(admin, pages[0]))
    # Der Zuschlag reicht nur einmal: Eine zweite Anrechnung zählt die erste mit
    for amount, expected in (("-19.20", False), ("-19.21", True)):
        other = repo.create_order(school.id, with_surcharge(amount))
        assert (notice in plain(page(admin, f"{ORDERS}/{other.id}"))) == expected


@pytest.mark.parametrize("late", [False, True])
def test_surcharge_cancelled_after_the_page_was_shown(admin, repo, school, monkeypatch, late):
    """``late``: Das Storno kommt erst, nachdem die Route den Auftrag gelesen hat."""
    paid, credit = (
        repo.confirm(repo.create_order(school.id, with_surcharge(amount)).id) for amount in ("39", "-19.80")
    )
    invoice = repo.get_invoice(issue(admin, paid))
    path = f"{ORDERS}/{credit.id}/issue"
    form = hidden_of(page(admin, path))
    original = InvoiceRepository.issue

    def cancelled_first(self, *args, **kwargs):
        monkeypatch.setattr(InvoiceRepository, "issue", original)
        led_to(cancel(admin, invoice))
        return original(self, *args, **kwargs)

    if late:
        monkeypatch.setattr(InvoiceRepository, "issue", cancelled_first)
    else:
        led_to(cancel(admin, invoice))
    r = post(admin, path, **form)
    assert r.headers["location"] == f"{ORDERS}/{credit.id}?stale=1"
    assert repo.find_invoice_for_order(credit.id) is None
    notice = "Dieser Auftrag rechnet einen Zuschlag an"
    assert notice in plain(page(admin, r.headers["location"])) and notice in plain(page(admin, path))
    # Mit der frischen Seite geht es: Die Warnung sperrt nicht
    assert repo.get_invoice(issue(admin, credit)).order_id == credit.id


def test_surcharge_of_another_period_is_not_credited(admin, repo, school):
    paid = repo.confirm(repo.create_order(school.id, with_surcharge("39")).id)
    invoice = repo.get_invoice(issue(admin, paid))
    other = replace(with_surcharge("-19.80"), ends_on=CONTENT.ends_on + timedelta(days=1))
    issue(admin, repo.confirm(repo.create_order(school.id, other).id))
    led_to(cancel(admin, invoice))
    assert "rechnet den Zuschlag" not in page(admin, f"{LIST}/{invoice.id}")


# --- Aufbewahrung ---


def test_expired_invoices_can_be_deleted(admin, repo, invoice):
    old = add_expired(admin.app.state.connection, invoice, "RE-2012-0001", issued_on="2012-05-01")
    path = f"{LIST}/{old}"
    text = page(admin, "/admin/")
    assert f'<a href="{LIST}?state=expired">1 Rechnung zum Löschen frei</a>' in text
    assert numbers(page(admin, f"{LIST}?state=expired")) == ["RE-2012-0001"]
    assert f'href="{path}/delete"' in page(admin, path)
    text = page(admin, f"{path}/delete")
    assert "Endgültig löschen" in text and "RE-2012-0001" in text and "31.12.2020" in text
    r = post(admin, f"{path}/delete")
    assert led_to(r) == LIST and "gelöscht" in page(admin, r.headers["location"])
    assert [entry.number for entry in repo.list_invoices()] == ["RE-2027-0001"]
    assert "zum Löschen frei" not in page(admin, "/admin/")


def test_running_retention_blocks_deleting(admin, repo, invoice, clock):
    path = f"{LIST}/{invoice.id}"
    assert f"{path}/delete" not in page(admin, path)
    text = page(admin, f"{path}/delete")
    assert "31.12.2035" in text and "Endgültig löschen" not in text
    assert post(admin, f"{path}/delete").status_code == 409
    # Die Uhr des Dienstes geht vor, die der Datenbank entscheidet
    clock.now = datetime(2036, 1, 1, 9, tzinfo=UTC)
    r = post(admin, f"{path}/delete")
    assert r.status_code == 409 and "nicht gelöscht" in html.unescape(r.text)
    assert repo.get_invoice(invoice.id) is not None


# --- Datenschutz ---


def test_no_names_in_logs_addresses_or_audit(admin, repo, schools, caplog):
    caplog.set_level(logging.DEBUG)
    repo.set_seller(SELLER)
    school = schools.create_school(SchoolContent(name="Geheimschule"))
    schools.create_assigned_billing_party(school.id, replace(RECIPIENT, name="Geheimträger"))
    order = repo.confirm(repo.create_order(school.id, CONTENT).id)
    path = f"{ORDERS}/{order.id}/issue"
    assert "Geheimträger" in page(admin, path)
    responses = [send(admin, path)]
    invoice = repo.find_invoice_for_order(order.id)
    responses += [
        pay(admin, invoice, "12,34"),
        cancel(admin, invoice),
        admin.get(f"{LIST}/{invoice.id}/invoice.pdf"),
    ]
    page(admin, LIST)
    seen = caplog.text + "".join(str(dict(r.headers)) for r in responses)
    seen += "".join(f"{entry.action} {entry.subject}" for entry in repo.list_log(100))
    assert LIST in caplog.text  # Gegenprobe: es wurde mitgeschrieben
    assert "geheim" not in seen.lower() and "12,34" not in seen and "12.34" not in seen
    title = re.search(r"<title>(.*?)</title>", page(admin, f"{LIST}/{invoice.id}")).group(1)
    assert "Geheim" not in title
