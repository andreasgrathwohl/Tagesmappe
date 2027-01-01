"""Rechnungen und Erinnerungen verschicken (FR-18.8). Hier geht nie eine echte E-Mail hinaus."""
# ruff: noqa: F811 – die Fixtures kommen aus test_admin_invoices

import email
import email.policy
import ipaddress
import logging
import re
import smtplib
import socket
import sqlite3
import ssl
import threading
import time
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from types import SimpleNamespace
from uuid import UUID, uuid4

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID
from test_admin_feedback import post
from test_admin_invoices import (  # noqa: F401
    CONTENT,
    DUE,
    KEY,
    LIST,
    NOW,
    ORDERS,
    RECIPIENT,
    admin,
    admin_without_factor,
    cancel,
    facts,
    invoice,
    issue,
    order,
    pay,
    repo,
    school,
    schools,
    send,
    sessions_never_end,
)
from test_admin_orders import hidden_of, led_to, page, plain, primary

from frontstage_service.db import open_connection, write_transaction
from frontstage_service.invoices import mail as mail_module
from frontstage_service.invoices.forms import parse_mail
from frontstage_service.invoices.mail import (
    Attachment,
    Mail,
    MailFailed,
    MailUnclear,
    build_message,
    send_message,
)
from frontstage_service.invoices.models import DeliveryKind, DeliveryState
from frontstage_service.invoices.repository import AlreadySent, InvoiceChanged, InvoiceRepository
from frontstage_service.settings import Settings, SettingsError, SmtpSettings

D = Decimal
SENDER = "rechnung@example.com"
SMTP = SmtpSettings("mail.example.com", 465, SENDER, "betreiber", "geheimes-kennwort")
MAIL = Mail("amt@example.com", "Rechnung für Öhringen", "Guten Tag,\n\n.Punkt am Anfang, 96,52 €\n")
OVERDUE = NOW + timedelta(days=31)  # DUE ist der 31.01.


@pytest.fixture
def settings(settings: Settings) -> Settings:
    return replace(settings, data_key=KEY, smtp=SMTP)


@pytest.fixture
def without_smtp(client, settings) -> None:
    client.app.state.settings = replace(settings, smtp=None)


class FakeSmtp:
    """Platzhalter für smtplib: merkt sich die Schritte und scheitert auf Wunsch an einem davon."""

    def __init__(self) -> None:
        self.steps: list[str] = []
        self.messages: list[email.message.EmailMessage] = []
        self.fail: dict[str, Exception] = {}
        self.codes: dict[str, int] = {}
        self.during = lambda: None
        self.sock = None

    def connect(self, smtp, deadline):
        return self._step("connect", self)

    def _step(self, name, result):
        self.steps.append(name)
        if name in self.fail:
            raise self.fail[name]
        return result

    def ehlo_or_helo_if_needed(self):
        self._step("ehlo", None)

    def starttls(self, *, context):
        self._step("starttls", (220, b""))

    def login(self, user, password):
        self.credentials = (user, password)
        self._step("login", (235, b""))

    def mail(self, sender):
        self.sender = sender
        return self._step("mail", (self.codes.get("mail", 250), b"geheime Antwort"))

    def rcpt(self, recipient):
        self.recipient = recipient
        return self._step("rcpt", (self.codes.get("rcpt", 250), b"geheime Antwort"))

    def data(self, content):
        self.during()
        result = self._step("data", (self.codes.get("data", 250), b"geheime Antwort"))
        if result[0] == 250:
            self.messages.append(email.message_from_bytes(content, policy=email.policy.SMTP))
        return result

    def quit(self):
        self._step("quit", None)

    def close(self):
        self.steps.append("close")


@pytest.fixture(autouse=True)
def smtp(monkeypatch) -> FakeSmtp:
    fake = FakeSmtp()
    monkeypatch.setattr(mail_module, "_Connection", fake.connect)
    return fake


def path_of(invoice, step: str = "/send") -> str:
    return f"{LIST}/{invoice.id}{step}"


def fields_of(text: str) -> dict[str, str]:
    """Alle Felder des Formulars, ohne das Häkchen."""
    form = hidden_of(text)
    for name, value in re.findall(r'<input id="(\w+)" [^>]*?value="([^"]*)">', text, re.S):
        form[name] = value
    form.pop("again", None)
    form["message"] = re.search(r'<textarea id="message"[^>]*>(.*?)</textarea>', text, re.S).group(1)
    return form


def again_of(text: str) -> str:
    """Wert des Häkchens „noch einmal“."""
    return re.search(r'name="again"[^>]* value="([^"]+)"', text).group(1)


def body_of(message) -> str:
    """Der Text, wie ihn ein Mailprogramm zeigt."""
    return message.get_body().get_content().replace("\r\n", "\n")


def deliver(client, invoice, step: str = "/send", **changes):
    path = path_of(invoice, step)
    return post(client, path, **fields_of(page(client, path)) | changes)


def actions(repo, number: str) -> list[str]:
    return [entry.action for entry in repo.list_log(50, subject=number)]


def states(repo, invoice) -> list[DeliveryState]:
    return [delivery.state for delivery in repo.deliveries(invoice.id)]


# --- Der Weg ---


def test_issue_then_send_then_pay(admin, repo, order, smtp):
    r = send(admin, f"{ORDERS}/{order.id}/issue")
    text = page(admin, r.headers["location"])
    assert primary(text) == ["Rechnung verschicken"]
    invoice = repo.find_invoice_for_order(order.id)
    path = path_of(invoice)
    assert f'href="{path}"' in text
    form_page = page(admin, path)
    assert primary(form_page) == ["Jetzt verschicken"]
    form = fields_of(form_page)
    assert form["recipient"] == "amt@example.com" and form["subject"] == "Rechnung RE-2027-0001"
    assert "96,52 €" in form["message"] and "31.01.2027" in form["message"] and "Sie" in form["message"]
    assert "RE-2027-0001.pdf" in form_page and "RE-2027-0001.xml" in form_page
    assert smtp.steps == []  # Öffnen verschickt nichts

    r = post(
        admin, path, **form | {"subject": "Ihre Rechnung für Öhringen", "recipient": "kasse@example.com"}
    )
    assert led_to(r) == path_of(invoice, "")
    text = page(admin, r.headers["location"])
    assert "Der Mailserver hat die E-Mail angenommen" in text
    assert primary(text) == ["Zahlung eintragen"]
    assert "01.01.2027, 10:00 Uhr per E-Mail" in facts(text)["Verschickt"]
    assert actions(repo, "RE-2027-0001") == ["invoice_sent", "invoice_issued"]

    (message,) = smtp.messages
    assert (smtp.sender, smtp.recipient) == (SENDER, "kasse@example.com")
    assert message["To"] == "kasse@example.com" and message["Subject"] == "Ihre Rechnung für Öhringen"
    assert message["From"].addresses[0].addr_spec == SENDER
    assert message["From"].addresses[0].display_name == "Max Mustermann"
    assert body_of(message).strip() == form["message"].strip()
    files = {part.get_filename(): part.get_content() for part in message.iter_attachments()}
    assert files == {
        "RE-2027-0001.pdf": repo.invoice_file(invoice.id, "pdf"),
        "RE-2027-0001.xml": repo.invoice_file(invoice.id, "xml"),
    }


def test_pdf_alone_without_xrechnung(admin, repo, schools, school, order, smtp):
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, email=""))
    invoice = repo.get_invoice(issue(admin, order))
    text = page(admin, path_of(invoice))
    assert fields_of(text)["recipient"] == "" and "XRechnung" not in plain(text)
    r = deliver(admin, invoice)
    assert r.status_code == 422 and smtp.steps == []
    led_to(deliver(admin, invoice, recipient="amt@example.com"))
    assert [part.get_filename() for part in smtp.messages[0].iter_attachments()] == ["RE-2027-0001.pdf"]


def test_recipient_comes_from_the_frozen_invoice(admin, schools, school, invoice):
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, email="neu@example.com"))
    assert fields_of(page(admin, path_of(invoice)))["recipient"] == "amt@example.com"


def test_route_id_names_the_portal(admin, repo, schools, school, order, invoice):
    assert "Portal der Behörde" not in plain(page(admin, path_of(invoice)))
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, route_id="991-12345-67"))
    led_to(cancel(admin, invoice))
    other = repo.get_invoice(issue(admin, order))
    for query in ("", "?manual=1"):
        assert "Portal der Behörde" in plain(page(admin, path_of(other) + query))


NO_CONSENT = "Beim Rechnungsempfänger ist keine Zustimmung zur elektronischen Rechnung vermerkt."


@pytest.mark.parametrize("query", ["", "?manual=1"])
def test_missing_consent_is_named_with_the_way_to_enter_it(admin, schools, school, invoice, smtp, query):
    """Es gilt der heutige Stand des Empfängers, nicht der beim Ausstellen."""
    text = page(admin, path_of(invoice) + query)
    assert NO_CONSENT in plain(text)
    edit = f"/admin/billing/{school.billing_party_id}/edit?school={school.id}"
    assert f'href="{edit}"' in text and page(admin, edit)
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, accepts_electronic=True))
    assert NO_CONSENT not in plain(page(admin, path_of(invoice) + query))


def test_missing_consent_warns_but_does_not_stop(admin, repo, invoice, smtp):
    led_to(deliver(admin, invoice))
    assert states(repo, invoice) == [DeliveryState.sent]
    led_to(cancel(admin, invoice))
    storno = repo.get_invoice(repo.get_invoice(invoice.id).cancelled_by_id)
    assert NO_CONSENT in plain(page(admin, path_of(storno)))


def test_consent_warning_stays_after_a_failed_sending(admin, invoice, smtp):
    r = deliver(admin, invoice, recipient="amt")
    assert r.status_code == 422 and NO_CONSENT in plain(r.text)


@pytest.mark.parametrize("consent", [False, True])
@pytest.mark.parametrize("gone", ["removed", "damaged"])
def test_without_a_recipient_the_invoice_itself_decides(admin, repo, schools, school, order, consent, gone):
    schools.update_billing_party(school.billing_party_id, replace(RECIPIENT, accepts_electronic=consent))
    invoice = repo.get_invoice(issue(admin, order))
    if gone == "removed":
        schools.set_billing_party(school.id, None)
    else:
        admin.app.state.connection.execute("UPDATE billing_parties SET content = 'fsv1:AAAA'")
    text = page(admin, path_of(invoice))
    assert (NO_CONSENT in plain(text)) == (not consent)
    assert (f'href="/admin/schools/{school.id}/billing"' in text) == (not consent)


def test_reminder_does_not_ask_for_consent(admin, overdue, smtp):
    assert NO_CONSENT not in plain(page(admin, path_of(overdue, "/reminder")))


def test_cancellation_can_be_sent(admin, repo, invoice, smtp):
    led_to(cancel(admin, invoice))
    storno = repo.get_invoice(repo.get_invoice(invoice.id).cancelled_by_id)
    assert primary(page(admin, path_of(storno, ""))) == ["Stornorechnung verschicken"]
    form = fields_of(page(admin, path_of(storno)))
    assert form["subject"] == "Stornorechnung ST-2027-0001"
    assert "RE-2027-0001" in form["message"] and "überweisen" not in form["message"]
    led_to(deliver(admin, storno))
    assert actions(repo, "ST-2027-0001")[0] == "invoice_sent"
    assert primary(page(admin, path_of(storno, ""))) == ["PDF herunterladen"]


def test_cancelled_invoice_is_not_sent(admin, repo, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    led_to(cancel(admin, invoice))
    assert led_to(admin.get(path_of(invoice))) == path_of(invoice, "")
    r = post(admin, path_of(invoice), **form)
    assert r.headers["location"] == path_of(invoice, "?stale=1") and smtp.steps == []
    assert "nichts verschickt" in page(admin, r.headers["location"])


@pytest.mark.parametrize(
    ("paid", "expected"),
    [("10,00", "Davon sind noch 86,52 € offen"), ("96,52", "Es ist nichts mehr zu zahlen")],
)
def test_text_follows_the_payments(admin, invoice, paid, expected):
    led_to(pay(admin, invoice, paid))
    assert expected in fields_of(page(admin, path_of(invoice)))["message"]
    assert primary(page(admin, path_of(invoice, ""))) == ["Rechnung verschicken"]


def test_invoice_over_nothing_asks_for_no_transfer(admin, repo, order):
    repo.update_order(order.id, replace(CONTENT, discount_percent=D(100)))
    repo.confirm(order.id)
    invoice = repo.get_invoice(issue(admin, order))
    message = fields_of(page(admin, path_of(invoice)))["message"]
    assert "Es ist nichts zu zahlen." in message and "überweisen" not in message
    assert "Bezahlt" in page(admin, path_of(invoice, ""))


# --- Genau einmal ---


def test_double_click_sends_once(admin, repo, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    first, second = (post(admin, path_of(invoice), **form) for _ in range(2))
    assert first.headers["location"] == second.headers["location"]
    assert len(smtp.messages) == 1 and actions(repo, invoice.number).count("invoice_sent") == 1


def test_two_parallel_posts_send_once(admin, repo, invoice, smtp, settings):
    """Die zweite Anfrage kommt, während die erste noch mit dem Mailserver spricht."""
    form = fields_of(page(admin, path_of(invoice)))
    results = []

    def second_click() -> None:
        smtp.during = lambda: None
        # Keine offene Transaktion während des Versands: Andere können schreiben
        other = open_connection(settings.data_dir)
        other.execute("PRAGMA busy_timeout = 0")
        with write_transaction(other):
            pass
        other.close()
        results.append(post(admin, path_of(invoice), **form))
        results.append(page(admin, path_of(invoice, "")))
        results.append(page(admin, path_of(invoice)))

    smtp.during = second_click
    led_to(post(admin, path_of(invoice), **form))
    assert len(smtp.messages) == 1 and smtp.steps.count("data") == 1
    assert results[0].headers["location"] == path_of(invoice, "")  # behauptet keinen Erfolg
    assert "läuft gerade" in results[1] and "läuft gerade" in results[2]
    assert primary(results[2]) == []


def test_reservation_is_atomic(repo, invoice, settings, clock):
    """Viele Threads mit eigener Verbindung: genau einer darf senden, auch mit verschiedenen Kennungen."""
    shared = uuid4()
    won, refused = [], []
    barrier = threading.Barrier(8)

    def reserve(delivery_id: UUID) -> None:
        connection = open_connection(settings.data_dir)
        own = InvoiceRepository(connection, clock, repo._cipher)
        barrier.wait()
        try:
            if own.start_delivery(delivery_id, invoice.id, DeliveryKind.invoice, by_mail=True) is None:
                won.append(delivery_id)
        except AlreadySent:
            refused.append(delivery_id)
        finally:
            connection.close()

    ids = [shared] * 4 + [uuid4() for _ in range(4)]
    threads = [threading.Thread(target=reserve, args=(entry,)) for entry in ids]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert len(won) == 1 and len(repo.deliveries(invoice.id)) == 1


def test_second_sending_needs_its_own_confirmation(admin, repo, invoice, smtp, clock):
    stale_tab = fields_of(page(admin, path_of(invoice)))
    led_to(deliver(admin, invoice))
    clock.now += timedelta(hours=1)
    # Ein zweites Fenster, das vom ersten Versand nichts weiß
    r = post(admin, path_of(invoice), **stale_tab | {"delivery_id": str(uuid4()), "message": "Mein Text"})
    assert r.status_code == 409 and len(smtp.messages) == 1
    text = r.text
    assert "01.01.2027, 10:00 Uhr" in plain(text) and "Mein Text" in text
    text = page(admin, path_of(invoice))
    assert "01.01.2027, 10:00 Uhr per E-Mail" in plain(text) and primary(text) == ["Noch einmal verschicken"]
    assert deliver(admin, invoice).status_code == 409 and len(smtp.messages) == 1
    again = again_of(text)
    led_to(deliver(admin, invoice, again=again))
    assert len(smtp.messages) == 2 and actions(repo, invoice.number).count("invoice_sent") == 2
    # Die alte Bestätigung gilt nicht für ein drittes Mal
    assert deliver(admin, invoice, again=again).status_code == 409 and len(smtp.messages) == 2


@pytest.mark.parametrize("delivery_id", ["", "x"])
def test_without_its_id_nothing_is_sent(admin, repo, invoice, smtp, delivery_id):
    r = deliver(admin, invoice, delivery_id=delivery_id)
    assert r.status_code == 409 and "noch nicht verschickt" in plain(r.text)
    assert smtp.steps == [] and repo.deliveries(invoice.id) == []


def test_id_of_another_invoice_is_refused(admin, repo, school, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    led_to(post(admin, path_of(invoice), **form))
    from test_invoice_repository import CONTENT

    other = repo.get_invoice(issue(admin, repo.confirm(repo.create_order(school.id, CONTENT).id)))
    r = post(admin, path_of(other), **form)
    assert r.headers["location"].endswith("?stale=1") and len(smtp.messages) == 1


# --- Fehler und unklarer Ausgang ---

REFUSED = {
    "connect": (OSError("geheimer Grund"), "nicht erreichbar"),
    "timeout": (TimeoutError("geheimer Grund"), "nicht erreichbar"),
    "certificate": (ssl.SSLCertVerificationError("geheimer Grund"), "Zertifikat"),
    "tls": (ssl.SSLError("geheimer Grund"), "SMTP_SECURITY"),
}


@pytest.mark.parametrize("name", REFUSED)
def test_failed_connection_is_explained(admin, repo, invoice, smtp, caplog, name):
    error, expected = REFUSED[name]
    smtp.fail["connect"] = error
    check_failure(admin, repo, invoice, smtp, caplog, expected)


@pytest.mark.parametrize(
    ("step", "error", "expected"),
    [
        ("login", smtplib.SMTPAuthenticationError(535, b"geheimer Grund"), "SMTP_PASSWORD"),
        ("login", smtplib.SMTPNotSupportedError("geheimer Grund"), "Anmeldung"),
        ("mail", smtplib.SMTPServerDisconnected("geheimer Grund"), "abgebrochen"),
        ("data", smtplib.SMTPDataError(554, b"geheimer Grund"), "abgelehnt"),
        ("ehlo", RuntimeError("geheimer Grund"), "nicht geklappt"),
        ("ehlo", smtplib.SMTPHeloError(550, b"geheimer Grund"), "Begrüßung (EHLO)"),
    ],
)
def test_failed_step_is_explained(admin, repo, invoice, smtp, caplog, step, error, expected):
    smtp.fail[step] = error
    check_failure(admin, repo, invoice, smtp, caplog, expected)


@pytest.mark.parametrize(
    ("step", "expected"), [("mail", "SMTP_FROM"), ("rcpt", "Adresse"), ("data", "abgelehnt")]
)
def test_refusal_by_code_is_explained(admin, repo, invoice, smtp, caplog, step, expected):
    smtp.codes[step] = 550
    check_failure(admin, repo, invoice, smtp, caplog, expected)


def check_failure(admin, repo, invoice, smtp, caplog, expected: str) -> None:
    caplog.set_level(logging.DEBUG)
    before = actions(repo, invoice.number)
    r = deliver(admin, invoice, subject="Geheimer Betreff", message="Geheimer Text")
    assert r.status_code == 409 and expected in plain(r.text)
    assert "nicht verschickt" in plain(r.text)
    assert 'value="Geheimer Betreff"' in r.text and "Geheimer Text" in r.text
    assert actions(repo, invoice.number) == before and states(repo, invoice) == [DeliveryState.failed]
    assert "RE-2027-0001" in caplog.text
    for secret in ("geheim", "amt@", SENDER, "mail.example.com", "betreiber"):
        assert secret not in caplog.text.lower(), secret
    assert "geheimer Grund" not in r.text and "geheime Antwort" not in r.text
    # Gescheitert zählt nicht als verschickt; die Seite trägt eine neue Kennung und geht gleich noch einmal
    assert primary(page(admin, path_of(invoice, ""))) == ["Rechnung verschicken"]
    smtp.fail, smtp.codes = {}, {}
    led_to(post(admin, path_of(invoice), **fields_of(r.text)))
    assert len(smtp.messages) == 1


def test_failed_page_sent_again_does_not_send(admin, repo, invoice, smtp):
    """Zurückgeblättert und mit der verbrauchten Kennung abgeschickt: erst zeigen, dann senden."""
    form = fields_of(page(admin, path_of(invoice)))
    smtp.fail["connect"] = OSError()
    post(admin, path_of(invoice), **form)
    smtp.fail = {}
    r = post(admin, path_of(invoice), **form)
    assert r.status_code == 409 and "noch nicht verschickt" in plain(r.text) and smtp.messages == []
    led_to(post(admin, path_of(invoice), **fields_of(r.text)))
    assert len(smtp.messages) == 1


def test_failed_form_is_not_offered_again_when_it_no_longer_applies(admin, repo, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    smtp.fail["connect"] = OSError()
    post(admin, path_of(invoice), **form)
    led_to(cancel(admin, invoice))
    assert post(admin, path_of(invoice), **form).headers["location"] == path_of(invoice, "?stale=1")


CHANGED = {
    "recipient": "kasse@example.com",
    "subject": "Anderer Betreff",
    "message": "Anderer Text",
}


def check_changed_repeat(admin, repo, invoice, smtp, form, change: dict[str, str], expected: str) -> str:
    """Die Kennung ist verbraucht, der Inhalt neu: Das darf nicht wie ein Erfolg aussehen."""
    sent = smtp.steps.count("data")
    r = post(admin, path_of(invoice), **form | change)
    text = plain(r.text)
    assert r.status_code == 409 and "Deine Änderungen sind nicht verschickt" in text and expected in text
    shown = fields_of(r.text)
    assert all(shown[name].strip() == value for name, value in change.items())
    assert shown["delivery_id"] != form["delivery_id"] and 'name="again"' in r.text
    assert smtp.steps.count("data") == sent and len(repo.deliveries(invoice.id)) == 1
    return r.text


@pytest.mark.parametrize("field", CHANGED)
def test_changed_repeat_after_success_is_not_a_success(admin, repo, invoice, smtp, field):
    form = fields_of(page(admin, path_of(invoice)))
    led_to(post(admin, path_of(invoice), **form))
    change = {field: CHANGED[field]}
    text = check_changed_repeat(admin, repo, invoice, smtp, form, change, "Die frühere Fassung ging hinaus")
    # Mit der neuen Kennung und dem Häkchen geht die geänderte Fassung wirklich hinaus
    led_to(post(admin, path_of(invoice), **fields_of(text), again=again_of(text)))
    assert len(smtp.messages) == 2
    # Unverändert abgeschickt bleibt es beim früheren Ausgang
    assert post(admin, path_of(invoice), **form).headers["location"] == path_of(invoice, "?saved=sent")
    assert len(smtp.messages) == 2


def test_invalid_change_on_a_repeat_is_not_a_success(admin, repo, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    led_to(post(admin, path_of(invoice), **form))
    r = post(admin, path_of(invoice), **form | {"recipient": "kasse"})
    assert r.status_code == 422 and 'id="recipient-error"' in r.text and len(smtp.messages) == 1
    assert "Deine Änderungen sind nicht verschickt" in plain(r.text)


def test_changed_repeat_after_an_unclear_result(admin, repo, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    smtp.fail["data"] = TimeoutError()
    post(admin, path_of(invoice), **form)
    change = {"recipient": "kasse@example.com"}
    check_changed_repeat(
        admin, repo, invoice, smtp, form, change, "Die frühere Fassung ist vielleicht angekommen"
    )


def test_changed_repeat_while_sending(admin, repo, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    change = {"recipient": "kasse@example.com"}

    def second_click() -> None:
        smtp.during = lambda: None
        expected = "Die frühere Fassung wird gerade verschickt"
        text = check_changed_repeat(admin, repo, invoice, smtp, form, change, expected)
        # Solange sie läuft, hilft auch das Häkchen nicht, und die Eingaben bleiben stehen
        r = post(admin, path_of(invoice), **fields_of(text), again=again_of(text))
        assert r.status_code == 409 and fields_of(r.text)["recipient"] == "kasse@example.com"

    smtp.during = second_click
    led_to(post(admin, path_of(invoice), **form))
    assert smtp.recipient == "amt@example.com" and len(smtp.messages) == 1


@pytest.mark.parametrize("failed", [False, True])
@pytest.mark.parametrize("change", [{}, {"recipient": "kasse@example.com"}])
def test_parallel_post_that_lost_the_race(admin, repo, invoice, smtp, monkeypatch, failed, change):
    """Die Kennung war beim ersten Nachsehen noch frei und beim Reservieren schon vergeben."""
    form = fields_of(page(admin, path_of(invoice)))
    if failed:
        smtp.fail["connect"] = OSError()
    post(admin, path_of(invoice), **form)
    smtp.fail = {}
    original, looked = InvoiceRepository.get_delivery, []

    def too_early(self, delivery_id):
        looked.append(delivery_id)
        return None if len(looked) == 1 else original(self, delivery_id)

    monkeypatch.setattr(InvoiceRepository, "get_delivery", too_early)
    r = post(admin, path_of(invoice), **form | change)
    if failed:
        assert r.status_code == 409 and "noch nicht verschickt" in plain(r.text)
        assert "ging hinaus" not in plain(r.text)
    elif change:
        assert r.status_code == 409 and "Deine Änderungen sind nicht verschickt" in plain(r.text)
    else:
        assert r.headers["location"] == path_of(invoice, "?saved=sent")
    assert len(smtp.messages) == (0 if failed else 1)


def test_fingerprint_is_not_readable(admin, repo, invoice, smtp):
    led_to(deliver(admin, invoice))
    (row,) = admin.app.state.connection.execute("SELECT * FROM deliveries").fetchall()
    assert row["fingerprint"].startswith("fsv1:") and "amt@" not in str(tuple(row))
    (delivery,) = repo.deliveries(invoice.id)
    assert delivery.fingerprint and delivery.fingerprint not in row["fingerprint"] + repr(delivery)


@pytest.mark.parametrize("paid", ["10", "96.52"])
def test_invoice_mail_after_a_payment_is_not_sent(admin, repo, invoice, smtp, paid):
    """Der Text auf der Seite verlangt sonst Geld, das schon da ist."""
    form = fields_of(page(admin, path_of(invoice)))
    repo.add_payment(invoice.id, D(paid), date(2027, 1, 1))
    r = post(admin, path_of(invoice), **form)
    assert r.headers["location"] == path_of(invoice, "?stale=1") and smtp.steps == []
    assert "nichts verschickt" in page(admin, r.headers["location"])
    form = fields_of(page(admin, path_of(invoice)))
    assert ("überweisen" in form["message"]) == (paid == "10")
    led_to(post(admin, path_of(invoice), **form))
    assert len(smtp.messages) == 1


def test_payment_just_before_the_invoice_stops_it(admin, repo, invoice, smtp, monkeypatch):
    original = InvoiceRepository.start_delivery

    def paid_first(self, *args, **kwargs):
        repo.add_payment(invoice.id, D("96.52"), date(2027, 1, 1))
        return original(self, *args, **kwargs)

    monkeypatch.setattr(InvoiceRepository, "start_delivery", paid_first)
    assert deliver(admin, invoice).headers["location"].endswith("?stale=1") and smtp.steps == []


def test_payment_does_not_stop_marking_by_hand(admin, repo, invoice):
    """Verschickt ist verschickt, auch wenn inzwischen Geld kam."""
    form = hidden_of(page(admin, path_of(invoice, "/send?manual=1")))
    repo.add_payment(invoice.id, D("10"), date(2027, 1, 1))
    assert post(admin, path_of(invoice), **form).headers["location"].endswith("?saved=marked")


@pytest.mark.parametrize(
    "error", [smtplib.SMTPServerDisconnected("geheimer Grund"), TimeoutError(), ssl.SSLError("x")]
)
def test_lost_connection_after_handing_over_is_unclear(admin, repo, invoice, smtp, caplog, error):
    caplog.set_level(logging.DEBUG)
    smtp.fail["data"] = error
    form = fields_of(page(admin, path_of(invoice)))
    for _ in range(2):  # auch der Doppelklick behauptet nichts
        r = post(admin, path_of(invoice), **form)
        assert r.headers["location"] == path_of(invoice, "")
    assert smtp.steps.count("data") == 1
    text = page(admin, path_of(invoice, ""))
    assert "vielleicht angekommen" in text and "Der Mailserver hat die E-Mail angenommen" not in text
    assert "Verschickt" not in facts(text) and primary(text) == ["Rechnung verschicken"]
    assert states(repo, invoice) == [DeliveryState.unclear]
    assert actions(repo, invoice.number) == ["invoice_delivery_unclear", "invoice_issued"]
    assert "geheim" not in caplog.text
    # Noch einmal nur mit Bestätigung, die den unklaren Versand nennt
    smtp.fail = {}
    text = page(admin, path_of(invoice))
    assert "vielleicht angekommen" in text and deliver(admin, invoice).status_code == 409
    led_to(deliver(admin, invoice, again=again_of(text)))
    assert "vielleicht angekommen" not in page(admin, path_of(invoice, ""))


def test_quit_does_not_change_the_result(admin, repo, invoice, smtp):
    smtp.fail["quit"] = smtplib.SMTPServerDisconnected("weg")
    assert deliver(admin, invoice).headers["location"].endswith("?saved=sent")
    assert states(repo, invoice) == [DeliveryState.sent] and smtp.steps[-1] == "close"


def test_crash_during_sending_is_unclear(admin, repo, invoice, clock):
    repo.start_delivery(uuid4(), invoice.id, DeliveryKind.invoice, by_mail=True)
    assert states(repo, invoice) == [DeliveryState.sending]
    clock.now += timedelta(minutes=3)
    assert states(repo, invoice) == [DeliveryState.unclear]
    # Warum die Bestätigung fehlt, ist hier nicht bekannt
    for step in ("", "/send"):
        text = page(admin, path_of(invoice, step))
        assert "vielleicht angekommen" in text and "keine Bestätigung" in plain(text)
        assert "Verbindung" not in plain(text)


def test_unsaved_result_is_unclear_not_an_error(admin, repo, invoice, smtp, monkeypatch, clock):
    def broken(*_, **__):
        raise sqlite3.OperationalError("database is locked")

    monkeypatch.setattr(InvoiceRepository, "finish_delivery", broken)
    assert deliver(admin, invoice).headers["location"] == path_of(invoice, "")
    clock.now += timedelta(minutes=3)
    assert "vielleicht angekommen" in page(admin, path_of(invoice, ""))


def test_damaged_file_sends_nothing(admin, repo, invoice, smtp):
    db = admin.app.state.connection
    db.execute("DROP TRIGGER invoices_no_update")
    db.execute("UPDATE invoices SET xml_sha256 = 'x'")
    r = deliver(admin, invoice)
    assert r.status_code == 409 and "beschädigt" in r.text
    assert smtp.steps == [] and repo.deliveries(invoice.id) == []


# --- Eingaben ---


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("recipient", "amt@example.com\r\nBcc: x@example.com"),
        ("recipient", "amt@example.com\nx@example.com"),
        ("recipient", "amt@example.com, x@example.com"),
        ("recipient", "Amt <amt@example.com>"),
        ("recipient", "amt@müsterstadt.example"),
        ("recipient", "amt@example.com\x00"),
        ("recipient", "amt"),
        ("recipient", ""),
        ("subject", "Rechnung\r\nBcc: x@example.com"),
        ("subject", "Rechnung\nX"),
        ("subject", "Rechnung\x1b"),
        ("subject", "Rechnung\u2028X"),
        ("subject", " "),
        ("subject", "x" * 201),
        ("message", "  "),
        ("message", "Text\x07"),
        ("message", "x" * 5001),
    ],
)
def test_bad_fields_send_nothing(admin, repo, invoice, smtp, field, value):
    r = deliver(admin, invoice, **{field: value})
    assert r.status_code == 422 and f'id="{field}-error"' in r.text
    assert smtp.steps == [] and repo.deliveries(invoice.id) == []
    assert (
        parse_mail({"recipient": "a@example.com", "subject": "S", "message": "T"} | {field: value})[0] is None
    )


def test_message_survives_the_transport():
    message = build_message(
        SMTP, "Müller, „Schule“ GmbH", MAIL, [Attachment("a.pdf", b"\x00\r\n.\xff", "pdf")], NOW
    )
    raw = message.as_bytes()
    assert raw.isascii() and max(map(len, raw.split(b"\r\n"))) <= 998
    read = email.message_from_bytes(raw, policy=email.policy.default)
    assert read["Subject"] == MAIL.subject and read["Date"].datetime == NOW
    assert read["From"].addresses[0].display_name == "Müller, „Schule“ GmbH"
    assert body_of(read) == MAIL.text
    assert [part.get_content() for part in read.iter_attachments()] == [b"\x00\r\n.\xff"]
    assert read["Message-ID"].endswith("@example.com>")
    with pytest.raises(ValueError):
        build_message(SMTP, "Max", replace(MAIL, subject="a\r\nBcc: x@example.com"), [], NOW)


# --- Ohne SMTP_HOST und von Hand ---


def test_without_smtp_download_and_mark(admin, repo, invoice, smtp, without_smtp, clock):
    text = page(admin, path_of(invoice, ""))
    assert primary(text) == ["Als verschickt vermerken"] and f'href="{path_of(invoice)}"' in text
    path = path_of(invoice)
    text = page(admin, path)
    assert "herunter" in text and "SMTP_HOST" in text and primary(text) == ["Als verschickt vermerken"]
    assert f'{path_of(invoice, "/invoice.pdf")}"' in text and "amt@example.com" in text
    form = hidden_of(text)
    for _ in range(2):
        assert post(admin, path, **form).headers["location"].endswith("?saved=marked")
    assert actions(repo, invoice.number) == ["invoice_marked_sent", "invoice_issued"]
    text = page(admin, path_of(invoice, ""))
    assert primary(text) == ["Zahlung eintragen"] and "von Hand vermerkt" in facts(text)["Verschickt"]
    # Ein zweiter Eintrag nur mit Bestätigung
    text = page(admin, path)
    r = post(admin, path, **hidden_of(text))
    assert r.status_code == 409 and actions(repo, invoice.number).count("invoice_marked_sent") == 1
    again = again_of(text)
    led_to(post(admin, path, **hidden_of(text), again=again))
    assert actions(repo, invoice.number).count("invoice_marked_sent") == 2 and smtp.steps == []


def test_mail_form_without_smtp_sends_nothing(admin, repo, invoice, smtp, settings):
    form = fields_of(page(admin, path_of(invoice)))
    admin.app.state.settings = replace(settings, smtp=None)
    r = post(admin, path_of(invoice), **form)
    assert r.status_code == 409 and "nicht verschickt" in plain(r.text)
    assert smtp.steps == [] and repo.deliveries(invoice.id) == []


def test_marking_by_hand_settles_an_unclear_sending(admin, repo, invoice, smtp):
    smtp.fail["data"] = TimeoutError()
    deliver(admin, invoice)
    path = path_of(invoice, "/send?manual=1")
    text = page(admin, path)
    assert primary(text) == ["Als verschickt vermerken"] and 'name="again"' not in text
    led_to(post(admin, path_of(invoice), **hidden_of(text)))
    text = page(admin, path_of(invoice, ""))
    assert "vielleicht angekommen" not in text and primary(text) == ["Zahlung eintragen"]


@pytest.mark.parametrize(
    ("state", "expected"),
    [
        (DeliveryState.sent, "Mit dieser Seite ging schon eine E-Mail hinaus"),
        (DeliveryState.unclear, "Die E-Mail von dieser Seite ist vielleicht angekommen"),
        (DeliveryState.sending, "Die E-Mail von dieser Seite wird gerade verschickt"),
        (DeliveryState.failed, "Es ist noch nichts vermerkt"),
    ],
)
def test_marking_with_the_id_of_a_mail(admin, repo, invoice, state, expected):
    """Geändert hat hier niemand etwas; es ist nur nichts vermerkt."""
    form = hidden_of(page(admin, path_of(invoice, "/send?manual=1")))
    delivery_id = UUID(form["delivery_id"])
    repo.start_delivery(
        delivery_id, invoice.id, DeliveryKind.invoice, by_mail=True, fingerprint=MAIL.fingerprint
    )
    if state != DeliveryState.sending:
        repo.finish_delivery(delivery_id, state)
    r = post(admin, path_of(invoice), **form)
    text = plain(r.text)
    assert r.status_code == 409 and expected in text and "Änderungen" not in text
    assert "nichts vermerkt" in text and "invoice_marked_sent" not in actions(repo, invoice.number)


def test_mail_with_the_id_of_a_mark(admin, repo, invoice, smtp):
    form = fields_of(page(admin, path_of(invoice)))
    repo.start_delivery(UUID(form["delivery_id"]), invoice.id, DeliveryKind.invoice, by_mail=False)
    r = post(admin, path_of(invoice), **form)
    text = plain(r.text)
    assert r.status_code == 409 and "Die E-Mail ist nicht verschickt" in text and smtp.steps == []
    assert "schon von Hand vermerkt" in text and "Änderungen" not in text


# --- Erinnerung ---


@pytest.fixture
def overdue(admin, repo, invoice, clock):
    led_to(pay(admin, invoice, "6,52"))
    clock.now = OVERDUE
    return repo.get_invoice(invoice.id)


def test_reminder(admin, repo, overdue, smtp):
    text = page(admin, path_of(overdue, ""))
    assert f'href="{path_of(overdue, "/reminder")}"' in text
    form = fields_of(page(admin, path_of(overdue, "/reminder")))
    assert form["subject"] == "Zahlungserinnerung zur Rechnung RE-2027-0001"
    assert "90,00 €" in form["message"] and "08.02.2027" in form["message"]
    assert "Mahn" not in form["message"] and "ebühr" not in form["message"]
    r = deliver(admin, overdue, "/reminder")
    text = page(admin, r.headers["location"])
    assert "Der Mailserver hat die Zahlungserinnerung angenommen" in text
    assert actions(repo, overdue.number)[0] == "reminder_sent"
    log = plain(text[text.index('id="h-log"') :])
    assert "Zahlungserinnerung per E-Mail verschickt 01.02.2027, 10:00 Uhr" in log
    (part,) = smtp.messages[0].iter_attachments()
    assert part.get_filename() == "RE-2027-0001-Zahlungserinnerung.pdf"
    assert part.get_content().startswith(b"%PDF")
    # Nichts davon ist gespeichert, und die Rechnung selbst gilt dadurch nicht als verschickt
    assert primary(text) == ["Rechnung verschicken"]
    text = page(admin, path_of(overdue, "/reminder"))
    assert "01.02.2027, 10:00 Uhr" in plain(text) and deliver(admin, overdue, "/reminder").status_code == 409


def test_reminder_pdf_shows_the_open_amount_and_changes_nothing(admin, overdue, monkeypatch):
    from frontstage_service.admin import routes_deliveries

    seen = []
    original = routes_deliveries.reminder_pdf
    monkeypatch.setattr(routes_deliveries, "reminder_pdf", lambda *args: seen.append(args) or original(*args))
    before = list(admin.app.state.connection.iterdump())
    r = admin.get(path_of(overdue, "/reminder.pdf"))
    assert r.status_code == 200 and r.content.startswith(b"%PDF") and r.headers["cache-control"] == "no-store"
    assert 'filename="RE-2027-0001-Zahlungserinnerung.pdf"' in r.headers["content-disposition"]
    assert seen[0][1:] == (D("90.00"), OVERDUE)
    assert list(admin.app.state.connection.iterdump()) == before


def test_reminder_without_smtp(admin, repo, overdue, without_smtp, smtp):
    text = page(admin, path_of(overdue, "/reminder"))
    assert f'{path_of(overdue, "/reminder.pdf")}"' in text and primary(text) == ["Als verschickt vermerken"]
    led_to(post(admin, path_of(overdue, "/reminder"), **hidden_of(text)))
    assert actions(repo, overdue.number)[0] == "reminder_marked_sent" and smtp.steps == []


@pytest.mark.parametrize("day", [NOW, datetime(2027, 1, 31, 12, tzinfo=UTC)])
def test_no_reminder_before_it_is_overdue(admin, repo, invoice, clock, day):
    clock.now = day
    assert "/reminder" not in page(admin, path_of(invoice, ""))
    for step in ("/reminder", "/reminder.pdf"):
        assert led_to(admin.get(path_of(invoice, step))) == path_of(invoice, "")
    assert post(admin, path_of(invoice, "/reminder"), delivery_id=str(uuid4())).status_code == 303
    assert repo.deliveries(invoice.id) == []


CHANGES = {
    "part": lambda a, r, i, c: r.add_payment(i.id, D("10"), date(2027, 2, 1)),
    "paid": lambda a, r, i, c: r.add_payment(i.id, D("90"), date(2027, 2, 1)),
    "cancelled": lambda a, r, i, c: led_to(cancel(a, i)),
    "day": lambda a, r, i, c: setattr(c, "now", c.now + timedelta(days=1)),
}


@pytest.mark.parametrize("manual", [False, True])
@pytest.mark.parametrize("change", CHANGES)
def test_reminder_only_for_what_the_page_showed(admin, repo, overdue, clock, smtp, change, manual):
    path = path_of(overdue, "/reminder")
    text = page(admin, path + ("?manual=1" if manual else ""))
    form = hidden_of(text) if manual else fields_of(text)
    CHANGES[change](admin, repo, overdue, clock)
    r = post(admin, path, **form)
    assert r.headers["location"] == path_of(overdue, "?stale=1")
    assert smtp.steps == [] and repo.deliveries(overdue.id) == []
    assert "nichts verschickt" in page(admin, r.headers["location"])


def test_payment_just_before_the_reminder_stops_it(admin, repo, overdue, smtp, monkeypatch):
    original = InvoiceRepository.start_delivery

    def paid_first(self, *args, **kwargs):
        repo.add_payment(overdue.id, D("90"), date(2027, 2, 1))
        return original(self, *args, **kwargs)

    monkeypatch.setattr(InvoiceRepository, "start_delivery", paid_first)
    assert deliver(admin, overdue, "/reminder").headers["location"].endswith("?stale=1")
    assert smtp.steps == []


# --- Datenbank ---


def test_deliveries_go_with_their_invoice(admin, repo, invoice):
    from test_invoice_repository import add_expired

    old = UUID(add_expired(admin.app.state.connection, invoice, "RE-2012-0001", issued_on="2012-05-01"))
    repo.start_delivery(uuid4(), old, DeliveryKind.invoice, by_mail=False)
    repo.delete_expired(old)
    assert repo.deliveries(old) == []


def test_changed_invoice_is_not_reserved(repo, invoice):
    with pytest.raises(InvoiceChanged):
        repo.start_delivery(uuid4(), invoice.id, DeliveryKind.reminder, by_mail=True, open_amount=D("1"))
    with pytest.raises(LookupError):
        repo.start_delivery(uuid4(), uuid4(), DeliveryKind.invoice, by_mail=True)


# --- Einstellungen ---

ENV = {"APP_KEY": "k" * 32, "SESSION_SECRET": "s" * 32, "ADMIN_PASSWORD_HASH": "$argon2id$x"}
GOOD = {"SMTP_HOST": "mail.example.com", "SMTP_FROM": SENDER}


def test_smtp_settings():
    assert Settings.from_env(ENV).smtp is None
    # Ohne SMTP_HOST stört nichts davon den Start
    assert Settings.from_env(ENV | {"SMTP_PORT": "x", "SMTP_SECURITY": "keine"}).smtp is None
    smtp = Settings.from_env(ENV | GOOD).smtp
    assert smtp == SmtpSettings("mail.example.com", 465, SENDER) and smtp.security == "tls"
    full = {"SMTP_USER": "betreiber", "SMTP_PASSWORD": "geheimes-kennwort", "SMTP_SECURITY": "starttls"}
    settings = Settings.from_env(ENV | GOOD | full)
    assert (settings.smtp.port, settings.smtp.security) == (587, "starttls")
    assert settings.smtp.password == "geheimes-kennwort" and "geheim" not in repr(settings)
    assert Settings.from_env(ENV | GOOD | full | {"SMTP_PORT": "2525"}).smtp.port == 2525


@pytest.mark.parametrize(
    ("name", "changes"),
    [
        ("SMTP_HOST", {"SMTP_HOST": "https://mail.example.com"}),
        ("SMTP_HOST", {"SMTP_HOST": "mail.example.com:465"}),
        ("SMTP_PORT", {"SMTP_PORT": "abc"}),
        ("SMTP_PORT", {"SMTP_PORT": "0"}),
        ("SMTP_PORT", {"SMTP_PORT": "65536"}),
        ("SMTP_FROM", {"SMTP_FROM": ""}),
        ("SMTP_FROM", {"SMTP_FROM": "Max <rechnung@example.com>"}),
        ("SMTP_SECURITY", {"SMTP_SECURITY": "none"}),
        ("SMTP_PASSWORD", {"SMTP_USER": "betreiber"}),
        ("SMTP_USER", {"SMTP_PASSWORD": "geheim"}),
        ("SMTP_PASSWORD", {"SMTP_USER": "betreiber", "SMTP_PASSWORD": "gehéim"}),
    ],
)
def test_wrong_smtp_settings_stop_the_start(name, changes):
    with pytest.raises(SettingsError, match=name) as error:
        Settings.from_env(ENV | GOOD | changes)
    assert "geh" not in str(error.value)


# --- Gegen einen echten Server auf diesem Rechner ---


@pytest.fixture(scope="module")
def certificate(tmp_path_factory):
    key = ec.generate_private_key(ec.SECP256R1())
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "localhost")])
    today = datetime.now(UTC)
    made = (
        x509.CertificateBuilder()
        .subject_name(name)
        .issuer_name(name)
        .public_key(key.public_key())
        .serial_number(1)
        .not_valid_before(today - timedelta(days=1))
        .not_valid_after(today + timedelta(days=1))
        .add_extension(x509.SubjectAlternativeName([x509.DNSName("localhost")]), False)
        .add_extension(x509.BasicConstraints(ca=True, path_length=None), True)
        .sign(key, hashes.SHA256())
    )
    path = tmp_path_factory.mktemp("tls") / "server.pem"
    path.write_bytes(
        key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        )
        + made.public_bytes(serialization.Encoding.PEM)
    )
    assert ipaddress.ip_address("127.0.0.1").is_loopback
    return path


class LocalServer:
    """Spricht gerade genug SMTP; ``drop`` bricht nach diesem Befehl ab, ``stall`` schweigt dann.

    ``slow`` sind die Sekunden vor jeder Antwort; nach ``drip`` kommt sie endlos, Zeichen für Zeichen.
    """

    def __init__(self, certificate, *, tls=True, offer=True, drop="", stall="", slow=0.0, drip="") -> None:
        self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        self.context.load_cert_chain(certificate)
        self.tls, self.offer, self.drop, self.stall = tls, offer, drop, stall
        self.slow, self.drip = slow, drip
        self.commands: list[tuple[str, bool]] = []
        self.content = b""
        self.done = threading.Event()
        self.listener = socket.create_server(("127.0.0.1", 0))
        self.port = self.listener.getsockname()[1]
        self.thread = threading.Thread(target=self.run, daemon=True)
        self.thread.start()

    def run(self) -> None:
        try:
            connection, _ = self.listener.accept()
            connection.settimeout(5)
            if self.tls:
                connection = self.context.wrap_socket(connection, server_side=True)
            self.talk(connection)
        except OSError:
            pass

    def talk(self, connection) -> None:
        secure = self.tls
        reader = connection.makefile("rb")
        connection.sendall(b"220 localhost\r\n")
        while line := reader.readline():
            command = line.split()[0].decode().upper()
            self.commands.append((command, secure))
            if command == "DATA":
                connection.sendall(b"354 weiter\r\n")
                lines = []
                while (part := reader.readline()) != b".\r\n":
                    lines.append(part[1:] if part.startswith(b".") else part)
                self.content = b"".join(lines)
            time.sleep(self.slow)
            if command == self.stall:
                self.done.wait(5)
                return
            while command == self.drip and not self.done.wait(0.1):
                connection.sendall(b"2")
            if command == self.drop:
                reader.close()
                connection.close()
                return
            if command == "EHLO":
                offer = b"250-STARTTLS\r\n" if self.offer and not secure else b""
                connection.sendall(b"250-localhost\r\n" + offer + b"250 AUTH PLAIN\r\n")
            elif command == "STARTTLS":
                connection.sendall(b"220 los\r\n")
                connection = self.context.wrap_socket(connection, server_side=True)
                reader, secure = connection.makefile("rb"), True
            else:
                connection.sendall(b"235 ok\r\n" if command == "AUTH" else b"250 ok\r\n")


REAL = mail_module._Connection


@pytest.fixture
def talk(monkeypatch, certificate):
    """Verschickt an den Server auf diesem Rechner; ``trusted``: Sein Zertifikat gilt als vertraut."""
    monkeypatch.setattr(mail_module, "_Connection", REAL)
    # Unter Windows wartet „localhost“ sonst zwei Sekunden auf IPv6
    connect = socket.create_connection
    monkeypatch.setattr(
        socket, "create_connection", lambda address, *args: connect(("127.0.0.1", address[1]), *args)
    )
    context = ssl.create_default_context(cafile=str(certificate))
    default = ssl.create_default_context

    def run(security="tls", host="localhost", trusted=True, **server_options):
        monkeypatch.setattr(ssl, "create_default_context", lambda: context if trusted else default())
        server = LocalServer(certificate, tls=security == "tls", **server_options)
        smtp = SmtpSettings(host, server.port, SENDER, "betreiber", "kennwort", security)
        message = build_message(smtp, "Max Mustermann", MAIL, [Attachment("a.pdf", b"\r\n.\r\n", "pdf")], NOW)
        try:
            send_message(smtp, message)
        finally:
            server.done.set()
            server.listener.close()
            server.thread.join(5)
            run.server = server
        return server

    return run


@pytest.mark.parametrize("security", ["tls", "starttls"])
def test_real_conversation(talk, security):
    server = talk(security)
    assert ("AUTH", True) in server.commands and ("DATA", True) in server.commands
    assert all(secure for command, secure in server.commands if command not in ("EHLO", "STARTTLS"))
    read = email.message_from_bytes(server.content, policy=email.policy.default)
    assert body_of(read) == MAIL.text
    assert [part.get_content() for part in read.iter_attachments()] == [b"\r\n.\r\n"]


@pytest.mark.parametrize("security", ["tls", "starttls"])
@pytest.mark.parametrize("wrong", [{"trusted": False}, {"host": "127.0.0.1"}])
def test_certificate_and_host_name_are_checked(talk, security, wrong):
    with pytest.raises(MailFailed, match="Zertifikat"):
        talk(security, **wrong)
    assert not {"AUTH", "MAIL", "DATA"} & {command for command, _ in talk.server.commands}


def test_starttls_never_falls_back_to_plain_text(talk):
    with pytest.raises(MailFailed, match="STARTTLS"):
        talk("starttls", offer=False)
    assert {command for command, _ in talk.server.commands} <= {"EHLO", "QUIT"}


@pytest.mark.parametrize(("drop", "error"), [("RCPT", MailFailed), ("DATA", MailUnclear)])
def test_dropped_connection(talk, drop, error):
    with pytest.raises(error):
        talk(drop=drop)


@pytest.mark.parametrize(("stall", "error"), [("MAIL", MailFailed), ("DATA", MailUnclear)])
def test_time_limit(talk, monkeypatch, stall, error):
    monkeypatch.setattr(mail_module, "TIME_LIMIT", 1.5)
    monkeypatch.setattr(mail_module, "HANDOVER_RESERVE", 0.2)
    started = time.monotonic()
    with pytest.raises(error):
        talk(stall=stall)
    assert time.monotonic() - started < 4


def test_time_limit_covers_the_whole_conversation(talk, monkeypatch):
    """Zwei langsame Antworten zählen mit: Der dritte Schritt bekommt nur noch den Rest."""
    monkeypatch.setattr(mail_module, "TIME_LIMIT", 2.0)
    started = time.monotonic()
    with pytest.raises(MailFailed):
        talk(slow=0.6, stall="MAIL")
    assert time.monotonic() - started < 2.8


@pytest.mark.parametrize("security", ["tls", "starttls"])
@pytest.mark.parametrize(("drip", "error"), [("EHLO", MailFailed), ("DATA", MailUnclear)])
def test_dripping_server_does_not_stretch_the_limit(talk, monkeypatch, security, drip, error):
    """Jedes Zeichen kommt rechtzeitig, die Antwort nie."""
    monkeypatch.setattr(mail_module, "TIME_LIMIT", 1.5)
    monkeypatch.setattr(mail_module, "HANDOVER_RESERVE", 0.2)
    started = time.monotonic()
    with pytest.raises(error):
        talk(security, drip=drip)
    assert time.monotonic() - started < 3


def test_limit_covers_all_addresses_of_the_server(monkeypatch):
    """Hat der Name mehrere Adressen, bekommt jede nur den Rest."""
    limits = []
    now = [100.0]
    monkeypatch.setattr(mail_module, "time", SimpleNamespace(monotonic=lambda: now[0]))

    def connect(address, timeout):
        limits.append((address[0], timeout))
        now[0] += 2
        raise TimeoutError

    found = [(0, 0, 0, "", (f"192.0.2.{n}", 465)) for n in (1, 2)]
    monkeypatch.setattr(socket, "getaddrinfo", lambda *args, **options: found)
    monkeypatch.setattr(socket, "create_connection", connect)
    with pytest.raises(TimeoutError):
        REAL(SMTP, now[0] + 5)
    assert limits == [("192.0.2.1", 5), ("192.0.2.2", 3)]


def test_late_connection_is_not_handed_over(smtp, monkeypatch):
    """Ist die Zeit vor der Übergabe fast um, lieber sicher gar nicht als vielleicht."""
    monkeypatch.setattr(mail_module, "TIME_LIMIT", 1.0)
    message = build_message(SMTP, "Max", MAIL, [], NOW)
    with pytest.raises(MailFailed):
        send_message(SMTP, message)
    assert "data" not in smtp.steps


def test_dates_match(invoice):
    assert invoice.due_on == DUE
