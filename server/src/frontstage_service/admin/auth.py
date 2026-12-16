"""Anmeldung: Passwortprüfung und Sitzungsschutz der Verwaltung."""

import hmac
import secrets
from datetime import datetime, timedelta
from typing import Annotated
from urllib.parse import quote

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError
from fastapi import Depends, HTTPException, Request

LOGIN_PATH = "/admin/login"
ADMIN_HOME = "/admin/"
# Dauer einer Sitzung; gilt für das Cookie (max_age) und wird zusätzlich serverseitig geprüft.
SESSION_LIFETIME = timedelta(hours=8)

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


def start_session(request: Request) -> None:
    """Neue Sitzung: alte Werte (auch das Vor-Anmelde-Token) verwerfen."""
    request.session.clear()
    request.session["admin"] = True
    request.session["login_at"] = request.app.state.clock().isoformat()
    request.session["password"] = _password_fingerprint(request)
    request.session["generation"] = request.app.state.session_generation


def end_session(request: Request) -> None:
    """Abmelden. Entwertet auch Kopien des Cookies: Ein Konto, darum enden alle Sitzungen."""
    # Nur angemeldet: sonst könnte jeder mit einem Vor-Anmelde-Token den Betreiber abmelden
    if is_logged_in(request):
        request.app.state.session_generation = secrets.token_hex(16)
    request.session.clear()


def is_logged_in(request: Request) -> bool:
    session = request.session
    if session.get("admin") is not True:
        return False
    try:
        age = request.app.state.clock() - datetime.fromisoformat(session.get("login_at", ""))
    except (TypeError, ValueError):
        return False
    return (
        age <= SESSION_LIFETIME
        and _matches(session.get("password"), _password_fingerprint(request))
        and _matches(session.get("generation"), request.app.state.session_generation)
    )


def require_admin(request: Request) -> None:
    """Abhängigkeit: ohne Sitzung 303 auf die Anmeldung, bei htmx 401 mit ``HX-Redirect``."""
    if is_logged_in(request):
        return
    target = request.url.path
    if request.url.query:
        target += "?" + request.url.query
    location = f"{LOGIN_PATH}?next={quote(target, safe='')}"
    if request.headers.get("HX-Request") == "true":
        raise HTTPException(status_code=401, headers={"HX-Redirect": location})
    raise HTTPException(status_code=303, headers={"Location": location})


AdminSessionDep = Annotated[None, Depends(require_admin)]
