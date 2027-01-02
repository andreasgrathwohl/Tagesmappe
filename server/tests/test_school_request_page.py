"""Anfrageformular auf der Website und die Seiten, die davon sprechen (FR-18.9)."""

import logging
import re
import sqlite3
import threading
from contextlib import closing
from dataclasses import replace
from datetime import date, timedelta
from decimal import Decimal
from itertools import chain, combinations
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from test_school_requests import CONTENT, FORM, KEY, NO_BILLING

from frontstage_service import main as main_module
from frontstage_service.crypto import ContentCipher
from frontstage_service.db import open_connection
from frontstage_service.invoices.models import LineItem, OrderContent
from frontstage_service.invoices.pricing import DEFAULT_TIERS, PriceTier
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.legal import ALL_SECTIONS, active_sections, legal_page
from frontstage_service.main import create_app
from frontstage_service.school_requests import routes
from frontstage_service.school_requests.models import MAX_MESSAGE, MAX_OPEN_REQUESTS
from frontstage_service.school_requests.repository import SchoolRequestRepository
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository

PATH = "/schule/anfrage/"
DONE = "/schule/anfrage/gesendet/"
CLOSED = "Anfragen nehmen wir gerade nicht an"
OLD_SENTENCE = (
    "Eine Fassung für Schulen gibt es noch nicht. Hast du Interesse daran, schreib uns; "
    'die Adresse steht im <a href="/impressum/">Impressum</a>.'
)
NEW_SENTENCE = (
    "Eine Fassung für Schulen ist in Vorbereitung. Hat deine Schule Interesse, stell eine unverbindliche "
    'Anfrage: <a href="/schule/anfrage/">Anfrage für Schulen</a>.'
)
BUTTON = '<a class="button" href="/schule/anfrage/">Für deine Schule anfragen</a>'
LINK = '<a class="link-quiet" href="/schule/anfrage/">Für deine Schule anfragen</a>'
REQUESTS_OPEN = "<p>Stellst du eine Anfrage für deine Schule, "
REQUESTS_CLOSED = "<p>Hast du eine Anfrage für deine Schule gestellt, "
REQUESTS_TEXT = (
    "speichern wir Name und Ort der Schule, Ansprechperson, "
    "E-Mail-Adresse, Zahl der Lehrkräfte, Rechnungsanschrift und deine Nachricht. Wir brauchen die Angaben, "
    "um die Anfrage zu beantworten und ein Angebot vorzubereiten (Art. 6 Abs. 1 lit. b und f DSGVO). "
    "Wir speichern sie verschlüsselt. Kommt keine Bestellung zustande, löschen wir sie spätestens sechs "
    "Monate nach dem letzten Kontakt. Kommt eine Bestellung zustande, gelten die gesetzlichen "
    "Aufbewahrungsfristen."
)
CONTACT_TEXT = (
    "<p>Die Anfrage läuft wie jeder Aufruf dieser Seite über Cloudflare; mehr dazu steht oben bei „Wer daran "
    "beteiligt ist“. Mails, die wir danach mit dir wechseln, liegen in unserem Postfach. Kommt keine "
    "Bestellung zustande, löschen wir sie mit.</p>"
)
SCHOOLS_TEXT = (
    "Bestellt deine Schule bei uns, speichern wir die Angaben zur Schule, zur Ansprechperson und zum "
    "Rechnungsempfänger, dazu Aufträge, Rechnungen und Zahlungen. Wir brauchen sie für den Vertrag und für "
    "unsere Pflichten bei Steuer und Buchführung (Art. 6 Abs. 1 lit. b und c DSGVO). Namen, "
    "Anschriften, den Inhalt der Aufträge und die Belege speichern wir verschlüsselt. Rechnungen bewahren "
    "wir so lange auf, wie das Gesetz es verlangt, danach löschen wir sie."
)
BACKUP_TEXT = (
    "Wir sichern unsere Datenbank verschlüsselt. Was wir löschen, verschwindet aus den Sicherungen nach "
    "30 Tagen, an denen gesichert wurde."
)
OLD_SUMMARY = (
    "Bei uns kommt nur an, was du selbst als Rückmeldung abschickst. Wir löschen es nach zwölf Monaten."
)
NEW_SUMMARY = "Bei uns kommt nur an, was du selbst als Rückmeldung oder als Anfrage abschickst"
ORDER_SUMMARY = "abschickst, und bei einer Bestellung die Angaben deiner Schule. "
FEEDBACK_DELETION = "Rückmeldungen löschen wir nach zwölf Monaten."
OLD_FORM_SENTENCE = "Es gibt kein Formular und keine Anmeldung."
NEW_FORM_SENTENCE = "Ein Formular gibt es nur für die Anfrage von Schulen, eine Anmeldung nicht."
DELETED_AT_ONCE = "dann löschen wir sie sofort."

ORDER = OrderContent(
    (LineItem("Jahreslizenz", Decimal(40), Decimal("5")),),
    Decimal(0),
    40,
    date(2026, 11, 16),
    date(2027, 7, 31),
    "",
)


@pytest.fixture
def settings(settings):
    return replace(settings, data_key=KEY)


@pytest.fixture
def requests(client, settings, clock):
    with closing(open_connection(settings.data_dir)) as connection:
        yield SchoolRequestRepository(connection, clock, ContentCipher(KEY))


@pytest.fixture
def opened(client, requests):
    """Der Client mit eingeschalteten Anfragen."""
    requests.set_open(True)
    return client


def form_id(page: str) -> str:
    return re.search(r'name="request_id" value="([0-9a-f-]{36})"', page).group(1)


def send(client, form=FORM, *, headers=None, **extra):
    data = {"request_id": str(uuid4())} | form | extra
    return client.post(PATH, data=data, headers={"Sec-Fetch-Site": "same-origin"} | (headers or {}))


def field(page: str, name: str) -> str:
    return re.search(rf'<(?:input|textarea)[^>]*\bname="{name}"[^>]*>', page).group(0)


# --- Ausgeschaltet ---


def assert_closed(response):
    assert response.status_code == 404
    assert response.headers["content-type"].startswith("text/html")
    assert response.headers["cache-control"] == "no-store"
    assert CLOSED in response.text
    assert 'href="/impressum/"' in response.text
    assert "<form" not in response.text


def test_closed_by_default(client, requests):
    assert_closed(client.get(PATH))
    response = send(client)
    assert_closed(response)
    assert "nicht gespeichert" in response.text
    assert requests.count() == 0
    school = client.get("/schule/").text
    assert OLD_SENTENCE in school
    assert PATH not in school
    privacy = client.get("/datenschutz/").text
    assert 'id="schulanfrage"' not in privacy
    assert NEW_SUMMARY not in privacy and OLD_FORM_SENTENCE in privacy


def test_without_data_key_there_are_no_requests(settings, clock):
    bare = replace(settings, data_key=None)
    with TestClient(
        create_app(bare, clock=clock), base_url="https://testserver", follow_redirects=False
    ) as c:
        assert_closed(c.get(PATH))
        assert_closed(send(c))
        assert c.get(DONE).status_code == 404
        assert OLD_SENTENCE in c.get("/schule/").text
        assert SCHOOLS_TEXT not in c.get("/datenschutz/").text


def test_switched_off_while_the_form_is_open(opened, requests):
    page = opened.get(PATH).text
    requests.set_open(False)
    assert_closed(send(opened, request_id=form_id(page)))
    assert requests.count() == 0


# --- Formular ---


def test_form_says_what_happens(opened):
    response = opened.get(PATH)
    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"
    page = response.text
    assert (
        "Die Anfrage ist unverbindlich. Die Fassung für Schulen ist in Vorbereitung; "
        "wir melden uns per E-Mail."
    ) in page
    assert 'href="/datenschutz/#schulanfrage"' in page
    assert "Bitte keine Namen von Schülerinnen und Schülern." in page
    assert f'maxlength="{MAX_MESSAGE}"' in field(page, "message")
    for name in ("school_name", "city", "contact_name", "contact_email", "seats"):
        assert 'aria-required="true"' in field(page, name)
        assert f'<label for="{name}">' in page
    for name in FORM:
        assert f'for="{name}"' in page
    assert 'autocomplete="email"' in field(page, "contact_email")
    assert 'autocomplete="billing postal-code"' in field(page, "billing_postcode")
    assert "Bitte leer lassen" in page
    assert opened.head(PATH).status_code == 200


def test_address_without_slash_redirects(opened):
    for path in ("/schule/anfrage", "/schule", "/schule/anfrage/gesendet"):
        response = opened.get(path)
        assert response.status_code == 308
        assert response.headers["location"] == path + "/"


def test_each_form_has_its_own_id(opened):
    assert form_id(opened.get(PATH).text) != form_id(opened.get(PATH).text)


def test_prices_follow_the_settings(opened, settings, clock):
    page = opened.get(PATH).text
    assert "je Lehrkraft und Schuljahr, netto, zuzüglich Umsatzsteuer, falls sie anfällt" in page
    assert "1 bis 10" in page and "9,90 €" in page and "ab 61" in page and "99,00 €" in page
    with closing(open_connection(settings.data_dir)) as connection:
        InvoiceRepository(connection, clock, ContentCipher(KEY)).set_pricing(
            [PriceTier(1, Decimal("20")), PriceTier(25, Decimal("7.35")), PriceTier(None, Decimal("3"))],
            Decimal("0"),
        )
    page = opened.get(PATH).text
    rows = re.findall(r'<th scope="row">(.*?)</th><td>(.*?)</td>', page)
    assert rows == [("1", "20,00 €"), ("2 bis 25", "7,35 €"), ("ab 26", "3,00 €")]
    assert "Mindestbetrag" not in page


@pytest.mark.parametrize(
    ("tiers", "minimum", "text"),
    [
        (
            DEFAULT_TIERS,
            "99",
            "Beispiel für 40 Lehrkräfte: 10 × 9,90 €, 20 × 7,90 € und 10 × 5,90 €, "
            "zusammen 316,00 € netto im Schuljahr.",
        ),
        ((PriceTier(None, Decimal("5")),), "0", "40 Lehrkräfte: 40 × 5,00 €, zusammen 200,00 € netto"),
        (
            (PriceTier(None, Decimal("2")),),
            "99",
            "40 × 2,00 € und 19,00 € bis zum Mindestbetrag, zusammen 99,00 € netto",
        ),
    ],
)
def test_example_is_computed_from_the_tiers(opened, settings, clock, tiers, minimum, text):
    with closing(open_connection(settings.data_dir)) as connection:
        InvoiceRepository(connection, clock, ContentCipher(KEY)).set_pricing(tiers, Decimal(minimum))
    page = opened.get(PATH).text.replace("\u00a0", " ")
    assert text in page
    assert "in seiner Stufe" not in page


def test_form_works_without_prices(opened, monkeypatch):
    def broken(self):
        raise sqlite3.OperationalError("database is locked")

    monkeypatch.setattr(InvoiceRepository, "get_pricing", broken)
    response = opened.get(PATH)
    assert response.status_code == 200
    assert "<table" not in response.text
    assert "<form" in response.text


# --- Absenden ---


def test_sending_stores_exactly_one(opened, requests, caplog):
    with caplog.at_level(logging.DEBUG):
        response = send(opened, request_id=form_id(opened.get(PATH).text))
    assert response.status_code == 303
    assert response.headers["location"] == DONE
    assert response.headers["cache-control"] == "no-store"
    (stored,) = requests.list()
    assert stored.content == CONTENT
    for value in ("Zitronenfalter", "Mustermann", "example.com", "Musterweg", "Angebot"):
        assert value not in caplog.text
    done = opened.get(DONE)
    assert done.status_code == 200
    assert "Danke" in done.text
    assert done.headers["cache-control"] == "no-store"


def test_billing_party_may_stay_open(opened, requests):
    assert send(opened, NO_BILLING).status_code == 303
    assert requests.list()[0].content.billing is None


def test_sending_again_stores_nothing_new_and_does_not_count(opened, requests):
    # Review Focus 5: Neuladen und Doppelklick
    request_id = str(uuid4())
    for _ in range(6):
        assert send(opened, request_id=request_id).status_code == 303
    assert requests.count() == 1
    assert send(opened, request_id=request_id, city="Musterdorf").status_code == 303
    assert requests.count() == 2


def _send_twice_at_once(client, monkeypatch, request_id):
    """Beide prüfen zugleich, ob es die Anfrage schon gibt, sofern nichts sie nacheinander zwingt."""
    both = threading.Barrier(2)
    original = SchoolRequestRepository.is_stored

    def slow(self, *args):
        found = original(self, *args)
        try:
            both.wait(timeout=0.5)
        except threading.BrokenBarrierError:
            pass
        return found

    answers = []
    with monkeypatch.context() as patch:
        patch.setattr(SchoolRequestRepository, "is_stored", slow)
        threads = [
            threading.Thread(target=lambda: answers.append(send(client, request_id=request_id).status_code))
            for _ in range(2)
        ]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()
    return answers


def test_double_click_on_the_last_free_slot_is_not_refused(opened, requests, monkeypatch):
    for n in range(2):
        send(opened, school_name=f"Musterschule {n}")
    assert _send_twice_at_once(opened, monkeypatch, str(uuid4())) == [303, 303]
    assert requests.count() == 3


def test_double_click_uses_one_slot(opened, requests, monkeypatch):
    assert _send_twice_at_once(opened, monkeypatch, str(uuid4())) == [303, 303]
    assert requests.count() == 1
    assert [send(opened, school_name=str(n)).status_code for n in range(3)] == [303, 303, 429]


@pytest.mark.parametrize("request_id", ["", "kaputt", "1"])
def test_damaged_form_id_loses_nothing(opened, requests, request_id):
    assert send(opened, request_id=request_id).status_code == 303
    assert requests.count() == 1


def test_errors_stand_at_the_field_and_inputs_stay(opened, requests):
    request_id = str(uuid4())
    response = send(
        opened,
        request_id=request_id,
        school_name='<b>"Muster"</b>',
        contact_email="kontakt",
        seats="1001",
        billing_postcode="12",
        message="Zeile 1\r\nZeile 2",
    )
    assert response.status_code == 422
    assert response.headers["cache-control"] == "no-store"
    page = response.text
    assert requests.count() == 0
    assert "<title>Fehler: " in page
    assert re.search(r'role="alert" tabindex="-1" autofocus', page)
    for name in ("contact_email", "seats", "billing_postcode"):
        assert f'href="#{name}"' in page
        assert f'id="{name}-error"' in page
        assert 'aria-invalid="true"' in field(page, name)
        assert re.search(rf'aria-describedby="[^"]*\b{name}-error\b', field(page, name))
    assert 'aria-invalid="true"' not in field(page, "city")
    assert "<b>" not in page
    assert 'value="&lt;b&gt;&#34;Muster&#34;&lt;/b&gt;"' in field(page, "school_name")
    assert 'value="1001"' in field(page, "seats")
    assert 'value="Musterweg 1"' in field(page, "billing_street")
    assert " checked" in field(page, "billing_accepts_electronic")
    assert "Zeile 1\nZeile 2</textarea>" in page
    assert form_id(page) == request_id


def test_summary_follows_the_order_of_the_form(opened):
    page = send(opened, message="x" * 1001, billing_city="", school_name="").text
    linked = re.findall(r'<li><a href="#(\w+)">', page)
    assert linked == ["school_name", "billing_city", "message"]


def test_invisible_and_unprintable_input_is_shown_safely(opened, requests):
    # Review Focus 3
    response = send(opened, school_name="Muster\u202eschule 🦋", city="M" * 201, seats="\u200b")
    assert response.status_code == 422
    assert "\u202e" not in response.text and "\u200b" not in response.text
    assert 'value="Musterschule 🦋"' in field(response.text, "school_name")
    assert "M" * 201 in response.text
    assert requests.count() == 0


def test_lone_surrogate_does_not_break_the_page(opened):
    body = "school_name=Muster%ED%A0%80&city=&request_id=x"
    response = opened.post(PATH, content=body, headers={"Content-Type": "application/x-www-form-urlencoded"})
    assert response.status_code == 422


def test_empty_body_is_an_incomplete_form(opened):
    assert opened.post(PATH).status_code == 422


# --- Schutz ---


def test_filled_trap_field_looks_sent_but_stores_nothing(opened, requests, caplog):
    # Der Dienst richtet kein Logging ein: Unter WARNING erscheint nichts
    with caplog.at_level(logging.WARNING):
        response = send(opened, website="https://example.com")
    assert caplog.text.count("verstecktes Feld") == 1
    assert "example.com" not in caplog.text and "Zitronenfalter" not in caplog.text
    assert response.status_code == 303
    assert response.headers["location"] == DONE
    assert requests.count() == 0


def test_trap_logs_at_most_one_line_per_minute(opened, clock, caplog):
    def lines() -> list[str]:
        return [record.getMessage() for record in caplog.records if "verstecktes Feld" in record.getMessage()]

    for _ in range(3):
        send(opened, website="x")
    assert len(lines()) == 1 and "1-mal" in lines()[0]
    clock.now += timedelta(seconds=59)
    send(opened, website="x")
    assert len(lines()) == 1
    clock.now += timedelta(seconds=1)
    send(opened, website="x")
    assert len(lines()) == 2 and "4-mal" in lines()[1]
    clock.now += timedelta(minutes=5)
    send(opened, website="x")
    assert len(lines()) == 3 and "1-mal" in lines()[2]


def test_hundred_requests_from_one_sender(opened, requests):
    # Review Focus 2
    answers = [send(opened, school_name=f"Musterschule {n}") for n in range(100)]
    assert [answer.status_code for answer in answers[:4]] == [303, 303, 303, 429]
    assert {answer.status_code for answer in answers[3:]} == {429}
    assert requests.count() == 3
    fourth, last = answers[3], answers[-1]
    assert int(fourth.headers["retry-after"]) == 3600
    assert "60 Minuten" in fourth.text
    # Ab dem 21. Versuch greift schon die Grenze je Minute
    assert int(last.headers["retry-after"]) == 60
    assert "in einer Minute" in last.text
    assert last.headers["cache-control"] == "no-store"
    assert 'value="Musterschule 99"' in field(last.text, "school_name")
    assert "Bitte ein Angebot." in last.text


def test_twenty_attempts_a_minute_per_sender(opened, requests, clock, monkeypatch):
    """Auch Wiederholungen, Tippfehler und das versteckte Feld zählen; danach wird nichts mehr geprüft."""
    request_id = str(uuid4())
    for _ in range(18):
        assert send(opened, request_id=request_id).status_code == 303
    assert send(opened, city="").status_code == 422
    assert send(opened, website="x").status_code == 303
    with monkeypatch.context() as patch:
        for name in ("is_stored", "add"):
            patch.setattr(SchoolRequestRepository, name, lambda *_: pytest.fail("nicht abgewiesen"))
        answer = send(opened, request_id=request_id, message="Bitte aufheben")
    assert answer.status_code == 429
    assert answer.headers["retry-after"] == "60"
    assert "Von deinem Anschluss" in answer.text
    assert "Bitte aufheben</textarea>" in answer.text and form_id(answer.text) == request_id
    clock.now += timedelta(minutes=1)
    assert send(opened, request_id=request_id).status_code == 303
    assert requests.count() == 1


def test_foreign_pages_do_not_use_up_the_attempts(opened):
    for _ in range(25):
        assert send(opened, headers={"Sec-Fetch-Site": "cross-site"}).status_code == 403
    assert send(opened).status_code == 303


def test_ten_a_day_per_sender(opened, requests, clock):
    for hour in range(4):
        for n in range(3):
            send(opened, school_name=f"Musterschule {hour}-{n}")
        clock.now += timedelta(hours=1)
    assert requests.count() == 10
    answer = send(opened)
    assert answer.status_code == 429
    assert "20 Stunden" in answer.text


def test_mistakes_do_not_use_up_the_limit(opened, requests):
    for _ in range(5):
        assert send(opened, city="").status_code == 422
    assert send(opened).status_code == 303
    assert opened.app.state.school_request_global_limiter.tracked_keys() == 1


def test_fifty_an_hour_from_all_senders(opened, requests):
    for _ in range(50):
        opened.app.state.school_request_global_limiter.record("*")
    answer = send(opened)
    assert answer.status_code == 429
    assert "retry-after" in answer.headers
    assert requests.count() == 0
    # Der Absender kann nichts dafür: Es zählt nicht auf seine Grenze
    assert opened.app.state.school_request_limiter.tracked_keys() == 0


def test_full_storage_is_explained_and_does_not_count(opened, monkeypatch):
    monkeypatch.setattr(SchoolRequestRepository, "add", lambda *_: False)
    answer = send(opened)
    assert answer.status_code == 503
    assert 'href="/impressum/"' in answer.text
    assert 'value="Musterstadt"' in field(answer.text, "city")
    assert opened.app.state.school_request_limiter.tracked_keys() == 0
    assert opened.app.state.school_request_global_limiter.tracked_keys() == 0
    assert MAX_OPEN_REQUESTS == 200


def test_busy_database_is_explained(opened, monkeypatch, caplog):
    def busy(*_):
        raise sqlite3.OperationalError("database is locked")

    monkeypatch.setattr(SchoolRequestRepository, "add", busy)
    answer = send(opened)
    assert answer.status_code == 503
    assert 'value="Musterstadt"' in field(answer.text, "city")
    assert opened.app.state.school_request_limiter.tracked_keys() == 0
    assert "Zitronenfalter" not in caplog.text


def assert_not_stored(opened, requests, answer):
    assert answer.status_code == 503
    assert "Das Speichern hat nicht geklappt" in answer.text
    assert 'value="Musterstadt"' in field(answer.text, "city")
    assert requests.count() == 0
    assert opened.app.state.school_request_limiter.tracked_keys() == 0


def test_waiting_for_the_lock_ends(opened, requests, monkeypatch):
    # Hängt das Speichern, dürfen Wartende nicht alle Threads des Dienstes belegen
    assert routes.LOCK_SECONDS == 2
    monkeypatch.setattr(routes, "LOCK_SECONDS", 0.05)
    with opened.app.state.school_request_lock:
        for _ in range(routes.MAX_STORING + 1):  # jeder gibt seinen Platz wieder frei
            assert_not_stored(opened, requests, send(opened))
    assert send(opened).status_code == 303


def test_only_a_few_wait_for_the_lock(opened, requests, monkeypatch):
    monkeypatch.setattr(routes, "LOCK_SECONDS", 60)  # wer hier wartet, lässt den Test hängen
    slots = opened.app.state.school_request_slots
    for _ in range(routes.MAX_STORING):
        assert slots.acquire(blocking=False)
    with opened.app.state.school_request_lock:
        assert_not_stored(opened, requests, send(opened))
    for _ in range(routes.MAX_STORING):
        slots.release()
    assert send(opened).status_code == 303


def test_busy_places_are_logged_once_a_minute(opened, clock, monkeypatch, caplog):
    def lines() -> list[str]:
        return [record.getMessage() for record in caplog.records if "belegt" in record.getMessage()]

    slots = opened.app.state.school_request_slots
    for _ in range(routes.MAX_STORING):
        assert slots.acquire(blocking=False)
    for _ in range(3):
        assert send(opened).status_code == 503
    assert len(lines()) == 1 and "1-mal" in lines()[0]
    clock.now += timedelta(minutes=1)
    for _ in range(routes.MAX_STORING):
        slots.release()
    monkeypatch.setattr(routes, "LOCK_SECONDS", 0.05)
    with opened.app.state.school_request_lock:
        assert send(opened).status_code == 503
    assert len(lines()) == 2 and "3-mal" in lines()[1]
    assert "Zitronenfalter" not in caplog.text and "testclient" not in caplog.text


def test_lock_is_free_after_an_error(opened, monkeypatch):
    def broken(*_):
        raise RuntimeError("kaputt")

    for _ in range(routes.MAX_STORING + 1):
        with monkeypatch.context() as patch:
            patch.setattr(SchoolRequestRepository, "is_stored", broken)
            with pytest.raises(RuntimeError):
                send(opened)
    assert send(opened).status_code == 303


@pytest.mark.parametrize(
    "headers",
    [
        {"Sec-Fetch-Site": "cross-site"},
        {"Sec-Fetch-Site": "same-site"},
        {"Sec-Fetch-Site": "cross-site", "Origin": "https://testserver"},
        {"Origin": "https://example.com"},
        {"Origin": "https://testserver.example.com"},
        {"Origin": "https://testserver:8443"},
        {"Origin": "null"},
        {"Origin": "https://["},
    ],
)
def test_foreign_pages_cannot_send(opened, requests, headers):
    response = opened.post(PATH, data=FORM, headers=headers)
    assert response.status_code == 403
    assert response.headers["content-type"].startswith("text/html")
    assert f'href="{PATH}"' in response.text
    assert requests.count() == 0


@pytest.mark.parametrize(
    "headers",
    [
        {"Sec-Fetch-Site": "same-origin"},
        # no-referrer macht aus dem eigenen Origin „null“; Sec-Fetch-Site weiß es besser
        {"Sec-Fetch-Site": "same-origin", "Origin": "null"},
        {"Sec-Fetch-Site": "none"},
        {"Origin": "https://testserver"},
        # Hinter dem Tunnel spricht der Dienst http, der Browser https
        {"Origin": "http://TESTSERVER"},
        # Ohne beide Angaben ist es kein heutiger Browser, und es gibt keine Sitzung zum Ausnutzen
        {},
    ],
)
def test_own_page_can_send(opened, requests, headers):
    assert opened.post(PATH, data=FORM, headers=headers).status_code == 303
    assert requests.count() == 1


def test_form_page_lets_older_browsers_name_their_origin(opened):
    # Referrer-Policy no-referrer schickte sonst „Origin: null“
    assert '<meta name="referrer" content="same-origin">' in opened.get(PATH).text


def test_body_limits(opened, requests):
    form = {"Content-Type": "application/x-www-form-urlencoded"}
    assert opened.post(PATH, content="a=" + "x" * (32 * 1024), headers=form).status_code == 413
    assert opened.post(PATH, content=iter([b"city=x"]), headers=form).status_code == 413
    assert opened.post(PATH, files={"school_name": ("a.txt", b"x")}).status_code == 415
    assert requests.count() == 0


def test_longest_valid_request_fits(opened, requests):
    # Jedes Zeichen braucht URL-kodiert sechs Byte
    umlauts = dict.fromkeys(
        ("school_name", "city", "contact_name", "billing_name", "billing_street"), "ä" * 200
    )
    assert send(opened, **umlauts, message="ä" * 1000).status_code == 303
    assert requests.count() == 1


SENDER_LIMITERS = ["school_request_limiter", "school_request_attempt_limiter"]


@pytest.mark.parametrize("name", SENDER_LIMITERS)
def test_addresses_of_senders_leave_memory_within_a_day(settings, clock, monkeypatch, name):
    # Datenschutz-Seite: „höchstens einen Tag im Arbeitsspeicher“
    monkeypatch.setattr(main_module, "SWEEP_INTERVAL_SECONDS", 0.01)
    app = create_app(settings, clock=clock)
    limiter = getattr(app.state, name)
    limiter.record("192.0.2.1")
    with TestClient(app, base_url="https://testserver") as c:
        assert limiter.tracked_keys() == 1
        clock.now += timedelta(days=1)
        for _ in range(200):
            if limiter.tracked_keys() == 0:
                break
            c.portal.call(main_module.asyncio.sleep, 0.01)
    assert limiter.tracked_keys() == 0


@pytest.mark.parametrize("name", SENDER_LIMITERS)
def test_purge_sweeps_the_limiter(client, clock, name):
    limiter = getattr(client.app.state, name)
    limiter.record("192.0.2.1")
    clock.now += timedelta(days=1)
    client.app.state.run_purge()
    assert limiter.tracked_keys() == 0


def test_no_public_answer_sets_a_cookie_or_runs_inline_code(opened):
    foreign = opened.post(PATH, data=FORM, headers={"Origin": "null"})
    answers = [opened.get(path) for path in (PATH, DONE, "/schule/", "/datenschutz/", "/schule/anfrage")]
    answers += [send(opened), send(opened, city=""), send(opened, website="x"), foreign]
    answers += [send(opened, school_name=str(n)) for n in range(4)]
    assert answers[-1].status_code == 429
    for answer in answers:
        assert "set-cookie" not in answer.headers
        csp = answer.headers["content-security-policy"]
        assert "script-src 'self'" in csp and "unsafe-inline" not in csp
        assert "<script" not in answer.text
        assert not re.search(r'\sstyle="|<style|\son\w+="', answer.text)


def test_pages_use_the_current_stylesheet(opened):
    mark = r"/assets/site\.css\?v=[0-9a-f]{10}"
    expected = re.search(mark, opened.get("/schule/").text).group(0)
    assert re.search(mark, opened.get(PATH).text).group(0) == expected


# --- Seiten, die davon sprechen ---


def test_school_page_links_the_form(opened):
    page = opened.get("/schule/").text
    assert NEW_SENTENCE in page
    assert OLD_SENTENCE not in page
    # Der Knopf steht vor den Unterlagen, nicht erst am Ende der Seite
    assert BUTTON in page and page.index(BUTTON) < page.index('class="downloads"')
    assert "Abo oder Einmalkauf schließt jede Lehrkraft für sich im App Store ab." in page
    assert opened.get("/schule/frontstage-datenblatt.pdf").content.startswith(b"%PDF-")


def test_start_page_links_the_form_only_while_open(client, requests):
    assert PATH not in client.get("/").text and "data-if" not in client.get("/").text
    requests.set_open(True)
    page = client.get("/").text
    assert page.count(LINK) == page.count(BUTTON) == 1
    assert "data-if" not in page and "{{" not in page
    # Das übrige Angebot bleibt gleich
    requests.set_open(False)
    rest = page.replace(LINK, "")
    for part in (r'<section [^>]*id="kollegium".*?</section>', r'<aside class="school-note".*?</aside>'):
        rest, count = re.subn(part, "", rest, flags=re.S)
        assert count == 1
    assert client.get("/").text.split() == rest.split()


def school_section(client) -> str:
    """Sichtbarer Text des Abschnitts für Schulen auf der Startseite."""
    section = re.search(r'<section [^>]*id="kollegium".*?</section>', client.get("/").text, re.S).group(0)
    return " ".join(re.sub(r"<[^>]+>", " ", section).replace("\u00a0", " ").split())


def test_start_page_explains_the_offer_for_schools(opened):
    text = school_section(opened)
    assert "Für dein ganzes Kollegium." in text
    assert "Die Fassung für Schulen ist in Vorbereitung." in text
    assert "Die Anfrage ist unverbindlich." in text
    assert "ab 4,90 € netto je Lehrkraft und Schuljahr" in text
    assert "Die ersten 10 Lehrkräfte kosten je 9,90 €, ab der 61. sind es je 4,90 €." in text
    assert "Der Mindestbetrag je Rechnung ist 99,00 € netto." in text


@pytest.mark.parametrize(
    ("tiers", "minimum", "present", "absent"),
    [
        (
            ((25, "7.35"), (None, "3")),
            "0",
            ["ab 3,00 € netto", "Die ersten 25 Lehrkräfte kosten je 7,35 €, ab der 26. sind es je 3,00 €."],
            "Mindest",
        ),
        (
            ((1, "20"), (None, "3")),
            "50",
            ["Die erste Lehrkraft kostet 20,00 €, ab der 2. sind es je 3,00 €.", "ist 50,00 €"],
            "je 20",
        ),
        # Gleich teure Stufen zählen zusammen
        (((10, "9"), (30, "5"), (None, "5")), "0", ["ab der 11. sind es je 5,00 €."], "31."),
        (
            ((10, "9"), (30, "5"), (None, "6")),
            "0",
            ["ab 5,00 €", "von der 11. bis zur 30. sind es je 5,00 €."],
            "ab der",
        ),
        (((10, "5"), (None, "9")), "0", ["ab 5,00 €", "Das gilt für die ersten 10 Lehrkräfte."], "ab der"),
        (((1, "5"), (None, "9")), "0", ["Das gilt für die erste Lehrkraft."], "ersten"),
        # Ein Preis für alle: kein „ab“
        (((None, "5"),), "0", ["5,00 € netto je Lehrkraft"], "ab 5,00"),
    ],
)
def test_start_page_price_follows_the_settings(opened, settings, clock, tiers, minimum, present, absent):
    with closing(open_connection(settings.data_dir)) as connection:
        InvoiceRepository(connection, clock, ContentCipher(KEY)).set_pricing(
            [PriceTier(up_to, Decimal(price)) for up_to, price in tiers], Decimal(minimum)
        )
    text = school_section(opened)
    for part in present:
        assert part in text
    assert absent not in text


def test_start_page_without_readable_prices(opened, monkeypatch):
    def broken(_):
        raise sqlite3.OperationalError("database is locked")

    monkeypatch.setattr(InvoiceRepository, "get_pricing", broken)
    text = school_section(opened)
    assert "Für deine Schule anfragen" in text
    assert "€" not in text and "{{" not in text


def test_note_for_schools_waits_for_the_script(opened):
    page = opened.get("/").text
    note = re.search(r'<aside class="school-note".*?</aside>', page, re.S).group(0)
    # Ohne Skript bleibt sie unsichtbar, und ihr Ziel ist der Abschnitt auf derselben Seite
    assert re.match(r"<aside [^>]* hidden>", note)
    assert 'href="#kollegium"' in note and 'aria-label="Hinweis schließen"' in note


def test_start_page_works_without_database(opened, monkeypatch):
    def broken(*_):
        raise sqlite3.OperationalError("database is locked")

    monkeypatch.setattr("frontstage_service.main.open_connection", broken)
    page = opened.get("/")
    assert page.status_code == 200 and PATH not in page.text


def test_start_page_without_data_key(settings):
    with TestClient(create_app(replace(settings, data_key=None))) as bare:
        page = bare.get("/")
    assert page.status_code == 200 and PATH not in page.text and "data-if" not in page.text


def test_privacy_page_covers_requests(opened):
    page = opened.get("/datenschutz/").text
    assert 'id="schulanfrage"' in page
    for text in (REQUESTS_TEXT, CONTACT_TEXT, NEW_SUMMARY + ". ", NEW_FORM_SENTENCE):
        assert text in page
    assert OLD_SUMMARY not in page and OLD_FORM_SENTENCE not in page


@pytest.mark.parametrize(
    "sections",
    [
        frozenset(names)
        for names in chain.from_iterable(
            combinations(sorted(ALL_SECTIONS), n) for n in range(len(ALL_SECTIONS) + 1)
        )
    ],
    ids=lambda names: "-".join(sorted(names)) or "nichts",
)
def test_every_combination_is_true(settings, sections):
    page = legal_page(settings, "datenschutz", sections)
    for name, text in {"request_data": REQUESTS_TEXT, "schools": SCHOOLS_TEXT, "backup": BACKUP_TEXT}.items():
        assert (text in page) == (name in sections)
    assert (CONTACT_TEXT in page) == ("request_data" in sections)
    assert (REQUESTS_OPEN + REQUESTS_TEXT in page) == (sections >= {"requests", "request_data"})
    # Ausgeschaltet kann niemand mehr eine Anfrage stellen
    assert (REQUESTS_CLOSED + REQUESTS_TEXT in page) == (
        "request_data" in sections and "requests" not in sections
    )
    assert (NEW_FORM_SENTENCE in page) == ("requests" in sections) == (OLD_FORM_SENTENCE not in page)
    assert (DELETED_AT_ONCE in page) == ("backup" not in sections)
    more_than_feedback = bool(sections & {"request_data", "schools"})
    assert (OLD_SUMMARY in page) != more_than_feedback
    assert (FEEDBACK_DELETION in page) == more_than_feedback
    assert (NEW_SUMMARY in page) == ("request_data" in sections)
    assert (ORDER_SUMMARY in page) == ("schools" in sections)
    assert ("Nur dabei kommen Daten bei uns an." in page) != more_than_feedback
    assert ("Nur dabei kommen Daten aus der App bei uns an." in page) == more_than_feedback
    shown = bool(sections & {"request_data", "schools", "backup"})
    assert ("Stand: Januar 2027" in page) == shown == ("Stand: Dezember 2026" not in page)
    assert "<template" not in page and ":off" not in page


def test_sections_follow_what_runs(settings, tmp_path):
    def active(settings, requests_open=False, has_request_data=False, has_order_data=False):
        return active_sections(
            settings,
            requests_open=requests_open,
            has_request_data=has_request_data,
            has_order_data=has_order_data,
        )

    assert active(replace(settings, data_key=None, backup_dir=tmp_path), True, True, True) == set()
    assert active(settings) == set()
    assert active(settings, has_order_data=True) == {"schools"}
    assert active(settings, requests_open=True) == {"requests", "request_data"}
    assert active(settings, has_request_data=True) == {"request_data"}
    assert active(replace(settings, backup_dir=tmp_path)) == {"backup"}


def test_data_key_alone_changes_nothing_in_public(client, settings, clock):
    """Das Ausrollen veröffentlicht keinen ungelesenen Text."""
    with TestClient(
        create_app(replace(settings, data_key=None, data_dir=settings.data_dir / "ohne"))
    ) as bare:
        for path in ("/datenschutz/", "/schule/"):
            assert client.get(path).text == bare.get(path).text
    privacy = client.get("/datenschutz/").text
    assert OLD_SUMMARY in privacy and "Nur dabei kommen Daten bei uns an." in privacy
    assert "Stand: Dezember 2026" in privacy


@pytest.mark.parametrize("kind", ["school", "billing_party", "order", "invoice"])
def test_order_section_appears_with_the_first_record(client, settings, clock, kind):
    with closing(open_connection(settings.data_dir)) as connection:
        schools = SchoolRepository(connection, clock, ContentCipher(KEY))
        if kind == "school":
            schools.create_school(SchoolContent("Musterschule"))
        elif kind == "billing_party":
            schools.create_billing_party(BillingContent("Schulträger Musterstadt"))
        else:
            # Ohne Schule verhindert das die Datenbank; der Abschnitt soll sich nicht darauf verlassen
            connection.execute("PRAGMA foreign_keys = OFF")
            if kind == "order":
                connection.execute(
                    "INSERT INTO orders (id, school_id, status, content, created_at, updated_at)"
                    " VALUES ('a', 'weg', 'draft', '', '', '')"
                )
            else:
                connection.execute(
                    "INSERT INTO invoices (id, number, kind, order_id, school_id, issued_on, tax_mode,"
                    " net_cents, tax_cents, gross_cents, content, pdf, xml, pdf_sha256, xml_sha256,"
                    " retention_until, created_at) VALUES ('a', 'RE-2026-0001', 'invoice', 'weg', 'weg',"
                    " '2026-11-16', 'standard', 0, 0, 0, '', '', '', '', '', '2034-12-31', '')"
                )
    page = client.get("/datenschutz/").text
    assert SCHOOLS_TEXT in page and ORDER_SUMMARY in page and "Stand: Januar 2027" in page


@pytest.mark.parametrize("path", ["/", "/datenschutz/", "/schule/"])
def test_changing_pages_are_not_kept_by_caches(client, path):
    # Sonst zeigte ein Zwischenspeicher nach dem Umschalten noch den alten Text
    assert client.get(path).headers["cache-control"] == "no-cache"
    assert client.head(path).headers["cache-control"] == "no-cache"


def test_section_stays_while_requests_are_stored(opened, requests):
    assert send(opened).status_code == 303
    requests.set_open(False)
    privacy = opened.get("/datenschutz/").text
    assert REQUESTS_CLOSED + REQUESTS_TEXT in privacy and NEW_SUMMARY in privacy
    # Das Formular selbst gibt es nicht mehr
    assert OLD_FORM_SENTENCE in privacy
    assert OLD_SENTENCE in opened.get("/schule/").text
    requests.delete(requests.list()[0].id)
    assert REQUESTS_TEXT not in opened.get("/datenschutz/").text


@pytest.mark.parametrize(
    ("step", "stays"),
    [
        ("license", False),
        ("draft", True),
        ("declined", True),
        ("confirmed", False),
        ("delete", True),
        ("delete_all", False),
        ("other_party", True),
    ],
)
def test_section_stays_for_accepted_schools_without_order(opened, requests, settings, clock, step, stays):
    send(opened)
    school_id = requests.accept(requests.list()[0].id)
    requests.set_open(False)
    assert REQUESTS_TEXT in opened.get("/datenschutz/").text
    with closing(open_connection(settings.data_dir)) as connection:
        schools = SchoolRepository(connection, clock, ContentCipher(KEY))
        if step == "license":
            schools.set_license(school_id, SchoolLicense(40, date(2026, 11, 16), date(2027, 7, 31)))
        elif step in ("draft", "declined", "confirmed"):
            invoices = InvoiceRepository(connection, clock, ContentCipher(KEY))
            order = invoices.create_order(school_id, ORDER)
            if step != "draft":
                invoices.confirm(order.id)
            if step == "declined":
                invoices.decline(order.id)
        elif step == "delete":
            assert schools.delete_school(school_id) is False  # der Empfänger bleibt übrig
        elif step == "delete_all":
            party_id = schools.get_school(school_id).billing_party_id
            assert schools.delete_school(school_id, party_id=party_id) is True
        else:
            # Auch ein Austausch lässt den Empfänger aus der Anfrage übrig
            schools.set_license(school_id, SchoolLicense(40, date(2026, 11, 16), date(2027, 7, 31)))
            schools.create_assigned_billing_party(school_id, BillingContent("Schulträger Neu"))
    assert (REQUESTS_TEXT in opened.get("/datenschutz/").text) == stays


def test_schools_entered_by_hand_do_not_show_the_section(client, settings, clock):
    with closing(open_connection(settings.data_dir)) as connection:
        schools = SchoolRepository(connection, clock, ContentCipher(KEY))
        schools.create_school(SchoolContent("Musterschule"))
        # War das Formular nie eingeschaltet, kommt auch ein Empfänger ohne Schule nicht von dort
        schools.create_billing_party(BillingContent("Schulträger Musterstadt"))
    assert REQUESTS_TEXT not in client.get("/datenschutz/").text


@pytest.mark.parametrize("page", ["impressum", "datenschutz", "schule"])
def test_raw_files_are_not_served(client, page):
    response = client.get(f"/{page}/index.html")
    assert response.status_code == 308
    assert response.headers["location"] == f"/{page}/"


def test_other_pages_do_not_change(client, requests):
    paths = ("/impressum/", "/anleitung/", "/schule/frontstage-vorlagen.docx")
    before = [client.get(path).content for path in paths]
    requests.set_open(True)
    assert [client.get(path).content for path in paths] == before
