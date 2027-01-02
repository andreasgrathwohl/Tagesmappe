"""Link annehmen: Einladung oder Zurücksetzen (FR-18.10).

Der Link trägt sein Token im Pfad. Die erste Seite merkt sich davon nur den Abdruck in der Sitzung und leitet
weiter: So steht das Token weder in der Adresszeile noch im Verlauf der nächsten Seiten, auch ohne JavaScript.
Das Öffnen verbraucht nichts, sonst entwertete schon die Vorschau eines Mailprogramms den Link.
"""

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..admins.models import AccessLink, EmailTaken, LinkInvalid, LinkKind
from ..admins.repository import AdminRepository, token_digest
from ..deps import AdminRepositoryDep
from ..ratelimit import client_key
from ..schools.forms import FormReader
from .auth import start_account_session
from .csrf import require_csrf
from .routes_accounts import ADDRESS_TAKEN, ROLES, account_email
from .routes_auth import NO_STORE, AttemptRejected, too_many
from .routes_schools import FormDep
from .setup import (
    Draft,
    account_page,
    check_new_password,
    code_step,
    confirm_code,
    hashed_password,
    load_draft,
    recovery_page,
    save_draft,
)

INVITE_PATH = "/admin/invite"
CODE_STEP_PATH = f"{INVITE_PATH}/code"


def _limit(request: Request) -> None:
    """Je Absender; die Seiten stehen offen im Netz und hinter dem Formular wartet Argon2."""
    host = client_key(request.client.host if request.client else "unknown")
    wait = request.app.state.invite_limiter.check(host)
    if wait is not None:
        raise HTTPException(429, too_many("", wait).message, {"Retry-After": str(wait)})


router = APIRouter(prefix=INVITE_PATH, tags=["admin"], dependencies=[Depends(_limit)])


def _to(path: str) -> Response:
    return RedirectResponse(path, status_code=303, headers=NO_STORE)


def _digest(request: Request) -> str:
    digest = request.session.get("invite")
    return digest if isinstance(digest, str) else ""


def _link(request: Request, admins: AdminRepository | None) -> AccessLink | None:
    try:
        return admins.find_link(_digest(request)) if admins else None
    except LookupError:  # das Konto wurde gerade gelöscht
        return None


def _invalid(request: Request) -> Response:
    """Dieselbe Seite für unbekannt, abgelaufen, zurückgezogen und benutzt."""
    return account_page(request, "invite_invalid.html", logged_in=False, status_code=404)


def _purpose(request: Request) -> str:
    """Ein Entwurf gehört zu genau einem Link."""
    return f"link:{_digest(request)}"


def _start_page(
    request: Request,
    link: AccessLink,
    values=None,
    errors=None,
    rejected: AttemptRejected | None = None,
    **more,
) -> Response:
    return account_page(
        request,
        "invite.html",
        logged_in=False,
        values=values or {},
        errors=errors,
        rejected=rejected,
        email=link.email,
        role=ROLES[link.role.value],
        is_reset=link.kind is LinkKind.reset,
        needs_identity=link.needs_identity,
        **more,
    )


def _code_page(
    request: Request, link: AccessLink, draft: Draft, rejected: AttemptRejected | None = None
) -> Response:
    return code_step(
        request,
        draft,
        link.email or draft.email,
        action=CODE_STEP_PATH,
        button="Konto anlegen" if link.kind is LinkKind.invite else "Zugang speichern",
        logged_in=False,
        rejected=rejected,
    )


@router.get("", response_class=HTMLResponse)
def invite_start(request: Request, admins: AdminRepositoryDep, expired: str = "") -> Response:
    link = _link(request, admins)
    return _start_page(request, link, expired=expired == "1") if link else _invalid(request)


@router.post("", dependencies=[Depends(require_csrf)])
def invite_prepare(request: Request, admins: AdminRepositoryDep, form: FormDep) -> Response:
    link = _link(request, admins)
    if link is None:
        return _invalid(request)
    read = FormReader(form)
    name, email = link.name, link.email
    if link.kind is LinkKind.invite or link.needs_identity:
        name = read.name()
    if link.needs_identity:
        email = account_email(read)
        if email and admins.is_taken(email):
            read.fail("login_email", ADDRESS_TAKEN)
    errors = read.errors | check_new_password(form, name, email)
    if errors:
        return _start_page(request, link, form, errors)
    try:
        password_hash = hashed_password(request, form["new_password"])
    except AttemptRejected as rejected:
        return _start_page(request, link, form, rejected=rejected)
    save_draft(request, _purpose(request), name=name, email=email, password_hash=password_hash)
    return _to(CODE_STEP_PATH)


# Vor ``/{token}``, sonst gälte „code“ als Token
@router.get("/code", response_class=HTMLResponse)
def invite_code(request: Request, admins: AdminRepositoryDep) -> Response:
    link = _link(request, admins)
    if link is None:
        return _invalid(request)
    draft = load_draft(request, _purpose(request))
    return _code_page(request, link, draft) if draft else _to(f"{INVITE_PATH}?expired=1")


@router.post("/code", dependencies=[Depends(require_csrf)])
def invite_accept(request: Request, admins: AdminRepositoryDep, form: FormDep) -> Response:
    link = _link(request, admins)
    if link is None:
        return _invalid(request)
    draft = load_draft(request, _purpose(request))
    if draft is None:
        return _to(f"{INVITE_PATH}?expired=1")
    digest = _digest(request)

    def accept():
        code = form.get("code", "")
        return admins.accept(digest, draft.name, draft.password_hash, draft.secret, code, draft.email)

    try:
        admin, codes = confirm_code(request, accept, digest)
    except AttemptRejected as rejected:
        return _code_page(request, link, draft, rejected)
    except EmailTaken:  # seit der ersten Seite vergeben
        values = {"name": draft.name, "login_email": draft.email}
        return _start_page(request, link, values, {"login_email": ADDRESS_TAKEN})
    except (LinkInvalid, LookupError):
        return _invalid(request)
    start_account_session(request, admin)
    if link.kind is LinkKind.invite:
        message = "Dein Konto ist angelegt, du bist angemeldet."
    else:
        message = "Dein neues Passwort und dein Telefon gelten ab jetzt, du bist angemeldet."
    return recovery_page(request, codes, message=message, target="/admin/")


@router.get("/{token}")
def invite_open(request: Request, token: str) -> Response:
    """Prüft noch nichts: Ob der Link gilt, sagt die nächste Seite."""
    request.session["invite"] = token_digest(token)
    return _to(INVITE_PATH)
