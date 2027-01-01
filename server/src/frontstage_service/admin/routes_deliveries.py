"""Rechnungen, Stornorechnungen und Erinnerungen verschicken oder als verschickt vermerken (FR-18.8).

Jedes Formular trägt eine einmalige Kennung. Sie wird gespeichert, bevor etwas hinausgeht; darum sendet auch
ein Doppelklick nur einmal. Gesendet wird ohne offene Transaktion und im Threadpool (sync-Routen).
"""

import logging
import sqlite3
from collections.abc import Mapping
from dataclasses import asdict, dataclass
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..invoices.forms import parse_mail
from ..invoices.mail import (
    Attachment,
    Mail,
    MailFailed,
    MailUnclear,
    build_message,
    invoice_mail,
    reminder_mail,
    send_message,
)
from ..invoices.models import (
    Delivery,
    DeliveryKind,
    DeliveryState,
    Invoice,
    InvoiceKind,
    PaymentState,
    latest_delivery,
)
from ..invoices.pdf import reminder_pdf
from ..invoices.repository import AlreadySent, DamagedInvoice, InvoiceChanged, InvoiceRepository
from ..schools.repository import SchoolRepository
from .auth import AdminSessionDep
from .csrf import require_csrf
from .order_view import Problem, file_download, german_moment, invoice_state, readable_party
from .routes_invoices import _invoice_or_404, _invoice_path, _invoices_page, _no_invoice, _title
from .routes_orders import InvoicesDep
from .routes_schools import BILLING_PATH, SCHOOLS_PATH, FormDep, SchoolsDep, _leave_to, _today

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/admin", tags=["admin"])

NOT_SENT = "Die E-Mail ist noch nicht verschickt. Prüf die Angaben und schick sie noch einmal ab."
NOT_MARKED = "Es ist noch nichts vermerkt. Versuch es noch einmal."


@dataclass(frozen=True)
class _Document:
    """Was je Art des Versands verschieden heißt; ``step`` ist das Ende der Adresse."""

    kind: DeliveryKind
    name: str
    step: str


def _document_of(invoice: Invoice, kind: DeliveryKind) -> _Document:
    if kind == DeliveryKind.reminder:
        return _Document(kind, "Zahlungserinnerung", "/reminder")
    name = "Rechnung" if invoice.kind == InvoiceKind.invoice else "Stornorechnung"
    return _Document(kind, name, "/send")


def _stale(invoice: Invoice) -> HTTPException:
    return _leave_to(_invoice_path(invoice, "?stale=1"))


def _is_sendable(request: Request, invoice: Invoice, kind: DeliveryKind) -> bool:
    """Stornierte Rechnungen gehen nicht mehr hinaus, Erinnerungen nur zu Überfälligem."""
    if invoice.document is None or invoice.cancelled_by_id:
        return False
    return kind == DeliveryKind.invoice or invoice_state(invoice, _today(request)) == PaymentState.overdue


def _has_xrechnung(invoice: Invoice) -> bool:
    """Nur mit E-Mail des Empfängers ist beim Ausstellen eine entstanden (``routes_invoices._rendered``)."""
    return bool(invoice.document and invoice.document.recipient.email)


def _seen(request: Request, invoice: Invoice, kind: DeliveryKind, *, manual: bool) -> str:
    """Worauf sich der Text bezieht: offener Betrag, bei Erinnerungen auch der Tag, von dem ihre Frist zählt.

    Leer, wenn eine Rechnung von Hand vermerkt wird: Eine Zahlung ändert nichts daran, dass sie hinausging.
    """
    if kind == DeliveryKind.reminder:
        return f"{_today(request)} {invoice.open_amount}"
    return "" if manual else str(invoice.open_amount)


def _reminder_name(invoice: Invoice) -> str:
    return f"{invoice.number}-Zahlungserinnerung.pdf"


def _attachments(
    request: Request, invoices: InvoiceRepository, invoice: Invoice, kind: DeliveryKind
) -> list[Attachment]:
    if kind == DeliveryKind.reminder:
        pdf = reminder_pdf(invoice.document, invoice.open_amount, request.app.state.clock())
        return [Attachment(_reminder_name(invoice), pdf, "pdf")]
    subtypes = ("pdf", "xml") if _has_xrechnung(invoice) else ("pdf",)
    return [
        Attachment(f"{invoice.number}.{subtype}", invoices.invoice_file(invoice.id, subtype), subtype)
        for subtype in subtypes
    ]


def _consent_path(schools: SchoolRepository, invoice: Invoice) -> str:
    """Wo die Zustimmung zur elektronischen Rechnung fehlt; leer, wenn sie vermerkt ist.

    Es zählt der heutige Stand des Empfängers. Gibt es ihn nicht mehr, gilt, was beim Ausstellen vermerkt war.
    """
    school = schools.get_school(invoice.school_id)
    party = readable_party(schools, school) if school else None
    if (party.content if party else invoice.document.recipient).accepts_electronic:
        return ""
    if party:
        return f"{BILLING_PATH}/{party.id}/edit?school={school.id}"
    return f"{SCHOOLS_PATH}/{invoice.school_id}/billing"


def _delivery_page(
    request: Request,
    invoices: InvoiceRepository,
    schools: SchoolRepository,
    invoice: Invoice,
    kind: DeliveryKind,
    *,
    manual: bool,
    values: Mapping[str, str] | None = None,
    delivery_id: UUID | None = None,
    errors: Mapping[str, str] | None = None,
    problem: Problem | None = None,
) -> Response:
    today = _today(request)
    smtp = request.app.state.settings.smtp
    manual = manual or smtp is None
    deliveries = invoices.deliveries(invoice.id)
    earlier = latest_delivery(deliveries, kind)
    if kind == DeliveryKind.reminder:
        suggested = reminder_mail(invoice, today)
    else:
        suggested = invoice_mail(invoice, today, with_xml=_has_xrechnung(invoice))
    fields = asdict(suggested)
    return _invoices_page(
        request,
        "invoice_send.html",
        errors=errors,
        status_code=409 if problem else 200,
        invoice=invoice,
        title=_title(invoice),
        what=_document_of(invoice, kind),
        is_reminder=kind == DeliveryKind.reminder,
        manual=manual,
        sender=smtp.sender if smtp else "",
        values=values or {**fields, "message": fields["text"]},
        suggested=suggested,
        attachments=[_reminder_name(invoice)]
        if kind == DeliveryKind.reminder
        else [f"{invoice.number}.pdf"] + [f"{invoice.number}.xml"] * _has_xrechnung(invoice),
        has_xrechnung=_has_xrechnung(invoice),
        consent_path=_consent_path(schools, invoice) if kind == DeliveryKind.invoice else "",
        route_id=invoice.document.recipient.route_id,
        earlier=earlier,
        earlier_at=german_moment(earlier.created_at) if earlier else "",
        never_sent=latest_delivery(deliveries, DeliveryKind.invoice) is None,
        delivery_id=delivery_id or uuid4(),
        seen=_seen(request, invoice, kind, manual=manual),
        problem=problem,
    )


def _result(invoice: Invoice, delivery: Delivery) -> Response:
    """Zur Rechnung. Einen Erfolg meldet nur, was wirklich angenommen ist; das Übrige steht dort ohnehin."""
    saved = ""
    if delivery.state == DeliveryState.sent:
        saved = "?saved=" + (
            "marked" if not delivery.by_mail else {"invoice": "sent"}.get(delivery.kind, "reminded")
        )
    return RedirectResponse(_invoice_path(invoice, saved), status_code=303)


def _used_up(known: Delivery, *, manual: bool) -> Problem:
    """Die Kennung ist verbraucht, und was jetzt ankam, ist weder verschickt noch vermerkt."""
    if known.state == DeliveryState.failed:
        return Problem(NOT_MARKED if manual else NOT_SENT)
    if manual:
        mail = {
            DeliveryState.sending: "Die E-Mail von dieser Seite wird gerade verschickt.",
            DeliveryState.unclear: "Die E-Mail von dieser Seite ist vielleicht angekommen.",
        }.get(known.state, "Mit dieser Seite ging schon eine E-Mail hinaus.")
        return Problem(f"Es ist nichts vermerkt. {mail}")
    if not known.by_mail:
        return Problem("Die E-Mail ist nicht verschickt: Der Versand ist schon von Hand vermerkt.")
    earlier = {
        DeliveryState.sending: "Die frühere Fassung wird gerade verschickt.",
        DeliveryState.unclear: "Die frühere Fassung ist vielleicht angekommen.",
    }.get(known.state, "Die frühere Fassung ging hinaus.")
    return Problem(f"Deine Änderungen sind nicht verschickt. {earlier}")


def _delivery_id(form: Mapping[str, str]) -> UUID | None:
    try:
        return UUID(form.get("delivery_id", ""))
    except ValueError:
        return None


def _deliver(
    request: Request,
    invoices: InvoiceRepository,
    schools: SchoolRepository,
    invoice: Invoice,
    kind: DeliveryKind,
    form: Mapping[str, str],
) -> Response:
    smtp = request.app.state.settings.smtp
    manual = form.get("manual") == "1"
    delivery_id = _delivery_id(form)

    def show(**options: object) -> Response:
        values = (
            None if manual else {name: form.get(name, "") for name in ("recipient", "subject", "message")}
        )
        return _delivery_page(
            request, invoices, schools, invoice, kind, manual=manual, values=values, **options
        )

    mail: Mail | None = None
    errors: dict[str, str] = {}
    if not manual:
        mail, errors = parse_mail(form)
    fingerprint = mail.fingerprint if mail else ""

    def is_repeat(known: Delivery) -> bool:
        """Dasselbe unverändert abgeschickt, etwa mit einem Doppelklick: Dann gilt der frühere Ausgang."""
        return known.state != DeliveryState.failed and not errors and known.fingerprint == fingerprint

    known = invoices.get_delivery(delivery_id) if delivery_id else None
    if known and (known.invoice_id, known.kind) != (invoice.id, kind):
        raise _stale(invoice)
    if known and is_repeat(known):
        return _result(invoice, known)
    seen = _seen(request, invoice, kind, manual=manual)
    if not _is_sendable(request, invoice, kind) or form.get("seen", "") != seen:
        raise _stale(invoice)
    if known:
        return show(problem=_used_up(known, manual=manual), errors=errors)
    if not manual and smtp is None:
        return show(
            problem=Problem("Die E-Mail ist nicht verschickt: Im Dienst ist kein Mailserver eingerichtet.")
        )
    if errors:
        return show(delivery_id=delivery_id, errors=errors)
    if delivery_id is None:
        return show(problem=Problem(NOT_MARKED if manual else NOT_SENT))

    message = None
    if mail:
        try:
            # Vor dem Reservieren: Scheitert es hier, ist die Kennung noch frei
            attachments = _attachments(request, invoices, invoice, kind)
            sender_name = invoice.document.seller.name
            message = build_message(smtp, sender_name, mail, attachments, request.app.state.clock())
        except DamagedInvoice:
            text = (
                "Die E-Mail ist nicht verschickt: Eine Datei dieses Belegs ist beschädigt. "
                "Hol sie aus einer früheren Sicherung zurück."
            )
            return show(delivery_id=delivery_id, problem=Problem(text))
        except LookupError:
            raise _no_invoice() from None  # eben gelöscht
        except Exception as error:  # noqa: BLE001
            # Nur die Art: Der Text der Ausnahme kann Inhalte nennen
            logger.error("E-Mail zu %s nicht erstellt (%s).", invoice.number, type(error).__name__)
            text = "Die E-Mail ist nicht verschickt, sie lässt sich nicht erstellen. Den Grund nennt das Log."
            return show(delivery_id=delivery_id, problem=Problem(text))
    try:
        known = invoices.start_delivery(
            delivery_id,
            invoice.id,
            kind,
            by_mail=not manual,
            fingerprint=fingerprint,
            again=form.get("again", ""),
            open_amount=invoice.open_amount if seen else None,
        )
    except AlreadySent:
        done = "Es ist nichts vermerkt" if manual else "Die E-Mail ist nicht verschickt"
        text = f"{done}, denn es gab schon einen früheren Versand. Näheres steht unten."
        return show(delivery_id=delivery_id, problem=Problem(text))
    except InvoiceChanged:
        raise _stale(invoice) from None
    except LookupError:
        raise _no_invoice() from None
    if known and not is_repeat(known):
        # Ein paralleles Absenden war schneller
        return show(problem=_used_up(known, manual=manual))
    if known is None and message is not None:
        state = DeliveryState.sent
        problem = None
        try:
            send_message(smtp, message)
        except MailFailed as error:
            logger.error("E-Mail zu %s nicht verschickt (%s).", invoice.number, error.cause)
            state, problem = DeliveryState.failed, Problem(f"Die E-Mail ist nicht verschickt. {error.text}")
        except MailUnclear:
            logger.error("E-Mail zu %s: Ausgang unklar, die Bestätigung fehlt.", invoice.number)
            state = DeliveryState.unclear
        try:
            invoices.finish_delivery(delivery_id, state)
        except (sqlite3.Error, LookupError) as error:
            # Der Eintrag bleibt auf „läuft“ und gilt nach kurzer Zeit als unklar: Mehr ist nicht belegt
            logger.error("Versand zu %s nicht vermerkt (%s).", invoice.number, type(error).__name__)
        if problem:
            return show(problem=problem)
    stored = known or invoices.get_delivery(delivery_id)
    if stored is None:
        raise _no_invoice()
    return _result(invoice, stored)


def _open_page(
    request: Request,
    invoices: InvoiceRepository,
    schools: SchoolRepository,
    invoice_id: str,
    kind: DeliveryKind,
    manual: str,
) -> Response:
    invoice = _invoice_or_404(invoices, invoice_id)
    if not _is_sendable(request, invoice, kind):
        raise _leave_to(_invoice_path(invoice))
    return _delivery_page(request, invoices, schools, invoice, kind, manual=manual == "1")


@router.get("/invoices/{invoice_id}/send", response_class=HTMLResponse)
def send_form(
    request: Request,
    invoice_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    manual: str = "",
) -> Response:
    """Zeigt, was hinausginge; verschickt selbst nie."""
    return _open_page(request, invoices, schools, invoice_id, DeliveryKind.invoice, manual)


@router.post("/invoices/{invoice_id}/send", dependencies=[Depends(require_csrf)])
def send_invoice(
    request: Request,
    invoice_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    form: FormDep,
) -> Response:
    invoice = _invoice_or_404(invoices, invoice_id)
    return _deliver(request, invoices, schools, invoice, DeliveryKind.invoice, form)


@router.get("/invoices/{invoice_id}/reminder", response_class=HTMLResponse)
def reminder_form(
    request: Request,
    invoice_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    manual: str = "",
) -> Response:
    return _open_page(request, invoices, schools, invoice_id, DeliveryKind.reminder, manual)


@router.post("/invoices/{invoice_id}/reminder", dependencies=[Depends(require_csrf)])
def send_reminder(
    request: Request,
    invoice_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoicesDep,
    form: FormDep,
) -> Response:
    invoice = _invoice_or_404(invoices, invoice_id)
    return _deliver(request, invoices, schools, invoice, DeliveryKind.reminder, form)


@router.get("/invoices/{invoice_id}/reminder.pdf")
def reminder_pdf_download(
    request: Request, invoice_id: str, _: AdminSessionDep, invoices: InvoicesDep
) -> Response:
    """Die Erinnerung, wie sie heute hinausginge; sie wird nirgends gespeichert."""
    invoice = _invoice_or_404(invoices, invoice_id)
    if not _is_sendable(request, invoice, DeliveryKind.reminder):
        raise _leave_to(_invoice_path(invoice))
    (attachment,) = _attachments(request, invoices, invoice, DeliveryKind.reminder)
    return file_download(attachment.content, attachment.filename, "application/pdf")
