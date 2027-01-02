"""Umstieg vom gemeinsamen Passwort auf Konten und Anmelden mit einem Konto (FR-18.10)."""

import html
import logging
import os
import threading
from dataclasses import replace
from datetime import timedelta

import pytest
from accounts import (
    CODE_PATTERN,
    PASSWORD,
    add_owner,
    add_person,
    admins_of,
    enter_login,
    log_in,
    logged_in,
    new_browser,
    post,
    shown_secret,
    token_of,
    totp,
)
from argon2 import PasswordHasher
from fastapi.testclient import TestClient

from frontstage_service.admin import routes_auth
from frontstage_service.admin.auth import DUMMY_PASSWORD_HASH
from frontstage_service.admins.models import Role
from frontstage_service.admins.repository import AdminRepository
from frontstage_service.main import create_app
from frontstage_service.second_factor import SecondFactor, new_secret

OLD_PASSWORD = "altes-gemeinsames-passwort"
OLD_HASH = PasswordHasher(time_cost=1, memory_cost=8, parallelism=1).hash(OLD_PASSWORD)
FIRST = "/admin/settings/accounts/first"
WRONG_LOGIN = "E-Mail-Adresse oder Passwort stimmt nicht."


@pytest.fixture
def settings(settings):
    return replace(settings, data_key=os.urandom(32), admin_password_hash=OLD_HASH)


def old_login(browser):
    return post(browser, "/admin/login", password=OLD_PASSWORD)


def send_first(browser, **changes):
    data = {
        "name": "Max Mustermann",
        "login_email": "max@example.com",
        "new_password": PASSWORD,
        "repeat_password": PASSWORD,
        "password": OLD_PASSWORD,
    }
    return post(browser, FIRST, form=FIRST, **(data | changes))


# --- Umstieg ---


def test_switch_from_the_shared_password(client, clock, caplog):
    other = new_browser(client.app)
    old_login(other)
    old_login(client)
    assert FIRST in client.get("/admin/").text
    assert FIRST in client.get("/admin/settings").text
    with caplog.at_level(logging.DEBUG):
        r = send_first(client)
        assert (r.status_code, r.headers["location"]) == (303, f"{FIRST}/code")
        page = client.get(f"{FIRST}/code")
        secret = shown_secret(page)
        assert shown_secret(client.get(f"{FIRST}/code")) == secret  # Neuladen ändert nichts
        assert not admins_of(client.app).exists()
        page = post(client, f"{FIRST}/code", form=f"{FIRST}/code", code=totp(secret, clock))
    assert page.status_code == 200 and page.headers["cache-control"] == "no-store"
    codes = CODE_PATTERN.findall(page.text)
    assert len(codes) == 10
    assert logged_in(client) and not logged_in(other)
    for private in ("Mustermann", "max@", PASSWORD, *codes):
        assert private not in caplog.text

    # Das alte Passwort gilt nirgends mehr
    browser = new_browser(client.app)
    page = old_login(browser)
    assert page.status_code == 200 and WRONG_LOGIN in page.text
    assert not logged_in(browser)
    assert 'name="email"' in browser.get("/admin/login").text
    page = client.get("/admin/settings").text
    assert "Zweiter Faktor" not in page and FIRST not in page
    for action in ("enable", "disable", "recovery-codes"):
        r = post(client, f"/admin/settings/second-factor/{action}", form="/admin/", password=OLD_PASSWORD)
        assert (r.status_code, r.headers["location"]) == (303, "/admin/settings")
    assert admins_of(client.app).exists()
    for path in (FIRST, f"{FIRST}/code"):
        assert client.get(path).headers["location"] == "/admin/settings/accounts"


def test_switch_needs_the_old_code_when_there_is_one(client, clock):
    state = client.app.state
    secret = new_secret()
    factor = SecondFactor(state.connection, clock, state.cipher, state.settings.session_secret)
    recovery = factor.enable(secret, totp(secret, clock))
    old_login(client)
    post(client, "/admin/login/code", form="/admin/login/code", code=recovery[0])
    page = send_first(client, code="000")
    assert page.status_code == 422 and "Code stimmt nicht" in page.text
    assert send_first(client, code=recovery[1]).status_code == 303
    new = shown_secret(client.get(f"{FIRST}/code"))
    assert post(client, f"{FIRST}/code", form=f"{FIRST}/code", code=totp(new, clock)).status_code == 200
    assert state.connection.execute("SELECT COUNT(*) FROM second_factor").fetchone()[0] == 0


@pytest.mark.parametrize(
    ("changes", "message"),
    [
        ({"password": "falsch"}, "Passwort stimmt nicht."),
        ({"name": ""}, "Bitte ausfüllen."),
        ({"login_email": "max"}, "genau eine Adresse"),
        ({"new_password": "kurz", "repeat_password": "kurz"}, "mindestens 12 Zeichen"),
        ({"new_password": "x" * 129, "repeat_password": "x" * 129}, "höchstens 128 Zeichen"),
        ({"new_password": "MAX@example.com", "repeat_password": "MAX@example.com"}, "nicht deinen Namen"),
        ({"new_password": "max mustermann", "repeat_password": "max mustermann"}, "nicht deinen Namen"),
        ({"repeat_password": "etwas-ganz-anderes"}, "verschieden"),
    ],
)
def test_switch_explains_what_is_wrong(client, changes, message):
    old_login(client)
    page = send_first(client, **changes)
    assert page.status_code == 422
    assert message in html.unescape(page.text) and 'aria-invalid="true"' in page.text
    assert PASSWORD not in page.text and OLD_PASSWORD not in page.text
    assert client.get(f"{FIRST}/code").headers["location"] == f"{FIRST}?expired=1"


def test_wrong_code_keeps_the_qr_code(client, clock):
    old_login(client)
    send_first(client)
    secret = shown_secret(client.get(f"{FIRST}/code"))
    page = post(client, f"{FIRST}/code", form=f"{FIRST}/code", code="12")
    assert page.status_code == 422 and shown_secret(page) == secret
    clock.now += timedelta(minutes=31)
    assert client.get(f"{FIRST}/code").headers["location"] == f"{FIRST}?expired=1"
    assert "zu lange gedauert" in client.get(f"{FIRST}?expired=1").text


def test_switch_without_data_key_explains_and_changes_nothing(settings, clock):
    app = create_app(replace(settings, data_key=None), clock=clock)
    with TestClient(app, base_url="https://testserver", follow_redirects=False) as client:
        old_login(client)
        page = client.get(FIRST)
        assert page.status_code == 200 and "DATA_KEY" in page.text and "<form class" not in page.text
        r = client.post(FIRST, data={"csrf_token": token_of(page), "name": "Max", "password": OLD_PASSWORD})
        assert (r.status_code, r.headers["location"]) == (303, FIRST)
        assert client.get(f"{FIRST}/code").status_code == 303
        assert "DATA_KEY" in client.get("/admin/settings").text
        assert logged_in(client)


# --- Anmelden ---


@pytest.fixture
def owner(client, clock):
    return add_owner(client.app, clock)


@pytest.fixture
def staff(client, clock, owner):
    return add_person(client.app, clock, owner)


def test_login_always_asks_for_the_code(client, clock, owner):
    clock.now += timedelta(seconds=30)
    r = enter_login(client, " MAX@example.COM ")
    assert r.headers["location"].startswith("/admin/login/code")
    assert not logged_in(client)
    code = totp(owner.secret, clock)
    r = post(client, "/admin/login/code", form="/admin/login/code", code=code)
    assert (r.status_code, r.headers["location"]) == (303, "/admin/")
    assert logged_in(client)
    assert admins_of(client.app).get(owner.id).last_login_at == clock()
    # derselbe Code noch einmal
    browser = new_browser(client.app)
    enter_login(browser, owner.email)
    assert post(browser, "/admin/login/code", form="/admin/login/code", code=code).status_code == 200
    assert not logged_in(browser)


def test_one_message_and_one_check_for_everything(client, clock, owner, staff, monkeypatch):
    admins_of(client.app).block(staff.id, owner.id)
    checked = []
    verify = routes_auth.verify_password
    monkeypatch.setattr(
        routes_auth, "verify_password", lambda hashed, given: checked.append(hashed) or verify(hashed, given)
    )
    for email, password in (
        (owner.email, "falsch"),
        ("niemand@example.com", PASSWORD),
        (staff.email, PASSWORD),
        ("", OLD_PASSWORD),
    ):
        page = enter_login(client, email, password)
        assert page.status_code == 200 and WRONG_LOGIN in page.text
    assert checked[1:] == [DUMMY_PASSWORD_HASH] * 3


def test_dummy_hash_costs_as_much_as_a_real_one():
    assert not PasswordHasher().check_needs_rehash(DUMMY_PASSWORD_HASH)


def test_wrong_codes_lock_only_this_account(client, clock, owner, staff):
    enter_login(client, staff.email)
    for _ in range(5):
        assert post(client, "/admin/login/code", form="/admin/login/code", code="0").status_code == 200
    page = post(client, "/admin/login/code", form="/admin/login/code", code=staff.codes[0])
    assert page.status_code == 429
    assert logged_in(log_in(client.app, clock, owner))


def test_block_between_password_and_code(client, clock, owner, staff):
    enter_login(client, staff.email)
    admins_of(client.app).block(staff.id, owner.id)
    r = client.get("/admin/login/code")
    assert r.headers["location"].startswith("/admin/login?next=")


def test_block_while_the_code_is_checked(client, clock, owner, staff, monkeypatch):
    enter_login(client, staff.email)
    original = AdminRepository.verify_code

    def blocked_right_after(self, admin_id, code):
        result = original(self, admin_id, code)
        self.block(staff.id, owner.id)
        return result

    monkeypatch.setattr(AdminRepository, "verify_code", blocked_right_after)
    post(client, "/admin/login/code", form="/admin/login/code", code=staff.codes[0])
    assert not logged_in(client)


@pytest.mark.parametrize("change", ["block", "set_role", "delete", "change_password"])
def test_session_ends_at_once_and_only_for_this_person(client, clock, owner, staff, change):
    admins = admins_of(client.app)
    working, boss = log_in(client.app, clock, staff), log_in(client.app, clock, owner)
    assert logged_in(working)
    {
        "block": lambda: admins.block(staff.id, owner.id),
        "set_role": lambda: admins.set_role(staff.id, Role.owner, owner.id),
        "delete": lambda: admins.delete(staff.id, owner.id),
        "change_password": lambda: admins.change_password(staff.id, "x", admins.get(staff.id).session_key),
    }[change]()
    r = working.get("/admin/schools")
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    assert logged_in(boss)


def test_logout_ends_all_sessions_of_this_person(client, clock, owner, staff):
    first, second = log_in(client.app, clock, staff), log_in(client.app, clock, staff)
    boss = log_in(client.app, clock, owner)
    assert post(first, "/admin/logout", form="/admin/").status_code == 303
    assert not logged_in(first) and not logged_in(second) and logged_in(boss)


def test_session_survives_a_restart(client, clock, settings, owner):
    browser = log_in(client.app, clock, owner)
    again = new_browser(create_app(settings, clock=clock))
    again.cookies.update(browser.cookies)
    assert logged_in(again)
    clock.now += timedelta(hours=8, seconds=1)
    assert not logged_in(again)
    again.app.state.connection.close()


def test_old_session_ends_when_someone_else_switches(client, clock):
    old_login(client)
    assert logged_in(client)
    add_owner(client.app, clock)
    assert not logged_in(client)


def test_same_code_in_two_browsers_at_once(client, clock, owner):
    clock.now += timedelta(seconds=30)
    code, results = totp(owner.secret, clock), []
    browsers = [new_browser(client.app) for _ in range(2)]
    tokens = []
    for browser in browsers:
        enter_login(browser, owner.email)
        tokens.append(token_of(browser.get("/admin/login/code")))
    barrier = threading.Barrier(2)

    def send(browser, token) -> None:
        barrier.wait()
        r = browser.post("/admin/login/code", data={"csrf_token": token, "code": code})
        results.append(r.status_code)

    threads = [threading.Thread(target=send, args=pair) for pair in zip(browsers, tokens, strict=True)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sorted(results) == [200, 303]
