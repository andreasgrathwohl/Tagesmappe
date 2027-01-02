"""Seite „Konten“ der Verwaltung: erstes Konto anlegen, einladen, Rollen, sperren (FR-18.10)."""

from enum import StrEnum
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..admins.models import (
    MAX_ACCOUNTS,
    AccountsExist,
    Admin,
    EmailTaken,
    LastOwner,
    NotAllowed,
    OwnAccount,
    Role,
    TooManyAccounts,
)
from ..admins.repository import AdminRepository
from ..deps import AdminRepositoryDep, SecondFactorDep, SettingsDep
from ..mail_address import MAIL_ADDRESS_HINT, is_mail_address
from ..schools.forms import FormReader
from .auth import (
    LOGIN_PATH,
    OwnerRequired,
    OwnerSessionDep,
    current_admin,
    has_accounts,
    start_account_session,
)
from .csrf import require_csrf
from .order_view import german_moment, log_rows
from .routes_auth import AttemptRejected, check_code, check_own_password, check_password
from .routes_schools import FormDep
from .setup import (
    account_page,
    check_new_password,
    code_step,
    confirm_code,
    hashed_password,
    load_draft,
    recovery_page,
    save_draft,
)

ACCOUNTS_PATH = "/admin/settings/accounts"
FIRST_PATH = f"{ACCOUNTS_PATH}/first"
router = APIRouter(prefix=ACCOUNTS_PATH, tags=["admin"])

ROLES = {Role.staff.value: "Mitarbeit", Role.owner.value: "Inhaber"}
ROLE_HINTS = {
    Role.staff.value: "Mitarbeit darf alles außer Löschen, Einstellungen und Konten.",
    Role.owner.value: "Ein Inhaber darf alles, auch Löschen, Einstellungen und Konten.",
}
# Protokollierte Vorgänge; ``{}`` steht für das betroffene Konto
ACTIONS = {
    "first_account_created": "Erstes Konto angelegt: {}",
    "account_invited": "Einladung erstellt",
    "invitation_withdrawn": "Einladung zurückgezogen",
    "invitation_accepted": "Einladung angenommen: {}",
    "account_reset_created": "Link zum Zurücksetzen erstellt: {}",
    "account_reset_at_server": "Link zum Zurücksetzen am Server erstellt: {}",
    "account_reset_withdrawn": "Link zum Zurücksetzen zurückgezogen: {}",
    "account_reset_done": "Zugang zurückgesetzt: {}",
    "password_changed": "Passwort geändert: {}",
    "phone_changed": "Neues Telefon verbunden: {}",
    "recovery_codes_renewed": "Wiederherstellungscodes erneuert: {}",
    "account_made_owner": "Zum Inhaber gemacht: {}",
    "account_made_staff": "Zur Mitarbeit gemacht: {}",
    "account_blocked": "Konto gesperrt: {}",
    "account_unblocked": "Konto entsperrt: {}",
    "account_deleted": "Konto gelöscht: {}",
}
LOG_ENTRIES = 20
ADDRESS_TAKEN = "Zu dieser Adresse gibt es schon ein Konto oder eine offene Einladung."
SAVED = {
    "withdrawn": "Einladung zurückgezogen. Der Link gilt nicht mehr.",
    "reset_withdrawn": "Link zurückgezogen. Der Link gilt nicht mehr, der bisherige Zugang schon.",
    "role": "Rolle geändert. Die Person muss sich neu anmelden.",
    "block": "Konto gesperrt. Die Person ist abgemeldet.",
    "unblock": "Konto entsperrt.",
    "delete": "Konto gelöscht.",
}


def _to(path: str) -> Response:
    return RedirectResponse(path, status_code=303)


def account_email(read: FormReader) -> str:
    """Strenger als bei Schulen: Mit dieser Adresse meldet man sich an."""
    value = read.line("login_email", required=True)
    if value and not is_mail_address(value):
        read.fail("login_email", MAIL_ADDRESS_HINT)
    return value


# --- Erstes Konto: löst das gemeinsame Passwort ab ---


@router.get("/first", response_class=HTMLResponse)
def first_account(
    request: Request, _: OwnerSessionDep, factor: SecondFactorDep, expired: str = ""
) -> Response:
    if has_accounts(request):
        return _to(ACCOUNTS_PATH)
    return account_page(
        request,
        "account_first.html",
        has_key=request.app.state.cipher is not None,
        needs_code=factor.is_enabled(),
        expired=expired == "1",
    )


@router.post("/first", dependencies=[Depends(require_csrf)])
def prepare_first_account(
    request: Request, _: OwnerSessionDep, factor: SecondFactorDep, settings: SettingsDep, form: FormDep
) -> Response:
    if has_accounts(request) or request.app.state.cipher is None:
        return _to(ACCOUNTS_PATH if has_accounts(request) else FIRST_PATH)
    needs_code = factor.is_enabled()
    read = FormReader(form)
    name, email = read.name(), account_email(read)
    errors = read.errors | check_new_password(form, name, email)
    rejected = None
    if not errors:
        try:
            # Passwort zuerst: Ein falsches soll keinen Code verbrauchen
            check_password(request, settings, form.get("password", ""))
            if needs_code:
                check_code(request, lambda: factor.verify(form.get("code", "")))
            password_hash = hashed_password(request, form["new_password"])
        except AttemptRejected as attempt:
            rejected = attempt
    if errors or rejected:
        return account_page(
            request,
            "account_first.html",
            errors=errors,
            rejected=rejected,
            values=form,
            has_key=True,
            needs_code=needs_code,
        )
    save_draft(request, "first", name=name, email=email, password_hash=password_hash)
    return _to(f"{FIRST_PATH}/code")


def _first_code_step(request: Request, draft, rejected: AttemptRejected | None = None) -> Response:
    return code_step(
        request,
        draft,
        draft.email,
        action=f"{FIRST_PATH}/code",
        button="Konto anlegen",
        cancel=ACCOUNTS_PATH,
        rejected=rejected,
    )


@router.get("/first/code", response_class=HTMLResponse)
def first_account_code(request: Request, _: OwnerSessionDep) -> Response:
    if has_accounts(request):
        return _to(ACCOUNTS_PATH)
    draft = load_draft(request, "first")
    return _first_code_step(request, draft) if draft else _to(f"{FIRST_PATH}?expired=1")


@router.post("/first/code", dependencies=[Depends(require_csrf)])
def create_first_account(
    request: Request,
    _: OwnerSessionDep,
    admins: AdminRepositoryDep,
    factor: SecondFactorDep,
    form: FormDep,
) -> Response:
    if has_accounts(request):
        return _to(ACCOUNTS_PATH)
    had_factor = factor.is_enabled()
    draft = load_draft(request, "first")
    if draft is None:
        return _to(f"{FIRST_PATH}?expired=1")

    def create():
        code = form.get("code", "")
        return admins.create_first(draft.name, draft.email, draft.password_hash, draft.secret, code)

    try:
        admin, codes = confirm_code(request, create, "first")
    except AttemptRejected as rejected:
        return _first_code_step(request, draft, rejected)
    except AccountsExist:
        return _to(LOGIN_PATH)  # jemand war schneller; das gemeinsame Passwort gilt nicht mehr
    start_account_session(request, admin)
    return recovery_page(
        request,
        codes,
        message="Dein Konto ist angelegt. Melde dich ab jetzt mit deiner E-Mail-Adresse an."
        + (" Den alten Eintrag „Verwaltung“ in der App kannst du löschen." if had_factor else ""),
        target=ACCOUNTS_PATH,
        nav="settings",
    )


# --- Liste und Einladungen ---


def _state(admin: Admin) -> dict[str, object]:
    return {
        "id": admin.id,
        "name": admin.name,
        "email": admin.email or "nicht lesbar",
        "role": ROLES[admin.role.value],
        "state_key": "blocked" if admin.blocked_at else "active",
        "state": "Gesperrt" if admin.blocked_at else "Aktiv",
        "last_login": german_moment(admin.last_login_at) if admin.last_login_at else "noch nie",
    }


def _acting(request: Request) -> UUID:
    """Der angemeldete Inhaber; ohne Konten gibt es hier nichts zu tun."""
    admin = current_admin(request)
    if admin is None:
        raise HTTPException(status_code=303, headers={"Location": FIRST_PATH})
    return admin.id


@router.get("", response_class=HTMLResponse)
def account_list(
    request: Request, _: OwnerSessionDep, admins: AdminRepositoryDep, saved: str = ""
) -> Response:
    own_id = _acting(request)
    accounts = admins.list_all()
    names = {str(admin.id): admin.name for admin in accounts}
    return account_page(
        request,
        "accounts.html",
        accounts=[_state(admin) | {"is_own": admin.id == own_id} for admin in accounts],
        invitations=[
            {
                "id": link.id,
                "email": link.email or "nicht lesbar",
                "role": ROLES[link.role.value],
                "expires": german_moment(link.expires_at),
            }
            for link in admins.invitations()
        ],
        resets=[
            {"id": link.admin_id, "name": link.name, "expires": german_moment(link.expires_at)}
            for link in admins.open_resets()
        ],
        message=SAVED.get(saved, ""),
        log=log_rows(
            request,
            admins.log_entries(LOG_ENTRIES, ACTIONS),
            lambda entry: ACTIONS[entry.action].format(names.get(entry.subject, "gelöschtes Konto")),
        ),
    )


def _link_page(request: Request, token: str, who: str, *, is_reset: bool) -> Response:
    """Der Link steht nur in dieser einen Antwort, nie in einer Adresse, im Log oder im Protokoll."""
    base = str(request.base_url)
    if request.app.state.settings.cookie_secure:  # hinter dem Tunnel kommt die Anfrage ohne TLS an
        base = base.replace("http://", "https://", 1)
    return account_page(
        request, "account_link.html", link=f"{base}admin/invite/{token}", who=who, is_reset=is_reset
    )


def _invite_form(request: Request, values, errors=None, rejected: AttemptRejected | None = None) -> Response:
    return account_page(
        request,
        "account_invite.html",
        values=values,
        errors=errors,
        rejected=rejected,
        roles=ROLES,
        role_hints=ROLE_HINTS,
    )


@router.get("/invite", response_class=HTMLResponse)
def invite_form(request: Request, _: OwnerSessionDep) -> Response:
    _acting(request)
    return _invite_form(request, {"role": Role.staff.value})


@router.post("/invite", dependencies=[Depends(require_csrf)])
def invite(request: Request, _: OwnerSessionDep, admins: AdminRepositoryDep, form: FormDep) -> Response:
    by = _acting(request)
    read = FormReader(form)
    email = account_email(read)
    if form.get("role") not in ROLES:
        read.fail("role", "Bitte eine Rolle wählen.")
    if read.errors:
        return _invite_form(request, form, read.errors)
    try:
        check_own_password(request, current_admin(request), form.get("password", ""))
        token = admins.invite(email, Role(form["role"]), by)
    except AttemptRejected as rejected:
        return _invite_form(request, form, rejected=rejected)
    except EmailTaken:
        return _invite_form(request, form, {"login_email": ADDRESS_TAKEN})
    except TooManyAccounts:
        message = f"Es gibt schon {MAX_ACCOUNTS} Konten und Einladungen, mehr geht nicht."
        return _invite_form(request, form, {"login_email": message})
    except NotAllowed as error:
        raise OwnerRequired from error
    return _link_page(request, token, email, is_reset=False)


@router.post("/invitations/{link_id}/withdraw", dependencies=[Depends(require_csrf)])
def withdraw_invitation(
    request: Request, _: OwnerSessionDep, admins: AdminRepositoryDep, link_id: UUID
) -> Response:
    by = _acting(request)
    try:
        admins.withdraw_invitation(link_id, by)
    except LookupError as error:
        message = "Diese Einladung gibt es nicht mehr. Vielleicht wurde sie gerade angenommen."
        raise HTTPException(404, message) from error
    except NotAllowed as error:
        raise OwnerRequired from error
    return _to(f"{ACCOUNTS_PATH}?saved=withdrawn")


@router.post("/{admin_id}/reset/withdraw", dependencies=[Depends(require_csrf)])
def withdraw_reset(
    request: Request, _: OwnerSessionDep, admins: AdminRepositoryDep, admin_id: UUID
) -> Response:
    by = _acting(request)
    try:
        admins.withdraw_reset(admin_id, by)
    except LookupError as error:
        message = "Diesen Link gibt es nicht mehr. Vielleicht wurde er gerade benutzt."
        raise HTTPException(404, message) from error
    except NotAllowed as error:
        raise OwnerRequired from error
    return _to(f"{ACCOUNTS_PATH}/{admin_id}?saved=reset_withdrawn")


# --- Ein Konto ändern ---


class Change(StrEnum):
    role = "role"
    block = "block"
    unblock = "unblock"
    reset = "reset"
    delete = "delete"


# Was sich schwer zurücknehmen lässt oder Rechte gibt, verlangt das eigene Passwort
NEEDS_PASSWORD = {Change.role, Change.reset, Change.delete}


def _find(admins: AdminRepository, admin_id: UUID) -> Admin:
    admin = admins.get(admin_id)
    if admin is None:
        raise HTTPException(404, "Dieses Konto gibt es nicht mehr.")
    return admin


def _other_role(admin: Admin) -> Role:
    return Role.staff if admin.is_owner else Role.owner


@router.get("/{admin_id}", response_class=HTMLResponse)
def account_detail(
    request: Request, _: OwnerSessionDep, admins: AdminRepositoryDep, admin_id: UUID, saved: str = ""
) -> Response:
    own_id = _acting(request)
    admin = _find(admins, admin_id)
    reset = next((link for link in admins.open_resets() if link.admin_id == admin_id), None)
    return account_page(
        request,
        "account.html",
        reset_until=german_moment(reset.expires_at) if reset else "",
        account=_state(admin),
        created=german_moment(admin.created_at),
        is_own=admin_id == own_id,
        other_role=ROLES[_other_role(admin).value],
        role_hint=ROLE_HINTS[admin.role.value],
        message=SAVED.get(saved, ""),
    )


def _confirm(
    request: Request, admin: Admin, change: Change, rejected: AttemptRejected | None = None
) -> Response:
    return account_page(
        request,
        "account_confirm.html",
        rejected=rejected,
        account=_state(admin),
        change=change.value,
        needs_password=change in NEEDS_PASSWORD,
        new_role=_other_role(admin).value,
        new_role_name=ROLES[_other_role(admin).value],
        role_hint=ROLE_HINTS[_other_role(admin).value],
    )


@router.get("/{admin_id}/{change}", response_class=HTMLResponse)
def confirm_change(
    request: Request, _: OwnerSessionDep, admins: AdminRepositoryDep, admin_id: UUID, change: Change
) -> Response:
    own_id = _acting(request)
    admin = _find(admins, admin_id)
    if admin_id == own_id or (change is Change.reset and admin.blocked_at):
        return _to(f"{ACCOUNTS_PATH}/{admin_id}")
    return _confirm(request, admin, change)


@router.post("/{admin_id}/{change}", dependencies=[Depends(require_csrf)])
def change_account(
    request: Request,
    _: OwnerSessionDep,
    admins: AdminRepositoryDep,
    form: FormDep,
    admin_id: UUID,
    change: Change,
) -> Response:
    by = _acting(request)
    admin = _find(admins, admin_id)
    detail = f"{ACCOUNTS_PATH}/{admin_id}"
    if change is Change.role and form.get("role") not in ROLES:
        raise HTTPException(400, "Die neue Rolle fehlt. Öffne das Konto noch einmal. Geändert wurde nichts.")
    try:
        if change in NEEDS_PASSWORD:
            check_own_password(request, current_admin(request), form.get("password", ""))
        match change:
            case Change.role:
                # Die Rolle steht im Formular: Ein zweites Absenden dreht sie nicht wieder zurück
                admins.set_role(admin_id, Role(form["role"]), by)
            case Change.block:
                admins.block(admin_id, by)
            case Change.unblock:
                admins.unblock(admin_id, by)
            case Change.reset:
                if admin.blocked_at:
                    return _to(detail)
                return _link_page(request, admins.create_reset(admin_id, by), admin.name, is_reset=True)
            case Change.delete:
                admins.delete(admin_id, by)
                return _to(f"{ACCOUNTS_PATH}?saved=delete")
    except AttemptRejected as rejected:
        return _confirm(request, admin, change, rejected)
    except LookupError as error:
        raise HTTPException(404, "Dieses Konto gibt es nicht mehr.") from error
    except (OwnAccount, LastOwner):
        return _to(detail)
    except NotAllowed as error:
        raise OwnerRequired from error
    return _to(f"{detail}?saved={change.value}")
