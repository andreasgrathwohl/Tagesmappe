"""Anfrageformular auf der Website und die Seiten, die davon sprechen (FR-18.9)."""

import logging
import re
import sqlite3
from contextlib import closing
from dataclasses import replace
from datetime import timedelta
from decimal import Decimal
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from test_school_requests import CONTENT, FORM, KEY, NO_BILLING

from frontstage_service import main as main_module
from frontstage_service.crypto import ContentCipher
from frontstage_service.db import open_connection
from frontstage_service.invoices.pricing import PriceTier
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.legal import ALL_SECTIONS, active_sections, legal_page
from frontstage_service.main import create_app
from frontstage_service.school_requests.models import MAX_MESSAGE, MAX_OPEN_REQUESTS
from frontstage_service.school_requests.repository import SchoolRequestRepository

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
REQUESTS_TEXT = (
    "Stellst du eine Anfrage für deine Schule, speichern wir Name und Ort der Schule, Ansprechperson, "
    "E-Mail-Adresse, Zahl der Lehrkräfte, Rechnungsanschrift und deine Nachricht. Wir brauchen die Angaben, "
    "um die Anfrage zu beantworten und ein Angebot vorzubereiten (Art. 6 Abs. 1 lit. b und f DSGVO). "
    "Wir speichern sie verschlüsselt. Kommt keine Bestellung zustande, löschen wir sie spätestens sechs "
    "Monate nach dem letzten Kontakt. Kommt eine Bestellung zustande, gelten die gesetzlichen "
    "Aufbewahrungsfristen."
)
SCHOOLS_TEXT = (
    "Bestellt deine Schule bei uns, speichern wir die Angaben zur Schule, zur Ansprechperson und zum "
    "Rechnungsempfänger, dazu Aufträge, Rechnungen und Zahlungen. Wir brauchen sie für den Vertrag und für "
    "unsere Pflichten bei Steuer und Buchführung (Art. 6 Abs. 1 lit. b und c DSGVO). Wir speichern sie "
    "verschlüsselt. Rechnungen bewahren wir so lange auf, wie das Gesetz es verlangt, danach löschen wir sie."
)
BACKUP_TEXT = (
    "Wir sichern unsere Datenbank verschlüsselt. Was wir löschen, verschwindet aus den Sicherungen nach "
    "30 Tagen, an denen gesichert wurde."
)
OLD_SUMMARY = "was du selbst als Rückmeldung abschickst. Wir löschen es nach zwölf Monaten."
NEW_SUMMARY = (
    "Bei uns kommt nur an, was du selbst als Rückmeldung oder als Anfrage abschickst. "
    "Rückmeldungen löschen wir nach zwölf Monaten."
)
OLD_FORM_SENTENCE = "Es gibt kein Formular und keine Anmeldung."
NEW_FORM_SENTENCE = "Ein Formular gibt es nur für die Anfrage von Schulen, eine Anmeldung nicht."
DELETED_AT_ONCE = "dann löschen wir sie sofort."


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
    assert OLD_SUMMARY in privacy and OLD_FORM_SENTENCE in privacy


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
    for path in ("/schule/anfrage", "/schule"):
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


def test_filled_trap_field_looks_sent_but_stores_nothing(opened, requests):
    response = send(opened, website="https://example.com")
    assert response.status_code == 303
    assert response.headers["location"] == DONE
    assert requests.count() == 0


def test_hundred_requests_from_one_sender(opened, requests):
    # Review Focus 2
    answers = [send(opened, school_name=f"Musterschule {n}") for n in range(100)]
    assert [answer.status_code for answer in answers[:4]] == [303, 303, 303, 429]
    assert {answer.status_code for answer in answers[3:]} == {429}
    assert requests.count() == 3
    last = answers[-1]
    assert int(last.headers["retry-after"]) == 3600
    assert last.headers["cache-control"] == "no-store"
    assert "60 Minuten" in last.text
    assert 'value="Musterschule 99"' in field(last.text, "school_name")
    assert "Bitte ein Angebot." in last.text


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


def test_addresses_of_senders_leave_memory_within_a_day(settings, clock, monkeypatch):
    # Datenschutz-Seite: „höchstens einen Tag im Arbeitsspeicher“
    monkeypatch.setattr(main_module, "SWEEP_INTERVAL_SECONDS", 0.01)
    app = create_app(settings, clock=clock)
    limiter = app.state.school_request_limiter
    limiter.record("192.0.2.1")
    with TestClient(app, base_url="https://testserver") as c:
        assert limiter.tracked_keys() == 1
        clock.now += timedelta(days=1)
        for _ in range(200):
            if limiter.tracked_keys() == 0:
                break
            c.portal.call(main_module.asyncio.sleep, 0.01)
    assert limiter.tracked_keys() == 0


def test_purge_sweeps_the_limiter(client, clock):
    client.app.state.school_request_limiter.record("192.0.2.1")
    clock.now += timedelta(days=1)
    client.app.state.run_purge()
    assert client.app.state.school_request_limiter.tracked_keys() == 0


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
    assert "Abo oder Einmalkauf schließt jede Lehrkraft für sich im App Store ab." in page
    assert opened.get("/schule/frontstage-datenblatt.pdf").content.startswith(b"%PDF-")


def test_privacy_page_covers_requests(opened):
    page = opened.get("/datenschutz/").text
    assert 'id="schulanfrage"' in page
    for text in (REQUESTS_TEXT, NEW_SUMMARY, NEW_FORM_SENTENCE):
        assert text in page
    assert OLD_SUMMARY not in page and OLD_FORM_SENTENCE not in page


@pytest.mark.parametrize("sections", [set(), {"requests"}, {"schools"}, {"backup"}, set(ALL_SECTIONS)])
def test_each_section_stands_alone(settings, sections):
    page = legal_page(settings, "datenschutz", frozenset(sections))
    for name, text in {"requests": REQUESTS_TEXT, "schools": SCHOOLS_TEXT, "backup": BACKUP_TEXT}.items():
        assert (text in page) == (name in sections)
    assert (NEW_SUMMARY in page) == ("requests" in sections) == (OLD_SUMMARY not in page)
    assert (NEW_FORM_SENTENCE in page) == ("requests" in sections) == (OLD_FORM_SENTENCE not in page)
    assert (DELETED_AT_ONCE in page) == ("backup" not in sections)
    assert "<template" not in page and ":off" not in page


def test_sections_follow_what_runs(settings, tmp_path):
    bare = replace(settings, data_key=None, backup_dir=tmp_path)
    assert active_sections(bare, requests_open=True) == set()
    assert active_sections(settings, requests_open=False) == {"schools"}
    assert active_sections(settings, requests_open=True) == {"schools", "requests"}
    assert active_sections(replace(settings, backup_dir=tmp_path), requests_open=False) == {
        "schools",
        "backup",
    }


def test_other_pages_do_not_change(client, requests):
    paths = ("/", "/impressum/", "/anleitung/", "/schule/frontstage-vorlagen.docx")
    before = [client.get(path).content for path in paths]
    requests.set_open(True)
    assert [client.get(path).content for path in paths] == before
