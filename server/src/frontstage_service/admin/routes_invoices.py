"""Seiten zu Rechnungen: Liste, Ausstellen, Dateien, Zahlungen, Storno und Löschen nach Ablauf (FR-18.8).

Was ausgestellt ist, ändert sich nie mehr. Darum gilt beim Ausstellen nur, was die Bestätigungsseite gezeigt
hat; geprüft wird das in der Schreibtransaktion. Weiterleitungen und Dateinamen nennen nur Kennungen und
Nummern.
"""

import logging
import sqlite3
from collections.abc import Callable, Iterator, Mapping
from datetime import date, datetime
from tempfile import SpooledTemporaryFile
from typing import Annotated, Literal
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response, StreamingResponse

from ..invoices.einvoice import invoice_xml
from ..invoices.export import DamagedExport, invoices_csv, payments_csv, write_archive
from ..invoices.forms import input_number, parse_payment
from ..invoices.models import (
    REVENUE_LIMITS,
    UNITS,
    DeliveryKind,
    DeliveryState,
    Invoice,
    InvoiceDocument,
    InvoiceKind,
    Order,
    OrderStatus,
    RenderedInvoice,
    Seller,
    TaxMode,
    amount_rows,
    euro,
    invoice_fingerprint,
    latest_delivery,
    reached_revenue_limits,
    totals,
)
from ..invoices.pdf import invoice_pdf
from ..invoices.repository import (
    AlreadyCancelled,
    DamagedInvoice,
    DamagedOrder,
    InvoiceRepository,
    OrderChanged,
    OrderLocked,
    PaymentTooLow,
)
from ..schools.forms import FormReader
from ..schools.models import BillingParty, School, berlin_today, german_day
from ..schools.repository import SchoolRepository
from .auth import AdminSessionDep, OwnerSessionDep, is_owner
from .csrf import require_csrf
from .order_view import (
    BILLING_SETTINGS_PATH,
    INVOICE_STATES,
    INVOICES_PATH,
    ORDER_STATES,
    TAX_MODES,
    Problem,
    backup_problem,
    file_download,
    german_moment,
    granted_codes,
    invoice_state,
    log_rows,
    order_document,
    order_title,
    owner_only,
    readable_party,
    render_problem,
    small_business_ended,
)
from .routes_feedback import NO_STORE, _uuid_or_404
from .routes_orders import (
    InvoicesDep,
    RenderFailed,
    _content,
    _log_failed,
    _order_in,
    _order_or_404,
    _order_path,
    _quote_is_outdated,
    _school_of,
    _seen_revision,
    _stale,
)
from .routes_schools import BILLING_PATH, SCHOOLS_PATH, FormDep, SchoolsDep, _leave_to, _page, _today

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/admin", tags=["admin"])

UNISSUED = "unissued"
EXPIRED = "expired"
# Auswahl über der Liste; ``expired`` liegt quer zu den Zuständen
FILTERS = {UNISSUED: "Noch nicht ausgestellt", **INVOICE_STATES, EXPIRED: "Löschbar"}
ACTIONS = {
    "invoice_issued": "Rechnung ausgestellt",
    "invoice_cancelled": "Rechnung storniert",
    "cancellation_issued": "Stornorechnung ausgestellt",
    "payment_added": "Zahlung eingetragen",
    "invoice_sent": "Per E-Mail verschickt",
    "invoice_marked_sent": "Als verschickt vermerkt",
    "invoice_delivery_unclear": "E-Mail mit unklarem Ausgang",
    "reminder_sent": "Zahlungserinnerung per E-Mail verschickt",
    "reminder_marked_sent": "Zahlungserinnerung als verschickt vermerkt",
    "reminder_delivery_unclear": "Zahlungserinnerung mit unklarem Ausgang",
}
LOG_ENTRIES = 50
STALE = "Die Rechnung oder ihr Stand hat sich inzwischen geändert. Jetzt ist nichts verschickt oder vermerkt."
# Pflichtangaben des Absenders in PDF und E-Rechnung; die Steuernummer prüft ``_seller_gaps``
_SELLER_FIELDS = {
    "name": "Name",
    "street": "Straße",
    "postcode": "PLZ",
    "city": "Ort",
    "contact": "Ansprechperson",
    "phone": "Telefon",
    "email": "E-Mail",
    "iban": "IBAN",
    "bank": "Bank",
}
_RECIPIENT_FIELDS = {"name": "Name", "street": "Straße", "postcode": "PLZ", "city": "Ort"}


# --- Zugriff und Gemeinsames ---


def _invoice_path(invoice: Invoice, step: str = "") -> str:
    return f"{INVOICES_PATH}/{invoice.id}{step}"


def _no_invoice() -> HTTPException:
    return HTTPException(status_code=404, detail="Rechnung nicht gefunden.")


def _invoice_or_404(invoices: InvoiceRepository, invoice_id: str) -> Invoice:
    invoice = invoices.get_invoice(_uuid_or_404(invoice_id))
    if invoice is None:
        raise _no_invoice()
    return invoice


def _invoices_page(request: Request, template: str, **context: object) -> Response:
    return _page(request, template, nav="invoices", **context)


def _saved(invoice: Invoice, what: str) -> Response:
    return RedirectResponse(_invoice_path(invoice, f"?saved={what}"), status_code=303)


def _title(invoice: Invoice) -> str:
    kind = "Rechnung" if invoice.kind == InvoiceKind.invoice else "Stornorechnung"
    return f"{kind} {invoice.number}"


def _rendered(document: InvoiceDocument, created_at: datetime) -> RenderedInvoice:
    """PDF mit eingebettetem ZUGFeRD-XML, daneben die XRechnung; ohne E-Mail des Empfängers gibt es keine."""
    embedded = invoice_xml(document, xrechnung=False)
    pdf = invoice_pdf(document, embedded, created_at)
    xml = invoice_xml(document, xrechnung=True) if document.recipient.email else embedded
    return RenderedInvoice(document, pdf, xml)


def _write_document(
    what: str, subject: UUID, document: InvoiceDocument, write: Callable[[], Invoice]
) -> Invoice | Problem:
    """Schreibt einen Beleg; was am Erzeugen scheitert, wird zur Meldung, und keine Nummer ist verbraucht.

    Ausnahmen über den Stand der Daten gehen an die Route weiter.
    """
    try:
        return write()
    except (OrderLocked, AlreadyCancelled, DamagedOrder, DamagedInvoice):
        raise
    except RenderFailed:
        return render_problem(f"Die {what} lässt sich nicht erzeugen.", document)
    except Exception as error:
        _log_failed(what, subject, error)
        return Problem(
            f"Die {what} lässt sich gerade nicht erstellen. Es wurde nichts gespeichert und keine Nummer "
            "verbraucht. Versuch es noch einmal. Hilft das nicht, steht im Log des Dienstes, woran es liegt."
        )


def _render_or_fail(what: str, subject: UUID, document: InvoiceDocument, now: datetime) -> RenderedInvoice:
    try:
        return _rendered(document, now)
    except ValueError as error:
        _log_failed(what, subject, error)
        raise RenderFailed from None


# --- Liste ---


def _invoice_row(invoice: Invoice, today: date) -> dict[str, object]:
    return {
        "href": _invoice_path(invoice),
        "number": invoice.number,
        "recipient": invoice.document.recipient.name if invoice.document else "Inhalt beschädigt",
        "state": invoice_state(invoice, today),
        "day": invoice.issued_on,
        "order_state": "",
        "due_on": invoice.due_on,
        "open": invoice.open_amount if invoice.kind == InvoiceKind.invoice else None,
        "to_refund": invoice.to_refund,
        "gross": invoice.gross,
    }


def _unissued_rows(
    invoices: InvoiceRepository, schools: SchoolRepository, today: date
) -> list[dict[str, object]]:
    mode = invoices.tax_mode_on(today)
    rows = []
    for order in invoices.unissued_orders():
        school = schools.get_school(order.school_id)
        party = readable_party(schools, school) if school else None
        rows.append(
            {
                "href": _order_path(order),
                "number": FILTERS[UNISSUED],
                "recipient": party.content.name if party else "Empfänger fehlt",
                "state": UNISSUED,
                "order_state": order.status.value,
                "order_label": ORDER_STATES[order.status],
                "granted_codes": granted_codes(order, school, today) if school else None,
                # Nach einer Änderung ist er nicht mehr angenommen; dann zählt der Tag der Änderung
                "day": order.confirmed_on or berlin_today(order.updated_at),
                "due_on": None,
                "open": None,
                "to_refund": 0,
                "gross": totals(order.content, mode).gross if order.content else None,
            }
        )
    return rows


def _revenue(invoices: InvoiceRepository, year: int) -> dict[str, object]:
    received, external = invoices.received_in(year), invoices.external_revenue(year)
    total = received + external
    # Die kleine Grenze entscheidet über das Folgejahr, die große über das laufende
    years = (year + 1, year)
    return {
        "year": year,
        "received": received,
        "external": external,
        "total": total,
        # Abgerundet: 80 % steht erst da, wenn sie erreicht sind
        "limits": [
            (y, lim, max(0, int(total * 100 // lim))) for y, lim in zip(years, REVENUE_LIMITS, strict=True)
        ],
        "reached": reached_revenue_limits(total),
    }


@router.get("/invoices", response_class=HTMLResponse)
def invoice_list(
    request: Request,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    state: str = "",
    year: str = "",
    deleted: str | None = None,
) -> Response:
    today = _today(request)
    if state == EXPIRED:
        rows = [_invoice_row(invoice, today) for invoice in invoices.expired(today)]
    else:
        rows = _unissued_rows(invoices, schools, today)
        rows += [_invoice_row(invoice, today) for invoice in invoices.list_invoices()]
    found_any = bool(rows)
    years = sorted({row["day"].year for row in rows} | invoices.revenue_years() | {today.year}, reverse=True)
    wanted_state = state if state in FILTERS else ""
    wanted_year = int(year) if year in map(str, years) else None
    if wanted_state and wanted_state != EXPIRED:
        rows = [row for row in rows if row["state"] == wanted_state]
    if wanted_year:
        rows = [row for row in rows if row["day"].year == wanted_year]
    # Überfällige nach vorn, die älteste zuerst; sortiert wird stabil, das Übrige bleibt neueste zuerst
    rows.sort(key=lambda row: row["day"], reverse=True)
    rows.sort(key=lambda row: row["due_on"] if row["state"] == "overdue" else date.max)
    revenue = _revenue(invoices, wanted_year or today.year)
    return _invoices_page(
        request,
        "invoices.html",
        rows=rows,
        states=FILTERS,
        years=years,
        wanted_state=wanted_state,
        wanted_year=wanted_year,
        filtered=bool(wanted_state or wanted_year),
        show_filters=found_any or bool(wanted_state or wanted_year),
        revenue=revenue,
        ended=small_business_ended(today.year)
        if revenue["year"] == today.year
        and revenue["total"] > REVENUE_LIMITS[1]
        and invoices.tax_mode_on(today) == TaxMode.small_business
        else "",
        billing_settings=BILLING_SETTINGS_PATH,
        deleted=deleted == "1",
    )


# --- Ausfuhr ---

CHUNK_BYTES = 64 * 1024
# Bis hierher bleibt das ZIP im Speicher, darüber liegt es in /tmp (im Container ein tmpfs)
SPOOL_BYTES = 8 * 1024 * 1024
# Je Format, was zu sagen ist, wenn der Zeitraum leer ist
EMPTY_EXPORT = {
    "zip": "weder eine Rechnung noch eine Zahlung",
    "csv": "keine Rechnung",
    "payments": "keine Zahlung",
}


def _export_page(request: Request, values: Mapping[str, str], **context: object) -> Response:
    return _invoices_page(request, "invoice_export.html", values=values, **context)


def _chunks(file: SpooledTemporaryFile) -> Iterator[bytes]:
    with file:
        while chunk := file.read(CHUNK_BYTES):
            yield chunk


# Vor ``/invoices/{invoice_id}``, sonst gälte „export“ als Kennung
@router.get("/invoices/export")
def invoice_export(
    request: Request,
    _: AdminSessionDep,
    invoices: InvoicesDep,
    first: Annotated[str | None, Query(alias="from")] = None,
    last: Annotated[str | None, Query(alias="to")] = None,
    wanted: Annotated[str, Query(alias="format")] = "",
) -> Response:
    """Formular und, mit Zeitraum und Format, die Datei. Liest nur."""
    today = _today(request)
    if first is None and last is None:
        return _export_page(request, {"from": f"{today.year}-01-01", "to": today.isoformat()})
    values = {"from": first or "", "to": last or ""}
    read = FormReader(values)
    start, end = read.day("from"), read.day("to")
    if start and end and end < start:
        read.fail("to", "Das Ende darf nicht vor dem Beginn liegen.")
    if read.errors or wanted not in EMPTY_EXPORT:
        return _export_page(request, values, errors=read.errors)
    entries = invoices.invoices_between(start, end) if wanted != "payments" else []
    payments = invoices.payments_between(start, end) if wanted != "csv" else []
    if not entries and not payments:
        return _export_page(request, values, empty=EMPTY_EXPORT[wanted])
    name = "zahlungen" if wanted == "payments" else "rechnungen"
    suffix = "zip" if wanted == "zip" else "csv"
    headers = {
        **NO_STORE,
        "Content-Disposition": f'attachment; filename="{name}-{start}-bis-{end}.{suffix}"',
        "X-Content-Type-Options": "nosniff",
    }
    file = None
    try:
        if suffix == "csv":
            content = (
                payments_csv(invoices, payments) if wanted == "payments" else invoices_csv(invoices, entries)
            )
            return Response(content, media_type="text/csv; charset=utf-8", headers=headers)
        file = SpooledTemporaryFile(max_size=SPOOL_BYTES)  # noqa: SIM115 – ``_chunks`` schließt sie
        write_archive(file, invoices, entries, payments, request.app.state.clock())
    except BaseException as error:
        if file:
            file.close()
        if not isinstance(error, DamagedExport):
            raise
        text = (
            f"Nichts heruntergeladen, denn diese Belege sind beschädigt: {', '.join(error.numbers)}. "
            "Hol sie aus einer früheren Sicherung zurück oder wähl einen anderen Zeitraum."
        )
        return _export_page(request, values, problem=Problem(text), status_code=409)
    headers["Content-Length"] = str(file.tell())
    file.seek(0)
    return StreamingResponse(_chunks(file), media_type="application/zip", headers=headers)


# --- Ausstellen ---


def _seller_gaps(seller: Seller) -> list[str]:
    gaps = [name for field, name in _SELLER_FIELDS.items() if not getattr(seller, field).strip()]
    if not (seller.tax_number.strip() or seller.vat_id.strip()):
        gaps.append("Steuernummer oder USt-IdNr.")
    return gaps


def _missing(
    request: Request,
    invoices: InvoiceRepository,
    order: Order,
    school: School,
    party: BillingParty | None,
) -> list[Problem]:
    """Alles, was das Ausstellen sperrt, mit dem Ort zum Beheben."""
    found = []
    seller = invoices.get_seller()
    seller_path = f"{BILLING_SETTINGS_PATH}/seller"
    if seller is None:
        found.append(owner_only(request, Problem("Der Absender fehlt.", seller_path, "Absender eintragen")))
    elif gaps := _seller_gaps(seller):
        text = f"Beim Absender fehlt: {', '.join(gaps)}."
        found.append(owner_only(request, Problem(text, seller_path, "Absender ergänzen")))
    if party is None:
        found.append(
            Problem(
                "Der Rechnungsempfänger fehlt oder ist nicht lesbar.",
                f"{SCHOOLS_PATH}/{school.id}/billing",
                "Empfänger festlegen",
            )
        )
    elif gaps := [n for field, n in _RECIPIENT_FIELDS.items() if not getattr(party.content, field).strip()]:
        found.append(
            Problem(
                f"Beim Rechnungsempfänger fehlt: {', '.join(gaps)}.",
                f"{BILLING_PATH}/{party.id}/edit?school={school.id}",
                "Empfänger ergänzen",
            )
        )
    if _quote_is_outdated(order, invoices.tax_mode_on(_today(request))):
        found.append(
            Problem(
                f"Das Angebot {order.quote_number} nennt eine andere Steuerart, als heute gilt. Die Rechnung "
                "hätte einen anderen Hinweis oder Betrag, als die Schule angenommen hat. Öffne den Auftrag, "
                "speichere ihn, erstelle ein neues Angebot und nimm es an.",
                _order_path(order, "/edit"),
                "Auftrag öffnen",
            )
        )
    if problem := backup_problem(request):
        found.append(problem)
    return found


def _issuable(invoices: InvoiceRepository, order_id: str) -> Order:
    """Der angenommene Auftrag; gibt es seine Rechnung schon, geht es zu ihr (Doppelklick)."""
    order = _order_or_404(invoices, order_id)
    if order.status == OrderStatus.invoiced:
        raise _to_invoice(invoices, order)
    return _order_in(invoices, order_id, OrderStatus.confirmed)


def _to_invoice(invoices: InvoiceRepository, order: Order) -> HTTPException:
    invoice = invoices.find_invoice_for_order(order.id)
    return _leave_to(_invoice_path(invoice, "?saved=issued")) if invoice else _stale(order)


def _issue_page(
    request: Request,
    invoices: InvoiceRepository,
    schools: SchoolRepository,
    order: Order,
    *,
    problem: Problem | None = None,
    refused: bool = False,
) -> Response:
    school = _school_of(schools, order)
    party = readable_party(schools, school)
    document = order_document(invoices, order, party, "", _today(request))
    lacks_surcharge = invoices.lacks_surcharge(order)
    return _page(
        request,
        "invoice_issue.html",
        status_code=409 if problem or refused else 200,
        order=order,
        title=order_title(order),
        school=school,
        party=party,
        document=document,
        amounts=amount_rows(document.content, document.tax_mode),
        tax_mode=TAX_MODES[document.tax_mode],
        missing=_missing(request, invoices, order, school, party),
        lacks_surcharge=lacks_surcharge,
        uncovered=invoices.uncovered_credits(order.id),
        invoice_seen=invoice_fingerprint(document, lacks_surcharge=lacks_surcharge),
        problem=problem,
    )


@router.get("/orders/{order_id}/issue", response_class=HTMLResponse)
def issue_confirmation(
    request: Request, order_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    """Bestätigungsseite; stellt selbst nie aus."""
    order = _issuable(invoices, order_id)
    _content(order)
    return _issue_page(request, invoices, schools, order)


@router.post("/orders/{order_id}/issue", dependencies=[Depends(require_csrf)])
def issue_invoice(
    request: Request,
    order_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    form: FormDep,
) -> Response:
    order = _issuable(invoices, order_id)
    _content(order)
    school = _school_of(schools, order)
    party = readable_party(schools, school)
    if _missing(request, invoices, order, school, party):
        return _issue_page(request, invoices, schools, order, refused=True)

    def render(number: str, day: date) -> RenderedInvoice:
        # In der Transaktion neu gelesen: Solange sie läuft, ändert niemand etwas
        current = invoices.get_order(order.id) or order
        document = order_document(
            invoices, current, readable_party(schools, _school_of(schools, order)), number, day
        )
        seen = invoice_fingerprint(document, lacks_surcharge=invoices.lacks_surcharge(current))
        if seen != form.get("invoice_seen"):
            raise OrderChanged(f"Die Angaben zu Auftrag {order.id} haben sich inzwischen geändert.")
        return _render_or_fail("Rechnung", order.id, document, request.app.state.clock())

    try:
        result = _write_document(
            "Rechnung",
            order.id,
            order_document(invoices, order, party, "", _today(request)),
            lambda: invoices.issue(order.id, render, revision=_seen_revision(form)),
        )
    except OrderLocked:
        # Ein Doppelklick war schneller: zur Rechnung, sonst zum jetzigen Stand des Auftrags
        raise _to_invoice(invoices, order) from None
    if isinstance(result, Problem):
        return _issue_page(request, invoices, schools, order, problem=result)
    request.app.state.backup_runner.request()
    return _saved(result, "issued")


# --- Ansehen ---


def _original(invoices: InvoiceRepository, invoice: Invoice) -> Invoice:
    """Zu einer Stornorechnung ihre Rechnung."""
    return (invoices.get_invoice(invoice.cancels_id) if invoice.cancels_id else None) or invoice


def _is_expired(invoices: InvoiceRepository, invoice: Invoice, today: date) -> bool:
    """Darf diese Rechnung gelöscht werden? Auch die Frist ihres Stornos muss vorbei sein."""
    return invoice.retention_until < today and any(
        entry.id == invoice.id for entry in invoices.expired(today)
    )


def _invoice_page(
    request: Request,
    invoices: InvoiceRepository,
    schools: SchoolRepository,
    invoice: Invoice,
    *,
    message: str = "",
    problem: Problem | None = None,
) -> Response:
    today = _today(request)
    order = invoices.get_order(invoice.order_id)
    document = invoice.document
    state = invoice_state(invoice, today)
    cancelled = invoice.cancelled_by_id is not None
    school = schools.get_school(invoice.school_id)
    deliveries = invoices.deliveries(invoice.id)
    latest = {kind.value: latest_delivery(deliveries, kind) for kind in DeliveryKind}
    sent = [
        entry
        for entry in deliveries
        if entry.kind == DeliveryKind.invoice and entry.state == DeliveryState.sent
    ]
    return _invoices_page(
        request,
        "invoice.html",
        status_code=409 if problem else 200,
        invoice=invoice,
        title=_title(invoice),
        is_invoice=invoice.kind == InvoiceKind.invoice,
        state=INVOICE_STATES[state],
        state_key=state,
        document=document,
        units=UNITS,
        amounts=amount_rows(document.content, document.tax_mode) if document else [],
        tax_mode=TAX_MODES[invoice.tax_mode],
        payments=invoices.payments(invoice.id),
        uncovered=invoices.uncovered_credits(invoice.order_id) if cancelled else [],
        cancels=invoices.get_invoice(invoice.cancels_id) if invoice.cancels_id else None,
        cancelled_by=invoices.get_invoice(invoice.cancelled_by_id) if cancelled else None,
        replaced_by=invoices.find_invoice_for_order(invoice.order_id) if cancelled else None,
        order=order,
        order_title=order_title(order) if order else "",
        order_reopened=cancelled and order is not None and order.status == OrderStatus.confirmed,
        school=school,
        log=log_rows(
            request,
            invoices.list_log(LOG_ENTRIES, subject=invoice.number),
            lambda entry: ACTIONS.get(entry.action, entry.action),
        ),
        deletable=_is_expired(invoices, invoice, today) and is_owner(request),
        latest=latest,
        sent=sent[-1] if sent else None,
        german_moment=german_moment,
        has_smtp=request.app.state.settings.smtp is not None,
        message=message,
        problem=problem,
    )


@router.get("/invoices/{invoice_id}", response_class=HTMLResponse)
def invoice_detail(
    request: Request,
    invoice_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    saved: str | None = None,
    stale: str | None = None,
) -> Response:
    invoice = _invoice_or_404(invoices, invoice_id)
    messages = {
        "issued": f"Die Rechnung {invoice.number} ist ausgestellt. Als Nächstes schickst du sie ab.",
        "sent": "Der Mailserver hat die E-Mail angenommen.",
        "reminded": "Der Mailserver hat die Zahlungserinnerung angenommen.",
        "marked": "Als verschickt vermerkt.",
        "payment": "Die Zahlung ist eingetragen.",
        "cancelled": "Die Rechnung ist storniert. Schick dem Empfänger auch die Stornorechnung.",
    }
    message = STALE if stale else messages.get(saved or "", "")
    return _invoice_page(request, invoices, schools, invoice, message=message)


def _download(
    request: Request,
    invoices: InvoiceRepository,
    schools: SchoolRepository,
    invoice_id: str,
    kind: Literal["pdf", "xml"],
) -> Response:
    """Die Datei, wie sie beim Ausstellen entstanden ist; nie neu erzeugt."""
    invoice = _invoice_or_404(invoices, invoice_id)
    try:
        content = invoices.invoice_file(invoice.id, kind)
    except DamagedInvoice:
        problem = Problem(
            f"Die {kind.upper()}-Datei dieses Belegs ist beschädigt und nicht mehr die ausgestellte. "
            "Hol sie aus einer früheren Sicherung zurück."
        )
        return _invoice_page(request, invoices, schools, invoice, problem=problem)
    except LookupError:
        raise _no_invoice() from None  # eben gelöscht
    return file_download(content, f"{invoice.number}.{kind}", f"application/{kind}")


@router.get("/invoices/{invoice_id}/invoice.pdf")
def invoice_pdf_download(
    request: Request, invoice_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    return _download(request, invoices, schools, invoice_id, "pdf")


@router.get("/invoices/{invoice_id}/invoice.xml")
def invoice_xml_download(
    request: Request, invoice_id: str, _: AdminSessionDep, schools: SchoolsDep, invoices: InvoicesDep
) -> Response:
    return _download(request, invoices, schools, invoice_id, "xml")


# --- Zahlungen ---


def _payable(invoices: InvoiceRepository, invoice_id: str) -> Invoice:
    """Auf eine Stornorechnung gibt es keine Zahlung; ihre Seite verweist auf die Rechnung."""
    invoice = _invoice_or_404(invoices, invoice_id)
    if invoice.kind != InvoiceKind.invoice:
        raise _leave_to(_invoice_path(invoice))
    return invoice


def _payment_page(
    request: Request,
    invoice: Invoice,
    values: Mapping[str, str],
    *,
    entry_id: UUID | None = None,
    errors: Mapping[str, str] | None = None,
    problem: Problem | None = None,
) -> Response:
    """``entry_id`` gilt für genau eine Zahlung: Doppelt abgeschickt wird sie trotzdem nur einmal gebucht."""
    return _invoices_page(
        request,
        "payment_form.html",
        errors=errors,
        status_code=409 if problem else 200,
        invoice=invoice,
        title=_title(invoice),
        values=values,
        entry_id=entry_id or uuid4(),
        today=_today(request).isoformat(),
        problem=problem,
    )


@router.get("/invoices/{invoice_id}/payment", response_class=HTMLResponse)
def payment_form(request: Request, invoice_id: str, _: AdminSessionDep, invoices: InvoicesDep) -> Response:
    invoice = _payable(invoices, invoice_id)
    # Was noch fehlt oder zurückzuzahlen ist. Der Tag bleibt leer: Er steht auf dem Kontoauszug
    expected = invoice.open_amount or -(invoice.to_refund or invoice.overpaid)
    return _payment_page(request, invoice, {"amount": input_number(expected, 2) if expected else ""})


def _entry_id(form: Mapping[str, str]) -> UUID | None:
    try:
        return UUID(form.get("entry_id", ""))
    except ValueError:
        return None


@router.post("/invoices/{invoice_id}/payment", dependencies=[Depends(require_csrf)])
def add_payment(
    request: Request, invoice_id: str, _: AdminSessionDep, invoices: InvoicesDep, form: FormDep
) -> Response:
    invoice = _payable(invoices, invoice_id)
    entry_id = _entry_id(form)
    parsed, errors = parse_payment(form, invoice.issued_on, _today(request))
    if parsed is None:
        return _payment_page(request, invoice, form, entry_id=entry_id, errors=errors)
    if entry_id is None:
        problem = Problem(
            "Die Zahlung ist noch nicht eingetragen. Prüf die Angaben und speichere noch einmal."
        )
        return _payment_page(request, invoice, form, problem=problem)
    try:
        stored = invoices.add_payment(invoice.id, *parsed, entry_id)
    except PaymentTooLow:
        paid = (invoices.get_invoice(invoice.id) or invoice).paid
        message = f"Abziehen lassen sich höchstens {euro(paid)}, mehr ist nicht eingegangen."
        return _payment_page(request, invoice, form, entry_id=entry_id, errors={"amount": message})
    except LookupError:
        raise _no_invoice() from None  # eben gelöscht
    if (stored.amount, stored.received_on) != parsed:
        # Zurückgeblättert und anderes eingetragen: Das wäre eine zweite Zahlung, also erst zeigen
        problem = Problem(
            f"Mit dieser Seite sind schon {euro(stored.amount)} vom {german_day(stored.received_on)} "
            "eingetragen. Speicherst du jetzt, kommt eine zweite Zahlung dazu.",
            _invoice_path(invoice),
            "Rechnung ansehen",
        )
        return _payment_page(request, invoices.get_invoice(invoice.id) or invoice, form, problem=problem)
    return _saved(invoice, "payment")


# --- Storno ---


def _cancel_block(invoices: InvoiceRepository, invoice: Invoice) -> Problem | None:
    """Warum sich dieser Beleg nicht stornieren lässt."""
    if invoice.kind != InvoiceKind.invoice:
        return Problem(
            "Eine Stornorechnung lässt sich nicht stornieren. Stell stattdessen eine neue Rechnung aus."
        )
    if invoice.cancelled_by_id:
        cancellation = invoices.get_invoice(invoice.cancelled_by_id)
        number = cancellation.number if cancellation else ""
        return Problem(
            f"Diese Rechnung ist schon storniert, mit der Stornorechnung {number}.",
            f"{INVOICES_PATH}/{invoice.cancelled_by_id}",
            "Stornorechnung ansehen",
        )
    if invoice.document is None:
        return Problem(
            "Der Inhalt dieser Rechnung ist beschädigt. Ohne ihn lässt sich keine Stornorechnung erzeugen. "
            "Hol ihn aus einer früheren Sicherung zurück."
        )
    return None


def _cancel_page(
    request: Request,
    invoices: InvoiceRepository,
    invoice: Invoice,
    *,
    problem: Problem | None = None,
    refused: bool = False,
) -> Response:
    return _invoices_page(
        request,
        "invoice_cancel.html",
        status_code=409 if problem or refused else 200,
        invoice=invoice,
        title=_title(invoice),
        recipient=invoice.document.recipient.name if invoice.document else "",
        blocked=_cancel_block(invoices, invoice),
        problem=problem,
    )


@router.get("/invoices/{invoice_id}/cancel", response_class=HTMLResponse)
def cancel_confirmation(
    request: Request, invoice_id: str, _: AdminSessionDep, invoices: InvoicesDep
) -> Response:
    """Bestätigungsseite; storniert selbst nie."""
    return _cancel_page(request, invoices, _invoice_or_404(invoices, invoice_id))


@router.post("/invoices/{invoice_id}/cancel", dependencies=[Depends(require_csrf)])
def cancel_invoice(request: Request, invoice_id: str, _: AdminSessionDep, invoices: InvoicesDep) -> Response:
    invoice = _invoice_or_404(invoices, invoice_id)
    if invoice.cancelled_by_id:
        return _saved(invoice, "cancelled")  # Doppelklick
    if _cancel_block(invoices, invoice):
        return _cancel_page(request, invoices, invoice, refused=True)
    now = request.app.state.clock()

    def render(number: str, day: date) -> RenderedInvoice:
        document = invoice.document.cancelled_by(number, day)
        return _render_or_fail("Stornorechnung", invoice.id, document, now)

    try:
        result = _write_document(
            "Stornorechnung", invoice.id, invoice.document, lambda: invoices.cancel(invoice.id, render)
        )
    except AlreadyCancelled:
        return _saved(invoice, "cancelled")
    if isinstance(result, Problem):
        # Alle Angaben sind eingefroren: Zu prüfen oder zu ändern gibt es für den Betreiber nichts
        problem = Problem(
            "Die Stornorechnung lässt sich nicht erstellen. Die Rechnung ist nicht storniert, und es ist "
            "keine Nummer verbraucht. Versuch es noch einmal. Hilft das nicht, steht im Log des Dienstes, "
            "woran es liegt."
        )
        return _cancel_page(request, invoices, invoice, problem=problem)
    request.app.state.backup_runner.request()
    return _saved(invoice, "cancelled")


# --- Löschen nach Ablauf der Aufbewahrung ---


def _delete_page(
    request: Request, invoices: InvoiceRepository, invoice: Invoice, *, refused: bool = False
) -> Response:
    cancellation = invoices.get_invoice(invoice.cancelled_by_id) if invoice.cancelled_by_id else None
    ends = [entry.retention_until for entry in (invoice, cancellation) if entry]
    return _invoices_page(
        request,
        "invoice_expired_delete.html",
        status_code=409 if refused else 200,
        invoice=invoice,
        title=_title(invoice),
        cancellation=cancellation,
        keep_until=max(ends),
        allowed=_is_expired(invoices, invoice, _today(request)),
        refused=refused,
    )


@router.get("/invoices/{invoice_id}/delete", response_class=HTMLResponse)
def delete_confirmation(
    request: Request, invoice_id: str, _: OwnerSessionDep, invoices: InvoicesDep
) -> Response:
    """Bestätigungsseite; löscht selbst nie."""
    return _delete_page(request, invoices, _original(invoices, _invoice_or_404(invoices, invoice_id)))


@router.post("/invoices/{invoice_id}/delete", dependencies=[Depends(require_csrf)])
def delete_invoice(request: Request, invoice_id: str, _: OwnerSessionDep, invoices: InvoicesDep) -> Response:
    invoice = _original(invoices, _invoice_or_404(invoices, invoice_id))
    if not _is_expired(invoices, invoice, _today(request)):
        return _delete_page(request, invoices, invoice, refused=True)
    try:
        invoices.delete_expired(invoice.id)
    except sqlite3.IntegrityError:
        # Ob die Frist vorbei ist, entscheidet die Uhr der Datenbank
        return _delete_page(request, invoices, invoice, refused=True)
    except LookupError:
        raise _no_invoice() from None
    return RedirectResponse(f"{INVOICES_PATH}?deleted=1", status_code=303)
