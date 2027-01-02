"""Seite „Konten“ der Verwaltung: erstes Konto anlegen, einladen, Rollen, sperren (FR-18.10)."""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..admins.models import AccountsExist
from ..deps import AdminRepositoryDep, SecondFactorDep, SettingsDep
from ..mail_address import MAIL_ADDRESS_HINT, is_mail_address
from ..schools.forms import FormReader
from .auth import LOGIN_PATH, OwnerSessionDep, has_accounts, start_account_session
from .csrf import require_csrf
from .routes_auth import AttemptRejected, check_code, check_password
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
    request: Request, _: OwnerSessionDep, admins: AdminRepositoryDep, form: FormDep
) -> Response:
    if has_accounts(request):
        return _to(ACCOUNTS_PATH)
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
        message="Dein Konto ist angelegt. Melde dich ab jetzt mit deiner E-Mail-Adresse an.",
        target=ACCOUNTS_PATH,
        nav="settings",
    )


# --- Liste ---


@router.get("", response_class=HTMLResponse)
def account_list(request: Request, _: OwnerSessionDep) -> Response:
    if not has_accounts(request):
        return _to(FIRST_PATH)
    return account_page(request, "accounts.html")
