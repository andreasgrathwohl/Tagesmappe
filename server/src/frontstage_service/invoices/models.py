"""Datentypen, Summen und Zustände der Rechnungen.

Reine Regeln ohne I/O. Geld ist ``Decimal`` und wird nur mit :func:`cent` gerundet.
"""

import hashlib
from collections.abc import Sequence
from dataclasses import dataclass, field, replace
from datetime import date, datetime
from decimal import ROUND_HALF_UP, Decimal
from enum import StrEnum
from uuid import UUID

from ..schools.models import BillingContent, SchoolLicense, german_day

# Erlaubte Einheiten einer Position (Codes nach UN/ECE Rec. 20) mit ihrem Namen auf dem Beleg
UNITS = {"C62": "Stück", "HUR": "Stunde", "LS": "pauschal"}
# Regelsteuersatz in Prozent
STANDARD_TAX_RATE = Decimal(19)
# Aufbewahrung in vollen Jahren, gerechnet ab dem Ende des Ausstellungsjahrs
RETENTION_YEARS = 8
# Hinweis auf jedem Beleg eines Kleinunternehmers (§ 34a UStDV)
SMALL_BUSINESS_NOTICE = "Steuerbefreiung für Kleinunternehmer (§ 19 UStG)"
# Grenzen der Kleinunternehmerregelung (§ 19 UStG): für das Folgejahr und für das laufende Jahr
REVENUE_LIMITS = (Decimal(25_000), Decimal(100_000))
# Ab diesem Anteil einer Grenze kommt der Hinweis
REVENUE_NOTICE_PERCENT = 80


_NOTHING = Decimal("0.00")


def cent(value: Decimal) -> Decimal:
    """Kaufmännisch auf ganze Cent gerundet."""
    # „+ 0.00“ macht aus -0.00 eine 0.00
    return value.quantize(Decimal("0.01"), ROUND_HALF_UP) + Decimal("0.00")


def german_number(value: Decimal, places: int = 0) -> str:
    """Deutsche Schreibweise mit mindestens ``places`` Nachkommastellen und echtem Minuszeichen."""
    places = max(places, -value.normalize().as_tuple().exponent)
    return f"{value:,.{places}f}".translate(str.maketrans(",.-", ".,−"))


def euro(value: Decimal) -> str:
    return f"{german_number(value, 2)} €"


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
    """Eine Position; ``unit`` ist ein Schlüssel aus ``UNITS``.

    ``is_surcharge`` kennzeichnet den Zuschlag bis zum Mindestbetrag und seine Anrechnung, auch wenn jemand
    sie umbenennt.
    """

    name: str
    quantity: Decimal
    unit_price: Decimal
    unit: str = "C62"
    description: str = ""
    is_surcharge: bool = False

    @property
    def net(self) -> Decimal:
        return cent(self.quantity * self.unit_price)


@dataclass(frozen=True)
class OrderContent:
    """Inhalt eines Auftrags."""

    lines: tuple[LineItem, ...]
    discount_percent: Decimal
    seats: int
    starts_on: date
    ends_on: date
    note: str

    @property
    def surcharge(self) -> Decimal:
        """Zuschlag bis zum Mindestbetrag vor Rabatt (negativ: Anrechnung)."""
        return cent(sum((line.net for line in self.lines if line.is_surcharge), Decimal(0)))

    @property
    def paid_surcharge(self) -> Decimal:
        """Der Zuschlag nach Rabatt; ihn rechnet die nächste Bestellung an.

        Gerundet wird wie in ``totals``: erst der Abzug. Weil dort nur einmal über alle Positionen gerundet
        wird, kann die Summe einzeln gerundeter Anteile um einen Cent abweichen. Es gilt dieser Anteil; der
        Cent zählt zu den übrigen Positionen, der Betrag der Rechnung bleibt, wie er ist.
        """
        return self.surcharge - cent(self.surcharge * self.discount_percent / 100)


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


def amount_rows(
    content: OrderContent, mode: TaxMode, total_name: str = "Gesamtbetrag"
) -> list[tuple[str, Decimal]]:
    """Die Zeilen unter den Positionen, auf dem Beleg wie in der Verwaltung; zuletzt der Gesamtbetrag."""
    sums = totals(content, mode)
    rows = []
    if sums.discount:
        rows.append(("Summe der Positionen", sums.lines))
        rows.append((f"Rabatt {german_number(content.discount_percent)} %", -sums.discount))
    if mode == TaxMode.standard:
        rows.append(("Nettobetrag", sums.net))
        rows.append((f"Umsatzsteuer {german_number(sums.tax_rate)} %", sums.tax))
    return [*rows, (total_name, sums.gross)]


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
            f"Stornorechnung zur Rechnung {number} vom {german_day(day)}. "
            "Die Rechnung wird vollständig aufgehoben."
        )

    @property
    def nothing_to_pay(self) -> bool:
        """Beleg über 0,00 €, etwa eine Nachbestellung, die der Mindestbetrag schon deckt."""
        return totals(self.content, self.tax_mode).gross == 0

    @property
    def payment_terms(self) -> str:
        if self.nothing_to_pay:
            return "Es ist nichts zu zahlen."
        if self.kind == InvoiceKind.cancellation:
            return "Der stornierte Betrag wird verrechnet oder erstattet."
        return f"Zahlbar ohne Abzug bis {german_day(self.due_on)}." if self.due_on else ""


@dataclass(frozen=True)
class RenderedInvoice:
    """Ein fertiger Beleg, wie er eingefroren wird."""

    document: InvoiceDocument
    pdf: bytes
    xml: bytes


@dataclass(frozen=True)
class Order:
    """Auftrag; ``content`` ist ``None``, wenn der Datensatz beschädigt ist.

    Die Angaben zum Angebot bleiben nach einer Änderung stehen, bis es ein neues gibt: Das alte ist schon
    verschickt. ``granted``: Seine Codes stehen in der Lizenz; das gilt auch nach einem Storno und einer
    Änderung, bis er abgelehnt ist. ``revision`` zählt jeden Schritt am Auftrag:
    Daran erkennt eine Seite, ob sie veraltet ist.
    """

    id: UUID
    school_id: UUID
    status: OrderStatus
    content: OrderContent | None
    quote_number: str | None
    quoted_on: date | None
    quote_valid_until: date | None
    quote_tax_mode: TaxMode | None
    confirmed_on: date | None
    granted: bool
    # Seine Codes standen in der Lizenz, aber der Eintrag dazu ging mit beschädigtem Inhalt verloren
    grant_lost: bool
    created_at: datetime
    updated_at: datetime
    revision: int

    @property
    def damaged(self) -> bool:
        return self.content is None


@dataclass(frozen=True)
class Invoice:
    """Ausgestellter Beleg; ``document`` ist ``None``, wenn der Inhalt beschädigt ist.

    ``cancels_id`` zeigt vom Storno auf die Rechnung, ``cancelled_by_id`` von der Rechnung auf ihr Storno.
    """

    id: UUID
    number: str
    kind: InvoiceKind
    order_id: UUID
    school_id: UUID
    cancels_id: UUID | None
    cancelled_by_id: UUID | None
    issued_on: date
    due_on: date | None
    tax_mode: TaxMode
    net: Decimal
    tax: Decimal
    gross: Decimal
    paid: Decimal
    retention_until: date
    created_at: datetime
    document: InvoiceDocument | None

    @property
    def damaged(self) -> bool:
        return self.document is None

    @property
    def _is_due(self) -> bool:
        return self.kind == InvoiceKind.invoice and self.cancelled_by_id is None

    @property
    def open_amount(self) -> Decimal:
        """Was noch zu zahlen ist; bei Stornierten und Stornorechnungen nichts."""
        return max(self.gross - self.paid, _NOTHING) if self._is_due else _NOTHING

    @property
    def overpaid(self) -> Decimal:
        return max(self.paid - self.gross, _NOTHING) if self._is_due else _NOTHING

    @property
    def to_refund(self) -> Decimal:
        """Was auf eine stornierte Rechnung eingegangen und noch nicht erstattet ist."""
        return self.paid if self.cancelled_by_id else _NOTHING


@dataclass(frozen=True)
class Payment:
    """Zahlungseingang; negativ bei Gegenbuchung oder Erstattung."""

    id: int
    invoice_id: UUID
    amount: Decimal
    received_on: date


class DeliveryKind(StrEnum):
    invoice = "invoice"
    reminder = "reminder"


class DeliveryState(StrEnum):
    """``unclear``: Die Nachricht ging womöglich hinaus, eine Bestätigung des Mailservers fehlt."""

    sending = "sending"
    sent = "sent"
    failed = "failed"
    unclear = "unclear"


@dataclass(frozen=True)
class Delivery:
    """Versand eines Belegs oder einer Erinnerung; ``by_mail`` ist falsch, wenn er von Hand vermerkt ist.

    ``fingerprint`` steht für Empfänger, Betreff und Text (``Mail.fingerprint``), ``None`` für unlesbar.
    """

    id: UUID
    invoice_id: UUID
    kind: DeliveryKind
    by_mail: bool
    state: DeliveryState
    created_at: datetime
    fingerprint: str | None = field(default="", repr=False)


def latest_delivery(deliveries: Sequence[Delivery], kind: DeliveryKind) -> Delivery | None:
    """Der letzte Versand, der angekommen ist oder sein könnte; Gescheitertes zählt nicht."""
    found = [entry for entry in deliveries if entry.kind == kind and entry.state != DeliveryState.failed]
    return found[-1] if found else None


@dataclass(frozen=True)
class AuditEntry:
    at: datetime
    action: str
    subject: str


@dataclass(frozen=True)
class LicenseGrant:
    """Was ein angenommener Auftrag in die Lizenz eingetragen hat.

    ``position`` zählt je Schule in der Reihenfolge der ersten Annahme, ``confirmed_on`` ist deren Tag.
    ``before`` und ``after`` sind die Lizenz direkt vor und nach diesem Auftrag. ``edited_after`` merkt sich
    dauerhaft, dass die Lizenz danach von Hand geändert wurde.
    """

    position: int
    confirmed_on: date
    seats: int
    starts_on: date
    ends_on: date
    before: SchoolLicense | None = None
    after: SchoolLicense | None = None
    edited_after: bool = False

    def applied_to(self, license: SchoolLicense | None) -> "LicenseGrant":
        return replace(self, before=license, after=extended_license(license, self, self.confirmed_on))


@dataclass(frozen=True)
class LicensePreview:
    """Die Lizenz nach dem Annehmen oder Ablehnen.

    ``edited_by_hand``: Sie wurde von Hand geändert; der Auftrag ändert sie darum nicht.
    ``already_entered``: Der Auftrag steht mit denselben Codes und demselben Zeitraum schon darin.
    ``set_by_later``: Der Auftrag ändert seinen eigenen Eintrag, aber ein später angenommener gleicht das aus.
    """

    license: SchoolLicense | None
    edited_by_hand: bool = False
    already_entered: bool = False
    set_by_later: bool = False


def license_fingerprint(current: SchoolLicense | None, preview: LicensePreview) -> str:
    """Kennzeichen für „Lizenz jetzt und danach“: Damit gilt nur, was die Bestätigungsseite gezeigt hat."""
    return hashlib.sha256(repr((current, preview)).encode()).hexdigest()


def invoice_fingerprint(document: InvoiceDocument, *, lacks_surcharge: bool) -> str:
    """Kennzeichen für alles auf dem Beleg außer der Nummer: Damit wird nur ausgestellt, was gezeigt wurde.

    Dazu gehört auch, ob die Seite vor einer ungedeckten Anrechnung gewarnt hat.
    """
    return hashlib.sha256(repr((replace(document, number=""), lacks_surcharge)).encode()).hexdigest()


def extended_license(
    current: SchoolLicense | None, order: OrderContent | LicenseGrant, day: date
) -> SchoolLicense | None:
    """Die Lizenz, nachdem ein Auftrag am Tag ``day`` angenommen ist; ohne Codes bleibt sie, wie sie ist.

    Endet er nicht später als die Lizenz, kommen seine Codes dazu und das Ende bleibt. Endet er später, gelten
    sein Ende und seine Zahl; der Beginn einer laufenden Lizenz bleibt stehen.
    """
    if order.seats == 0:
        return current
    added = current is not None and order.ends_on <= current.ends_on
    if current is None or (current.ends_on < day and not added):
        return SchoolLicense(order.seats, order.starts_on, order.ends_on)
    starts_on = current.starts_on
    if starts_on > day:
        # Noch nicht begonnen: Der Auftrag darf die Codes früher gelten lassen
        starts_on = min(starts_on, order.starts_on)
    if added:
        return SchoolLicense(current.seats + order.seats, starts_on, current.ends_on)
    return SchoolLicense(order.seats, starts_on, order.ends_on)


def replayed_license(
    chain: Sequence[LicenseGrant],
    position: int,
    changed: OrderContent | None,
    current: SchoolLicense | None,
) -> tuple[list[LicenseGrant], LicensePreview]:
    """Ändert den Eintrag ``position`` (``None``: nimmt ihn heraus) und rechnet alle späteren neu.

    ``chain`` sind die Einträge einer Schule in ihrer Reihenfolge, ``current`` ist ihre jetzige Lizenz. Eine
    Änderung von Hand ist ein Fixpunkt: Was nach ihr kommt, bleibt samt der Lizenz stehen.
    """
    start = next(index for index, grant in enumerate(chain) if grant.position == position)
    result = list(chain[:start])
    license = chain[start].before
    for index, old in enumerate(chain[start:], start):
        grant = old
        if index == start and changed:
            grant = replace(old, seats=changed.seats, starts_on=changed.starts_on, ends_on=changed.ends_on)
        if index > start or changed:
            result.append(grant.applied_to(license))
            license = result[-1].after
        later = chain[index + 1 :]
        if old.edited_after or old.after != (later[0].before if later else current):
            # Vermerken, denn nach dem Neurechnen können die Werte zufällig wieder zusammenpassen
            if result:
                result[-1] = replace(result[-1], edited_after=True)
            return [*result, *later], LicensePreview(current, edited_by_hand=True)
    return result, LicensePreview(license)


def payment_state(gross: Decimal, paid: Decimal, due_on: date, today: date, cancelled: bool) -> PaymentState:
    """Storniert geht vor; der Fälligkeitstag selbst ist noch nicht überfällig."""
    if cancelled:
        return PaymentState.cancelled
    if paid >= gross:
        return PaymentState.paid
    if today > due_on:
        return PaymentState.overdue
    return PaymentState.partly if paid > 0 else PaymentState.open


def reached_revenue_limits(total: Decimal) -> list[tuple[Decimal, bool]]:
    """Jede Grenze, von der dieser Jahresumsatz mindestens 80 % erreicht, und ob sie überschritten ist."""
    return [
        (limit, total > limit) for limit in REVENUE_LIMITS if total * 100 >= limit * REVENUE_NOTICE_PERCENT
    ]


def retention_until(issued_on: date) -> date:
    """Letzter Tag der Aufbewahrungsfrist."""
    return date(issued_on.year + RETENTION_YEARS, 12, 31)


def route_id_is_valid(value: str) -> bool:
    """Prüfziffer der Leitweg-ID nach ISO 7064 mod 97-10 (Buchstaben A=10 … Z=35)."""
    raw = value.replace("-", "")
    if value.count("-") not in (1, 2) or not raw.isascii() or not raw.isalnum():
        return False
    return int("".join(str(int(char, 36)) for char in raw)) % 97 == 1
