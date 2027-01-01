"""Anmeldung: Passwortprüfung und Sitzungsschutz der Verwaltung."""

import hmac
import re
import secrets
from datetime import datetime, timedelta
from typing import Annotated
from urllib.parse import quote

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError
from fastapi import Depends, HTTPException, Request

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

_hasher = PasswordHasher()


def verify_password(password_hash: str, password: str) -> bool:
    """Prüft das Passwort gegen den Argon2-Hash; jeder Fehler (auch ein kaputter Hash) ergibt False."""
    try:
        return _hasher.verify(password_hash, password)
    except (VerificationError, InvalidHashError):
        return False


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
    """Gehört das Cookie zum jetzigen Passwort und zur jetzigen Kennung?"""
    session = request.session
    return _matches(session.get("password"), _password_fingerprint(request)) and _matches(
        session.get("generation"), request.app.state.session_generation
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


def is_setup_recent(request: Request) -> bool:
    return _is_recent(request, "setup_at", SETUP_LIFETIME)


def renew_sessions(request: Request) -> None:
    """Beendet alle Sitzungen und beginnt für diesen Browser eine neue."""
    request.app.state.session_generation = secrets.token_hex(16)
    start_session(request)


def end_session(request: Request) -> None:
    """Abmelden. Entwertet auch Kopien des Cookies: Ein Konto, darum enden alle Sitzungen."""
    # Nur angemeldet: sonst könnte jeder mit einem Vor-Anmelde-Token den Betreiber abmelden
    if is_logged_in(request):
        request.app.state.session_generation = secrets.token_hex(16)
    request.session.clear()


def is_logged_in(request: Request) -> bool:
    return (
        request.session.get("admin") is True
        and _is_recent(request, "login_at", SESSION_LIFETIME)
        and _is_bound(request)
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
