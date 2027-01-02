"""Anmeldung: Passwortprüfung und Sitzungsschutz der Verwaltung.

Zwei Betriebsarten (ADR-0036): Ohne Konten gilt das gemeinsame Passwort aus ``ADMIN_PASSWORD_HASH``, die
Sitzung hängt an ihm und an der Kennung ``session_generation``. Sobald es ein Konto gibt, gelten nur noch
Konten; die Sitzung hängt dann an Konto und ``session_key``, und jede Anfrage liest das Konto neu.
"""

import hmac
import re
import secrets
from collections.abc import Iterator
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Annotated
from urllib.parse import quote
from uuid import UUID

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError
from fastapi import Depends, HTTPException, Request

from ..admins.models import Admin
from ..admins.repository import AdminRepository
from ..db import open_connection

LOGIN_PATH = "/admin/login"
CODE_PATH = "/admin/login/code"
ADMIN_HOME = "/admin/"
# Seite eines einzelnen Datensatzes, am Anfang der Adresse seiner Formulare
RECORD_PATH = re.compile(r"/admin/(?:schools|feedback)/[0-9a-f-]{36}(?=/)")
# Dauer einer Sitzung; gilt für das Cookie (max_age) und wird zusätzlich serverseitig geprüft.
SESSION_LIFETIME = timedelta(hours=8)
# So lange gilt das richtige Passwort, bis der Code des zweiten Faktors folgen muss
PENDING_LIFETIME = timedelta(minutes=5)
# So lange lässt sich der zweite Faktor mit dem angezeigten Schlüssel einschalten
SETUP_LIFETIME = timedelta(minutes=30)

# Hash eines weggeworfenen Zufallswerts mit den Vorgaben von ``PasswordHasher``: Gegen ihn wird geprüft, wenn
# es zur Adresse kein Konto gibt, damit die Antwort gleich lange dauert.
DUMMY_PASSWORD_HASH = (
    "$argon2id$v=19$m=65536,t=3,p=4$I7PYILJLEXQtKB49g4lt5Q$vUMG7S27ECN4TmGj/YNBiy8lAOPGw0LJMfU4ohMDUzA"  # noqa: S105
)

_hasher = PasswordHasher()


def verify_password(password_hash: str, password: str) -> bool:
    """Prüft das Passwort gegen den Argon2-Hash; jeder Fehler (auch ein kaputter Hash) ergibt False."""
    try:
        return _hasher.verify(password_hash, password)
    except (VerificationError, InvalidHashError):
        return False


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def safe_next(value: str | None) -> str:
    """Erlaubt nur relative Pfade unterhalb von /admin (keine offene Umleitung)."""
    if not value or not value.startswith("/admin"):
        return ADMIN_HOME
    rest = value[len("/admin") :]
    if rest and rest[0] not in "/?":
        return ADMIN_HOME
    if "\\" in value or ".." in value or any(ord(c) < 32 for c in value):
        return ADMIN_HOME
    return value


# --- Konten ---


@dataclass(frozen=True)
class _Identity:
    has_accounts: bool
    # Konto, zu dem das Cookie gehört: angemeldet oder zwischen Passwort und Code
    admin: Admin | None


@contextmanager
def open_admins(request: Request) -> Iterator[AdminRepository]:
    """Ohne ``DATA_KEY`` nur für ``exists``: Dann gibt es keine Konten, sonst startete der Dienst nicht."""
    state = request.app.state
    connection = open_connection(state.settings.data_dir)
    try:
        yield AdminRepository(connection, state.clock, state.cipher, state.settings.session_secret)
    finally:
        connection.close()


def _identity(request: Request) -> _Identity:
    """Je Anfrage einmal gelesen. Gesperrt, gelöscht oder ``session_key`` erneuert: kein Konto."""
    known = getattr(request.state, "identity", None)
    if known is None:
        admin = None
        with open_admins(request) as admins:
            exists = admins.exists()
            if exists and (account_id := _session_account(request)):
                admin = admins.get(account_id)
        if admin and (
            admin.blocked_at is not None or not _matches(request.session.get("key"), admin.session_key)
        ):
            admin = None
        known = request.state.identity = _Identity(exists, admin)
    return known


def _session_account(request: Request) -> UUID | None:
    try:
        return UUID(request.session.get("account", ""))
    except (TypeError, ValueError, AttributeError):
        return None


def has_accounts(request: Request) -> bool:
    return _identity(request).has_accounts


def current_admin(request: Request) -> Admin | None:
    """Das angemeldete Konto; ``None`` auch bei einer Sitzung mit dem gemeinsamen Passwort."""
    # Zuerst das Cookie: Öffentliche Seiten fragen die Datenbank so nicht
    return _identity(request).admin if "account" in request.session and is_logged_in(request) else None


def is_owner(request: Request) -> bool:
    """Angemeldet und Inhaber; mit dem gemeinsamen Passwort darf man alles wie bisher."""
    admin = current_admin(request)
    return admin.is_owner if admin else is_logged_in(request)


def _bind_account(request: Request, admin: Admin) -> None:
    request.session.clear()
    request.session["account"] = str(admin.id)
    request.session["key"] = admin.session_key
    request.state.identity = _Identity(True, admin)


def start_account_session(request: Request, admin: Admin) -> None:
    """``admin`` so, wie er vor der Prüfung war: Wurde ``session_key`` inzwischen erneuert, gilt nichts."""
    _bind_account(request, admin)
    request.session["admin"] = True
    request.session["login_at"] = request.app.state.clock().isoformat()


def start_account_pending(request: Request, admin: Admin) -> None:
    """Zwischenstand: Passwort stimmt, der Code fehlt noch."""
    _bind_account(request, admin)
    request.session["pending_at"] = request.app.state.clock().isoformat()


def pending_admin(request: Request) -> Admin | None:
    return _identity(request).admin if _is_recent(request, "pending_at", PENDING_LIFETIME) else None


# --- Gemeinsames Passwort ---


def _password_fingerprint(request: Request) -> str:
    """Ändert sich mit ADMIN_PASSWORD_HASH; HMAC, damit das lesbare Cookie nichts über den Hash verrät."""
    settings = request.app.state.settings
    return hmac.new(
        settings.session_secret.encode(), settings.admin_password_hash.encode(), "sha256"
    ).hexdigest()


def _matches(value: object, expected: str) -> bool:
    return isinstance(value, str) and hmac.compare_digest(value.encode(), expected.encode())


def _bind(request: Request, generation: str) -> None:
    request.session["password"] = _password_fingerprint(request)
    request.session["generation"] = generation


def _is_bound(request: Request) -> bool:
    """Gehört das Cookie zum jetzigen Passwort und zur jetzigen Kennung? Nie mehr, sobald es Konten gibt."""
    session = request.session
    return (
        _matches(session.get("password"), _password_fingerprint(request))
        and _matches(session.get("generation"), request.app.state.session_generation)
        and not has_accounts(request)
    )


def _is_recent(request: Request, key: str, lifetime: timedelta) -> bool:
    try:
        age = request.app.state.clock() - datetime.fromisoformat(request.session.get(key, ""))
    except (TypeError, ValueError):
        return False
    return age <= lifetime


def start_session(request: Request, generation: str | None = None) -> None:
    """Neue Sitzung: alte Werte (auch das Vor-Anmelde-Token) verwerfen.

    ``generation``: die Kennung von vor der Prüfung. Wurde sie inzwischen erneuert, gilt die Sitzung nicht.
    """
    request.session.clear()
    request.session["admin"] = True
    request.session["login_at"] = request.app.state.clock().isoformat()
    _bind(request, generation or request.app.state.session_generation)


def start_pending(request: Request) -> None:
    """Zwischenstand: Passwort stimmt, der Code fehlt noch. ``is_logged_in`` bleibt falsch."""
    request.session.clear()
    request.session["pending_at"] = request.app.state.clock().isoformat()
    _bind(request, request.app.state.session_generation)


def is_pending(request: Request) -> bool:
    return _is_recent(request, "pending_at", PENDING_LIFETIME) and _is_bound(request)


# --- Beide ---


def is_setup_recent(request: Request) -> bool:
    return _is_recent(request, "setup_at", SETUP_LIFETIME)


def renew_sessions(request: Request) -> None:
    """Beendet alle Sitzungen und beginnt für diesen Browser eine neue."""
    request.app.state.session_generation = secrets.token_hex(16)
    start_session(request)


def end_session(request: Request) -> None:
    """Abmelden. Entwertet auch Kopien des Cookies, darum enden alle Sitzungen dieser Person."""
    # Nur angemeldet: sonst könnte jeder mit einem Vor-Anmelde-Token den Betreiber abmelden
    if admin := current_admin(request):
        with open_admins(request) as admins:
            admins.end_sessions(admin.id)
    elif is_logged_in(request):
        request.app.state.session_generation = secrets.token_hex(16)
    request.session.clear()


def is_logged_in(request: Request) -> bool:
    return (
        request.session.get("admin") is True
        and _is_recent(request, "login_at", SESSION_LIFETIME)
        and (_identity(request).admin is not None or _is_bound(request))
    )


def require_admin(request: Request) -> None:
    """Abhängigkeit: ohne Sitzung 303 auf die Anmeldung, bei htmx 401 mit ``HX-Redirect``."""
    if is_logged_in(request):
        return
    reading = request.method in ("GET", "HEAD")
    # Die Adresse eines abgeschickten Formulars lässt sich oft nicht öffnen: zurück zu dem, was es betraf
    record = RECORD_PATH.match(request.url.path)
    target = request.url.path if reading else record.group() if record else ADMIN_HOME
    if reading and target != ADMIN_HOME and request.url.query:
        target += "?" + request.url.query
    location = f"{LOGIN_PATH}?next={quote(target, safe='')}" + ("" if reading else "&lost=1")
    if request.headers.get("HX-Request") == "true":
        raise HTTPException(status_code=401, headers={"HX-Redirect": location})
    raise HTTPException(status_code=303, headers={"Location": location})


AdminSessionDep = Annotated[None, Depends(require_admin)]


class OwnerRequired(HTTPException):
    """Angemeldet, aber nicht als Inhaber. ``X-Denied`` sagt htmx, dass nicht die Sitzung abgelaufen ist."""

    def __init__(self) -> None:
        super().__init__(403, "Das darf nur ein Inhaber.", {"X-Denied": "owner"})


def require_owner(request: Request, _: AdminSessionDep) -> None:
    """Abhängigkeit: Konten, Einstellungen und alles Löschen."""
    if not is_owner(request):
        raise OwnerRequired


OwnerSessionDep = Annotated[None, Depends(require_owner)]


def require_account(request: Request, _: AdminSessionDep) -> Admin:
    """Abhängigkeit: das angemeldete Konto; mit dem gemeinsamen Passwort gibt es keines."""
    admin = current_admin(request)
    if admin is None:
        raise HTTPException(status_code=303, headers={"Location": "/admin/settings/accounts"})
    return admin


AccountDep = Annotated[Admin, Depends(require_account)]
