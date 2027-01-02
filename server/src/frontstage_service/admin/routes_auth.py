"""Routen: Anmeldung (Passwort, danach bei Bedarf der Code des zweiten Faktors) und Abmeldung.

Mit Konten: E-Mail und Passwort, danach immer der Code. Ohne Konten das gemeinsame Passwort wie bisher.
"""

from collections.abc import Callable, Iterator
from contextlib import contextmanager
from math import ceil
from typing import Annotated
from urllib.parse import quote

from fastapi import APIRouter, Depends, Form, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..admins.models import Admin
from ..admins.repository import AdminRepository
from ..deps import AdminRepositoryDep, SecondFactorDep, SettingsDep
from ..ratelimit import client_key
from ..settings import Settings
from .auth import (
    CODE_PATH,
    DUMMY_PASSWORD_HASH,
    LOGIN_PATH,
    end_session,
    has_accounts,
    is_logged_in,
    is_pending,
    pending_admin,
    safe_next,
    start_account_pending,
    start_account_session,
    start_pending,
    start_session,
    verify_password,
)
from .csrf import csrf_token, require_csrf
from .templating import templates

router = APIRouter(prefix="/admin", tags=["admin"])

NO_STORE = {"Cache-Control": "no-store"}
WRONG_PASSWORD = "Passwort stimmt nicht."  # noqa: S105
# Eine Meldung für alles: Sie verrät nicht, ob es zur Adresse ein Konto gibt oder ob es gesperrt ist
WRONG_LOGIN = "E-Mail-Adresse oder Passwort stimmt nicht."
WRONG_CODE = "Code stimmt nicht oder wurde schon benutzt."
BUSY = "Zu viele Versuche gleichzeitig. Versuch es gleich noch einmal."
# So lange wartet eine Anfrage auf einen freien Platz für Argon2
SLOT_WAIT_SECONDS = 2


class AttemptRejected(Exception):
    """Passwort oder Code abgewiesen; ``message`` steht am Feld ``field`` und nennt nie die Eingabe."""

    def __init__(self, field: str, message: str, status_code: int = 200) -> None:
        super().__init__(message)
        self.field = field
        self.message = message
        self.status_code = status_code


def too_many(field: str, wait_seconds: int) -> AttemptRejected:
    minutes = max(1, ceil(wait_seconds / 60))
    unit = "Minute" if minutes == 1 else "Minuten"
    return AttemptRejected(field, f"Zu viele Versuche. Versuch es in {minutes} {unit} erneut.", 429)


def _sender(request: Request) -> str:
    return client_key(request.client.host if request.client else "unknown")


@contextmanager
def argon2_slot(request: Request, field: str) -> Iterator[None]:
    """Platz für eine Prüfung oder einen neuen Hash; wirft ``AttemptRejected``, wenn keiner frei wird.

    Argon2 braucht je Aufruf so viel Speicher, wie der Hash vorgibt (Standard 64 MiB); höchstens zwei
    gleichzeitig halten den Dienst unter seinem Speicherlimit. Auch das Warten ist begrenzt: Es belegt je
    einen Faden.
    """
    state = request.app.state
    if not state.login_slots.acquire(blocking=False):
        if not state.login_waiting.acquire(blocking=False):
            raise AttemptRejected(field, BUSY, 429)
        try:
            found = state.login_slots.acquire(timeout=SLOT_WAIT_SECONDS)
        finally:
            state.login_waiting.release()
        if not found:
            raise AttemptRejected(field, BUSY, 429)
    try:
        yield
    finally:
        state.login_slots.release()


def _check_hash(request: Request, password_hash: str, password: str, message: str = WRONG_PASSWORD) -> None:
    """Prüft ein Passwort mit Fehlversuchsgrenze je Absender; wirft ``AttemptRejected``."""
    limiter = request.app.state.login_limiter
    host = _sender(request)
    # Zählen vor der Prüfung, sonst kommen gleichzeitige Anfragen alle an der Sperre vorbei;
    # eine erfolgreiche Anmeldung wird danach wieder freigegeben (es zählen nur Fehlversuche).
    wait = limiter.check(host)
    if wait is not None:
        raise too_many("password", wait)
    try:
        with argon2_slot(request, "password"):
            valid = verify_password(password_hash, password)
    except AttemptRejected:
        limiter.forget_latest(host)  # nichts geprüft, also auch kein Fehlversuch
        raise
    if not valid:
        raise AttemptRejected("password", message)
    limiter.forget_latest(host)


def check_password(request: Request, settings: Settings, password: str) -> None:
    """Das gemeinsame Passwort; gilt nur, solange es keine Konten gibt."""
    _check_hash(request, settings.admin_password_hash, password)


def check_own_password(request: Request, admin: Admin, password: str) -> None:
    """Das Passwort des angemeldeten Kontos, vor allem, was sich schwer zurücknehmen lässt."""
    _check_hash(request, admin.password_hash, password)


def _check_login(request: Request, admins: AdminRepository, email: str, password: str) -> Admin:
    admin = admins.find_by_email(email)
    usable = admin is not None and admin.blocked_at is None
    _check_hash(request, admin.password_hash if usable else DUMMY_PASSWORD_HASH, password, WRONG_LOGIN)
    if not usable:  # auch wenn jemand das Passwort zum Ersatz-Hash fände
        raise AttemptRejected("password", WRONG_LOGIN)
    return admin


def check_code[T](request: Request, attempt: Callable[[], T], key: str = "*") -> T:
    """Führt eine Codeprüfung mit Fehlversuchsgrenze aus; wirft ``AttemptRejected``.

    ``key``: wer prüft, etwa ``session_codes(admin)``; ``*`` gilt für das gemeinsame Passwort. Nur die
    Anmeldung mit Konto zählt anders (``_check_login_code``). Ein leeres Ergebnis heißt: falsch.
    """
    limiter = request.app.state.second_factor_limiter
    wait = limiter.check(key)  # wie oben: erst zählen, dann prüfen
    if wait is not None:
        raise too_many("code", wait)
    result = attempt()
    if not result:
        raise AttemptRejected("code", WRONG_CODE)
    limiter.forget_latest(key)
    return result


def session_codes(admin: Admin) -> str:
    """Eigener Schlüssel für angemeldete Sitzungen: Wer nur das Passwort kennt, sperrt sie nicht."""
    return f"session:{admin.id}"


def _check_login_code(request: Request, admins: AdminRepository, admin: Admin, code: str) -> None:
    """Code nach dem Passwort: begrenzt je Konto und Absender, dazu je Konto über alle Absender."""
    state = request.app.state
    limits = (
        (state.login_code_limiter, f"{admin.id} {_sender(request)}"),
        (state.login_code_total_limiter, str(admin.id)),
    )
    counted = []
    for limiter, key in limits:
        wait = limiter.check(key)
        if wait is not None:
            for earlier, earlier_key in counted:
                earlier.forget_latest(earlier_key)
            raise too_many("code", wait)
        counted.append((limiter, key))
    if not admins.verify_code(admin.id, code):
        admins.record_failed_code(admin.id)
        raise AttemptRejected("code", WRONG_CODE)
    for limiter, key in limits:
        limiter.forget_latest(key)


def _form_page(
    request: Request,
    template: str,
    next_path: str,
    rejected: AttemptRejected | None = None,
    *,
    lost: bool = False,
    email: str = "",
) -> Response:
    return templates.TemplateResponse(
        request,
        template,
        {
            "csrf_token": csrf_token(request),
            "next": next_path,
            "error": rejected.message if rejected else None,
            "logged_in": False,
            "lost": lost,
            "has_accounts": has_accounts(request),
            "email": email,
        },
        status_code=rejected.status_code if rejected else 200,
        headers=NO_STORE,
    )


def _redirect_with_next(path: str, next_path: str) -> Response:
    return RedirectResponse(f"{path}?next={quote(next_path, safe='')}", status_code=303)


@router.get("/login", response_class=HTMLResponse)
def login_form(request: Request, next: str | None = None, lost: str | None = None) -> Response:
    if is_logged_in(request):
        return RedirectResponse(safe_next(next), status_code=303)
    return _form_page(request, "admin/login.html", safe_next(next), lost=lost == "1")


@router.post("/login", dependencies=[Depends(require_csrf)])
def login(
    request: Request,
    settings: SettingsDep,
    factor: SecondFactorDep,
    admins: AdminRepositoryDep,
    email: Annotated[str, Form()] = "",
    password: Annotated[str, Form()] = "",
    next: Annotated[str, Form()] = "",
) -> Response:
    next_path = safe_next(next)
    if has_accounts(request):
        try:
            admin = _check_login(request, admins, email, password)
        except AttemptRejected as rejected:
            return _form_page(request, "admin/login.html", next_path, rejected, email=email)
        start_account_pending(request, admin)
        return _redirect_with_next(CODE_PATH, next_path)
    try:
        check_password(request, settings, password)
    except AttemptRejected as rejected:
        return _form_page(request, "admin/login.html", next_path, rejected)

    # Kennung vor dem Nachsehen lesen: Wird der Faktor genau jetzt eingeschaltet, ist sie danach überholt und
    # es entsteht keine Sitzung ohne Code.
    generation = request.app.state.session_generation
    if factor.is_enabled():
        start_pending(request)
        return _redirect_with_next(CODE_PATH, next_path)
    start_session(request, generation)
    csrf_token(request)
    return RedirectResponse(next_path, status_code=303)


@router.get("/login/code", response_class=HTMLResponse)
def code_form(request: Request, next: str | None = None) -> Response:
    next_path = safe_next(next)
    if is_logged_in(request):
        return RedirectResponse(next_path, status_code=303)
    if not is_pending(request) and not pending_admin(request):
        return _redirect_with_next(LOGIN_PATH, next_path)
    return _form_page(request, "admin/login_code.html", next_path)


@router.post("/login/code", dependencies=[Depends(require_csrf)])
def login_code(
    request: Request,
    factor: SecondFactorDep,
    admins: AdminRepositoryDep,
    code: Annotated[str, Form()] = "",
    next: Annotated[str, Form()] = "",
) -> Response:
    next_path = safe_next(next)
    if admin := pending_admin(request):
        try:
            _check_login_code(request, admins, admin, code)
        except AttemptRejected as rejected:
            return _form_page(request, "admin/login_code.html", next_path, rejected)
        admins.record_login(admin.id)
        start_account_session(request, admin)
        csrf_token(request)
        return RedirectResponse(next_path, status_code=303)
    # Wie in ``login``: Enden während der Prüfung alle Sitzungen, entsteht hier keine neue
    generation = request.app.state.session_generation
    if not is_pending(request):
        return _redirect_with_next(LOGIN_PATH, next_path)
    try:
        check_code(request, lambda: factor.verify(code))
    except AttemptRejected as rejected:
        return _form_page(request, "admin/login_code.html", next_path, rejected)
    start_session(request, generation)
    csrf_token(request)
    return RedirectResponse(next_path, status_code=303)


@router.post("/logout", dependencies=[Depends(require_csrf)])
def logout(request: Request) -> Response:
    end_session(request)
    return RedirectResponse(LOGIN_PATH, status_code=303)
