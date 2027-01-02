"""Konten gegen Übernahme, Aussperren und gleichzeitige Änderungen (Befunde der Sicherheitsprüfung)."""

import html
import os
import re
import threading
import time
from dataclasses import replace
from datetime import timedelta

import pytest
from accounts import (
    CODE_PATTERN,
    PASSWORD,
    PASSWORD_HASH,
    add_owner,
    add_person,
    admins_of,
    enter_login,
    log_in,
    logged_in,
    new_browser,
    post,
    shown_secret,
    totp,
)

from frontstage_service.admin import routes_account, routes_auth, setup
from frontstage_service.admins.models import EmailTaken, LinkInvalid, Role, SessionEnded
from frontstage_service.admins.repository import token_digest
from frontstage_service.second_factor import SecondFactor, new_secret

ACCOUNTS = "/admin/settings/accounts"
FIRST = f"{ACCOUNTS}/first"
CODE = "/admin/login/code"
NEW = {"new_password": "ein-neues-langes-passwort", "repeat_password": "ein-neues-langes-passwort"}
WARNING = "Jemand kennt vermutlich dein Passwort"


@pytest.fixture
def settings(settings):
    return replace(settings, data_key=os.urandom(32))


@pytest.fixture(autouse=True)
def cheap_hash(monkeypatch):
    monkeypatch.setattr(setup, "hash_password", lambda _: PASSWORD_HASH)


@pytest.fixture
def admins(client):
    return admins_of(client.app)


@pytest.fixture
def owner(client, clock):
    return add_owner(client.app, clock)


@pytest.fixture
def boss(client, clock, owner):
    return log_in(client.app, clock, owner)


@pytest.fixture
def person(client, clock, owner):
    return add_person(client.app, clock, owner)


def text_of(page) -> str:
    return " ".join(html.unescape(page.text).split())


def key_of(admins, person) -> str:
    return admins.get(person.id).session_key


def fresh(person, clock) -> str:
    clock.now += timedelta(seconds=30)
    return totp(person.secret, clock)


def change_password(browser, person, clock):
    return post(
        browser,
        "/admin/account/password",
        form="/admin/",
        password=PASSWORD,
        code=fresh(person, clock),
        **NEW,
    )


def wrong_codes(browser, times: int) -> list[int]:
    return [post(browser, CODE, form=CODE, code="0").status_code for _ in range(times)]


# --- Offene Links (W1, K6) ---


@pytest.mark.parametrize("what", ["password", "phone", "reset"])
def test_new_access_ends_every_open_link_of_this_person(client, admins, clock, owner, what):
    """Wer den Zugang kurz hatte, soll sich keinen Link zurücklegen können."""
    second = add_person(client.app, clock, owner, Role.owner)
    third = add_person(client.app, clock, owner, email="drei@example.com")
    links = [
        admins.invite("boese@example.com", Role.owner, second.id),
        admins.create_reset(third.id, second.id),
        admins.create_reset(second.id, owner.id),
    ]
    other = admins.invite("andere@example.com", Role.staff, owner.id)
    secret = new_secret()
    if what == "password":
        admins.change_password(second.id, "hash", key_of(admins, second))
    elif what == "phone":
        admins.change_phone(second.id, secret, totp(secret, clock), key_of(admins, second))
    else:
        admins.accept(token_digest(links[2]), "", "hash", secret, totp(secret, clock))
    assert [admins.find_link(token_digest(link)) for link in links] == [None] * 3
    assert admins.find_link(token_digest(other))


def test_open_reset_is_shown_and_can_be_withdrawn(admins, owner, boss, person):
    page = f"{ACCOUNTS}/{person.id}"
    assert "Link zurückziehen" not in boss.get(page).text
    token = admins.create_reset(person.id, owner.id)
    for path in (page, ACCOUNTS):
        assert f'action="{page}/reset/withdraw"' in boss.get(path).text
        assert token not in boss.get(path).text
    r = post(boss, f"{page}/reset/withdraw", form=page)
    assert r.headers["location"] == f"{page}?saved=reset_withdrawn"
    assert "Der Link gilt nicht mehr" in boss.get(r.headers["location"]).text
    assert admins.find_link(token_digest(token)) is None
    assert "reset/withdraw" not in boss.get(ACCOUNTS).text
    assert "Link zum Zurücksetzen zurückgezogen: Erika Muster" in text_of(boss.get(ACCOUNTS))
    assert post(boss, f"{page}/reset/withdraw", form=page).status_code == 404


def test_own_unexpected_reset_can_be_withdrawn(client, clock, admins, owner, boss):
    """Ein anderer Inhaber (oder wer dessen Zugang hat) hat mir einen Link ausgestellt."""
    second = add_person(client.app, clock, owner, Role.owner)
    token = admins.create_reset(owner.id, second.id)
    page = f"{ACCOUNTS}/{owner.id}"
    assert "reset/withdraw" in boss.get(page).text
    assert post(boss, f"{page}/reset/withdraw", form=page).status_code == 303
    assert admins.find_link(token_digest(token)) is None and logged_in(boss)


# --- Falsche Codes (W2) ---


def test_stranger_with_the_password_locks_nobody_out(client, clock, owner, boss):
    evil = new_browser(client.app, "203.0.113.5")
    for _ in range(8):  # über eine Stunde
        enter_login(evil, owner.email)
        assert 429 in wrong_codes(evil, 6)
        # von einem anderen Anschluss anmelden
        home = new_browser(client.app, "198.51.100.1")
        enter_login(home, owner.email)
        assert post(home, CODE, form=CODE, code=fresh(owner, clock)).status_code == 303
        clock.now += timedelta(minutes=10)
    assert change_password(boss, owner, clock).status_code == 303
    assert logged_in(boss) and evil.get(CODE).status_code == 303


def test_sender_is_limited_to_ten_wrong_codes_an_hour(client, clock, owner):
    evil = new_browser(client.app, "203.0.113.5")
    checked = 0
    for _ in range(5):
        enter_login(evil, owner.email)
        checked += wrong_codes(evil, 6).count(200)
        clock.now += timedelta(minutes=10)
    assert checked == 10


def test_guessing_from_many_senders_is_capped_per_account(client, clock, owner, boss, person):
    checked = []
    for number in range(8):
        evil = new_browser(client.app, f"203.0.113.{number}")
        enter_login(evil, owner.email)
        checked += wrong_codes(evil, 5)
    assert checked.count(200) == 30 and checked[30:] == [429] * 10
    # Die laufende Sitzung zählt für sich, andere Konten auch
    assert change_password(boss, owner, clock).status_code == 303
    assert logged_in(log_in(client.app, clock, person))


def test_session_has_its_own_limit_for_codes(client, clock, owner, boss):
    path = "/admin/account/recovery-codes"
    answers = [post(boss, path, form="/admin/", code="0").status_code for _ in range(6)]
    assert answers == [422] * 5 + [429]
    assert logged_in(log_in(client.app, clock, owner))


def test_wrong_codes_after_the_right_password_are_shown(client, clock, admins, owner, boss):
    evil = new_browser(client.app, "203.0.113.5")
    enter_login(evil, owner.email)
    wrong_codes(evil, 2)
    assert WARNING not in boss.get("/admin/").text
    wrong_codes(evil, 1)
    for path in ("/admin/", "/admin/account"):
        page = text_of(boss.get(path))
        assert WARNING in page and "3-mal" in page and 'href="/admin/account/password"' in page
    # Auch nach der nächsten Anmeldung, sonst sähe ihn nur, wer gerade angemeldet war
    later = log_in(client.app, clock, owner)
    assert WARNING in later.get("/admin/").text
    change_password(later, owner, clock)
    assert WARNING not in later.get("/admin/").text and admins.get(owner.id).failed_codes == 0


def test_own_typing_errors_can_be_dismissed(client, clock, admins, owner):
    browser = new_browser(client.app)
    enter_login(browser, owner.email)
    wrong_codes(browser, 2)
    post(browser, CODE, form=CODE, code=fresh(owner, clock))
    assert admins.get(owner.id).failed_codes == 0  # unter drei: mit der Anmeldung erledigt
    again = new_browser(client.app, "198.51.100.1")
    enter_login(again, owner.email)
    wrong_codes(again, 3)
    r = post(browser, "/admin/account/wrong-codes-seen", form="/admin/")
    assert r.status_code == 303 and WARNING not in browser.get("/admin/").text


# --- Beschädigter Inhaber (W3) ---


@pytest.fixture
def damaged(client, clock, admins, owner):
    """Name und Adresse des einzigen Inhabers sind nicht lesbar; er öffnet einen Link vom Server."""
    client.app.state.connection.execute("UPDATE admins SET content = 'fsv1:AAAA'")
    browser = new_browser(client.app)
    browser.get(f"/admin/invite/{admins.create_reset(owner.id, None)}")
    return browser


def test_damaged_owner_gets_a_new_name_and_address(client, clock, admins, owner, damaged):
    page = damaged.get("/admin/invite").text
    assert "nicht mehr lesbar" in page and 'name="login_email"' in page and 'name="name"' in page
    page = post(damaged, "/admin/invite", form="/admin/invite", **NEW)
    assert page.status_code == 422 and page.text.count("Bitte ausfüllen.") >= 2
    data = {"name": "Max Mustermann", "login_email": "neu@example.com"}
    assert post(damaged, "/admin/invite", form="/admin/invite", **data, **NEW).status_code == 303
    secret = shown_secret(damaged.get("/admin/invite/code"))
    page = post(damaged, "/admin/invite/code", form="/admin/invite/code", code=totp(secret, clock))
    assert page.status_code == 200 and len(CODE_PATTERN.findall(page.text)) == 10
    found = admins.find_by_email("neu@example.com")
    assert (found.id, found.name, found.is_owner) == (owner.id, "Max Mustermann", True)
    assert logged_in(log_in(client.app, clock, replace(owner, email="neu@example.com", secret=secret)))


def test_damaged_owner_cannot_take_a_used_address(client, clock, admins, owner):
    person = add_person(client.app, clock, owner)
    admins.invite("offen@example.com", Role.staff, owner.id)
    client.app.state.connection.execute(
        "UPDATE admins SET content = 'fsv1:AAAA' WHERE id = ?", (str(owner.id),)
    )
    token = admins.create_reset(owner.id, None)
    browser = new_browser(client.app)
    browser.get(f"/admin/invite/{token}")
    for email in (person.email.upper(), "offen@example.com"):
        data = {"name": "Max", "login_email": email}
        page = post(browser, "/admin/invite", form="/admin/invite", **data, **NEW)
        assert page.status_code == 422 and "schon ein Konto" in page.text
    secret = new_secret()
    with pytest.raises(EmailTaken):
        admins.accept(token_digest(token), "Max", "hash", secret, totp(secret, clock), email=person.email)
    with pytest.raises(LinkInvalid):  # ohne Adresse käme niemand mehr hinein
        admins.accept(token_digest(token), "Max", "hash", secret, totp(secret, clock))
    assert admins.find_link(token_digest(token))


def test_readable_account_keeps_its_name_and_address(client, clock, admins, owner, person):
    browser = new_browser(client.app)
    browser.get(f"/admin/invite/{admins.create_reset(person.id, owner.id)}")
    data = {"name": "Anders", "login_email": "anders@example.com"}
    assert post(browser, "/admin/invite", form="/admin/invite", **data, **NEW).status_code == 303
    secret = shown_secret(browser.get("/admin/invite/code"))
    post(browser, "/admin/invite/code", form="/admin/invite/code", code=totp(secret, clock))
    assert admins.find_by_email(person.email).name == "Erika Muster"


# --- Belegte Plätze (K1) ---


@pytest.fixture
def busy(client, monkeypatch):
    """Beide Plätze sind belegt; gibt sie wieder frei."""
    monkeypatch.setattr(routes_auth, "SLOT_WAIT_SECONDS", 0.05)
    slots = client.app.state.login_slots
    for _ in range(2):
        assert slots.acquire(blocking=False)
    state = {"held": 2}

    def free() -> None:
        while state["held"]:
            state["held"] -= 1
            slots.release()

    yield free
    free()


def test_busy_attempts_do_not_count(client, owner, busy):
    browser = new_browser(client.app, "198.51.100.2")
    for _ in range(7):
        page = enter_login(browser, owner.email)
        assert page.status_code == 429 and "gleichzeitig" in page.text
    busy()
    assert enter_login(browser, owner.email).status_code == 303


def test_short_wait_for_a_free_slot(client, owner, busy, monkeypatch):
    monkeypatch.setattr(routes_auth, "SLOT_WAIT_SECONDS", 2)
    timer = threading.Timer(0.2, busy)
    timer.start()
    assert enter_login(client, owner.email).status_code == 303
    timer.join()


def test_only_a_few_wait(client, owner, busy, monkeypatch):
    """Sonst stünde bald jeder Faden des Dienstes vor Argon2."""
    monkeypatch.setattr(routes_auth, "SLOT_WAIT_SECONDS", 2)
    waiting = client.app.state.login_waiting
    taken = 0
    while waiting.acquire(blocking=False):
        taken += 1
    assert taken == 8
    started = time.monotonic()
    assert enter_login(client, owner.email).status_code == 429
    assert time.monotonic() - started < 1
    for _ in range(taken):
        waiting.release()


def test_new_password_waits_too(client, admins, owner, busy):
    browser = new_browser(client.app)
    browser.get(f"/admin/invite/{admins.invite('erika@example.com', Role.staff, owner.id)}")
    page = post(browser, "/admin/invite", form="/admin/invite", name="Erika", **NEW)
    assert page.status_code == 429 and "gleichzeitig" in page.text
    busy()
    assert post(browser, "/admin/invite", form="/admin/invite", name="Erika", **NEW).status_code == 303


# --- Gleichzeitige Änderungen am eigenen Konto (K2, K3) ---


def during(monkeypatch, action) -> None:
    real = routes_account.hashed_password

    def hashed(request, password):
        action()
        return real(request, password)

    monkeypatch.setattr(routes_account, "hashed_password", hashed)


def test_old_session_cannot_overwrite_a_finished_reset(client, clock, admins, owner, person, monkeypatch):
    thief = log_in(client.app, clock, person)
    token, secret = admins.create_reset(person.id, owner.id), new_secret()
    during(
        monkeypatch,
        lambda: admins.accept(token_digest(token), "", "hash-neu", secret, totp(secret, clock)),
    )
    r = change_password(thief, person, clock)
    assert (r.status_code, r.headers["location"]) == (303, "/admin/login?lost=1")
    assert admins.get(person.id).password_hash == "hash-neu" and not logged_in(thief)


@pytest.mark.parametrize("what", ["delete", "block"])
def test_account_gone_during_the_own_change(client, clock, admins, owner, person, monkeypatch, what):
    browser = log_in(client.app, clock, person)
    during(monkeypatch, lambda: getattr(admins, what)(person.id, owner.id))
    r = change_password(browser, person, clock)
    assert (r.status_code, r.headers["location"]) == (303, "/admin/login?lost=1")


def test_phone_and_codes_need_the_same_session(admins, clock, owner, person):
    old = key_of(admins, person)
    admins.end_sessions(person.id)
    before, secret = admins.get(person.id), new_secret()
    for change in (
        lambda: admins.change_password(person.id, "x", old),
        lambda: admins.change_phone(person.id, secret, totp(secret, clock), old),
        lambda: admins.renew_recovery_codes(person.id, old),
    ):
        with pytest.raises(SessionEnded):
            change()
    assert admins.get(person.id) == before and admins.verify_code(person.id, person.codes[0])


def test_account_gone_while_codes_are_renewed(client, clock, admins, owner, person, monkeypatch):
    browser = log_in(client.app, clock, person)
    real = type(admins).verify_code

    def deleted_right_after(self, admin_id, code):
        result = real(self, admin_id, code)
        self.delete(admin_id, owner.id)
        return result

    monkeypatch.setattr(type(admins), "verify_code", deleted_right_after)
    r = post(browser, "/admin/account/recovery-codes", form="/admin/", code=fresh(person, clock))
    assert (r.status_code, r.headers["location"]) == (303, "/admin/login?lost=1")


# --- Rolle fehlt (K5) ---


@pytest.mark.parametrize("data", [{}, {"role": ""}, {"role": "chef"}])
def test_role_must_be_named(client, clock, admins, owner, boss, data):
    second = add_person(client.app, clock, owner, Role.owner)
    page = post(boss, f"{ACCOUNTS}/{second.id}/role", form="/admin/", password=PASSWORD, **data)
    assert page.status_code == 400 and "Geändert wurde nichts" in page.text
    assert admins.get(second.id).is_owner


# --- Ein Schritt statt zwei beim Einrichten ---


@pytest.fixture
def shared(client, settings):
    """Angemeldet mit dem gemeinsamen Passwort, noch ohne Konto."""
    client.app.state.settings = replace(settings, admin_password_hash=PASSWORD_HASH)
    post(client, "/admin/login", password=PASSWORD)
    return client


def test_every_way_to_the_factor_leads_to_the_account(shared):
    for path in ("/admin/", "/admin/schools", "/admin/settings"):
        page = shared.get(path).text
        assert FIRST in page and "Zweiten Faktor einrichten" not in page, path
    page = text_of(shared.get("/admin/settings"))
    assert page.index('id="h-accounts"') < page.index('id="h-factor"')
    assert page.count("Der zweite Faktor wird dabei gleich eingerichtet") == 1
    assert "brauchst du diesen Abschnitt nicht" in page


def test_switch_says_what_happens_to_the_old_entry(shared, clock):
    assert "alten Eintrag" not in shared.get(FIRST).text
    state, secret = shared.app.state, new_secret()
    factor = SecondFactor(state.connection, clock, state.cipher, state.settings.session_secret)
    recovery = factor.enable(secret, totp(secret, clock))
    assert "Den alten Eintrag „Verwaltung“" in text_of(shared.get(FIRST))
    data = {"name": "Max", "login_email": "max@example.com", "password": PASSWORD, "code": recovery[0]}
    assert post(shared, FIRST, form=FIRST, **data, **NEW).status_code == 303
    new = shown_secret(shared.get(f"{FIRST}/code"))
    page = post(shared, f"{FIRST}/code", form=f"{FIRST}/code", code=totp(new, clock))
    assert re.search("alten Eintrag „Verwaltung“ .*lösch", text_of(page))
