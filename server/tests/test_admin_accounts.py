"""Konten verwalten, Link annehmen, Mein Konto (FR-18.10)."""

import html
import logging
import os
import re
import threading
from dataclasses import replace
from datetime import timedelta
from pathlib import Path
from uuid import uuid4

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

from frontstage_service.access_log import HideInviteTokens
from frontstage_service.admin import setup
from frontstage_service.admins.models import LINK_LIFETIME, Role
from frontstage_service.admins.repository import token_digest

ACCOUNTS = "/admin/settings/accounts"
LINK = re.compile(r"https://testserver(/admin/invite/([A-Za-z0-9_-]{43}))<")
NEW_PASSWORD = "ein-neues-langes-passwort"
INVALID = "Dieser Link gilt nicht"


@pytest.fixture
def settings(settings):
    return replace(settings, data_key=os.urandom(32))


@pytest.fixture(autouse=True)
def cheap_hash(monkeypatch):
    """Argon2 in voller Stärke bremste nur; gespeichert wird immer der Hash von ``PASSWORD``."""
    monkeypatch.setattr(setup, "hash_password", lambda _: PASSWORD_HASH)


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


def send_invite(boss, email="erika@example.com", role="staff", password=PASSWORD):
    return post(
        boss, f"{ACCOUNTS}/invite", form=f"{ACCOUNTS}/invite", login_email=email, role=role, password=password
    )


def change(boss, person, what, **data):
    return post(boss, f"{ACCOUNTS}/{person.id}/{what}", form=ACCOUNTS, **data)


def fill_in(browser, **changes):
    data = {"name": "Erika Muster", "new_password": PASSWORD, "repeat_password": PASSWORD}
    return post(browser, "/admin/invite", form="/admin/invite", **(data | changes))


def finish(browser, clock):
    secret = shown_secret(browser.get("/admin/invite/code"))
    return post(browser, "/admin/invite/code", form="/admin/invite/code", code=totp(secret, clock)), secret


# --- Einladen und annehmen ---


def test_invitation_from_link_to_login(client, clock, boss, caplog):
    with caplog.at_level(logging.DEBUG):
        page = send_invite(boss)
        assert page.status_code == 200 and page.headers["cache-control"] == "no-store"
        path, token = LINK.search(page.text).groups()
        listing = boss.get(ACCOUNTS)
        assert "erika@example.com" in listing.text and token not in listing.text

        browser = new_browser(client.app)
        for _ in range(2):  # Öffnen verbraucht nichts
            r = browser.get(path)
            assert (r.status_code, r.headers["location"]) == (303, "/admin/invite")
            assert r.headers["referrer-policy"] == "no-referrer"
        page = browser.get("/admin/invite")
        assert "erika@example.com" in page.text and "Mitarbeit" in page.text and token not in page.text
        assert not logged_in(browser)
        r = fill_in(browser)
        assert (r.status_code, r.headers["location"]) == (303, "/admin/invite/code")
        assert len(admins_of(client.app).list_all()) == 1  # erst der Code legt das Konto an
        wrong = post(browser, "/admin/invite/code", form="/admin/invite/code", code="12")
        assert wrong.status_code == 422 and "Code stimmt nicht" in wrong.text
        page, _ = finish(browser, clock)
    assert page.status_code == 200
    codes = CODE_PATTERN.findall(page.text)
    assert len(codes) == 10 and logged_in(browser)
    # Ohne den Testbrowser: Der schreibt als Absender jede Adresse mit
    logged = "\n".join(r.getMessage() for r in caplog.records if not r.name.startswith("httpx"))
    for private in (token, token_digest(token), "erika", "Muster", PASSWORD, *codes):
        assert private not in logged
    dump = "\n".join(client.app.state.connection.iterdump())
    assert token not in dump and "erika" not in dump
    assert INVALID in new_browser(client.app).get(path, follow_redirects=True).text
    log = text_of(boss.get(ACCOUNTS))
    assert "Einladung erstellt" in log and "Einladung angenommen: Erika Muster" in log


@pytest.mark.parametrize("email", ["erika@example.com", " ERIKA@Example.com "])
def test_address_is_unique_in_any_spelling(boss, person, email):
    page = send_invite(boss, email)
    assert page.status_code == 422 and "schon ein Konto oder eine offene Einladung" in page.text


def test_open_invitation_also_blocks_the_address(boss):
    send_invite(boss)
    assert send_invite(boss, "Erika@example.com").status_code == 422


@pytest.mark.parametrize(
    ("data", "message"),
    [
        ({"email": "erika"}, "genau eine Adresse"),
        ({"role": "chef"}, "Bitte eine Rolle wählen"),
        ({"password": "falsch"}, "Passwort stimmt nicht."),
    ],
)
def test_invite_explains_what_is_wrong(client, boss, data, message):
    page = send_invite(boss, **data)
    assert page.status_code == 422 and message in html.unescape(page.text)
    assert not admins_of(client.app).invitations()


def test_every_dead_link_looks_the_same(client, clock, owner, boss, person):
    admins = admins_of(client.app)
    withdrawn = admins.invite("a@example.com", Role.staff, owner.id)
    link = admins.invitations()[0]
    page = post(boss, f"{ACCOUNTS}/invitations/{link.id}/withdraw", form=ACCOUNTS)
    assert page.headers["location"] == f"{ACCOUNTS}?saved=withdrawn"
    assert post(boss, f"{ACCOUNTS}/invitations/{link.id}/withdraw", form=ACCOUNTS).status_code == 404
    blocked = admins.create_reset(person.id, owner.id)
    change(boss, person, "block")
    expired = admins.invite("b@example.com", Role.staff, owner.id)
    clock.now += LINK_LIFETIME
    pages = set()
    for token in (withdrawn, blocked, expired, "unbekannt"):
        browser = new_browser(client.app)
        page = browser.get(f"/admin/invite/{token}", follow_redirects=True)
        assert page.status_code == 404 and INVALID in page.text
        pages.add(re.sub(r'"X-CSRF-Token": "[^"]+"', "", page.text))
        assert browser.get("/admin/invite/code").status_code == 404
    assert len(pages) == 1
    client.app.state.run_purge()
    assert client.app.state.connection.execute("SELECT COUNT(*) FROM admin_links").fetchone()[0] == 0


def test_link_dies_between_the_steps(client, clock, owner, boss):
    token = admins_of(client.app).invite("erika@example.com", Role.staff, owner.id)
    browser = new_browser(client.app)
    browser.get(f"/admin/invite/{token}")
    fill_in(browser)
    page = browser.get("/admin/invite/code")
    secret = shown_secret(page)
    admins_of(client.app).withdraw_invitation(admins_of(client.app).invitations()[0].id, owner.id)
    page = browser.post(
        "/admin/invite/code",
        data={
            "csrf_token": re.search(r'name="csrf_token" value="([^"]+)"', page.text).group(1),
            "code": totp(secret, clock),
        },
    )
    assert page.status_code == 404 and INVALID in page.text
    assert len(admins_of(client.app).list_all()) == 1


def test_link_used_twice_at_once_makes_one_account(client, clock, owner):
    token = admins_of(client.app).invite("erika@example.com", Role.staff, owner.id)
    ready = []
    for _ in range(2):
        browser = new_browser(client.app)
        browser.get(f"/admin/invite/{token}")
        fill_in(browser)
        page = browser.get("/admin/invite/code")
        csrf = re.search(r'name="csrf_token" value="([^"]+)"', page.text).group(1)
        ready.append((browser, {"csrf_token": csrf, "code": totp(shown_secret(page), clock)}))
    barrier, results = threading.Barrier(2), []

    def send(browser, data):
        barrier.wait()
        results.append(browser.post("/admin/invite/code", data=data).status_code)

    threads = [threading.Thread(target=send, args=pair) for pair in ready]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sorted(results) == [200, 404]
    assert len(admins_of(client.app).list_all()) == 2


def test_password_rules_when_accepting(client, clock, owner):
    browser = new_browser(client.app)
    browser.get(f"/admin/invite/{admins_of(client.app).invite('erika@example.com', Role.staff, owner.id)}")
    for data, message in (
        ({"name": ""}, "Bitte ausfüllen."),
        ({"new_password": "zu kurz"}, "mindestens 12 Zeichen"),
        ({"new_password": "erika@example.com"}, "nicht deinen Namen"),
        ({"repeat_password": "anders"}, "verschieden"),
    ):
        page = fill_in(browser, **data)
        assert page.status_code == 422 and message in page.text
    assert browser.get("/admin/invite/code").headers["location"] == "/admin/invite?expired=1"


def test_invite_pages_are_limited_per_sender(client):
    answers = [client.get(f"/admin/invite/{n}").status_code for n in range(61)]
    assert answers[:60] == [303] * 60 and answers[60] == 429
    assert "Zu viele Versuche" in client.get("/admin/invite").text


def test_access_log_never_shows_a_token():
    def shown(path):
        args = ("127.0.0.1:1", "GET", path, "1.1", 303)
        record = logging.LogRecord("uvicorn.access", 20, "", 0, '%s - "%s %s HTTP/%s" %d', args, None)
        assert HideInviteTokens().filter(record)
        return record.getMessage()

    assert shown("/admin/invite/geheim") == '127.0.0.1:1 - "GET /admin/invite/… HTTP/1.1" 303'
    assert "codegeheim" not in shown("/admin/invite/codegeheim?x=1")
    for harmless in ("/admin/invite", "/admin/invite/code", "/admin/invite/code?a=1", "/admin/schools/1"):
        assert harmless in shown(harmless)
    assert "--no-access-log" in (Path(__file__).parents[1] / "Dockerfile").read_text("utf-8")


# --- Konten ändern ---


def test_blocking_ends_the_session_in_the_middle_of_work(client, clock, boss, person):
    browser = log_in(client.app, clock, person)
    page = change(boss, person, "block")
    assert page.headers["location"] == f"{ACCOUNTS}/{person.id}?saved=block"
    r = browser.get("/admin/schools")
    assert r.status_code == 303 and r.headers["location"].startswith("/admin/login")
    assert "stimmt nicht" in enter_login(browser, person.email).text
    assert "Gesperrt" in boss.get(ACCOUNTS).text
    change(boss, person, "unblock")
    assert logged_in(log_in(client.app, clock, person))
    assert not logged_in(browser)


@pytest.mark.parametrize("what", ["role", "reset", "delete"])
def test_serious_changes_need_the_own_password(client, boss, person, what):
    before = admins_of(client.app).get(person.id)
    form = boss.get(f"{ACCOUNTS}/{person.id}/{what}")
    assert 'name="password"' in form.text
    page = change(boss, person, what, password="falsch", role="owner")
    assert page.status_code == 422 and "Passwort stimmt nicht." in page.text
    assert admins_of(client.app).get(person.id) == before
    links = client.app.state.connection.execute("SELECT COUNT(*) FROM admin_links").fetchone()[0]
    assert links == 0


def test_role_change_ends_the_session_and_is_not_undone_by_sending_twice(client, clock, boss, person):
    browser = log_in(client.app, clock, person)
    for _ in range(2):
        change(boss, person, "role", password=PASSWORD, role="owner")
    assert admins_of(client.app).get(person.id).is_owner and not logged_in(browser)
    assert log_in(client.app, clock, person).get(ACCOUNTS).status_code == 200


def test_two_owners_cannot_demote_each_other(client, clock, boss, owner):
    other = add_person(client.app, clock, owner, Role.owner)
    second = log_in(client.app, clock, other)
    forms = [
        (boss, other, post_data(boss)),
        (second, owner, post_data(second)),
    ]
    barrier, results = threading.Barrier(2), []

    def send(browser, target, data):
        barrier.wait()
        results.append(browser.post(f"{ACCOUNTS}/{target.id}/role", data=data).status_code)

    threads = [threading.Thread(target=send, args=form) for form in forms]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sum(admin.is_owner for admin in admins_of(client.app).list_all()) == 1
    assert len(results) == 2 and 500 not in results


def post_data(browser) -> dict[str, str]:
    csrf = re.search(r'name="csrf_token" value="([^"]+)"', browser.get(ACCOUNTS).text).group(1)
    return {"csrf_token": csrf, "password": PASSWORD, "role": "staff"}


def test_own_account_cannot_be_changed_here(client, boss, owner):
    page = boss.get(f"{ACCOUNTS}/{owner.id}")
    assert "dein eigenes Konto" in page.text and "/delete" not in page.text
    for what in ("role", "block", "reset", "delete"):
        assert boss.get(f"{ACCOUNTS}/{owner.id}/{what}").headers["location"] == f"{ACCOUNTS}/{owner.id}"
        r = change(boss, owner, what, password=PASSWORD, role="staff")
        assert (r.status_code, r.headers["location"]) == (303, f"{ACCOUNTS}/{owner.id}")
    admin = admins_of(client.app).get(owner.id)
    assert admin.is_owner and admin.blocked_at is None and logged_in(boss)


def test_deleting_an_account(client, clock, boss, person):
    browser = log_in(client.app, clock, person)
    assert "Endgültig löschen" in boss.get(f"{ACCOUNTS}/{person.id}/delete").text
    page = change(boss, person, "delete", password=PASSWORD)
    assert page.headers["location"] == f"{ACCOUNTS}?saved=delete"
    assert not logged_in(browser)
    page = text_of(boss.get(ACCOUNTS))
    assert "Erika Muster" not in page and "Konto gelöscht: gelöschtes Konto" in page
    assert boss.get(f"{ACCOUNTS}/{person.id}").status_code == 404
    assert change(boss, person, "block").status_code == 404


def test_unknown_change_or_account(boss, person):
    for path in (f"{person.id}/quatsch", f"{uuid4()}/block", "abc", "abc/block"):
        for page in (boss.get(f"{ACCOUNTS}/{path}"), post(boss, f"{ACCOUNTS}/{path}", form=ACCOUNTS)):
            if page.status_code == 405:  # „abc“ allein nimmt keine Formulare an
                continue
            assert page.status_code == 404 and "<h1>Nicht gefunden</h1>" in page.text, path
            assert "Zu den Konten" in page.text
    assert boss.get(f"{ACCOUNTS}/abc", headers={"HX-Request": "true"}).status_code == 422


def test_reset_keeps_the_old_access_until_it_is_finished(client, clock, boss, person):
    page = change(boss, person, "reset", password=PASSWORD)
    path, token = LINK.search(page.text).groups()
    browser = new_browser(client.app)
    page = browser.get(path, follow_redirects=True)
    assert "Zugang erneuern" in page.text and 'name="name"' not in page.text
    fill_in(browser)
    old = log_in(client.app, clock, person)
    page, secret = finish(browser, clock)
    assert page.status_code == 200 and len(CODE_PATTERN.findall(page.text)) == 10
    assert logged_in(browser) and not logged_in(old)
    changed = replace(person, secret=secret)
    assert logged_in(log_in(client.app, clock, changed))
    enter_login(old, person.email)
    clock.now += timedelta(seconds=30)
    page = post(old, "/admin/login/code", form="/admin/login/code", code=totp(person.secret, clock))
    assert "Code stimmt nicht" in page.text
    assert INVALID in new_browser(client.app).get(path, follow_redirects=True).text


def test_blocked_account_has_no_reset(client, boss, person):
    change(boss, person, "block")
    assert "/reset" not in boss.get(f"{ACCOUNTS}/{person.id}").text
    r = change(boss, person, "reset", password=PASSWORD)
    assert r.headers["location"] == f"{ACCOUNTS}/{person.id}"


# --- Mein Konto ---


def fresh(person, clock) -> str:
    clock.now += timedelta(seconds=30)
    return totp(person.secret, clock)


def test_changing_the_own_password(client, clock, person, monkeypatch):
    browser, other = (log_in(client.app, clock, person) for _ in range(2))
    hashed = []
    monkeypatch.setattr(setup, "hash_password", lambda password: hashed.append(password) or PASSWORD_HASH)
    path = "/admin/account/password"
    data = {"new_password": NEW_PASSWORD, "repeat_password": NEW_PASSWORD}
    code = fresh(person, clock)
    page = post(browser, path, form=path, password="falsch", code=code, **data)
    assert page.status_code == 422 and "Passwort stimmt nicht." in page.text
    page = post(browser, path, form=path, password=PASSWORD, code="12", **data)
    assert page.status_code == 422 and "Code stimmt nicht" in page.text and not hashed
    # Das falsche Passwort hat den Code nicht verbraucht
    page = post(browser, path, form=path, password=PASSWORD, code=code, **data)
    assert page.headers["location"] == "/admin/account?saved=password" and hashed == [NEW_PASSWORD]
    assert logged_in(browser) and not logged_in(other)
    assert "Neues Passwort gespeichert" in browser.get("/admin/account?saved=password").text


def test_renewing_recovery_codes_needs_a_code_only_once(client, clock, person):
    browser, path = log_in(client.app, clock, person), "/admin/account/recovery-codes"
    code = fresh(person, clock)
    page = post(browser, path, form=path, code=code)
    codes = CODE_PATTERN.findall(page.text)
    assert page.status_code == 200 and len(codes) == 10
    assert post(browser, path, form=path, code=code).status_code == 422  # derselbe Code zweimal
    assert post(browser, path, form=path, code=person.codes[0]).status_code == 422
    assert post(browser, path, form=path, code=codes[0]).status_code == 200


def test_new_phone_with_a_recovery_code(client, clock, person):
    browser, other = (log_in(client.app, clock, person) for _ in range(2))
    path = "/admin/account/phone"
    assert browser.get(f"{path}/code").headers["location"] == f"{path}?expired=1"
    r = post(browser, path, form=path, password=PASSWORD, code=person.codes[0])
    assert r.headers["location"] == f"{path}/code"
    secret = shown_secret(browser.get(f"{path}/code"))
    assert post(browser, f"{path}/code", form=f"{path}/code", code="12").status_code == 422
    assert logged_in(other)  # bis zum Code gilt das alte Telefon
    page = post(browser, f"{path}/code", form=f"{path}/code", code=totp(secret, clock))
    assert page.status_code == 200 and len(CODE_PATTERN.findall(page.text)) == 10
    assert logged_in(browser) and not logged_in(other)
    assert logged_in(log_in(client.app, clock, replace(person, secret=secret)))


def test_account_page_without_accounts_leads_to_the_first_one(settings, client):
    from argon2 import PasswordHasher

    client.app.state.settings = replace(
        settings,
        admin_password_hash=PasswordHasher(time_cost=1, memory_cost=8, parallelism=1).hash(PASSWORD),
    )
    post(client, "/admin/login", password=PASSWORD)
    for path in ("/admin/account", "/admin/account/password"):
        assert client.get(path).headers["location"] == ACCOUNTS
    assert client.get(ACCOUNTS).headers["location"] == f"{ACCOUNTS}/first"
    assert client.get(f"{ACCOUNTS}/invite").headers["location"] == f"{ACCOUNTS}/first"
