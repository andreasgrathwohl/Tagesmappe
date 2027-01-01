"""Seite „Einstellungen“ der Verwaltung: zweiten Faktor einrichten, ausschalten, Codes erneuern (FR-18.7)."""

import base64
from typing import Annotated

import segno
from fastapi import APIRouter, Depends, Form, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..crypto import ContentCipher, DecryptionError
from ..deps import SchoolRepositoryDep, SecondFactorDep, SettingsDep
from ..second_factor import SecondFactor, new_secret, provisioning_uri
from .auth import AdminSessionDep, is_setup_recent, renew_sessions
from .csrf import csrf_token, require_csrf
from .routes_auth import NO_STORE, AttemptRejected, check_code, check_password
from .templating import templates

SETTINGS_PATH = "/admin/settings"
router = APIRouter(prefix=SETTINGS_PATH, tags=["admin"])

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
    *,
    action: str = "",
    rejected: AttemptRejected | None = None,
    recovery_codes: list[str] | None = None,
    billing: bool = False,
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
    request: Request, _: AdminSessionDep, factor: SecondFactorDep, schools: SchoolRepositoryDep
) -> Response:
    billing = schools is not None and (factor.is_enabled() or schools.has_schools())
    return _page(request, factor, billing=billing)


@router.post("/second-factor/enable", dependencies=[Depends(require_csrf)])
def enable_second_factor(
    request: Request, _: AdminSessionDep, factor: SecondFactorDep, code: Annotated[str, Form()] = ""
) -> Response:
    cipher = request.app.state.cipher
    if cipher is None or factor.is_enabled():
        return _back()
    secret = _setup_secret(request, cipher)
    if secret is None:
        if "setup_secret" in request.session and not is_setup_recent(request):
            return _page(request, factor, action="enable", rejected=AttemptRejected("code", SETUP_EXPIRED))
        return _back()
    try:
        recovery_codes = check_code(request, lambda: factor.enable(secret, code))
    except AttemptRejected as rejected:
        return _page(request, factor, action="enable", rejected=rejected)
    # Erst speichern, dann die Kennung erneuern (siehe ``login``); der Schlüssel verschwindet dabei.
    renew_sessions(request)
    return _page(request, factor, recovery_codes=recovery_codes)


@router.post("/second-factor/recovery-codes", dependencies=[Depends(require_csrf)])
def renew_recovery_codes(
    request: Request, _: AdminSessionDep, factor: SecondFactorDep, code: Annotated[str, Form()] = ""
) -> Response:
    if not factor.is_enabled():
        return _back()
    try:
        check_code(request, lambda: factor.verify(code))
    except AttemptRejected as rejected:
        return _page(request, factor, action="renew", rejected=rejected)
    return _page(request, factor, recovery_codes=factor.renew_recovery_codes())


@router.post("/second-factor/disable", dependencies=[Depends(require_csrf)])
def disable_second_factor(
    request: Request,
    _: AdminSessionDep,
    settings: SettingsDep,
    factor: SecondFactorDep,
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
        return _page(request, factor, action="disable", rejected=rejected)
    factor.disable()
    renew_sessions(request)
    return _back()
