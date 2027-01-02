"""Bausteine für einen neuen Zugang: erstes Konto, Einladung, Zurücksetzen, neues Telefon.

Der Ablauf ist überall gleich: Angaben prüfen, QR-Code zeigen, Code aus der App prüfen, dann erst speichern
und die Wiederherstellungscodes zeigen. Dazwischen liegt alles nur verschlüsselt in der Sitzung (``Draft``).
"""

import json
from collections.abc import Callable, Mapping
from dataclasses import dataclass, field

import segno
from fastapi import Request
from fastapi.responses import Response

from ..admins.models import WrongCode
from ..admins.repository import normalized_email
from ..crypto import DecryptionError
from ..schools.forms import MISSING
from ..second_factor import new_secret, provisioning_uri, secret_from_text, secret_to_text
from .auth import SETUP_LIFETIME, _is_recent, hash_password
from .csrf import csrf_token
from .routes_auth import NO_STORE, AttemptRejected, check_code, too_many
from .templating import templates

MIN_PASSWORD, MAX_PASSWORD = 12, 128


def shown_secret(secret: bytes, account: str = "Verwaltung") -> dict[str, str]:
    text = secret_to_text(secret)
    uri = provisioning_uri(secret, account)
    return {
        # Immer dunkel auf weiß, sonst lesen ihn manche Kameras im dunklen Modus nicht
        "qr_code": segno.make(uri, micro=False).svg_data_uri(scale=5, light="white"),
        "secret_text": " ".join(text[i : i + 4] for i in range(0, len(text), 4)),
    }


# --- Entwurf ---


@dataclass(frozen=True)
class Draft:
    secret: bytes = field(repr=False)
    name: str = field(default="", repr=False)
    email: str = field(default="", repr=False)
    password_hash: str = field(default="", repr=False)


def _context(purpose: str) -> str:
    return f"admin_draft:{purpose}"


def save_draft(
    request: Request, purpose: str, *, name: str = "", email: str = "", password_hash: str = ""
) -> None:
    """Mit neuem Geheimnis. Nur der Ablauf ``purpose`` kann den Entwurf wieder öffnen."""
    data = {
        "secret": secret_to_text(new_secret()),
        "name": name,
        "email": email,
        "password_hash": password_hash,
    }
    cipher = request.app.state.cipher
    plain = json.dumps(data, ensure_ascii=False)
    request.session["draft"] = cipher.encrypt_text(plain, _context(purpose))
    request.session["draft_at"] = request.app.state.clock().isoformat()


def load_draft(request: Request, purpose: str) -> Draft | None:
    """``None`` ohne Entwurf, nach 30 Minuten und bei einem aus einem anderen Ablauf."""
    sealed = request.session.get("draft")
    if not isinstance(sealed, str) or not _is_recent(request, "draft_at", SETUP_LIFETIME):
        return None
    try:
        data = json.loads(request.app.state.cipher.decrypt_text(sealed, _context(purpose)))
    except (DecryptionError, ValueError):
        return None
    return Draft(**(data | {"secret": secret_from_text(data["secret"])}))


# --- Prüfen ---


def check_new_password(form: Mapping[str, str], name: str, email: str) -> dict[str, str]:
    """Fehler je Feld. Keine Regeln zu Zeichenarten: Sie machen Passwörter nur schwerer zu merken."""
    password = form.get("new_password", "")
    if not password:
        return {"new_password": MISSING}
    if len(password) < MIN_PASSWORD:
        return {"new_password": f"Bitte mindestens {MIN_PASSWORD} Zeichen nehmen."}
    if len(password) > MAX_PASSWORD:
        return {"new_password": f"Bitte höchstens {MAX_PASSWORD} Zeichen nehmen."}
    if normalized_email(password) in (normalized_email(name), normalized_email(email)):
        return {"new_password": "Nimm bitte nicht deinen Namen oder deine E-Mail-Adresse."}
    if form.get("repeat_password", "") != password:
        return {"repeat_password": "Die beiden Passwörter sind verschieden."}
    return {}


def hashed_password(request: Request, password: str) -> str:
    """Teilt sich die Plätze mit dem Prüfen: Ein Hash braucht genauso viel Speicher."""
    slots = request.app.state.login_slots
    if not slots.acquire(blocking=False):
        raise too_many("new_password", 60)
    try:
        return hash_password(password)
    finally:
        slots.release()


def confirm_code[T](request: Request, attempt: Callable[[], T], key: str) -> T:
    """Wie ``check_code`` für Aufrufe, die einen falschen Code mit ``WrongCode`` melden."""

    def run() -> T | None:
        try:
            return attempt()
        except WrongCode:
            return None

    return check_code(request, run, key)


# --- Seiten ---


def account_page(
    request: Request,
    template: str,
    *,
    errors: Mapping[str, str] | None = None,
    rejected: AttemptRejected | None = None,
    logged_in: bool = True,
    nav: str = "settings",
    status_code: int = 200,
    **context: object,
) -> Response:
    errors = dict(errors or {})
    if rejected:
        errors[rejected.field] = rejected.message
    if errors:
        status_code = 429 if rejected and rejected.status_code == 429 else 422
    return templates.TemplateResponse(
        request,
        f"admin/{template}",
        {
            "csrf_token": csrf_token(request),
            "logged_in": logged_in,
            "nav": nav,
            "errors": errors,
            "values": {},
            **context,
        },
        status_code=status_code,
        headers=NO_STORE,
    )


def code_step(
    request: Request,
    draft: Draft,
    account: str,
    *,
    action: str,
    button: str,
    cancel: str = "",
    rejected: AttemptRejected | None = None,
    logged_in: bool = True,
    nav: str = "settings",
) -> Response:
    """Der QR-Code und das Feld für den ersten Code aus der App."""
    return account_page(
        request,
        "account_code.html",
        rejected=rejected,
        logged_in=logged_in,
        nav=nav,
        action=action,
        button=button,
        cancel=cancel,
        **shown_secret(draft.secret, account),
    )


def recovery_page(
    request: Request, codes: list[str], *, message: str, target: str, nav: str = ""
) -> Response:
    """Die Wiederherstellungscodes; lesbar nur in dieser einen Antwort."""
    return account_page(
        request, "account_codes.html", recovery_codes=codes, message=message, target=target, nav=nav
    )
