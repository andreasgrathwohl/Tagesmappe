"""Einstellungen zu Rechnungen: Absender, Steuerart, Preise, Zahlungsziel, Umsatz außerhalb (FR-18.8)."""

from collections.abc import Mapping
from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..audit import AuditEntry
from ..invoices.forms import (
    MAX_DUE_DAYS,
    MAX_TIERS,
    TIER_LABELS,
    grouped_iban,
    input_number,
    parse_due_days,
    parse_pricing,
    parse_revenue,
    parse_seller,
    parse_tax_mode,
    pricing_values,
    seller_values,
)
from ..invoices.models import OrderStatus
from ..invoices.repository import InvoiceRepository, TaxModeLocked
from ..schools.forms import MIN_YEAR
from ..schools.models import german_day
from .auth import AdminSessionDep
from .csrf import require_csrf
from .order_view import (
    BILLING_SETTINGS_PATH,
    ORDER_STATES,
    TAX_MODES,
    backup_problem,
    german_moment,
    order_title,
)
from .routes_orders import InvoicesDep
from .routes_schools import FormDep, _page, _today

router = APIRouter(prefix=BILLING_SETTINGS_PATH, tags=["admin"])

SAVED = {
    "seller": "Gespeichert: Absender.",
    "tax_mode": "Gespeichert: Steuerart.",
    "pricing": "Gespeichert: Preisstaffel. Sie gilt für neue Aufträge.",
    "due_days": "Gespeichert: Zahlungsziel.",
    "revenue": "Gespeichert: Umsatz außerhalb.",
}

# Protokollierte Änderungen; ``{}`` steht für den Gegenstand, ein Jahr oder einen Tag
ACTIONS = {
    "seller_changed": "Absender geändert",
    "tax_mode_changed": "Steuerart ab {} eingetragen",
    "pricing_changed": "Preisstaffel geändert",
    "due_days_changed": "Zahlungsziel geändert",
    "external_revenue_changed": "Umsatz außerhalb für {} geändert",
}
LOG_ENTRIES = 20


def _log_text(entry: AuditEntry) -> str:
    subject = entry.subject
    if entry.action == "tax_mode_changed":
        subject = german_day(date.fromisoformat(subject))
    return ACTIONS[entry.action].format(subject)


def _settings_page(request: Request, template: str, **context: object) -> Response:
    return _page(request, template, nav="settings", **context)


def _saved(what: str) -> Response:
    return RedirectResponse(f"{BILLING_SETTINGS_PATH}?saved={what}", status_code=303)


def _tiers(invoices: InvoiceRepository) -> list[tuple[str, object]]:
    rows, lower = [], 1
    for tier in invoices.get_pricing()[0]:
        if tier.up_to is None:
            name = f"ab Code {lower}"
        else:
            name = f"Code {lower}" if tier.up_to == lower else f"Codes {lower} bis {tier.up_to}"
            lower = tier.up_to + 1
        rows.append((name, tier.price))
    return rows


def _quotes_with_other_tax(invoices: InvoiceRepository, today: date) -> dict[str, list[dict[str, object]]]:
    """Offene Angebote, deren Rechnung eine andere Steuerart hätte: schon heute oder ab einer Umstellung."""
    current = invoices.tax_mode_on(today)
    planned = [(day, mode) for day, mode in invoices.list_tax_modes() if day > today]
    outdated, affected = [], []
    for order in invoices.list_orders():
        quoted = order.quote_tax_mode
        if order.status not in (OrderStatus.quoted, OrderStatus.confirmed) or quoted is None:
            continue
        row = {
            "id": order.id,
            "title": order_title(order),
            "details": order.quote_number,
            "state_key": order.status.value,
            "state": ORDER_STATES[order.status],
        }
        if quoted != current:
            outdated.append(row)
        elif change := next((day for day, mode in planned if mode != quoted), None):
            affected.append(row | {"details": f"{order.quote_number} · betroffen ab {german_day(change)}"})
    return {"outdated_quotes": outdated, "affected_quotes": affected}


@router.get("", response_class=HTMLResponse)
def billing_settings(
    request: Request, _: AdminSessionDep, invoices: InvoicesDep, saved: str | None = None
) -> Response:
    today = _today(request)
    seller = invoices.get_seller()
    last_backup = request.app.state.backup_runner.last_success
    return _settings_page(
        request,
        "billing_settings.html",
        message=SAVED.get(saved or "", ""),
        seller=seller,
        iban=grouped_iban(seller.iban) if seller else "",
        tax_mode=TAX_MODES[invoices.tax_mode_on(today)],
        tax_modes=[
            (german_day(day), TAX_MODES[mode], day > today) for day, mode in invoices.list_tax_modes()
        ],
        **_quotes_with_other_tax(invoices, today),
        tiers=_tiers(invoices),
        minimum=invoices.get_pricing()[1],
        due_days=invoices.get_due_days(),
        last_backup=german_moment(last_backup) if last_backup else "",
        backup_problem=backup_problem(request),
        backup_configured=request.app.state.settings.backup_dir is not None,
        revenue=[(year, invoices.external_revenue(year)) for year in (today.year, today.year - 1)],
        log=[
            (german_moment(entry.at), _log_text(entry))
            for entry in invoices.list_log(LOG_ENTRIES, actions=ACTIONS)
        ],
    )


# --- Absender ---


def _seller_form(
    request: Request, values: Mapping[str, str], errors: Mapping[str, str] | None = None
) -> Response:
    return _settings_page(request, "seller_form.html", values=values, errors=errors)


@router.get("/seller", response_class=HTMLResponse)
def edit_seller(request: Request, _: AdminSessionDep, invoices: InvoicesDep) -> Response:
    seller = invoices.get_seller()
    return _seller_form(request, seller_values(seller) if seller else {})


@router.post("/seller", dependencies=[Depends(require_csrf)])
def update_seller(request: Request, _: AdminSessionDep, invoices: InvoicesDep, form: FormDep) -> Response:
    seller, errors = parse_seller(form)
    if seller is None:
        return _seller_form(request, form, errors)
    invoices.set_seller(seller)
    return _saved("seller")


# --- Steuerart ---


def _tax_mode_form(
    request: Request, values: Mapping[str, str], errors: Mapping[str, str] | None = None
) -> Response:
    return _settings_page(request, "tax_mode_form.html", values=values, errors=errors, modes=TAX_MODES)


@router.get("/tax-mode", response_class=HTMLResponse)
def edit_tax_mode(request: Request, _: AdminSessionDep, invoices: InvoicesDep) -> Response:
    today = _today(request)
    return _tax_mode_form(request, {"valid_from": today.isoformat(), "mode": invoices.tax_mode_on(today)})


@router.post("/tax-mode", dependencies=[Depends(require_csrf)])
def update_tax_mode(request: Request, _: AdminSessionDep, invoices: InvoicesDep, form: FormDep) -> Response:
    parsed, errors = parse_tax_mode(form)
    if parsed is None:
        return _tax_mode_form(request, form, errors)
    try:
        invoices.add_tax_mode(*parsed)
    except TaxModeLocked as error:
        return _tax_mode_form(request, form, {"valid_from": str(error)})
    return _saved("tax_mode")


# --- Preisstaffel ---


def _pricing_form(
    request: Request, values: Mapping[str, str], errors: Mapping[str, str] | None = None
) -> Response:
    return _settings_page(
        request, "pricing_form.html", values=values, errors=errors, labels=TIER_LABELS, tier_count=MAX_TIERS
    )


@router.get("/pricing", response_class=HTMLResponse)
def edit_pricing(request: Request, _: AdminSessionDep, invoices: InvoicesDep) -> Response:
    return _pricing_form(request, pricing_values(*invoices.get_pricing()))


@router.post("/pricing", dependencies=[Depends(require_csrf)])
def update_pricing(request: Request, _: AdminSessionDep, invoices: InvoicesDep, form: FormDep) -> Response:
    parsed, errors = parse_pricing(form)
    if parsed is None:
        return _pricing_form(request, form, errors)
    invoices.set_pricing(*parsed)
    return _saved("pricing")


# --- Zahlungsziel ---


def _due_days_form(
    request: Request, values: Mapping[str, str], errors: Mapping[str, str] | None = None
) -> Response:
    return _settings_page(
        request, "due_days_form.html", values=values, errors=errors, max_due_days=MAX_DUE_DAYS
    )


@router.get("/due-days", response_class=HTMLResponse)
def edit_due_days(request: Request, _: AdminSessionDep, invoices: InvoicesDep) -> Response:
    return _due_days_form(request, {"due_days": str(invoices.get_due_days())})


@router.post("/due-days", dependencies=[Depends(require_csrf)])
def update_due_days(request: Request, _: AdminSessionDep, invoices: InvoicesDep, form: FormDep) -> Response:
    days, errors = parse_due_days(form)
    if days is None:
        return _due_days_form(request, form, errors)
    invoices.set_due_days(days)
    return _saved("due_days")


# --- Umsatz außerhalb ---


def _known_year(request: Request, year: str) -> int:
    """Kein künftiges Jahr: Dort gibt es noch keinen Umsatz."""
    if not (year.isascii() and year.isdigit() and MIN_YEAR <= int(year[:5]) <= _today(request).year):
        raise HTTPException(status_code=404)
    return int(year)


def _revenue_form(
    request: Request, year: int, values: Mapping[str, str], errors: Mapping[str, str] | None = None
) -> Response:
    return _settings_page(request, "revenue_form.html", values=values, errors=errors, year=year)


@router.get("/revenue/{year}", response_class=HTMLResponse)
def edit_revenue(request: Request, year: str, _: AdminSessionDep, invoices: InvoicesDep) -> Response:
    known = _known_year(request, year)
    return _revenue_form(request, known, {"amount": input_number(invoices.external_revenue(known), 2)})


@router.post("/revenue/{year}", dependencies=[Depends(require_csrf)])
def update_revenue(
    request: Request, year: str, _: AdminSessionDep, invoices: InvoicesDep, form: FormDep
) -> Response:
    known = _known_year(request, year)
    amount, errors = parse_revenue(form)
    if amount is None:
        return _revenue_form(request, known, form, errors)
    invoices.set_external_revenue(known, amount)
    return _saved("revenue")
