"""Gemeinsames der Seiten zu Aufträgen und Rechnungen: Zustände, Zeilen, Beträge und der Beleg als Datensatz.

Liest nur; die Routen entscheiden, was geschieht.
"""

from collections.abc import Callable, Iterable
from dataclasses import asdict, dataclass
from datetime import date, datetime, timedelta
from enum import StrEnum
from uuid import UUID

from fastapi import Request
from fastapi.responses import Response

from ..audit import AuditEntry
from ..backup import backup_is_fresh
from ..invoices.models import (
    Invoice,
    InvoiceDocument,
    InvoiceKind,
    Order,
    OrderContent,
    OrderStatus,
    PaymentState,
    Seller,
    TaxMode,
    euro,
    payment_state,
    totals,
)
from ..invoices.pdf import shown_character, unprintable_characters
from ..invoices.repository import InvoiceRepository
from ..repository import BERLIN, UNREADABLE
from ..schools.models import (
    BillingContent,
    BillingParty,
    LicenseState,
    School,
    berlin_today,
    german_day,
    license_state,
)
from ..schools.repository import SchoolRepository
from .auth import is_owner, open_admins
from .routes_feedback import NO_STORE

ORDERS_PATH = "/admin/orders"
INVOICES_PATH = "/admin/invoices"
BILLING_SETTINGS_PATH = "/admin/settings/billing"

ORDER_STATES = {
    OrderStatus.draft: "Entwurf",
    OrderStatus.quoted: "Angebot erstellt",
    OrderStatus.confirmed: "Angenommen",
    OrderStatus.invoiced: "Rechnung ausgestellt",
    OrderStatus.declined: "Abgelehnt",
}
INVOICE_STATES = {
    PaymentState.open.value: "Offen",
    PaymentState.partly.value: "Teilweise bezahlt",
    PaymentState.overdue.value: "Überfällig",
    PaymentState.paid.value: "Bezahlt",
    PaymentState.cancelled.value: "Storniert",
    InvoiceKind.cancellation.value: "Stornorechnung",
}
TAX_MODES = {
    TaxMode.small_business: "Kleinunternehmer (§ 19 UStG)",
    TaxMode.standard: "Regelbesteuerung (19 % Umsatzsteuer)",
}
# Offen: kann noch zu einer Rechnung werden
OPEN_STATES = (OrderStatus.draft, OrderStatus.quoted, OrderStatus.confirmed)

# Die Vorschau geht immer, auch bevor alles eingetragen ist
_NO_SELLER = Seller("Absender fehlt noch", *[""] * 10)
_NO_RECIPIENT = BillingContent("Rechnungsempfänger fehlt noch")


@dataclass(frozen=True)
class Problem:
    """Meldung auf einer Seite, wahlweise mit dem Ort, an dem sie sich beheben lässt."""

    text: str
    href: str = ""
    label: str = ""


def owner_only(request: Request, problem: Problem) -> Problem:
    """Beheben lässt es sich in den Einstellungen: Die Mitarbeit erfährt, wer das kann, statt eines Links."""
    return problem if is_owner(request) else Problem(problem.text, "", "Das kann nur ein Inhaber ändern.")


def codes(count: int) -> str:
    return f"{count} {'Code' if count == 1 else 'Codes'}"


class GrantedCodes(StrEnum):
    """Was von den Codes eines Auftrags ohne gültige Rechnung stimmt."""

    valid = "valid"
    # Beginn noch nicht erreicht, Ende vorbei oder Schule gesperrt
    entered = "entered"
    # Die Lizenz ist entfernt
    removed = "removed"
    # ``Order.grant_lost``: Annehmen zählte womöglich doppelt, Ablehnen nähme nichts heraus
    lost = "lost"


def granted_codes(order: Order, school: School, today: date) -> GrantedCodes | None:
    """``None``, wenn der Auftrag nichts eingetragen hat oder eine gültige Rechnung da ist."""
    if not order.granted or order.status == OrderStatus.invoiced:
        return None
    if school.license is None:
        return GrantedCodes.removed
    if order.grant_lost:
        return GrantedCodes.lost
    if license_state(school, today) is LicenseState.active:
        return GrantedCodes.valid
    return GrantedCodes.entered


def small_business_ended(year: int) -> str:
    """Dringlich, sobald eine Grenze überschritten ist, die für dieses laufende Jahr zählt."""
    return (
        f"Nach den hinterlegten Grenzen gilt die Kleinunternehmerregelung {year} nicht mehr. "
        "Bitte sofort mit dem Steuerberater klären."
    )


def customer_number(school_id: UUID) -> str:
    """Kundennummer auf den Belegen: fest je Schule und ohne Rückschluss auf ihren Namen."""
    return f"K-{school_id.hex[:8].upper()}"


def order_title(order: Order) -> str:
    """Ohne Namen: Der Seitentitel wird beim Drucken zum Dateinamen."""
    return f"Auftrag vom {german_day(berlin_today(order.created_at))}"


def readable_party(schools: SchoolRepository, school: School) -> BillingParty | None:
    """Der Rechnungsempfänger; ``None`` auch, wenn seine Angaben beschädigt sind."""
    party = schools.get_billing_party(school.billing_party_id) if school.billing_party_id else None
    return None if party is None or party.content.name == UNREADABLE else party


def order_rows(invoices: InvoiceRepository, orders: Iterable[Order], today: date) -> list[dict[str, object]]:
    """Zeilen einer Auftragsliste."""
    mode = invoices.tax_mode_on(today)
    rows = []
    for order in orders:
        invoice = invoices.find_invoice_for_order(order.id) if order.status == OrderStatus.invoiced else None
        if order.content is None:
            details = ["Inhalt beschädigt"]
        else:
            gross = invoice.gross if invoice else totals(order.content, mode).gross
            details = [codes(order.content.seats), euro(gross)]
        details.append((invoice.number if invoice else order.quote_number) or "")
        rows.append(
            {
                "id": order.id,
                "title": order_title(order),
                "details": " · ".join(filter(None, details)),
                "state_key": order.status.value,
                "state": ORDER_STATES[order.status],
            }
        )
    return rows


def paid_by_minimum(content: OrderContent) -> bool:
    """Nachbestellung, die ein früherer Mindestbetrag schon deckt."""
    return content.surcharge < 0 and totals(content, TaxMode.small_business).gross == 0


def order_document(
    invoices: InvoiceRepository, order: Order, party: BillingParty | None, number: str, day: date
) -> InvoiceDocument:
    """Der Auftrag als Rechnung vom Tag ``day``; was fehlt, steht als Platzhalter darin.

    Liest nur, darf also in einem ``render`` laufen.
    """
    assert order.content is not None  # noqa: S101 – die Routen fangen Beschädigtes vorher ab
    return InvoiceDocument(
        kind=InvoiceKind.invoice,
        number=number,
        issued_on=day,
        due_on=day + timedelta(days=invoices.get_due_days()),
        seller=invoices.get_seller() or _NO_SELLER,
        recipient=party.content if party else _NO_RECIPIENT,
        customer_number=customer_number(order.school_id),
        content=order.content,
        tax_mode=invoices.tax_mode_on(day),
    )


def _texts(value: object) -> Iterable[str]:
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for item in value.values():
            yield from _texts(item)
    elif isinstance(value, list | tuple):
        for item in value:
            yield from _texts(item)


def render_problem(what: str, document: InvoiceDocument) -> Problem:
    """Warum sich ein Beleg nicht erzeugen ließ, ohne den Text der Ausnahme: Der kann Inhalte nennen."""
    found = []
    for name, part in (
        ("Absender", document.seller),
        ("Rechnungsempfänger", document.recipient),
        ("Auftrag", document.content),
    ):
        unknown = unprintable_characters("".join(_texts(asdict(part))))
        if unknown:
            found.append(f"{name}: {', '.join(map(shown_character, unknown[:5]))}")
    if found:
        return Problem(f"{what} Diese Zeichen lassen sich nicht drucken. {'; '.join(found)}.")
    return Problem(f"{what} Prüfe Absender, Rechnungsempfänger und Positionen.")


def german_moment(when: datetime) -> str:
    local = when.astimezone(BERLIN)
    return f"{german_day(local)}, {local:%H:%M} Uhr"


def log_rows(
    request: Request, entries: Iterable[AuditEntry], text: Callable[[AuditEntry], str]
) -> list[tuple[str, str, str]]:
    """Zeitpunkt, Vorgang und Person; das Protokoll kennt nur Kennungen, der Name kommt aus dem Konto.

    Ohne Person bleiben Einträge aus der Zeit vor den Konten und Befehle am Server.
    """
    entries = list(entries)
    names: dict[str, str] = {}
    if any(entry.actor for entry in entries):
        with open_admins(request) as admins:
            names = admins.names()
    return [
        (
            german_moment(entry.at),
            text(entry),
            names.get(entry.actor, "gelöschtes Konto") if entry.actor else "",
        )
        for entry in entries
    ]


def invoice_state(invoice: Invoice, today: date) -> str:
    """Schlüssel aus ``INVOICE_STATES``."""
    if invoice.kind == InvoiceKind.cancellation or invoice.due_on is None:
        return InvoiceKind.cancellation.value
    cancelled = invoice.cancelled_by_id is not None
    return payment_state(invoice.gross, invoice.paid, invoice.due_on, today, cancelled).value


def backup_problem(request: Request) -> Problem | None:
    """Ohne frische Sicherung wird nichts ausgestellt (ADR-0034, E7). Liest nur, was der Dienst sich merkt."""
    state = request.app.state
    latest = state.backup_runner.last_success
    if backup_is_fresh(latest, state.clock()):
        return None
    if latest is None and state.settings.backup_dir is None:
        text = (
            "Es ist noch keine Sicherung eingerichtet. Dafür braucht der Dienst einen Ordner in BACKUP_DIR."
        )
    elif latest is None:
        text = "Es gibt noch keine fertige Sicherung. Nach einem Start dauert sie einen Moment."
    else:
        text = f"Die letzte Sicherung ist älter als zwei Tage ({german_moment(latest)})."
    return owner_only(request, Problem(text, f"{BILLING_SETTINGS_PATH}#h-backup", "Sicherung prüfen"))


def file_download(content: bytes, filename: str, media_type: str) -> Response:
    """``filename`` besteht nur aus Nummer oder Datum, nie aus einem Namen."""
    headers = {
        **NO_STORE,
        "Content-Disposition": f'attachment; filename="{filename}"',
        "X-Content-Type-Options": "nosniff",
    }
    return Response(content, media_type=media_type, headers=headers)
