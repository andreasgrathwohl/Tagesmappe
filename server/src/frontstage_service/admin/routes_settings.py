"""Seite „Einstellungen“ der Verwaltung: zweiten Faktor einrichten, ausschalten, Codes erneuern (FR-18.7)."""

import base64
from typing import Annotated

import segno
from fastapi import APIRouter, Depends, Form, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..crypto import ContentCipher, DecryptionError
from ..deps import (
    SchoolRepositoryDep,
    SchoolRequestRepositoryDep,
    SecondFactorDep,
    SettingsDep,
    schools_reachable,
)
from ..legal import ALL_SECTIONS, legal_text
from ..school_requests.repository import SchoolRequestRepository
from ..second_factor import SecondFactor, new_secret, provisioning_uri
from .auth import AdminSessionDep, is_setup_recent, renew_sessions
from .csrf import csrf_token, require_csrf
from .routes_auth import NO_STORE, AttemptRejected, check_code, check_password
from .templating import templates

SETTINGS_PATH = "/admin/settings"
router = APIRouter(prefix=SETTINGS_PATH, tags=["admin"])

REQUESTS_SECTION = f"{SETTINGS_PATH}#h-requests"
PRIVACY_PREVIEW_PATH = f"{SETTINGS_PATH}/requests/privacy"
CONFIRM_READ = "Lies zuerst den Datenschutz-Text und setz dann das Häkchen."
REQUESTS_SAVED = {
    "requests_on": "Anfragen sind eingeschaltet. Das Formular steht jetzt auf der Website.",
    "requests_off": "Anfragen sind ausgeschaltet. Das Formular ist nicht mehr auf der Website.",
}

# Eigener Kontext: Der Wert aus dem Cookie lässt sich nicht als gespeichertes Geheimnis unterschieben
_SETUP_CONTEXT = "second_factor:setup"

SETUP_EXPIRED = (
    "Der Schlüssel war älter als 30 Minuten und gilt nicht mehr. Lösch den Eintrag in der App, scanne den"
    " neuen QR-Code und gib den neuen Code ein."
)


def _setup_secret(request: Request, cipher: ContentCipher) -> bytes | None:
    """Schlüssel der laufenden Einrichtung; er liegt bis zur Bestätigung nur verschlüsselt in der Sitzung.

    ``None`` auch nach Ablauf der Frist.
    """
    sealed = request.session.get("setup_secret")
    if not isinstance(sealed, str) or not is_setup_recent(request):
        return None
    try:
        return base64.b32decode(cipher.decrypt_text(sealed, _SETUP_CONTEXT))
    except (DecryptionError, ValueError):
        return None


def _setup_context(request: Request, cipher: ContentCipher) -> dict[str, str]:
    secret = _setup_secret(request, cipher)
    if secret is None:
        secret = new_secret()
        text = base64.b32encode(secret).decode("ascii")
        request.session["setup_secret"] = cipher.encrypt_text(text, _SETUP_CONTEXT)
        request.session["setup_at"] = request.app.state.clock().isoformat()
    text = base64.b32encode(secret).decode("ascii")
    return {
        # Immer dunkel auf weiß, sonst lesen ihn manche Kameras im dunklen Modus nicht
        "qr_code": segno.make(provisioning_uri(secret), micro=False).svg_data_uri(scale=5, light="white"),
        "secret_text": " ".join(text[i : i + 4] for i in range(0, len(text), 4)),
    }


def _page(
    request: Request,
    factor: SecondFactor,
    requests: SchoolRequestRepository | None,
    *,
    action: str = "",
    rejected: AttemptRejected | None = None,
    recovery_codes: list[str] | None = None,
    billing: bool = False,
    saved: str = "",
) -> Response:
    """``action`` und ``rejected`` sagen, an welchem Feld welches Formulars die Meldung steht.

    ``billing``: Die Einstellungen zu Rechnungen sind erreichbar (wie ``require_schools``).
    """
    cipher = request.app.state.cipher
    enabled = factor.is_enabled()
    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "settings",
        "has_key": cipher is not None,
        "enabled": enabled,
        "error_at": f"{action}-{rejected.field}" if rejected else "",
        "error": rejected.message if rejected else "",
        "recovery_codes": recovery_codes,
        "billing": billing,
        "requests_open": requests is not None and requests.is_open(),
        "request_count": requests.count() if requests else 0,
        "requests_data": requests is not None and requests.has_data(),
        "requests_saved": REQUESTS_SAVED.get(saved, ""),
    }
    if cipher is not None and not enabled:
        context |= _setup_context(request, cipher)
    return templates.TemplateResponse(
        request,
        "admin/settings.html",
        context,
        status_code=rejected.status_code if rejected else 200,
        headers=NO_STORE,
    )


def _back() -> Response:
    return RedirectResponse(SETTINGS_PATH, status_code=303)


@router.get("", response_class=HTMLResponse)
def settings_page(
    request: Request,
    _: AdminSessionDep,
    factor: SecondFactorDep,
    schools: SchoolRepositoryDep,
    requests: SchoolRequestRepositoryDep,
    saved: str = "",
) -> Response:
    return _page(request, factor, requests, billing=schools_reachable(schools, factor), saved=saved)


# --- Anfragen von Schulen ---


@router.get("/requests/privacy", response_class=HTMLResponse)
def privacy_preview(request: Request, _: AdminSessionDep, settings: SettingsDep) -> Response:
    """Der ganze Datenschutz-Text mit allen Abschnitten, auch solange nichts davon eingeschaltet ist."""
    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "settings",
        "back": REQUESTS_SECTION,
        "text": legal_text(settings, "datenschutz", ALL_SECTIONS),
    }
    return templates.TemplateResponse(request, "admin/privacy_preview.html", context, headers=NO_STORE)


@router.post("/requests/open", dependencies=[Depends(require_csrf)])
def open_requests(
    request: Request,
    _: AdminSessionDep,
    factor: SecondFactorDep,
    schools: SchoolRepositoryDep,
    requests: SchoolRequestRepositoryDep,
    confirm: Annotated[str, Form()] = "",
) -> Response:
    """Nur mit ``DATA_KEY``, zweitem Faktor und Häkchen; was fehlt, erklärt die Seite."""
    if requests is None or not factor.is_enabled():
        return RedirectResponse(REQUESTS_SECTION, status_code=303)
    if not requests.is_open():
        if confirm != "on":
            rejected = AttemptRejected("confirm", CONFIRM_READ, 422)
            billing = schools_reachable(schools, factor)
            return _page(request, factor, requests, action="requests", rejected=rejected, billing=billing)
        requests.set_open(True)
    return RedirectResponse(f"{SETTINGS_PATH}?saved=requests_on", status_code=303)


@router.post("/requests/close", dependencies=[Depends(require_csrf)])
def close_requests(_: AdminSessionDep, requests: SchoolRequestRepositoryDep) -> Response:
    """Auch ohne zweiten Faktor: Ausschalten geht immer."""
    if requests is None or not requests.is_open():
        return RedirectResponse(REQUESTS_SECTION, status_code=303)
    requests.set_open(False)
    return RedirectResponse(f"{SETTINGS_PATH}?saved=requests_off", status_code=303)


# --- Zweiter Faktor ---


@router.post("/second-factor/enable", dependencies=[Depends(require_csrf)])
def enable_second_factor(
    request: Request,
    _: AdminSessionDep,
    factor: SecondFactorDep,
    requests: SchoolRequestRepositoryDep,
    code: Annotated[str, Form()] = "",
) -> Response:
    cipher = request.app.state.cipher
    if cipher is None or factor.is_enabled():
        return _back()
    secret = _setup_secret(request, cipher)
    if secret is None:
        if "setup_secret" in request.session and not is_setup_recent(request):
            return _page(
                request, factor, requests, action="enable", rejected=AttemptRejected("code", SETUP_EXPIRED)
            )
        return _back()
    try:
        recovery_codes = check_code(request, lambda: factor.enable(secret, code))
    except AttemptRejected as rejected:
        return _page(request, factor, requests, action="enable", rejected=rejected)
    # Erst speichern, dann die Kennung erneuern (siehe ``login``); der Schlüssel verschwindet dabei.
    renew_sessions(request)
    return _page(request, factor, requests, recovery_codes=recovery_codes)


@router.post("/second-factor/recovery-codes", dependencies=[Depends(require_csrf)])
def renew_recovery_codes(
    request: Request,
    _: AdminSessionDep,
    factor: SecondFactorDep,
    requests: SchoolRequestRepositoryDep,
    code: Annotated[str, Form()] = "",
) -> Response:
    if not factor.is_enabled():
        return _back()
    try:
        check_code(request, lambda: factor.verify(code))
    except AttemptRejected as rejected:
        return _page(request, factor, requests, action="renew", rejected=rejected)
    return _page(request, factor, requests, recovery_codes=factor.renew_recovery_codes())


@router.post("/second-factor/disable", dependencies=[Depends(require_csrf)])
def disable_second_factor(
    request: Request,
    _: AdminSessionDep,
    settings: SettingsDep,
    factor: SecondFactorDep,
    requests: SchoolRequestRepositoryDep,
    password: Annotated[str, Form()] = "",
    code: Annotated[str, Form()] = "",
) -> Response:
    if not factor.is_enabled():
        return _back()
    try:
        # Passwort zuerst: Ein falsches soll keinen Code verbrauchen
        check_password(request, settings, password)
        check_code(request, lambda: factor.verify(code))
    except AttemptRejected as rejected:
        return _page(request, factor, requests, action="disable", rejected=rejected)
    factor.disable()
    renew_sessions(request)
    return _back()
