"""Datentypen, Summen und Zustände der Rechnungen.

Reine Regeln ohne I/O. Geld ist ``Decimal`` und wird nur mit :func:`cent` gerundet.
"""

from dataclasses import dataclass, replace
from datetime import date
from decimal import ROUND_HALF_UP, Decimal
from enum import StrEnum

from ..schools.models import BillingContent

# Erlaubte Einheiten einer Position (Codes nach UN/ECE Rec. 20) mit ihrem Namen auf dem Beleg
UNITS = {"C62": "Stück", "HUR": "Stunde", "LS": "pauschal"}
# Regelsteuersatz in Prozent
STANDARD_TAX_RATE = Decimal(19)
# Aufbewahrung in vollen Jahren, gerechnet ab dem Ende des Ausstellungsjahrs
RETENTION_YEARS = 8
# Hinweis auf jedem Beleg eines Kleinunternehmers (§ 34a UStDV)
SMALL_BUSINESS_NOTICE = "Steuerbefreiung für Kleinunternehmer (§ 19 UStG)"


def cent(value: Decimal) -> Decimal:
    """Kaufmännisch auf ganze Cent gerundet."""
    # „+ 0.00“ macht aus -0.00 eine 0.00
    return value.quantize(Decimal("0.01"), ROUND_HALF_UP) + Decimal("0.00")


class TaxMode(StrEnum):
    small_business = "small_business"
    standard = "standard"


class OrderStatus(StrEnum):
    draft = "draft"
    quoted = "quoted"
    confirmed = "confirmed"
    invoiced = "invoiced"
    declined = "declined"


class InvoiceKind(StrEnum):
    invoice = "invoice"
    cancellation = "cancellation"


class PaymentState(StrEnum):
    open = "open"
    partly = "partly"
    paid = "paid"
    overdue = "overdue"
    cancelled = "cancelled"


@dataclass(frozen=True)
class LineItem:
    """Eine Position; ``unit`` ist ein Schlüssel aus ``UNITS``."""

    name: str
    quantity: Decimal
    unit_price: Decimal
    unit: str = "C62"
    description: str = ""

    @property
    def net(self) -> Decimal:
        return cent(self.quantity * self.unit_price)


@dataclass(frozen=True)
class OrderContent:
    """Inhalt eines Auftrags. ``surcharge`` ist der Zuschlag bis zum Mindestbetrag (negativ: Anrechnung)."""

    lines: tuple[LineItem, ...]
    discount_percent: Decimal
    seats: int
    starts_on: date
    ends_on: date
    surcharge: Decimal
    note: str


@dataclass(frozen=True)
class Totals:
    lines: Decimal
    discount: Decimal
    net: Decimal
    tax_rate: Decimal
    tax: Decimal
    gross: Decimal


def totals(content: OrderContent, mode: TaxMode) -> Totals:
    """Der Rabatt gilt für das ganze Dokument, die Steuer für den Betrag nach Rabatt."""
    lines = cent(sum((line.net for line in content.lines), Decimal(0)))
    discount = cent(lines * content.discount_percent / 100)
    net = lines - discount
    tax_rate = STANDARD_TAX_RATE if mode == TaxMode.standard else Decimal(0)
    tax = cent(net * tax_rate / 100)
    return Totals(lines=lines, discount=discount, net=net, tax_rate=tax_rate, tax=tax, gross=net + tax)


@dataclass(frozen=True)
class Seller:
    """Absender der Belege. Von Steuernummer und USt-IdNr. darf eine leer sein."""

    name: str
    street: str
    postcode: str
    city: str
    contact: str
    phone: str
    email: str
    tax_number: str
    vat_id: str
    iban: str
    bank: str


@dataclass(frozen=True)
class InvoiceDocument:
    """Alles, was auf einem Beleg steht. ``cancels`` nennt Nummer und Datum der stornierten Rechnung."""

    kind: InvoiceKind
    number: str
    issued_on: date
    due_on: date | None
    seller: Seller
    recipient: BillingContent
    customer_number: str
    content: OrderContent
    tax_mode: TaxMode
    cancels: tuple[str, date] | None = None

    def cancelled_by(self, number: str, issued_on: date) -> "InvoiceDocument":
        """Stornorechnung über den ganzen Betrag, ohne den Hinweis der Rechnung."""
        # Das Minus steht in der Menge: einen negativen Preis verbietet die E-Rechnung (BR-27)
        lines = tuple(replace(line, quantity=-line.quantity) for line in self.content.lines)
        return replace(
            self,
            kind=InvoiceKind.cancellation,
            number=number,
            issued_on=issued_on,
            due_on=None,
            content=replace(self.content, lines=lines, note=""),
            cancels=(self.number, self.issued_on),
        )

    @property
    def cancellation_note(self) -> str:
        if self.cancels is None:
            return ""
        number, day = self.cancels
        return (
            f"Stornorechnung zur Rechnung {number} vom {day:%d.%m.%Y}. "
            "Die Rechnung wird vollständig aufgehoben."
        )

    @property
    def payment_terms(self) -> str:
        if self.kind == InvoiceKind.cancellation:
            return "Der stornierte Betrag wird verrechnet oder erstattet."
        return f"Zahlbar ohne Abzug bis {self.due_on:%d.%m.%Y}." if self.due_on else ""


def payment_state(gross: Decimal, paid: Decimal, due_on: date, today: date, cancelled: bool) -> PaymentState:
    """Storniert geht vor; der Fälligkeitstag selbst ist noch nicht überfällig."""
    if cancelled:
        return PaymentState.cancelled
    if paid >= gross:
        return PaymentState.paid
    if today > due_on:
        return PaymentState.overdue
    return PaymentState.partly if paid > 0 else PaymentState.open


def retention_until(issued_on: date) -> date:
    """Letzter Tag der Aufbewahrungsfrist."""
    return date(issued_on.year + RETENTION_YEARS, 12, 31)


def route_id_is_valid(value: str) -> bool:
    """Prüfziffer der Leitweg-ID nach ISO 7064 mod 97-10 (Buchstaben A=10 … Z=35)."""
    raw = value.replace("-", "")
    if value.count("-") not in (1, 2) or not raw.isascii() or not raw.isalnum():
        return False
    return int("".join(str(int(char, 36)) for char in raw)) % 97 == 1
