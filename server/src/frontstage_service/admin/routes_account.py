"""Mein Konto: Passwort, Wiederherstellungscodes und Telefon ändern (FR-18.10)."""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..admins.models import Admin
from ..deps import AdminRepositoryDep
from .auth import AccountDep, start_account_session
from .csrf import require_csrf
from .order_view import german_moment
from .routes_accounts import ROLE_HINTS, ROLES
from .routes_auth import AttemptRejected, check_code, check_own_password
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

ACCOUNT_PATH = "/admin/account"
PHONE_PATH = f"{ACCOUNT_PATH}/phone"
router = APIRouter(prefix=ACCOUNT_PATH, tags=["admin"])


def _to(path: str) -> Response:
    return RedirectResponse(path, status_code=303)


def _page(request: Request, template: str, **context: object) -> Response:
    return account_page(request, template, nav="account", **context)


@router.get("", response_class=HTMLResponse)
def my_account(request: Request, admin: AccountDep, saved: str = "") -> Response:
    return _page(
        request,
        "my_account.html",
        role=ROLES[admin.role.value],
        role_hint=ROLE_HINTS[admin.role.value],
        last_login=german_moment(admin.last_login_at) if admin.last_login_at else "",
        message="Neues Passwort gespeichert. Andere Geräte sind abgemeldet." if saved == "password" else "",
    )


# --- Passwort ---


@router.get("/password", response_class=HTMLResponse)
def password_form(request: Request, _: AccountDep) -> Response:
    return _page(request, "my_password.html")


@router.post("/password", dependencies=[Depends(require_csrf)])
def change_password(
    request: Request, admin: AccountDep, admins: AdminRepositoryDep, form: FormDep
) -> Response:
    if errors := check_new_password(form, admin.name, admin.email):
        return _page(request, "my_password.html", errors=errors)
    try:
        # Passwort zuerst: Ein falsches soll keinen Code verbrauchen
        check_own_password(request, admin, form.get("password", ""))
        check_code(request, lambda: admins.verify_code(admin.id, form.get("code", "")), str(admin.id))
        password_hash = hashed_password(request, form["new_password"])
    except AttemptRejected as rejected:
        return _page(request, "my_password.html", rejected=rejected)
    start_account_session(request, admins.change_password(admin.id, password_hash))
    return _to(f"{ACCOUNT_PATH}?saved=password")


# --- Wiederherstellungscodes ---


@router.get("/recovery-codes", response_class=HTMLResponse)
def recovery_form(request: Request, _: AccountDep) -> Response:
    return _page(request, "my_codes.html")


@router.post("/recovery-codes", dependencies=[Depends(require_csrf)])
def renew_recovery_codes(
    request: Request, admin: AccountDep, admins: AdminRepositoryDep, form: FormDep
) -> Response:
    try:
        check_code(request, lambda: admins.verify_code(admin.id, form.get("code", "")), str(admin.id))
    except AttemptRejected as rejected:
        return _page(request, "my_codes.html", rejected=rejected)
    return recovery_page(
        request,
        admins.renew_recovery_codes(admin.id),
        message="Du hast zehn neue Codes.",
        target=ACCOUNT_PATH,
        nav="account",
    )


# --- Neues Telefon ---


def _purpose(admin: Admin) -> str:
    return f"phone:{admin.id}"


def _phone_code(
    request: Request, admin: Admin, draft: Draft, rejected: AttemptRejected | None = None
) -> Response:
    return code_step(
        request,
        draft,
        admin.email,
        action=f"{PHONE_PATH}/code",
        button="Telefon verbinden",
        cancel=ACCOUNT_PATH,
        nav="account",
        rejected=rejected,
    )


@router.get("/phone", response_class=HTMLResponse)
def phone_form(request: Request, _: AccountDep, expired: str = "") -> Response:
    return _page(request, "my_phone.html", expired=expired == "1")


@router.post("/phone", dependencies=[Depends(require_csrf)])
def prepare_phone(request: Request, admin: AccountDep, admins: AdminRepositoryDep, form: FormDep) -> Response:
    try:
        check_own_password(request, admin, form.get("password", ""))
        check_code(request, lambda: admins.verify_code(admin.id, form.get("code", "")), str(admin.id))
    except AttemptRejected as rejected:
        return _page(request, "my_phone.html", rejected=rejected)
    save_draft(request, _purpose(admin))
    return _to(f"{PHONE_PATH}/code")


@router.get("/phone/code", response_class=HTMLResponse)
def phone_code(request: Request, admin: AccountDep) -> Response:
    draft = load_draft(request, _purpose(admin))
    return _phone_code(request, admin, draft) if draft else _to(f"{PHONE_PATH}?expired=1")


@router.post("/phone/code", dependencies=[Depends(require_csrf)])
def connect_phone(request: Request, admin: AccountDep, admins: AdminRepositoryDep, form: FormDep) -> Response:
    draft = load_draft(request, _purpose(admin))
    if draft is None:
        return _to(f"{PHONE_PATH}?expired=1")
    try:
        changed, codes = confirm_code(
            request,
            lambda: admins.change_phone(admin.id, draft.secret, form.get("code", "")),
            str(admin.id),
        )
    except AttemptRejected as rejected:
        return _phone_code(request, admin, draft, rejected)
    start_account_session(request, changed)
    return recovery_page(
        request,
        codes,
        message="Dein neues Telefon ist verbunden. Das alte gilt nicht mehr, lösch dort den Eintrag.",
        target=ACCOUNT_PATH,
        nav="account",
    )
