"""Zweiter Faktor der Verwaltung: TOTP, Wiederherstellungscodes, Ablauf der Anmeldung (FR-18.7)."""

import base64
import html
import json
import logging
import os
import re
import sqlite3
import threading
from collections.abc import Iterator
from dataclasses import replace
from datetime import timedelta
from pathlib import Path
from urllib.parse import unquote

import itsdangerous
import pytest
from cryptography.hazmat.primitives.hashes import SHA1
from cryptography.hazmat.primitives.twofactor.totp import TOTP
from fastapi.testclient import TestClient

from frontstage_service import reset_second_factor
from frontstage_service.admin import routes_settings
from frontstage_service.crypto import SECOND_FACTOR_CONTEXT, ContentCipher
from frontstage_service.db import DATABASE_NAME, connect, open_connection
from frontstage_service.main import create_app
from frontstage_service.second_factor import SecondFactor, new_secret, provisioning_uri

PASSWORD = "richtiges-passwort"
SESSION_SECRET = "test-session-secret-" + "y" * 20
CODE_PATTERN = re.compile(r"\b[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}\b")
COOKIE = "frontstage_admin"


def totp(secret: bytes, clock, *, ago: int = 0) -> str:
    totp = TOTP(secret, 6, SHA1(), 30)  # noqa: S303
    return totp.generate(clock().timestamp() - ago).decode()


def wrong_code(secret: bytes, clock) -> str:
    near = {totp(secret, clock, ago=ago) for ago in (-60, -30, 0, 30, 60)}
    return next(
        code for code in ("000000", "111111", "222222", "333333", "444444", "555555") if code not in near
    )


# --- Prüfung ohne Weboberfläche ---


@pytest.fixture
def secret() -> bytes:
    return new_secret()


@pytest.fixture
def connection(tmp_path) -> Iterator[sqlite3.Connection]:
    connection = connect(tmp_path / "unit")
    yield connection
    connection.close()


@pytest.fixture
def fresh_factor(connection, clock) -> SecondFactor:
    return SecondFactor(connection, clock, ContentCipher(os.urandom(32)), SESSION_SECRET)


@pytest.fixture
def recovery_codes(fresh_factor, clock, secret) -> list[str]:
    codes = fresh_factor.enable(secret, totp(secret, clock))
    assert codes is not None
    # Der Code der Einrichtung ist verbraucht; die Tests beginnen im übernächsten Zeitschritt
    clock.now += timedelta(seconds=60)
    return codes


@pytest.fixture
def factor(fresh_factor, recovery_codes) -> SecondFactor:
    return fresh_factor


def test_secret_has_20_bytes_and_uri_names_the_service(secret):
    assert len(secret) == 20
    assert new_secret() != secret
    uri = provisioning_uri(secret)
    assert uri.startswith("otpauth://totp/Frontstage:Verwaltung?")
    assert "issuer=Frontstage" in uri
    assert base64.b32encode(secret).decode() in uri


def test_enable_needs_a_fitting_code(fresh_factor, clock, secret):
    assert fresh_factor.enable(secret, wrong_code(secret, clock)) is None
    assert fresh_factor.is_enabled() is False
    codes = fresh_factor.enable(secret, totp(secret, clock))
    assert fresh_factor.is_enabled() is True
    assert len(set(codes)) == 10
    assert all(CODE_PATTERN.fullmatch(code) for code in codes)


def test_code_of_the_setup_is_used_up(fresh_factor, clock, secret):
    code = totp(secret, clock)
    assert fresh_factor.enable(secret, code)
    assert fresh_factor.verify(code) is False


def test_enable_never_replaces_an_active_factor(factor, recovery_codes, clock, secret):
    other = new_secret()
    assert factor.enable(other, totp(other, clock)) is None
    assert factor.verify(totp(other, clock)) is False
    assert factor.verify(totp(secret, clock)) is True
    assert factor.verify(recovery_codes[0]) is True


def test_same_code_twice_is_rejected(factor, clock, secret):
    code = totp(secret, clock)
    assert factor.verify(code) is True
    assert factor.verify(code) is False


def test_older_code_after_a_newer_one_is_rejected(factor, clock, secret):
    assert factor.verify(totp(secret, clock)) is True
    clock.now += timedelta(seconds=30)
    assert factor.verify(totp(secret, clock)) is True
    assert factor.verify(totp(secret, clock, ago=30)) is False


def test_one_step_drift_is_accepted(factor, clock, secret):
    clock.now += timedelta(seconds=120)
    assert factor.verify(totp(secret, clock, ago=90)) is False
    assert factor.verify(totp(secret, clock, ago=-90)) is False
    assert factor.verify(totp(secret, clock, ago=30)) is True
    assert factor.verify(totp(secret, clock, ago=-30)) is True


def test_code_may_contain_spaces(factor, clock, secret):
    code = totp(secret, clock)
    assert factor.verify(f" {code[:3]} {code[3:]} ") is True


@pytest.mark.parametrize("code", ["", " ", "12345", "1234567", "١٢٣٤٥٦", "²²²²²²", "ä" * 8, "-", "x" * 5000])
def test_nonsense_is_rejected(factor, code):
    assert factor.verify(code) is False


def test_recovery_code_works_once(factor, recovery_codes):
    first, second, third, *_ = recovery_codes
    assert factor.verify(first) is True
    assert factor.verify(first) is False
    assert factor.verify(second.lower()) is True
    assert factor.verify(third.replace("-", "").lower()) is True
    assert factor.verify(third) is False


def test_recovery_codes_are_not_stored_readable(factor, recovery_codes, connection):
    stored = " ".join(row["digest"] for row in connection.execute("SELECT digest FROM recovery_codes"))
    for code in recovery_codes:
        assert code not in stored
        assert code.replace("-", "") not in stored


def test_renewing_replaces_all_recovery_codes(factor, recovery_codes):
    renewed = factor.renew_recovery_codes()
    assert len(set(renewed)) == 10
    assert not set(renewed) & set(recovery_codes)
    assert not any(factor.verify(code) for code in recovery_codes)
    assert factor.verify(renewed[0]) is True


def test_disable_removes_everything(factor, recovery_codes, connection, clock, secret):
    factor.disable()
    assert factor.is_enabled() is False
    assert factor.verify(totp(secret, clock)) is False
    assert factor.verify(recovery_codes[0]) is False
    assert connection.execute("SELECT COUNT(*) FROM recovery_codes").fetchone()[0] == 0


def test_without_cipher_an_active_factor_still_blocks(factor, recovery_codes, connection, clock, secret):
    keyless = SecondFactor(connection, clock, None, SESSION_SECRET)
    assert keyless.is_enabled() is True
    assert keyless.verify(totp(secret, clock)) is False
    assert keyless.verify(recovery_codes[0]) is False


def test_damaged_secret_rejects_codes_but_not_recovery(factor, recovery_codes, connection, clock, secret):
    connection.execute("UPDATE second_factor SET secret = 'fsv1:AAAA'")
    assert factor.is_enabled() is True
    assert factor.verify(totp(secret, clock)) is False
    assert factor.verify(recovery_codes[0]) is True


@pytest.mark.parametrize("kind", ["totp", "recovery"])
def test_parallel_requests_use_a_code_only_once(tmp_path, clock, secret, kind):
    cipher = ContentCipher(os.urandom(32))
    connect(tmp_path / "parallel").close()

    def open_factor() -> tuple[sqlite3.Connection, SecondFactor]:
        own = open_connection(tmp_path / "parallel")
        return own, SecondFactor(own, clock, cipher, SESSION_SECRET)

    own, factor = open_factor()
    codes = factor.enable(secret, totp(secret, clock))
    own.close()
    clock.now += timedelta(seconds=60)
    code = totp(secret, clock) if kind == "totp" else codes[0]
    barrier = threading.Barrier(6)
    results: list[bool] = []

    def attempt() -> None:
        own, factor = open_factor()
        try:
            barrier.wait()
            results.append(factor.verify(code))
        finally:
            own.close()

    threads = [threading.Thread(target=attempt) for _ in range(6)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sorted(results) == [False] * 5 + [True]


# --- Anmeldung und Einstellungen ---


@pytest.fixture
def settings(settings):
    return replace(settings, data_key=os.urandom(32))


@pytest.fixture
def data_dir(settings) -> Path:
    return settings.data_dir


def new_client(app) -> TestClient:
    """Weiterer Browser an derselben App (der lifespan läuft schon über ``client``)."""
    return TestClient(app, base_url="https://testserver", follow_redirects=False)


def token_of(page) -> str:
    return re.search(r'"X-CSRF-Token":\s*"([^"]+)"', page.text).group(1)


def enter_password(client, password: str = PASSWORD, next_path: str = ""):
    token = token_of(client.get("/admin/login"))
    return client.post("/admin/login", data={"password": password, "csrf_token": token, "next": next_path})


def enter_code(client, code: str, next_path: str = ""):
    token = token_of(client.get("/admin/login/code"))
    return client.post("/admin/login/code", data={"code": code, "csrf_token": token, "next": next_path})


def post_settings(client, action: str, **data):
    token = token_of(client.get("/admin/settings"))
    return client.post(f"/admin/settings/second-factor/{action}", data={"csrf_token": token, **data})


def main_of(page) -> str:
    return page.text.split("<main", 1)[1]


def shown_secret(page) -> bytes:
    text = re.search(r'<code id="setup-secret">([A-Z2-7 ]+)</code>', page.text).group(1)
    return base64.b32decode(text.replace(" ", ""))


def session_of(client) -> dict:
    return json.loads(base64.b64decode(client.cookies[COOKIE].split(".")[0]))


def set_up(client, clock) -> tuple[bytes, list[str]]:
    """Meldet an und richtet den Faktor über die Oberfläche ein; danach ist der nächste Code frei."""
    assert enter_password(client).status_code == 303
    secret = shown_secret(client.get("/admin/settings"))
    page = post_settings(client, "enable", code=totp(secret, clock))
    assert page.status_code == 200
    codes = CODE_PATTERN.findall(main_of(page))
    assert len(codes) == 10
    clock.now += timedelta(seconds=60)
    return secret, codes


def logged_in(client) -> bool:
    return client.get("/admin/").status_code == 200


def test_login_needs_code_once_enabled(client, clock):
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    r = enter_password(browser)
    assert r.status_code == 303
    assert r.headers["location"] == "/admin/login/code?next=%2Fadmin%2F"
    assert browser.get("/admin/").status_code == 303
    page = browser.get(r.headers["location"])
    assert page.status_code == 200
    assert 'autocomplete="one-time-code"' in page.text
    assert 'inputmode="numeric"' not in page.text  # Wiederherstellungscodes enthalten Buchstaben
    assert page.headers["cache-control"] == "no-store"
    r = enter_code(browser, totp(secret, clock))
    assert (r.status_code, r.headers["location"]) == (303, "/admin/")
    assert browser.get("/admin/").status_code == 200


def test_nothing_is_reachable_between_password_and_code(client, clock):
    set_up(client, clock)
    browser = new_client(client.app)
    enter_password(browser)
    for path in (
        "/admin/",
        "/admin/settings",
        "/admin/usage",
        "/admin/export.csv",
        "/admin/export.json",
        "/admin/usage/export.csv",
    ):
        r = browser.get(path)
        assert r.status_code == 303, path
        assert r.headers["location"].startswith("/admin/login?next="), path
    token = token_of(browser.get("/admin/login/code"))
    for action in ("enable", "disable", "recovery-codes"):
        r = browser.post(f"/admin/settings/second-factor/{action}", data={"csrf_token": token})
        assert r.status_code == 303, action
        assert r.headers["location"].startswith("/admin/login?next="), action


def test_code_page_without_password_leads_to_login(client, clock):
    set_up(client, clock)
    browser = new_client(client.app)
    assert browser.get("/admin/login/code").headers["location"].startswith("/admin/login?next=")
    token = token_of(browser.get("/admin/login"))
    r = browser.post("/admin/login/code", data={"csrf_token": token, "code": "123456"})
    assert r.status_code == 303
    assert r.headers["location"].startswith("/admin/login?next=")


def test_code_step_needs_csrf_token(client, clock):
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    enter_password(browser)
    assert browser.post("/admin/login/code", data={"code": totp(secret, clock)}).status_code == 403
    assert not logged_in(browser)


def test_login_works_with_a_recovery_code_once(client, clock):
    _secret, codes = set_up(client, clock)
    first, second = new_client(client.app), new_client(client.app)
    enter_password(first)
    assert enter_code(first, codes[0].lower()).status_code == 303
    assert logged_in(first)
    enter_password(second)
    r = enter_code(second, codes[0])
    assert r.status_code == 200
    assert 'role="alert"' in r.text
    assert 'aria-invalid="true"' in r.text
    assert not logged_in(second)


def test_new_session_starts_after_the_code(client, clock):
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    before = token_of(browser.get("/admin/login"))
    enter_password(browser)
    pending = session_of(browser)
    assert "admin" not in pending
    between = token_of(browser.get("/admin/login/code"))
    enter_code(browser, totp(secret, clock))
    after = token_of(browser.get("/admin/"))
    assert len({before, between, after}) == 3
    assert "pending_at" not in session_of(browser)


@pytest.mark.parametrize("bad", ["https://evil.example.com", "//evil.example.com", "/admin/../x", "/other"])
def test_next_is_checked_in_both_steps(client, clock, bad):
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    assert enter_password(browser, next_path=bad).headers["location"] == "/admin/login/code?next=%2Fadmin%2F"
    assert "evil" not in main_of(browser.get("/admin/login/code", params={"next": bad}))
    assert enter_code(browser, totp(secret, clock), next_path=bad).headers["location"] == "/admin/"
    # Schon angemeldet: die Codeseite leitet weiter, aber ebenfalls nur innerhalb der Verwaltung
    assert browser.get("/admin/login/code", params={"next": bad}).headers["location"] == "/admin/"


def test_next_survives_both_steps(client, clock):
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    target = "/admin/feedback?status=new&kind=idea"
    location = enter_password(browser, next_path=target).headers["location"]
    page = browser.get(location)
    shown = html.unescape(re.search(r'name="next" value="([^"]*)"', page.text).group(1))
    assert shown == target
    assert enter_code(browser, totp(secret, clock), next_path=shown).headers["location"] == target


def test_pending_login_expires(client, clock):
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    enter_password(browser)
    token = token_of(browser.get("/admin/login/code"))
    clock.now += timedelta(minutes=6)
    r = browser.post("/admin/login/code", data={"code": totp(secret, clock), "csrf_token": token})
    assert r.status_code == 303
    assert r.headers["location"].startswith("/admin/login?next=")
    assert not logged_in(browser)


def test_pending_login_ends_with_the_sessions(client, clock):
    """Der Zwischenstand hängt an derselben Kennung wie eine Sitzung (Abmelden, Neustart, neues Passwort)."""
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    enter_password(browser)
    token = token_of(browser.get("/admin/login/code"))
    client.post("/admin/logout", data={"csrf_token": token_of(client.get("/admin/"))})
    r = browser.post("/admin/login/code", data={"code": totp(secret, clock), "csrf_token": token})
    assert r.headers["location"].startswith("/admin/login?next=")
    assert not logged_in(browser)


def test_five_wrong_codes_lock(client, clock):
    secret, codes = set_up(client, clock)
    for index in range(5):
        # Je Versuch ein anderer Absender: gezählt wird über alle zusammen
        browser = TestClient(
            client.app,
            base_url="https://testserver",
            follow_redirects=False,
            client=(f"192.0.2.{index}", 50000),
        )
        enter_password(browser)
        assert enter_code(browser, wrong_code(secret, clock)).status_code == 200
    browser = new_client(client.app)
    enter_password(browser)
    for code in (totp(secret, clock), codes[0]):
        r = enter_code(browser, code)
        assert r.status_code == 429
        assert "Zu viele Versuche. Versuch es in 10 Minuten erneut." in r.text
    assert not logged_in(browser)
    clock.now += timedelta(minutes=11)
    enter_password(browser)
    assert enter_code(browser, codes[0]).status_code == 303  # die Sperre hat ihn nicht verbraucht


def test_correct_codes_do_not_count_as_failures(client, clock):
    _secret, codes = set_up(client, clock)
    for code in codes[:7]:
        browser = new_client(client.app)
        enter_password(browser)
        assert enter_code(browser, code).status_code == 303


@pytest.mark.parametrize("action", ["enable", "disable", "recovery-codes"])
def test_lock_covers_the_settings_too(client, clock, action):
    if action == "enable":
        enter_password(client)
        secret = shown_secret(client.get("/admin/settings"))
    else:
        secret, _codes = set_up(client, clock)
    data = {"password": PASSWORD} if action == "disable" else {}
    for _ in range(5):
        assert post_settings(client, action, code=wrong_code(secret, clock), **data).status_code == 200
    assert post_settings(client, action, code=totp(secret, clock), **data).status_code == 429
    assert client.app.state.second_factor_limiter.blocked_for("*") is not None


def test_enabling_ends_other_sessions(client, clock):
    other = new_client(client.app)
    enter_password(other)
    assert logged_in(other)
    set_up(client, clock)
    assert not logged_in(other)
    assert logged_in(client)


def test_login_during_enabling_gives_no_session(client, clock, monkeypatch):
    """Passwortschritt liest „kein Faktor“, dann wird eingeschaltet: Die alte Kennung gilt nicht mehr."""
    original = SecondFactor.is_enabled

    def enabled_right_after(self):
        result = original(self)
        client.app.state.session_generation = "neue-kennung"
        return result

    monkeypatch.setattr(SecondFactor, "is_enabled", enabled_right_after)
    assert enter_password(client).status_code == 303
    assert not logged_in(client)


def test_login_code_during_renewal_gives_no_session(client, clock, monkeypatch):
    """Während der Codeprüfung enden alle Sitzungen: Die alte Kennung gilt nicht mehr."""
    secret, _codes = set_up(client, clock)
    browser = new_client(client.app)
    enter_password(browser)
    original = SecondFactor.verify

    def renewed_right_after(self, code):
        result = original(self, code)
        client.app.state.session_generation = "neue-kennung"
        return result

    monkeypatch.setattr(SecondFactor, "verify", renewed_right_after)
    assert enter_code(browser, totp(secret, clock)).status_code == 303
    assert not logged_in(browser)


def test_setup_secret_expires_after_30_minutes(client, clock):
    enter_password(client)
    page = client.get("/admin/settings")
    secret, token = shown_secret(page), token_of(page)
    clock.now += timedelta(minutes=30)
    assert shown_secret(client.get("/admin/settings")) == secret
    clock.now += timedelta(seconds=1)
    r = client.post(
        "/admin/settings/second-factor/enable", data={"csrf_token": token, "code": totp(secret, clock)}
    )
    assert r.status_code == 200
    assert "älter als 30 Minuten" in html.unescape(r.text) and 'aria-invalid="true"' in r.text
    fresh = shown_secret(r)
    assert fresh != secret
    assert "älter als" not in html.unescape(client.get("/admin/settings").text)
    # Der abgelehnte Versuch hat nichts eingeschaltet, der neue Schlüssel gilt
    assert shown_secret(client.get("/admin/settings")) == fresh
    assert len(CODE_PATTERN.findall(main_of(post_settings(client, "enable", code=totp(fresh, clock))))) == 10


def test_settings_page_renews_an_expired_setup_secret(client, clock):
    enter_password(client)
    secret = shown_secret(client.get("/admin/settings"))
    clock.now += timedelta(minutes=31)
    fresh = shown_secret(client.get("/admin/settings"))
    assert fresh != secret
    clock.now += timedelta(minutes=29)  # die Frist beginnt mit dem neuen Schlüssel
    assert shown_secret(client.get("/admin/settings")) == fresh


def test_secret_is_neither_in_cookie_nor_database(client, clock, data_dir):
    enter_password(client)
    secret = shown_secret(client.get("/admin/settings"))
    forms = [secret, base64.b32encode(secret), base64.b64encode(secret), secret.hex().encode()]

    def assert_hidden() -> None:
        cookie = client.cookies[COOKIE]
        places = [cookie.encode(), base64.b64decode(cookie.split(".")[0])]
        places += [path.read_bytes() for path in data_dir.glob(DATABASE_NAME + "*")]
        assert len(places) >= 3
        assert not any(form in place for form in forms for place in places)

    assert_hidden()
    assert post_settings(client, "enable", code=totp(secret, clock)).status_code == 200
    assert_hidden()
    assert "setup_secret" not in session_of(client)


def test_secrets_never_reach_the_log(client, clock, caplog):
    caplog.set_level(logging.DEBUG, logger="frontstage_service")
    secret, codes = set_up(client, clock)
    browser = new_client(client.app)
    enter_password(browser)
    code = wrong_code(secret, clock)
    page = enter_code(browser, code)
    assert code not in page.text
    enter_code(browser, codes[0])
    for value in (base64.b32encode(secret).decode(), code, *codes):
        assert value not in "\n".join(r.getMessage() for r in caplog.records if r.name != "httpx")


def test_setup_page_shows_qr_code_and_keeps_the_secret(client, clock):
    enter_password(client)
    page = client.get("/admin/settings")
    assert page.headers["cache-control"] == "no-store"
    source = html.unescape(re.search(r'<img class="qr" src="(data:image/svg\+xml[^"]+)"', page.text).group(1))
    assert "<svg" in unquote(source)
    assert 'aria-current="page">Einstellungen' in page.text
    # Die Navigation steht zweimal da (breit und schmal), markiert ist jeweils nur diese Seite
    assert re.findall(r'aria-current="page">([^<]+)', page.text) == ["Einstellungen"] * 2
    secret = shown_secret(page)
    r = post_settings(client, "enable", code=wrong_code(secret, clock))
    assert 'aria-invalid="true"' in r.text
    assert shown_secret(r) == secret == shown_secret(client.get("/admin/settings"))


def test_recovery_codes_appear_exactly_once(client, clock):
    enter_password(client)
    secret = shown_secret(client.get("/admin/settings"))
    page = post_settings(client, "enable", code=totp(secret, clock))
    assert page.headers["cache-control"] == "no-store"
    assert len(CODE_PATTERN.findall(main_of(page))) == 10
    again = client.get("/admin/settings")
    assert not CODE_PATTERN.findall(main_of(again))
    assert "setup-secret" not in again.text


def test_enabling_again_does_not_replace_the_secret(client, clock, settings):
    """Auch mit einer gültigen Sitzung, in der noch ein Einrichtungsschlüssel steckt."""
    secret, _codes = set_up(client, clock)
    other = new_secret()
    token = token_of(client.get("/admin/settings"))
    sealed = ContentCipher(settings.data_key).encrypt_text(
        base64.b32encode(other).decode(), routes_settings._SETUP_CONTEXT
    )
    session = {**session_of(client), "setup_secret": sealed}
    signer = itsdangerous.TimestampSigner(settings.session_secret)
    client.cookies.clear()
    client.cookies.set(COOKIE, signer.sign(base64.b64encode(json.dumps(session).encode())).decode())
    assert logged_in(client)
    r = client.post(
        "/admin/settings/second-factor/enable", data={"csrf_token": token, "code": totp(other, clock)}
    )
    assert (r.status_code, r.headers["location"]) == (303, "/admin/settings")
    browser = new_client(client.app)
    enter_password(browser)
    assert enter_code(browser, totp(secret, clock)).status_code == 303


def test_renewing_codes_needs_a_valid_code(client, clock):
    secret, codes = set_up(client, clock)
    r = post_settings(client, "recovery-codes", code=wrong_code(secret, clock))
    assert r.status_code == 200
    assert not CODE_PATTERN.findall(main_of(r))
    page = post_settings(client, "recovery-codes", code=codes[0])
    assert page.headers["cache-control"] == "no-store"
    renewed = CODE_PATTERN.findall(main_of(page))
    assert len(set(renewed)) == 10
    browser = new_client(client.app)
    enter_password(browser)
    assert enter_code(browser, codes[1]).status_code == 200
    assert enter_code(browser, renewed[0]).status_code == 303


def test_disabling_needs_password_and_code(client, clock):
    secret, codes = set_up(client, clock)
    other = new_client(client.app)
    enter_password(other)
    enter_code(other, codes[0])
    assert logged_in(other)
    r = post_settings(client, "disable", password="falsch", code=codes[1])
    assert "Passwort stimmt nicht." in r.text
    r = post_settings(client, "disable", password=PASSWORD, code=wrong_code(secret, clock))
    assert "Code stimmt nicht" in r.text
    assert enter_password(new_client(client.app)).headers["location"].startswith("/admin/login/code")
    # Der Code neben dem falschen Passwort wurde nicht verbraucht
    r = post_settings(client, "disable", password=PASSWORD, code=codes[1])
    assert (r.status_code, r.headers["location"]) == (303, "/admin/settings")
    assert logged_in(client)
    assert not logged_in(other)
    assert enter_password(new_client(client.app)).headers["location"] == "/admin/"


def test_wrong_passwords_in_settings_lock(client, clock):
    _secret, codes = set_up(client, clock)
    for _ in range(5):
        assert post_settings(client, "disable", password="falsch", code=codes[0]).status_code == 200
    assert post_settings(client, "disable", password=PASSWORD, code=codes[0]).status_code == 429


@pytest.mark.parametrize("action", ["enable", "disable", "recovery-codes"])
def test_settings_posts_need_csrf_and_session(client, clock, action):
    enter_password(client)
    path = f"/admin/settings/second-factor/{action}"
    assert client.post(path, data={"code": "123456"}).status_code == 403
    browser = new_client(client.app)
    token = token_of(browser.get("/admin/login"))
    r = browser.post(path, data={"code": "123456", "csrf_token": token})
    assert r.status_code == 303
    assert r.headers["location"].startswith("/admin/login?next=")


def test_settings_without_data_key_explains(settings, clock):
    with TestClient(
        create_app(replace(settings, data_key=None), clock=clock),
        base_url="https://testserver",
        follow_redirects=False,
    ) as client:
        enter_password(client)
        page = client.get("/admin/settings")
        assert page.status_code == 200
        assert "DATA_KEY" in page.text
        assert "<form" not in main_of(page)
        r = post_settings(client, "enable", code="123456")
        assert (r.status_code, r.headers["location"]) == (303, "/admin/settings")


def test_login_without_factor_is_unchanged(client):
    r = enter_password(client, next_path="/admin/usage")
    assert (r.status_code, r.headers["location"]) == (303, "/admin/usage")
    assert logged_in(client)
    assert client.get("/admin/login/code").headers["location"] == "/admin/"


# --- Zurücksetzen auf der Kommandozeile ---


def _stored_rows(data_dir: Path) -> int:
    connection = open_connection(data_dir)
    try:
        return sum(
            connection.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]  # noqa: S608
            for table in ("second_factor", "recovery_codes")
        )
    finally:
        connection.close()


def test_reset_command_disables(client, clock, data_dir, monkeypatch, capsys):
    set_up(client, clock)
    assert _stored_rows(data_dir) == 11
    for name in ("DATA_KEY", "APP_KEY", "SESSION_SECRET", "ADMIN_PASSWORD_HASH"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("DATA_DIR", str(data_dir))
    assert reset_second_factor.main() == 0
    assert capsys.readouterr().out.strip() == "Zweiter Faktor ausgeschaltet."
    assert _stored_rows(data_dir) == 0
    # Gilt sofort, auch im laufenden Dienst
    assert enter_password(new_client(client.app)).headers["location"] == "/admin/"


def test_reset_command_creates_no_database(tmp_path, monkeypatch, capsys):
    monkeypatch.setenv("DATA_DIR", str(tmp_path / "leer"))
    assert reset_second_factor.main() == 1
    assert "Keine Datenbank gefunden" in capsys.readouterr().err
    assert not (tmp_path / "leer").exists()


def test_reset_command_reports_an_unusable_database(tmp_path, monkeypatch, capsys):
    (tmp_path / DATABASE_NAME).write_bytes(b"keine Datenbank" * 100)
    monkeypatch.setenv("DATA_DIR", str(tmp_path))
    assert reset_second_factor.main() == 1
    output = capsys.readouterr()
    assert output.out == ""
    assert "nicht ausgeschaltet" in output.err


def test_stored_secret_is_bound_to_its_place(client, clock, settings):
    secret, _codes = set_up(client, clock)
    row = client.app.state.connection.execute("SELECT secret FROM second_factor").fetchone()
    plain = ContentCipher(settings.data_key).decrypt_text(row["secret"], SECOND_FACTOR_CONTEXT)
    assert base64.b32decode(plain) == secret
