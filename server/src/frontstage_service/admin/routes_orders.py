"""Seiten zu Aufträgen: anlegen, ändern, anbieten, annehmen und ablehnen (FR-18.8).

Jeder Zustand hat genau eine Hauptaktion. Annehmen und Ablehnen zeigen vorher, was aus der Lizenz wird; die
Regeln dafür stehen allein im Repository. Weiterleitungen nennen nur Kennungen.
"""

import sqlite3
from collections.abc import Mapping
from datetime import date, timedelta
from decimal import Decimal
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import InvoiceRepositoryDep, SecondFactorDep
from ..invoices.forms import (
    LINE_LABELS,
    MAX_LINES,
    NewOrder,
    line_values,
    order_values,
    parse_new_order,
    parse_order,
    parse_quote,
    used_lines,
)
from ..invoices.models import UNITS, LicensePreview, Order, OrderContent, OrderStatus, totals
from ..invoices.pdf import draft_pdf, quote_pdf
from ..invoices.pricing import suggest_lines
from ..invoices.repository import DamagedInvoice, DamagedOrder, InvoiceRepository, OrderLocked
from ..schools.forms import MAX_SEATS
from ..schools.models import School, SchoolLicense, default_license_end
from ..schools.repository import SchoolRepository
from .auth import AdminSessionDep, is_logged_in
from .csrf import csrf_token, require_csrf
from .order_view import (
    BILLING_SETTINGS_PATH,
    INVOICES_PATH,
    OPEN_STATES,
    ORDER_STATES,
    ORDERS_PATH,
    TAX_MODES,
    Problem,
    amount_rows,
    codes,
    german_day,
    order_document,
    order_title,
    paid_by_minimum,
    pdf_download,
    readable_party,
    render_problem,
)
from .routes_feedback import NO_STORE, _uuid_or_404
from .routes_schools import (
    SCHOOLS_PATH,
    FormDep,
    SchoolsDep,
    _leave_to,
    _no_school,
    _page,
    _require_factor,
    _school_or_404,
    _today,
)
from .templating import templates

router = APIRouter(prefix="/admin", tags=["admin"])

# So lange gilt ein Angebot, wenn nichts anderes eingetragen wird
QUOTE_DAYS = 30
SAVED = {
    "order": "Der Auftrag ist gespeichert.",
    "quote": "Das Angebot ist erstellt.",
    "confirm": "Der Auftrag ist angenommen.",
    "decline": "Der Auftrag ist abgelehnt.",
}
STALE = "Der Auftrag war inzwischen in einem anderen Zustand. Hier siehst du den jetzigen Stand."


def require_invoices(_: SchoolsDep, invoices: InvoiceRepositoryDep) -> InvoiceRepository:
    """Zugang wie bei den Schulen."""
    assert invoices is not None  # noqa: S101 – ohne DATA_KEY hat ``require_schools`` schon umgeleitet
    return invoices


InvoicesDep = Annotated[InvoiceRepository, Depends(require_invoices)]


# --- Zugriff ---


def _order_path(order: Order, step: str = "") -> str:
    return f"{ORDERS_PATH}/{order.id}{step}"


def _order_or_404(invoices: InvoiceRepository, order_id: str) -> Order:
    order = invoices.get_order(_uuid_or_404(order_id))
    if order is None:
        raise HTTPException(status_code=404, detail="Auftrag nicht gefunden.")
    return order


def _school_of(schools: SchoolRepository, order: Order) -> School:
    school = schools.get_school(order.school_id)
    if school is None:
        raise _no_school()  # eben gelöscht
    return school


def _stale(order: Order) -> HTTPException:
    return _leave_to(_order_path(order, "?stale=1"))


def _order_in(invoices: InvoiceRepository, order_id: str, *states: OrderStatus) -> Order:
    """Der Auftrag, wenn er in einem dieser Zustände ist; sonst zurück auf seine Seite."""
    order = _order_or_404(invoices, order_id)
    if order.status not in states:
        raise _stale(order)
    return order


def _content(order: Order) -> OrderContent:
    if order.content is None:
        raise DamagedOrder(f"Auftrag {order.id} ist beschädigt.", order.id)
    return order.content


def _saved(order: Order, what: str) -> Response:
    return RedirectResponse(_order_path(order, f"?saved={what}"), status_code=303)


def damaged_order_page(request: Request, exc: DamagedOrder) -> Response:
    """Für ``DamagedOrder`` aus jeder Route: führt zum beschädigten Auftrag, nicht zum angeklickten."""
    return templates.TemplateResponse(
        request,
        "admin/error.html",
        {
            "csrf_token": csrf_token(request),
            "logged_in": is_logged_in(request),
            "nav": "schools",
            "heading": "Ein Auftrag ist beschädigt",
            "message": "Ein Auftrag dieser Schule ist beschädigt und nicht lesbar. Solange das so ist, "
            "lässt sich nicht ausrechnen, was aus der Lizenz wird. Es wurde nichts geändert. "
            "Trag den beschädigten Auftrag neu ein und versuch es dann noch einmal.",
            "target": f"{ORDERS_PATH}/{exc.order_id}",
            "target_label": "Zum beschädigten Auftrag",
        },
        status_code=409,
        headers=NO_STORE,
    )


# --- Neuer Auftrag ---


def _suggested(invoices: InvoiceRepository, school: School, wanted: NewOrder) -> OrderContent:
    """Auftrag mit vorgeschlagenen Positionen; ``DamagedInvoice``, wenn eine frühere Rechnung unlesbar ist."""
    tiers, minimum = invoices.get_pricing()
    billed_seats, billed_surcharge = invoices.billed(school.id, wanted.ends_on)
    lines, surcharge = suggest_lines(
        tiers, minimum, wanted.seats, billed_seats=billed_seats, billed_surcharge=billed_surcharge
    )
    return OrderContent(
        lines=lines,
        discount_percent=Decimal(0),
        seats=wanted.seats,
        starts_on=wanted.starts_on,
        ends_on=wanted.ends_on,
        surcharge=surcharge,
        note="",
    )


NO_SUGGESTION = Problem(
    "Die Positionen lassen sich nicht vorschlagen: Eine frühere Rechnung dieser Schule ist nicht lesbar. "
    "Ohne sie ist offen, welche Codes schon berechnet sind."
)


def _default_term(school: School, today: date) -> NewOrder:
    """Bis zum Ende der laufenden Lizenz, sonst bis zum nächsten 31. Juli; ``seats`` bleibt offen (0)."""
    term = school.license
    if term is None or term.ends_on < today:
        return NewOrder(0, today, default_license_end(today))
    return NewOrder(0, max(today, term.starts_on), term.ends_on)


def _open_orders(invoices: InvoiceRepository, school: School, ends_on: date) -> list[Order]:
    return [
        order
        for order in invoices.list_orders(school.id)
        if order.status in OPEN_STATES and order.content and order.content.ends_on == ends_on
    ]


def _new_order_page(
    request: Request,
    invoices: InvoiceRepository,
    school: School,
    values: Mapping[str, str],
    ends_on: date | None,
    *,
    errors: Mapping[str, str] | None = None,
    problem: Problem | None = None,
) -> Response:
    """``ends_on``: für welches Ende die Seite offene Aufträge nennt."""
    return _page(
        request,
        "order_new.html",
        errors=errors,
        status_code=409 if problem else 200,
        school=school,
        values=values,
        problem=problem,
        seen_end=ends_on.isoformat() if ends_on else "",
        period_end=german_day(ends_on) if ends_on else "",
        open_orders=[
            {"id": order.id, "title": order_title(order), "codes": codes(order.content.seats)}
            for order in (_open_orders(invoices, school, ends_on) if ends_on else [])
        ],
    )


@router.get("/schools/{school_id}/orders/new", response_class=HTMLResponse)
def new_order(
    request: Request,
    school_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    factor: SecondFactorDep,
) -> Response:
    _require_factor(factor)
    school = _school_or_404(schools, school_id)
    term = _default_term(school, _today(request))
    values = {"starts_on": term.starts_on.isoformat(), "ends_on": term.ends_on.isoformat()}
    return _new_order_page(request, invoices, school, values, term.ends_on)


@router.post("/schools/{school_id}/orders/new", dependencies=[Depends(require_csrf)])
def create_order(
    request: Request,
    school_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    factor: SecondFactorDep,
    form: FormDep,
) -> Response:
    _require_factor(factor)
    school = _school_or_404(schools, school_id)
    wanted, errors = parse_new_order(form)
    if wanted is None:
        return _new_order_page(request, invoices, school, form, None, errors=errors)
    # Zu einem anderen Ende gewechselt, für das es schon einen offenen Auftrag gibt: erst darauf hinweisen
    if form.get("seen_end") != wanted.ends_on.isoformat() and _open_orders(invoices, school, wanted.ends_on):
        return _new_order_page(request, invoices, school, form, wanted.ends_on)
    try:
        order = invoices.create_order(school.id, _suggested(invoices, school, wanted))
    except DamagedInvoice:
        return _new_order_page(request, invoices, school, form, wanted.ends_on, problem=NO_SUGGESTION)
    except sqlite3.IntegrityError:
        raise _no_school() from None  # inzwischen gelöscht
    return RedirectResponse(_order_path(order, "/edit"), status_code=303)


# --- Ansehen ---


def _order_page(
    request: Request,
    invoices: InvoiceRepository,
    schools: SchoolRepository,
    order: Order,
    *,
    message: str = "",
    repaired: bool = False,
    problem: Problem | None = None,
) -> Response:
    school = _school_of(schools, order)
    invoice = invoices.find_invoice_for_order(order.id) if order.status == OrderStatus.invoiced else None
    content = order.content
    mode = invoice.tax_mode if invoice else invoices.tax_mode_on(_today(request))
    return _page(
        request,
        "order.html",
        status_code=409 if problem else 200,
        school=school,
        order=order,
        title=order_title(order),
        content=content,
        state=ORDER_STATES[order.status],
        units=UNITS,
        amounts=amount_rows(content, mode) if content else [],
        tax_mode=TAX_MODES[mode],
        paid_by_minimum=content is not None and paid_by_minimum(content),
        party=readable_party(schools, school),
        invoice_path=f"{INVOICES_PATH}/{invoice.id}" if invoice else "",
        invoice_number=invoice.number if invoice else "",
        # Mit der alten Steuerart stimmt der Betrag des Angebots nicht mehr
        quote_tax_changed=order.status in (OrderStatus.quoted, OrderStatus.confirmed)
        and order.quote_tax_mode not in (None, mode),
        message=message,
        repaired=repaired,
        problem=problem,
    )


@router.get("/orders/{order_id}", response_class=HTMLResponse)
def order_detail(
    request: Request,
    order_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    saved: str | None = None,
    stale: str | None = None,
) -> Response:
    message = STALE if stale else SAVED.get(saved or "", "")
    order = _order_or_404(invoices, order_id)
    return _order_page(request, invoices, schools, order, message=message, repaired=saved == "repaired")


@router.get("/orders/{order_id}/draft.pdf")
def order_preview(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    order = _order_or_404(invoices, order_id)
    _content(order)
    today = _today(request)
    party = readable_party(schools, _school_of(schools, order))
    document = order_document(invoices, order, party, "", today)
    try:
        pdf = draft_pdf(document, request.app.state.clock())
    except ValueError:  # nie ins Log: Die Meldung kann Inhalte nennen
        problem = render_problem("Die Vorschau lässt sich nicht erzeugen.", document)
        return _order_page(request, invoices, schools, order, problem=problem)
    return pdf_download(pdf, f"Entwurf-{today.isoformat()}.pdf")


# --- Ändern ---


def _edit_page(
    request: Request,
    invoices: InvoiceRepository,
    school: School,
    order: Order,
    values: Mapping[str, str],
    *,
    errors: Mapping[str, str] | None = None,
    suggested: bool = False,
    problem: Problem | None = None,
) -> Response:
    # Alles bis zur letzten ausgefüllten Zeile und eine freie; der Rest ist zugeklappt
    shown = min(max(used_lines(values), default=0) + 1, MAX_LINES)
    stored = order.content
    return _page(
        request,
        "order_form.html",
        errors=errors,
        status_code=409 if problem else 200,
        school=school,
        order=order,
        title=order_title(order),
        values=values,
        labels=LINE_LABELS,
        units=UNITS,
        shown=shown,
        line_count=MAX_LINES,
        stored_total=totals(stored, invoices.tax_mode_on(_today(request))).gross if stored else None,
        paid_by_minimum=stored is not None and not suggested and paid_by_minimum(stored),
        suggested=suggested,
        problem=problem,
    )


@router.get("/orders/{order_id}/edit", response_class=HTMLResponse)
def edit_order(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    order = _order_in(invoices, order_id, *(set(OrderStatus) - {OrderStatus.invoiced}))
    school = _school_of(schools, order)
    if order.content:
        values = order_values(order.content)
    else:
        term = _default_term(school, _today(request))
        values = {"starts_on": term.starts_on.isoformat(), "ends_on": term.ends_on.isoformat()}
    return _edit_page(request, invoices, school, order, values)


@router.post("/orders/{order_id}/edit", dependencies=[Depends(require_csrf)])
def update_order(
    request: Request,
    order_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    form: FormDep,
) -> Response:
    """Speichern oder, mit ``action=suggest``, nur neue Positionen ins Formular setzen."""
    order = _order_in(invoices, order_id, *(set(OrderStatus) - {OrderStatus.invoiced}))
    school = _school_of(schools, order)
    if form.get("action") == "suggest":
        wanted, errors = parse_new_order(form)
        if wanted is None:
            return _edit_page(request, invoices, school, order, form, errors=errors)
        try:
            lines = _suggested(invoices, school, wanted).lines
        except DamagedInvoice:
            return _edit_page(request, invoices, school, order, form, problem=NO_SUGGESTION)
        kept = {key: value for key, value in form.items() if key not in LINE_LABELS}
        return _edit_page(request, invoices, school, order, kept | line_values(lines), suggested=True)
    content, errors = parse_order(form)
    if content is None:
        return _edit_page(request, invoices, school, order, form, errors=errors)
    # Ohne Änderung bleibt das Angebot gültig. Angenommenes und Abgelehntes öffnet Speichern immer wieder
    if content != order.content or order.status not in (OrderStatus.draft, OrderStatus.quoted):
        try:
            invoices.update_order(order.id, content)
        except OrderLocked:
            raise _stale(order) from None
    return _saved(order, "repaired" if order.damaged else "order")


# --- Angebot ---


def _quote_page(
    request: Request,
    invoices: InvoiceRepository,
    school: School,
    order: Order,
    values: Mapping[str, str],
    *,
    party_known: bool,
    errors: Mapping[str, str] | None = None,
    problem: Problem | None = None,
    refused: bool = False,
) -> Response:
    missing = []
    if invoices.get_seller() is None:
        missing.append(Problem("Dein Absender", f"{BILLING_SETTINGS_PATH}/seller", "Absender eintragen"))
    if not party_known:
        missing.append(
            Problem("Der Rechnungsempfänger", f"{SCHOOLS_PATH}/{school.id}/billing", "Empfänger festlegen")
        )
    return _page(
        request,
        "order_quote.html",
        errors=errors,
        status_code=409 if problem or refused else 200,
        order=order,
        title=order_title(order),
        values=values,
        missing=missing,
        problem=problem,
    )


@router.get("/orders/{order_id}/quote", response_class=HTMLResponse)
def quote_form(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    order = _order_in(invoices, order_id, OrderStatus.draft)
    _content(order)
    school = _school_of(schools, order)
    values = {"valid_until": (_today(request) + timedelta(days=QUOTE_DAYS)).isoformat()}
    known = readable_party(schools, school) is not None
    return _quote_page(request, invoices, school, order, values, party_known=known)


@router.post("/orders/{order_id}/quote", dependencies=[Depends(require_csrf)])
def create_quote(
    request: Request,
    order_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    form: FormDep,
) -> Response:
    order = _order_in(invoices, order_id, OrderStatus.draft)
    _content(order)
    school = _school_of(schools, order)
    party = readable_party(schools, school)
    if party is None or invoices.get_seller() is None:
        known = party is not None
        return _quote_page(request, invoices, school, order, form, party_known=known, refused=True)
    today = _today(request)
    valid_until, errors = parse_quote(form, today)
    if valid_until is None:
        return _quote_page(request, invoices, school, order, form, party_known=True, errors=errors)

    def render(number: str) -> bytes:
        # In der Transaktion neu gelesen: Angeboten wird, was jetzt gespeichert ist
        document = order_document(invoices, invoices.get_order(order.id) or order, party, number, today)
        return quote_pdf(document, valid_until, request.app.state.clock())

    try:
        invoices.quote(order.id, valid_until, render)
    except OrderLocked:
        raise _stale(order) from None
    except ValueError:  # nie ins Log: Die Meldung kann Inhalte nennen
        document = order_document(invoices, order, party, "", today)
        problem = render_problem("Das Angebot lässt sich nicht erzeugen.", document)
        return _quote_page(request, invoices, school, order, form, party_known=True, problem=problem)
    return _saved(order, "quote")


@router.get("/orders/{order_id}/quote.pdf")
def quote_download(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    order = _order_or_404(invoices, order_id)
    try:
        pdf = invoices.quote_file(order.id)
    except DamagedOrder:
        problem = Problem(
            "Die Datei des Angebots ist beschädigt und nicht lesbar. Erstelle ein neues Angebot."
        )
        return _order_page(request, invoices, schools, order, problem=problem)
    if pdf is None:
        raise HTTPException(status_code=404, detail="Zu diesem Auftrag gibt es kein Angebot.")
    return pdf_download(pdf, f"{order.quote_number}.pdf")


# --- Annehmen und Ablehnen ---


def _license_rows(before: SchoolLicense | None, after: SchoolLicense | None) -> list[tuple[str, str, str]]:
    def column(term: SchoolLicense | None) -> tuple[str, str, str]:
        if term is None:
            return "–", "–", "–"
        return str(term.seats), german_day(term.starts_on), german_day(term.ends_on)

    return list(zip(("Codes", "Beginn", "Ende"), column(before), column(after), strict=True))


def _too_many(preview: LicensePreview) -> str:
    """Leer, wenn die Lizenz eingetragen werden kann."""
    if preview.license is None or preview.license.seats <= MAX_SEATS:
        return ""
    return (
        f"Danach hätte die Schule {preview.license.seats} Codes. Mehr als {MAX_SEATS} Codes "
        "kann eine Lizenz nicht haben. Ändere den Auftrag oder die Lizenz."
    )


def _deviations(content: OrderContent, license: SchoolLicense | None) -> list[str]:
    """Worin die Lizenz nach dem Annehmen hinter dem Auftrag zurückbleibt oder von ihm abweicht."""
    if license is None:
        return ["Die Schule hätte danach keine Lizenz."]
    found = []
    if license.seats < content.seats:
        found.append(f"Die Lizenz umfasst {codes(license.seats)}, der Auftrag {codes(content.seats)}.")
    if license.starts_on > content.starts_on:
        found.append(
            f"Die Lizenz beginnt am {german_day(license.starts_on)}, "
            f"der Auftrag am {german_day(content.starts_on)}."
        )
    if license.ends_on != content.ends_on:
        found.append(
            f"Die Lizenz endet am {german_day(license.ends_on)}, "
            f"der Auftrag am {german_day(content.ends_on)}."
        )
    return found


def _license_page(
    request: Request,
    template: str,
    school: School,
    order: Order,
    preview: LicensePreview,
    hints: list[str],
    *,
    refused: bool = False,
) -> Response:
    blocked = _too_many(preview)
    if refused and not blocked:
        blocked = "Die Lizenz lässt sich so nicht eintragen. Es wurde nichts geändert."
    after = preview.license
    return _page(
        request,
        template,
        status_code=409 if refused else 200,
        school=school,
        order=order,
        title=order_title(order),
        content=order.content,
        before=school.license,
        after=after,
        license_rows=_license_rows(school.license, after),
        changed=after != school.license,
        hints=hints,
        blocked=blocked,
        starts_later=german_day(after.starts_on) if after and after.starts_on > _today(request) else "",
    )


def _confirm_page(
    request: Request, invoices: InvoiceRepository, school: School, order: Order, *, refused: bool = False
) -> Response:
    preview = invoices.license_after_confirm(order.id)
    hints = []
    if preview.edited_by_hand:
        hints.append(
            "Die Lizenz wurde von Hand geändert. Darum trägt der Auftrag seine Codes nicht selbst ein: "
            "Zieh die Lizenz nach, wenn sie noch nicht stimmt."
        )
    elif preview.license == school.license:
        hints.append("Der Auftrag war schon einmal angenommen; Codes und Zeitraum sind dieselben geblieben.")
    hints += _deviations(_content(order), preview.license)
    return _license_page(request, "order_confirm.html", school, order, preview, hints, refused=refused)


def _confirmable(
    invoices: InvoiceRepository, schools: SchoolRepository, order_id: str
) -> tuple[Order, School]:
    """Ohne Empfänger zurück zum Auftrag: Dort ist er die Hauptaktion."""
    order = _order_in(invoices, order_id, OrderStatus.draft, OrderStatus.quoted)
    _content(order)
    school = _school_of(schools, order)
    if readable_party(schools, school) is None:
        raise _leave_to(_order_path(order))
    return order, school


@router.get("/orders/{order_id}/confirm", response_class=HTMLResponse)
def confirm_confirmation(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    """Bestätigungsseite; nimmt selbst nie an."""
    order, school = _confirmable(invoices, schools, order_id)
    return _confirm_page(request, invoices, school, order)


@router.post("/orders/{order_id}/confirm", dependencies=[Depends(require_csrf)])
def confirm_order(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    order, school = _confirmable(invoices, schools, order_id)
    try:
        invoices.confirm(order.id)
    except OrderLocked:
        raise _stale(order) from None
    except sqlite3.IntegrityError:
        return _confirm_page(request, invoices, school, order, refused=True)
    return _saved(order, "confirm")


def _decline_page(
    request: Request, invoices: InvoiceRepository, school: School, order: Order, *, refused: bool = False
) -> Response:
    preview = invoices.license_after_decline(order.id)
    hints = []
    if preview.edited_by_hand:
        hints.append(
            "Die Lizenz wurde von Hand geändert. Darum nimmt das Ablehnen die Codes dieses Auftrags nicht "
            "zurück: Zieh die Lizenz selbst nach."
        )
    return _license_page(request, "order_decline.html", school, order, preview, hints, refused=refused)


@router.get("/orders/{order_id}/decline", response_class=HTMLResponse)
def decline_confirmation(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    """Bestätigungsseite; lehnt selbst nie ab."""
    order = _order_in(invoices, order_id, OrderStatus.draft, OrderStatus.quoted)
    return _decline_page(request, invoices, _school_of(schools, order), order)


@router.post("/orders/{order_id}/decline", dependencies=[Depends(require_csrf)])
def decline_order(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    order = _order_in(invoices, order_id, OrderStatus.draft, OrderStatus.quoted)
    try:
        invoices.decline(order.id)
    except OrderLocked:
        raise _stale(order) from None
    except sqlite3.IntegrityError:
        return _decline_page(request, invoices, _school_of(schools, order), order, refused=True)
    return _saved(order, "decline")
