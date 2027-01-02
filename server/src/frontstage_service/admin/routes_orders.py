"""Seiten zu Aufträgen: anlegen, ändern, anbieten, annehmen und ablehnen (FR-18.8).

Jeder Zustand hat genau eine Hauptaktion. Annehmen und Ablehnen zeigen vorher, was aus der Lizenz wird; die
Regeln dafür stehen allein im Repository. Weiterleitungen nennen nur Kennungen.
"""

import logging
import re
import sqlite3
from collections.abc import Mapping
from datetime import date, timedelta
from decimal import Decimal
from typing import Annotated
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import InvoiceRepositoryDep, SecondFactorDep
from ..invoices.forms import (
    LINE_LABELS,
    MAX_LINES,
    SURCHARGE_FIELD,
    NewOrder,
    line_values,
    lines_left_behind,
    order_values,
    parse_new_order,
    parse_order,
    parse_quote,
    terms_key,
    used_lines,
    without_empty_marks,
)
from ..invoices.models import (
    UNITS,
    LicensePreview,
    Order,
    OrderContent,
    OrderStatus,
    TaxMode,
    amount_rows,
    euro,
    license_fingerprint,
    totals,
)
from ..invoices.pdf import draft_pdf, quote_pdf
from ..invoices.pricing import suggest_lines
from ..invoices.repository import DamagedInvoice, DamagedOrder, InvoiceRepository, OrderChanged, OrderLocked
from ..schools.forms import MAX_SEATS
from ..schools.models import School, SchoolLicense, default_license_end, german_day
from ..schools.repository import SchoolRepository
from .auth import AdminSessionDep, OwnerSessionDep, is_logged_in
from .csrf import csrf_token, require_csrf
from .order_view import (
    BILLING_SETTINGS_PATH,
    INVOICES_PATH,
    OPEN_STATES,
    ORDER_STATES,
    ORDERS_PATH,
    TAX_MODES,
    Problem,
    codes,
    file_download,
    granted_codes,
    order_document,
    order_title,
    owner_only,
    paid_by_minimum,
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

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/admin", tags=["admin"])

# So lange gilt ein Angebot, wenn nichts anderes eingetragen wird
QUOTE_DAYS = 30
SAVED = {
    "order": "Der Auftrag ist gespeichert.",
    "repaired": "Der Auftrag ist neu eingetragen.",
    "quote": "Das Angebot ist erstellt.",
    "confirm": "Der Auftrag ist angenommen.",
    "decline": "Der Auftrag ist abgelehnt.",
    "withdraw": "Der Auftrag ist zurückgenommen.",
}
STALE = (
    "Der Auftrag oder etwas, das dazugehört, hat sich inzwischen geändert: Lizenz, Empfänger, Absender, "
    "Steuerart oder Datum. Hier siehst du den jetzigen Stand. "
    "Wenn der Schritt noch fehlt, öffne ihn noch einmal."
)
_REVISION = re.compile(r"[0-9]{1,9}")
_SEATS = re.compile(r"[0-9]{1,4}")


class RenderFailed(Exception):
    """Der Beleg lässt sich mit diesen Angaben nicht erzeugen."""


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


def _log_failed(what: str, subject: UUID, error: Exception) -> None:
    """Nur Art und Kennung: Der Text der Ausnahme kann Inhalte nennen."""
    logger.error("%s zu %s nicht erstellt (%s).", what, subject, type(error).__name__)


def _seen_revision(form: Mapping[str, str]) -> int:
    """Der Stand, den die abgeschickte Seite gezeigt hat; ohne gültige Angabe einer, den es nie gibt."""
    value = form.get("version", "")
    return int(value) if _REVISION.fullmatch(value) else -1


def _quote_is_outdated(order: Order, mode: TaxMode) -> bool:
    """Mit der alten Steuerart stimmen Hinweis oder Betrag des Angebots nicht mehr."""
    return order.status in (OrderStatus.quoted, OrderStatus.confirmed) and order.quote_tax_mode not in (
        None,
        mode,
    )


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
    lines = suggest_lines(
        tiers, minimum, wanted.seats, billed_seats=billed_seats, billed_surcharge=billed_surcharge
    )
    return OrderContent(
        lines=lines,
        discount_percent=Decimal(0),
        seats=wanted.seats,
        starts_on=wanted.starts_on,
        ends_on=wanted.ends_on,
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


def _form_order_id(form: Mapping[str, str]) -> UUID:
    """Die Kennung aus dem Formular: Doppelt abgeschickt entsteht damit trotzdem nur ein Auftrag."""
    try:
        return UUID(form.get("order_id", ""))
    except ValueError:
        return uuid4()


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
    order_id: UUID | None = None,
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
        order_id=order_id or uuid4(),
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
    seats: str = "",
) -> Response:
    """``seats`` belegt die Zahl der Codes vor; geprüft wird sie erst beim Absenden."""
    _require_factor(factor)
    school = _school_or_404(schools, school_id)
    term = _default_term(school, _today(request))
    values = {
        "seats": seats if _SEATS.fullmatch(seats) else "",
        "starts_on": term.starts_on.isoformat(),
        "ends_on": term.ends_on.isoformat(),
    }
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
    order_id = _form_order_id(form)
    if existing := invoices.get_order(order_id):
        same = existing.school_id == school.id and existing.content
        if same and terms_key(existing.content) == terms_key(wanted):
            return RedirectResponse(_order_path(existing, "/edit"), status_code=303)
        # Zurückgeblättert und anderes eingetragen: Das wäre ein zweiter Auftrag, also erst zeigen
        return _new_order_page(request, invoices, school, form, wanted.ends_on)
    # Zu einem anderen Ende gewechselt, für das es schon einen offenen Auftrag gibt: erst darauf hinweisen
    if form.get("seen_end") != wanted.ends_on.isoformat() and _open_orders(invoices, school, wanted.ends_on):
        return _new_order_page(request, invoices, school, form, wanted.ends_on, order_id=order_id)
    try:
        order = invoices.create_order(school.id, _suggested(invoices, school, wanted), order_id)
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
        granted_codes=granted_codes(order, school, _today(request)),
        quote_tax_changed=_quote_is_outdated(order, mode),
        lacks_surcharge=order.status not in (OrderStatus.invoiced, OrderStatus.declined)
        and invoices.lacks_surcharge(order),
        can_delete=content is not None and invoices.can_delete_order(order.id),
        message=message,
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
    return _order_page(request, invoices, schools, order, message=message)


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
    return file_download(pdf, f"Entwurf-{today.isoformat()}.pdf", "application/pdf")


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
    values = without_empty_marks(values)
    # Alles bis zur letzten ausgefüllten Zeile und eine freie; der Rest ist zugeklappt
    shown = min(max(used_lines(values), default=0) + 1, MAX_LINES)
    stored = order.content
    mode = invoices.tax_mode_on(_today(request))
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
        stored_total=totals(stored, mode).gross if stored else None,
        paid_by_minimum=stored is not None and not suggested and paid_by_minimum(stored),
        suggested=suggested,
        quote_tax_changed=_quote_is_outdated(order, mode),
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
    return _edit_page(request, invoices, school, order, values | {"version": str(order.revision)})


LINES_LEFT_BEHIND = (
    "Codes oder Zeitraum sind geändert, die Positionen passen womöglich nicht mehr. "
    "Lass sie neu vorschlagen oder bestätige, dass sie so bleiben."
)


def _edit_conflict(
    request: Request, invoices: InvoiceRepository, school: School, order_id: str, form: Mapping[str, str]
) -> Response:
    """Die Eingaben bleiben stehen; wer dann noch einmal speichert, ersetzt wissentlich den neuen Stand."""
    order = _order_in(invoices, order_id, *(set(OrderStatus) - {OrderStatus.invoiced}))
    now = [ORDER_STATES[order.status]]
    if order.content:
        gross = totals(order.content, invoices.tax_mode_on(_today(request))).gross
        now += [codes(order.content.seats), euro(gross)]
    problem = Problem(
        f"Der Auftrag wurde inzwischen geändert. Jetziger Stand: {', '.join(now)}. Deine Eingaben sind noch "
        "nicht gespeichert. Speicherst du jetzt, ersetzen sie diesen Stand.",
        _order_path(order),
        "Jetzigen Stand ansehen",
    )
    values = {**form, "version": str(order.revision)}
    return _edit_page(request, invoices, school, order, values, problem=problem)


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
        kept = {
            key: value
            for key, value in form.items()
            if key not in LINE_LABELS and key != "keep_lines" and not key.startswith(SURCHARGE_FIELD)
        }
        values = kept | line_values(lines) | {"lines_for": terms_key(wanted)}
        return _edit_page(request, invoices, school, order, values, suggested=True)
    content, errors = parse_order(form)
    if content is None:
        return _edit_page(request, invoices, school, order, form, errors=errors)
    revision = _seen_revision(form)
    if content == order.content:
        # Ohne Änderung bleiben Angebot und Annahme gültig, außer es braucht ein neues Angebot
        reopens = order.status == OrderStatus.declined or _quote_is_outdated(
            order, invoices.tax_mode_on(_today(request))
        )
        # Ein Entwurf mit genau diesem Inhalt: doppelt abgeschickt, kein Konflikt
        if order.status == OrderStatus.draft or (revision == order.revision and not reopens):
            return _saved(order, "order")
    if revision != order.revision:
        return _edit_conflict(request, invoices, school, order_id, form)
    if lines_left_behind(form, order.content, content):
        values = {**form, "keep_lines": terms_key(content)}
        return _edit_page(request, invoices, school, order, values, errors={"keep_lines": LINES_LEFT_BEHIND})
    try:
        invoices.update_order(order.id, content, revision=revision)
    except OrderChanged:
        return _edit_conflict(request, invoices, school, order_id, form)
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
        seller = Problem("Der Absender", f"{BILLING_SETTINGS_PATH}/seller", "Absender eintragen")
        missing.append(owner_only(request, seller))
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
    values = {
        "valid_until": (_today(request) + timedelta(days=QUOTE_DAYS)).isoformat(),
        "version": str(order.revision),
    }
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
        try:
            return quote_pdf(document, valid_until, request.app.state.clock())
        except ValueError as error:
            _log_failed("Angebot", order.id, error)
            raise RenderFailed from None

    try:
        invoices.quote(order.id, valid_until, render, revision=_seen_revision(form))
    except OrderLocked:
        raise _stale(order) from None
    except DamagedOrder:
        raise
    except RenderFailed:
        document = order_document(invoices, order, party, "", today)
        problem = render_problem("Das Angebot lässt sich nicht erzeugen.", document)
    except Exception as error:
        _log_failed("Angebot", order.id, error)
        problem = Problem(
            "Das Angebot lässt sich gerade nicht erstellen. Es wurde nichts gespeichert. "
            "Versuch es noch einmal; hilft das nicht, steht die Ursache im Protokoll des Dienstes."
        )
    else:
        return _saved(order, "quote")
    return _quote_page(request, invoices, school, order, form, party_known=True, problem=problem)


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
    return file_download(pdf, f"{order.quote_number}.pdf", "application/pdf")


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


def _early_cut(
    content: OrderContent, before: SchoolLicense | None, after: SchoolLicense | None, today: date
) -> str:
    """Beginnt der Auftrag erst später, senkt das Annehmen die Zahl der Codes trotzdem schon vorher."""
    if before is None or after is None or after.seats >= before.seats or content.starts_on <= today:
        return ""
    if after.starts_on >= content.starts_on:
        return ""
    begins = german_day(content.starts_on)
    since = "ab sofort" if after.starts_on <= today else f"ab {german_day(after.starts_on)}"
    return (
        f"Die neue Zahl gilt {since}, nicht erst ab {begins}. Statt {codes(before.seats)} hat die Schule "
        f"dann nur noch {codes(after.seats)}. Nimm den Auftrag erst am {begins} an, wenn bis dahin "
        "alle Codes gelten sollen."
    )


def _license_page(
    request: Request,
    template: str,
    school: School,
    order: Order,
    preview: LicensePreview,
    hints: list[str],
    *,
    refused: bool = False,
    **context: object,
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
        granted_codes=granted_codes(order, school, _today(request)),
        before=school.license,
        after=after,
        license_rows=_license_rows(school.license, after),
        changed=after != school.license,
        license_seen=license_fingerprint(school.license, preview),
        hints=hints,
        blocked=blocked,
        starts_later=german_day(after.starts_on) if after and after.starts_on > _today(request) else "",
        **context,
    )


def _confirm_page(
    request: Request, invoices: InvoiceRepository, school: School, order: Order, *, refused: bool = False
) -> Response:
    preview = invoices.license_after_confirm(order.id)
    content = _content(order)
    hints = _deviations(content, preview.license)
    if preview.edited_by_hand:
        unchanged = "Sie wurde von Hand geändert, darum trägt der Auftrag seine Codes nicht selbst ein."
        hints.append("Zieh die Lizenz nach, wenn sie noch nicht stimmt.")
    elif preview.already_entered:
        unchanged = "Dieser Auftrag ist mit denselben Codes und demselben Zeitraum schon eingetragen."
    elif preview.set_by_later:
        unchanged = "Ein später angenommener Auftrag bestimmt sie schon."
    else:
        unchanged = "Der Auftrag führt zu derselben Lizenz."
    return _license_page(
        request,
        "order_confirm.html",
        school,
        order,
        preview,
        hints,
        refused=refused,
        unchanged=unchanged,
        early_cut=_early_cut(content, school.license, preview.license, _today(request)),
        total=totals(content, invoices.tax_mode_on(_today(request))).gross,
    )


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
    request: Request,
    order_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    form: FormDep,
) -> Response:
    order, school = _confirmable(invoices, schools, order_id)
    try:
        invoices.confirm(order.id, revision=_seen_revision(form), license_seen=form.get("license_seen", ""))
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
    return _license_page(
        request,
        "order_decline.html",
        school,
        order,
        preview,
        hints,
        refused=refused,
        uncovered=invoices.uncovered_credits(order.id),
    )


@router.get("/orders/{order_id}/decline", response_class=HTMLResponse)
def decline_confirmation(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    """Bestätigungsseite; lehnt selbst nie ab. Ein angenommener Auftrag wird zurückgenommen."""
    order = _order_in(invoices, order_id, *OPEN_STATES)
    return _decline_page(request, invoices, _school_of(schools, order), order)


@router.post("/orders/{order_id}/decline", dependencies=[Depends(require_csrf)])
def decline_order(
    request: Request,
    order_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    form: FormDep,
) -> Response:
    order = _order_in(invoices, order_id, *OPEN_STATES)
    try:
        invoices.decline(order.id, revision=_seen_revision(form), license_seen=form.get("license_seen", ""))
    except OrderLocked:
        raise _stale(order) from None
    except sqlite3.IntegrityError:
        return _decline_page(request, invoices, _school_of(schools, order), order, refused=True)
    return _saved(order, "withdraw" if order.status == OrderStatus.confirmed else "decline")


# --- Löschen ---


def _deletable(invoices: InvoiceRepository, order_id: str) -> Order:
    order = _order_in(invoices, order_id, OrderStatus.draft)
    # Beschädigt: Ob er schon einmal angenommen war, ist dann ungewiss
    _content(order)
    if not invoices.can_delete_order(order.id):
        raise _stale(order)
    return order


@router.get("/orders/{order_id}/delete", response_class=HTMLResponse)
def delete_confirmation(
    request: Request, order_id: str, _: OwnerSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    """Bestätigungsseite; löscht selbst nie."""
    order = _deletable(invoices, order_id)
    return _page(
        request,
        "order_delete.html",
        school=_school_of(schools, order),
        order=order,
        title=order_title(order),
        content=order.content,
    )


@router.post("/orders/{order_id}/delete", dependencies=[Depends(require_csrf)])
def delete_order(
    order_id: str, _: OwnerSessionDep, schools: SchoolsDep, invoices: InvoicesDep, form: FormDep
) -> Response:
    order = _deletable(invoices, order_id)
    try:
        invoices.delete_order(order.id, revision=_seen_revision(form))
    except OrderLocked:
        raise _stale(order) from None
    return RedirectResponse(f"{SCHOOLS_PATH}/{order.school_id}?saved=order_deleted", status_code=303)
