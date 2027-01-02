"""Hilfen für Tests mit Konten der Verwaltung: Konten ohne Umweg über die Oberfläche anlegen, anmelden."""

import base64
import re
from dataclasses import dataclass
from datetime import timedelta
from uuid import UUID

from argon2 import PasswordHasher
from cryptography.hazmat.primitives.hashes import SHA1
from cryptography.hazmat.primitives.twofactor.totp import TOTP
from fastapi.testclient import TestClient

from frontstage_service.admins.models import Role
from frontstage_service.admins.repository import AdminRepository, token_digest
from frontstage_service.second_factor import new_secret

PASSWORD = "ein-langes-passwort"
# Einmal je Lauf und mit wenig Aufwand: Hier geht es nicht um die Stärke des Hashs
PASSWORD_HASH = PasswordHasher(time_cost=1, memory_cost=8, parallelism=1).hash(PASSWORD)
CODE_PATTERN = re.compile(r"\b[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}\b")
CSRF = re.compile(r'"X-CSRF-Token":\s*"([^"]+)"')


@dataclass
class Person:
    id: UUID
    email: str
    secret: bytes
    codes: list[str]


def totp(secret: bytes, clock) -> str:
    return TOTP(secret, 6, SHA1(), 30).generate(clock().timestamp()).decode()  # noqa: S303


def admins_of(app) -> AdminRepository:
    state = app.state
    return AdminRepository(state.connection, state.clock, state.cipher, state.settings.session_secret)


def add_owner(app, clock, email: str = "max@example.com", name: str = "Max Mustermann") -> Person:
    """Der erste Inhaber."""
    secret = new_secret()
    admin, codes = admins_of(app).create_first(name, email, PASSWORD_HASH, secret, totp(secret, clock))
    return Person(admin.id, email, secret, codes)


def add_person(
    app,
    clock,
    owner: Person,
    role: Role = Role.staff,
    email: str = "erika@example.com",
    name: str = "Erika Muster",
) -> Person:
    secret, admins = new_secret(), admins_of(app)
    digest = token_digest(admins.invite(email, role, owner.id))
    admin, codes = admins.accept(digest, name, PASSWORD_HASH, secret, totp(secret, clock))
    return Person(admin.id, email, secret, codes)


def new_browser(app, host: str = "testclient") -> TestClient:
    """Weiterer Browser an derselben App (der lifespan läuft schon über ``client``), vom Absender ``host``."""
    return TestClient(app, base_url="https://testserver", follow_redirects=False, client=(host, 1))


def token_of(page) -> str:
    return CSRF.search(page.text).group(1)


def post(browser, path: str, *, form: str = "/admin/login", **data):
    """Schickt ein Formular mit dem Token der Seite ``form`` ab."""
    return browser.post(path, data={"csrf_token": token_of(browser.get(form)), **data})


def enter_login(browser, email: str, password: str = PASSWORD):
    return post(browser, "/admin/login", email=email, password=password)


def log_in(app, clock, person: Person) -> TestClient:
    browser = new_browser(app)
    clock.now += timedelta(seconds=30)  # jeder Code gilt nur einmal
    assert enter_login(browser, person.email).status_code == 303
    page = post(browser, "/admin/login/code", form="/admin/login/code", code=totp(person.secret, clock))
    assert page.status_code == 303
    return browser


def logged_in(browser) -> bool:
    return browser.get("/admin/").status_code == 200


def shown_secret(page) -> bytes:
    text = re.search(r'<code id="setup-secret">([A-Z2-7 ]+)</code>', page.text).group(1)
    return base64.b32decode(text.replace(" ", ""))
