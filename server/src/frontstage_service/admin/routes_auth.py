"""Routen: Anmeldung (Passwort, danach bei Bedarf der Code des zweiten Faktors) und Abmeldung."""

from collections.abc import Callable
from math import ceil
from typing import Annotated
from urllib.parse import quote

from fastapi import APIRouter, Depends, Form, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import SecondFactorDep, SettingsDep
from ..ratelimit import client_key
from ..settings import Settings
from .auth import (
    CODE_PATH,
    LOGIN_PATH,
    end_session,
    is_logged_in,
    is_pending,
    safe_next,
    start_pending,
    start_session,
    verify_password,
)
from .csrf import csrf_token, require_csrf
from .templating import templates

router = APIRouter(prefix="/admin", tags=["admin"])

NO_STORE = {"Cache-Control": "no-store"}


class AttemptRejected(Exception):
    """Passwort oder Code abgewiesen; ``message`` steht am Feld ``field`` und nennt nie die Eingabe."""

    def __init__(self, field: str, message: str, status_code: int = 200) -> None:
        super().__init__(message)
        self.field = field
        self.message = message
        self.status_code = status_code


def _too_many(field: str, wait_seconds: int) -> AttemptRejected:
    minutes = max(1, ceil(wait_seconds / 60))
    unit = "Minute" if minutes == 1 else "Minuten"
    return AttemptRejected(field, f"Zu viele Versuche. Versuch es in {minutes} {unit} erneut.", 429)


def check_password(request: Request, settings: Settings, password: str) -> None:
    """Prüft das Passwort mit Fehlversuchsgrenze je Absender; wirft ``AttemptRejected``."""
    limiter = request.app.state.login_limiter
    host = client_key(request.client.host if request.client else "unknown")
    # Zählen vor der Prüfung, sonst kommen gleichzeitige Anfragen alle an der Sperre vorbei;
    # eine erfolgreiche Anmeldung wird danach wieder freigegeben (es zählen nur Fehlversuche).
    wait = limiter.check(host)
    if wait is not None:
        raise _too_many("password", wait)
    # Argon2 braucht je Prüfung so viel Speicher, wie der gespeicherte Hash vorgibt (Standard 64 MiB);
    # höchstens zwei gleichzeitig halten den Dienst unter seinem Speicherlimit.
    slots = request.app.state.login_slots
    if not slots.acquire(blocking=False):
        raise _too_many("password", 60)
    try:
        valid = verify_password(settings.admin_password_hash, password)
    finally:
        slots.release()
    if not valid:
        raise AttemptRejected("password", "Passwort stimmt nicht.")
    limiter.forget_latest(host)


def check_code[T](request: Request, attempt: Callable[[], T]) -> T:
    """Führt eine Codeprüfung mit der gemeinsamen Fehlversuchsgrenze aus; wirft ``AttemptRejected``.

    Jede Stelle, die einen Code des zweiten Faktors prüft, geht hier durch. Ein leeres Ergebnis heißt: falsch.
    """
    limiter = request.app.state.second_factor_limiter
    wait = limiter.check("*")  # wie oben: erst zählen, dann prüfen
    if wait is not None:
        raise _too_many("code", wait)
    result = attempt()
    if not result:
        raise AttemptRejected("code", "Code stimmt nicht oder wurde schon benutzt.")
    limiter.forget_latest("*")
    return result


def _form_page(
    request: Request,
    template: str,
    next_path: str,
    rejected: AttemptRejected | None = None,
    *,
    lost: bool = False,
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
    password: Annotated[str, Form()] = "",
    next: Annotated[str, Form()] = "",
) -> Response:
    next_path = safe_next(next)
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
    if not is_pending(request):
        return _redirect_with_next(LOGIN_PATH, next_path)
    return _form_page(request, "admin/login_code.html", next_path)


@router.post("/login/code", dependencies=[Depends(require_csrf)])
def login_code(
    request: Request,
    factor: SecondFactorDep,
    code: Annotated[str, Form()] = "",
    next: Annotated[str, Form()] = "",
) -> Response:
    next_path = safe_next(next)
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
