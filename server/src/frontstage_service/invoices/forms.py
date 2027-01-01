"""Formulare zu Aufträgen und Rechnungseinstellungen prüfen, Fehler als ``{Feldname: Meldung}``.

Zeilen einer Liste tragen ihre Nummer am Feldnamen (``price_3``). Die Gegenstücke ``…_values`` füllen ein
Formular aus dem gespeicherten Stand.
"""

import re
import unicodedata
from collections.abc import Mapping, Sequence
from dataclasses import asdict, dataclass
from datetime import date, timedelta
from decimal import Decimal

from ..mail_address import is_mail_address
from ..schools.forms import MAX_SEATS, MISSING, FormReader
from ..schools.models import german_day
from .mail import Mail
from .models import UNITS, LineItem, OrderContent, Seller, TaxMode, german_number
from .pricing import PriceTier

MAX_LINES = 8
# Höchstens so viele Stufen, dass ein Vorschlag samt Zuschlag ins Auftragsformular passt
MAX_TIERS = 6
# Grenzen: Jeder Betrag passt in seine Spalte auf dem Beleg, auch mit Steuer und als Storno (pdf._COLUMNS)
MAX_QUANTITY = Decimal("9999.999")
MAX_PRICE = Decimal("99999.99")
MAX_LINE_NET = Decimal(1_000_000)
MAX_TIER_PRICE = Decimal("999.99")
MAX_REVENUE = Decimal("9999999.99")
MAX_DUE_DAYS = 120
MAX_QUOTE_DAYS = 365
# Mehr als jede Rechnung: acht Positionen zu MAX_LINE_NET, mit Steuer
MAX_PAYMENT = Decimal("9999999.99")
# So lange vor dem Rechnungsdatum darf Geld schon da gewesen sein (Vorkasse, Rechnung nach einem Storno)
PAYMENT_LEAD_DAYS = 365
_ZERO = Decimal(0)

# Verstecktes Feld je Zeile für ``LineItem.is_surcharge``
SURCHARGE_FIELD = "surcharge_"
_LINE_FIELDS = ("item", "description", "quantity", "price")
# Namen der Felder in der Zusammenfassung der Fehler
LINE_LABELS = {
    f"{field}_{n}": f"Position {n}, {label}"
    for n in range(1, MAX_LINES + 1)
    for field, label in {
        "item": "Leistung",
        "description": "Beschreibung",
        "quantity": "Menge",
        "unit": "Einheit",
        "price": "Einzelpreis",
    }.items()
}
TIER_LABELS = {
    f"{field}_{n}": f"Stufe {n}, {label}"
    for n in range(1, MAX_TIERS + 1)
    for field, label in {"up_to": "bis Code", "tier_price": "Preis je Code"}.items()
}

_VAT_ID = re.compile(r"DE[0-9]{9}")
_TAX_NUMBER = re.compile(r"[0-9/ ]+")
_IBAN = re.compile(r"[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}")


@dataclass(frozen=True)
class NewOrder:
    """Woraus die Positionen vorgeschlagen werden."""

    seats: int
    starts_on: date
    ends_on: date


def input_number(value: Decimal, places: int = 0) -> str:
    """Für ein Eingabefeld: wie auf dem Beleg, aber ohne Tausenderpunkte und mit einfachem Minus."""
    return german_number(value, places).replace(".", "").replace("−", "-")


# --- Auftrag ---


def _new_order(read: FormReader) -> NewOrder | None:
    seats = read.number("seats", 1, MAX_SEATS)
    starts_on, ends_on = read.period()
    return None if read.errors else NewOrder(seats, starts_on, ends_on)


def parse_new_order(form: Mapping[str, str]) -> tuple[NewOrder | None, dict[str, str]]:
    read = FormReader(form)
    return _new_order(read), read.errors


def _line(read: FormReader, n: int) -> LineItem | None:
    name = read.line(f"item_{n}", required=True)
    description = read.text(f"description_{n}")
    quantity = read.decimal(f"quantity_{n}", places=3, low=-MAX_QUANTITY, high=MAX_QUANTITY)
    if quantity == 0:
        read.fail(f"quantity_{n}", "Die Menge darf nicht 0 sein.")
    unit = read.line(f"unit_{n}")
    if unit not in UNITS:
        read.fail(f"unit_{n}", "Bitte eine Einheit aus der Liste wählen.")
    price = read.decimal(f"price_{n}", places=2, low=_ZERO, high=MAX_PRICE)
    mark = read.line(f"{SURCHARGE_FIELD}{n}")
    if mark not in ("", "on"):
        read.fail(f"item_{n}", "Bitte diese Zeile leeren und die Position neu eintragen.")
    if quantity is None or price is None:
        return None
    line = LineItem(name, quantity, price, unit, description, is_surcharge=mark == "on")
    if abs(line.net) > MAX_LINE_NET:
        read.fail(f"price_{n}", f"Eine Position darf höchstens {german_number(MAX_LINE_NET, 2)} € betragen.")
    return line


def used_lines(form: Mapping[str, str]) -> list[int]:
    """Nummern der ausgefüllten Zeilen; die Einheit allein zählt nicht, sie hat immer eine Vorgabe."""
    return [
        n
        for n in range(1, MAX_LINES + 1)
        if any(form.get(f"{field}_{n}", "").strip() for field in _LINE_FIELDS)
    ]


def terms_key(terms: NewOrder | OrderContent) -> str:
    """Codes und Zeitraum als Feldwert.

    ``lines_for``: Dafür wurden die Positionen vorgeschlagen. ``keep_lines``: Dafür sollen sie so bleiben.
    """
    return f"{terms.seats} {terms.starts_on} {terms.ends_on}"


def lines_left_behind(form: Mapping[str, str], old: OrderContent | None, new: OrderContent) -> bool:
    """Ob die Positionen womöglich nicht zu Codes und Zeitraum passen und niemand das bestätigt hat.

    Nach einem Vorschlag zählt, wofür er galt. Ohne Vorschlag zählt der gespeicherte Auftrag ``old``
    (``None``: unlesbar): Codes oder Zeitraum geändert, aber keine Menge und kein Preis.
    """
    key = terms_key(new)
    suggested_for = form.get("lines_for", "")
    if key in (suggested_for, form.get("keep_lines")):
        return False
    if suggested_for:
        return True

    def amounts(content: OrderContent) -> list[tuple[Decimal, Decimal]]:
        return [(line.quantity, line.unit_price) for line in content.lines]

    return old is not None and terms_key(old) != key and amounts(old) == amounts(new)


def without_empty_marks(form: Mapping[str, str]) -> dict[str, str]:
    """Eine geleerte Zeile ist kein Zuschlag mehr, auch wenn danach etwas anderes darin steht."""
    used = {f"{SURCHARGE_FIELD}{n}" for n in used_lines(form)}
    return {key: value for key, value in form.items() if not key.startswith(SURCHARGE_FIELD) or key in used}


def parse_order(form: Mapping[str, str]) -> tuple[OrderContent | None, dict[str, str]]:
    read = FormReader(form, printable=True)
    terms = _new_order(read)
    used = used_lines(form)
    if not used:
        read.fail("item_1", "Bitte mindestens eine Position eintragen.")
    lines = tuple(line for n in used if (line := _line(read, n)))
    discount = _ZERO
    if form.get("discount_percent", "").strip():
        discount = read.decimal("discount_percent", places=2, low=_ZERO, high=Decimal(100))
    note = read.text("order_note")
    if not read.errors and sum(line.net for line in lines) < 0:
        # An der ersten Zeile mit Minus: Dort steht, was abgezogen wird
        first = next(n for n, line in zip(used, lines, strict=True) if line.net < 0)
        read.fail(f"quantity_{first}", "Die Positionen dürfen zusammen nicht unter 0 € liegen.")
    if read.errors:
        return None, read.errors
    return OrderContent(
        lines=lines,
        discount_percent=discount,
        seats=terms.seats,
        starts_on=terms.starts_on,
        ends_on=terms.ends_on,
        note=note,
    ), {}


def line_values(lines: Sequence[LineItem]) -> dict[str, str]:
    values = {}
    for n, line in enumerate(lines, 1):
        values |= {
            f"item_{n}": line.name,
            f"description_{n}": line.description,
            f"quantity_{n}": input_number(line.quantity),
            f"unit_{n}": line.unit,
            f"price_{n}": input_number(line.unit_price, 2),
        }
        if line.is_surcharge:
            values[f"{SURCHARGE_FIELD}{n}"] = "on"
    return values


def order_values(content: OrderContent) -> dict[str, str]:
    return {
        "seats": str(content.seats),
        "starts_on": content.starts_on.isoformat(),
        "ends_on": content.ends_on.isoformat(),
        "discount_percent": input_number(content.discount_percent) if content.discount_percent else "",
        "order_note": content.note,
        **line_values(content.lines),
    }


def parse_quote(form: Mapping[str, str], today: date) -> tuple[date | None, dict[str, str]]:
    read = FormReader(form)
    day = read.day("valid_until")
    last = today + timedelta(days=MAX_QUOTE_DAYS)
    if day is not None and not today <= day <= last:
        read.fail("valid_until", f"Bitte einen Tag von heute bis zum {german_day(last)} eintragen.")
    return (None if read.errors else day), read.errors


# --- Zahlung ---


def parse_payment(
    form: Mapping[str, str], issued_on: date, today: date
) -> tuple[tuple[Decimal, date] | None, dict[str, str]]:
    """Mit Minus: Erstattung oder Gegenbuchung. Ob so viel eingegangen ist, prüft das Repository."""
    read = FormReader(form)
    amount = read.decimal("amount", places=2, low=-MAX_PAYMENT, high=MAX_PAYMENT)
    if amount == 0:
        read.fail("amount", "Bitte einen Betrag ungleich 0 eintragen.")
    day = read.day("received_on")
    first = issued_on - timedelta(days=PAYMENT_LEAD_DAYS)
    if day is not None and day > today:
        read.fail("received_on", "Das Datum darf nicht in der Zukunft liegen.")
    elif day is not None and day < first:
        read.fail("received_on", f"Bitte einen Tag ab dem {german_day(first)} eintragen.")
    return (None if read.errors else (amount, day)), read.errors


# --- Einstellungen ---


def _has_control_characters(value: str, allowed: str = "") -> bool:
    return any(char not in allowed and unicodedata.category(char) in ("Cc", "Zl", "Zp") for char in value)


def parse_mail(form: Mapping[str, str]) -> tuple[Mail | None, dict[str, str]]:
    read = FormReader(form)
    for field in ("recipient", "subject"):
        # Vor dem Lesen, das Umbrüche zu Leerzeichen macht: In einer Kopfzeile ist ein Umbruch ein Angriff
        if _has_control_characters(form.get(field, "")):
            read.fail(field, "Bitte ohne Zeilenumbrüche und Steuerzeichen eintragen.")
    mail = Mail(
        recipient=read.email("recipient", required=True),
        subject=read.line("subject", required=True),
        text=read.text("message", required=True),
    )
    if mail.recipient and not is_mail_address(mail.recipient):
        read.fail(
            "recipient",
            "Bitte genau eine Adresse ohne Umlaute eintragen. Eine Domain mit Umlaut beginnt mit xn--.",
        )
    if _has_control_characters(mail.text, allowed="\n\t"):
        read.fail("message", "Der Text enthält unsichtbare Steuerzeichen. Bitte neu eintippen.")
    return (None if read.errors else mail), read.errors


def _iban_is_valid(value: str) -> bool:
    """Prüfziffer nach ISO 7064 mod 97-10; Land und Prüfziffer wandern dafür ans Ende."""
    if not _IBAN.fullmatch(value) or (value.startswith("DE") and len(value) != 22):
        return False
    return int("".join(str(int(char, 36)) for char in value[4:] + value[:4])) % 97 == 1


def _digits(value: str) -> int:
    return sum(char.isascii() and char.isdigit() for char in value)


def parse_seller(form: Mapping[str, str]) -> tuple[Seller | None, dict[str, str]]:
    read = FormReader(form, printable=True)
    seller = Seller(
        name=read.name(),
        street=read.line("street", required=True),
        postcode=read.postcode(),
        city=read.line("city", required=True),
        contact=read.line("contact", required=True),
        phone=read.line("phone", required=True),
        email=read.email("email", required=True),
        tax_number=read.line("tax_number"),
        vat_id="".join(read.line("vat_id").split()).upper(),
        iban="".join(read.line("iban", required=True).split()).upper(),
        bank=read.line("bank", required=True),
    )
    if seller.phone and _digits(seller.phone) < 3:
        read.fail("phone", "Bitte eine Telefonnummer eintragen.")
    if seller.tax_number:
        if not _TAX_NUMBER.fullmatch(seller.tax_number) or not 10 <= _digits(seller.tax_number) <= 13:
            read.fail("tax_number", "Bitte eine Steuernummer wie 12/345/67890 eintragen.")
    elif not seller.vat_id:
        read.fail("tax_number", "Bitte die Steuernummer oder die USt-IdNr. eintragen.")
    if seller.vat_id and not _VAT_ID.fullmatch(seller.vat_id):
        read.fail("vat_id", "Bitte eine USt-IdNr. wie DE123456789 eintragen.")
    if seller.iban and not _iban_is_valid(seller.iban):
        read.fail("iban", "Diese IBAN stimmt nicht. Bitte prüfe die Ziffern.")
    return (None if read.errors else seller), read.errors


def grouped_iban(iban: str) -> str:
    return " ".join(iban[start : start + 4] for start in range(0, len(iban), 4))


def seller_values(seller: Seller) -> dict[str, str]:
    return asdict(seller) | {"iban": grouped_iban(seller.iban)}


def parse_pricing(
    form: Mapping[str, str],
) -> tuple[tuple[tuple[PriceTier, ...], Decimal] | None, dict[str, str]]:
    """Lückenlose, aufsteigende Stufen; genau die letzte ist nach oben offen."""
    read = FormReader(form)
    used = [
        n
        for n in range(1, MAX_TIERS + 1)
        if form.get(f"up_to_{n}", "").strip() or form.get(f"tier_price_{n}", "").strip()
    ]
    if not used:
        read.fail("tier_price_1", MISSING)
    tiers = []
    lower = 0
    for n in range(1, max(used, default=0) + 1):
        field = f"up_to_{n}"
        if n not in used:
            read.fail(field, "Bitte keine Zeile zwischen zwei Stufen leer lassen.")
            continue
        up_to = None
        if form.get(field, "").strip():
            up_to = read.number(field, 1, MAX_SEATS)
            if up_to is not None and up_to <= lower:
                read.fail(field, f"Bitte eine Zahl über {lower} eintragen: Die Stufen steigen an.")
            if n == used[-1]:
                read.fail(field, "Die letzte Stufe bleibt ohne Obergrenze. Bitte dieses Feld leeren.")
            lower = up_to or lower
        elif n != used[-1]:
            read.fail(field, "Nur die letzte Stufe bleibt ohne Obergrenze.")
        tiers.append(
            PriceTier(up_to, read.decimal(f"tier_price_{n}", places=2, low=_ZERO, high=MAX_TIER_PRICE))
        )
    minimum = read.decimal("minimum", places=2, low=_ZERO, high=MAX_PRICE)
    return (None if read.errors else (tuple(tiers), minimum)), read.errors


def pricing_values(tiers: Sequence[PriceTier], minimum: Decimal) -> dict[str, str]:
    values = {"minimum": input_number(minimum, 2)}
    for n, tier in enumerate(tiers, 1):
        values |= {
            f"up_to_{n}": "" if tier.up_to is None else str(tier.up_to),
            f"tier_price_{n}": input_number(tier.price, 2),
        }
    return values


def parse_tax_mode(form: Mapping[str, str]) -> tuple[tuple[date, TaxMode] | None, dict[str, str]]:
    read = FormReader(form)
    day = read.day("valid_from")
    mode = read.line("mode", required=True)
    if mode not in set(TaxMode):
        read.fail("mode", "Bitte eine Steuerart wählen.")
    return (None if read.errors else (day, TaxMode(mode))), read.errors


def parse_due_days(form: Mapping[str, str]) -> tuple[int | None, dict[str, str]]:
    read = FormReader(form)
    return read.number("due_days", 1, MAX_DUE_DAYS), read.errors


def parse_revenue(form: Mapping[str, str]) -> tuple[Decimal | None, dict[str, str]]:
    read = FormReader(form)
    return read.decimal("amount", places=2, low=_ZERO, high=MAX_REVENUE), read.errors
