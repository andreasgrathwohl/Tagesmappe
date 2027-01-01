"""Gemeinsames der Seiten zu Aufträgen und Rechnungen: Zustände, Zeilen, Beträge und der Beleg als Datensatz.

Liest nur; die Routen entscheiden, was geschieht.
"""

from collections.abc import Iterable
from dataclasses import asdict, dataclass
from datetime import date, timedelta
from decimal import Decimal
from uuid import UUID

from fastapi.responses import Response

from ..invoices.models import (
    InvoiceDocument,
    InvoiceKind,
    Order,
    OrderContent,
    OrderStatus,
    Seller,
    TaxMode,
    euro,
    german_number,
    totals,
)
from ..invoices.pdf import unprintable_characters
from ..invoices.repository import InvoiceRepository
from ..repository import UNREADABLE
from ..schools.models import BillingContent, BillingParty, School, berlin_today
from ..schools.repository import SchoolRepository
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


def german_day(day: date) -> str:
    return f"{day:%d.%m.%Y}"


def codes(count: int) -> str:
    return f"{count} {'Code' if count == 1 else 'Codes'}"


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


def amount_rows(content: OrderContent, mode: TaxMode) -> list[tuple[str, Decimal]]:
    """Beträge wie auf dem Beleg; der letzte ist der Gesamtbetrag."""
    sums = totals(content, mode)
    rows = []
    if sums.discount:
        rows.append(("Summe der Positionen", sums.lines))
        rows.append((f"Rabatt {german_number(content.discount_percent)} %", -sums.discount))
    if mode == TaxMode.standard:
        rows.append(("Nettobetrag", sums.net))
        rows.append((f"Umsatzsteuer {german_number(sums.tax_rate)} %", sums.tax))
    return [*rows, ("Gesamtbetrag", sums.gross)]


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
            found.append(f"{name}: {', '.join(f'„{char}“' for char in unknown[:5])}")
    if found:
        return Problem(f"{what} Diese Zeichen lassen sich nicht drucken. {'; '.join(found)}.")
    return Problem(f"{what} Prüfe Absender, Rechnungsempfänger und Positionen.")


def pdf_download(content: bytes, filename: str) -> Response:
    """``filename`` besteht nur aus Nummer oder Datum, nie aus einem Namen."""
    headers = {
        **NO_STORE,
        "Content-Disposition": f'attachment; filename="{filename}"',
        "X-Content-Type-Options": "nosniff",
    }
    return Response(content, media_type="application/pdf", headers=headers)
