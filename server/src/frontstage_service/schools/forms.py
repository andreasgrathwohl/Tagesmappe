"""Formulare der Schulverwaltung prüfen: reine Funktionen, Fehler als ``{Feldname: Meldung}``."""

import re
import unicodedata
from collections.abc import Mapping
from datetime import date
from decimal import Decimal

from ..invoices.models import route_id_is_valid
from ..invoices.pdf import shown_character, unprintable_characters
from ..repository import UNREADABLE
from .models import BillingContent, SchoolContent, SchoolLicense

MAX_LINE = 200
MAX_EMAIL = 254
MAX_NOTE = 5000
MAX_SEATS = 1000
# Textfelder, die von MAX_LINE abweichen; gilt für die Prüfung und für ``maxlength`` in den Vorlagen
_LIMITS = {
    "contact_email": MAX_EMAIL,
    "email": MAX_EMAIL,
    "login_email": MAX_EMAIL,
    "note": MAX_NOTE,
    # E-Mail zu einer Rechnung
    "recipient": MAX_EMAIL,
    "message": MAX_NOTE,
    # Acht Positionen und der Hinweis müssen zusammen unter die Obergrenze der Anfrage passen (body_limit.py)
    "description": 500,
    "order_note": 1000,
}
MIN_YEAR, MAX_YEAR = 2020, 2100

MISSING = "Bitte ausfüllen."

# Kürzel nach ISO 3166-2 ohne „DE-“
STATES = {
    "BW": "Baden-Württemberg",
    "BY": "Bayern",
    "BE": "Berlin",
    "BB": "Brandenburg",
    "HB": "Bremen",
    "HH": "Hamburg",
    "HE": "Hessen",
    "MV": "Mecklenburg-Vorpommern",
    "NI": "Niedersachsen",
    "NW": "Nordrhein-Westfalen",
    "RP": "Rheinland-Pfalz",
    "SL": "Saarland",
    "SN": "Sachsen",
    "ST": "Sachsen-Anhalt",
    "SH": "Schleswig-Holstein",
    "TH": "Thüringen",
}

# [0-9] statt \d: \d nimmt auch andere Schriften an
_ROUTE_ID = re.compile(r"[0-9]{2,12}(-[A-Za-z0-9]{1,30})?-[0-9]{2}")
_EMAIL = re.compile(r"[^@\s]+@[^@\s.]+(\.[^@\s.]+)+")
_POSTCODE = re.compile(r"[0-9]{5}")
_NUMBER = re.compile(r"[0-9]{1,9}")
_DAY = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")
_DECIMAL = re.compile(r"-?[0-9]{1,9}([.,][0-9]+)?")
# „1.000“ heißt auf Deutsch tausend, als Dezimalzahl aber eins: lieber nachfragen als falsch rechnen
_LOOKS_LIKE_THOUSANDS = re.compile(r"-?[1-9][0-9]{0,2}\.[0-9]{3}")
_ROW_NUMBER = re.compile(r"_[0-9]+$")
# Umbrüche, die aus Word oder einem PDF mitkommen
_PASTED_BREAKS = str.maketrans(dict.fromkeys("\x0b\x0c\x85\u2028\u2029", "\n"))


def max_length(field: str) -> int:
    """Felder mehrerer Zeilen tragen ihre Nummer am Ende: ``description_3``."""
    return _LIMITS.get(_ROW_NUMBER.sub("", field), MAX_LINE)


def _is_invisible(char: str) -> bool:
    """Auch einzelne Surrogate (``Cs``): Sie lassen sich weder anzeigen noch speichern."""
    if char in "\t\n":
        return False
    variation = "\ufe00" <= char <= "\ufe0f" or "\U000e0100" <= char <= "\U000e01ef"
    return variation or unicodedata.category(char) in ("Cc", "Cf", "Cs")


def printable_text(text: str) -> str:
    """Eingefügter Text ohne Unsichtbares, das auf einem Beleg nur stören würde."""
    # NFC: Auf dem Mac kopierte Umlaute bestehen oft aus Buchstabe und Punkten
    return "".join(char for char in unicodedata.normalize("NFC", text) if not _is_invisible(char))


class FormReader:
    """Liest Felder und sammelt je Feld die erste Meldung.

    ``printable``: Die Texte stehen später auf einem Beleg; was die Schrift nicht kennt, wird gemeldet.
    """

    def __init__(self, form: Mapping[str, str], *, printable: bool = False) -> None:
        self._form = form
        self._printable = printable
        self.errors: dict[str, str] = {}

    def _raw(self, field: str) -> str:
        value = self._form.get(field, "").replace("\r\n", "\n").replace("\r", "\n")
        return printable_text(value.translate(_PASTED_BREAKS)) if self._printable else value

    def fail(self, field: str, message: str) -> None:
        self.errors.setdefault(field, message)

    def _checked(
        self, field: str, value: str, required: bool, limit: int | None = None, printed: bool = True
    ) -> str:
        limit = limit or max_length(field)
        if required and not value:
            self.fail(field, MISSING)
        elif len(value) > limit:
            self.fail(field, f"Bitte höchstens {limit} Zeichen eintragen.")
        elif self._printable and printed and (unknown := unprintable_characters(value)):
            shown = ", ".join(map(shown_character, unknown[:5]))
            what = "Dieses Zeichen lässt" if len(unknown) == 1 else "Diese Zeichen lassen"
            self.fail(field, f"{what} sich nicht drucken: {shown}. Bitte ersetzen oder löschen.")
        return value

    def text(
        self, field: str, *, required: bool = False, limit: int | None = None, printed: bool = True
    ) -> str:
        """Mehrzeilig; Zeilenumbrüche werden zu ``\\n``.

        ``limit`` statt der üblichen Länge; ``printed=False``: steht trotz ``printable`` auf keinem Beleg.
        """
        return self._checked(field, self._raw(field).strip(), required, limit, printed)

    def line(self, field: str, *, required: bool = False) -> str:
        value = " ".join(self._raw(field).splitlines()).strip()
        return self._checked(field, value, required)

    def name(self, field: str = "name") -> str:
        value = self.line(field, required=True)
        # Der Platzhalter für Beschädigtes darf nie zum Inhalt werden
        if value == UNREADABLE:
            self.fail(field, "Bitte den richtigen Namen eintragen.")
        return value

    def email(self, field: str, *, required: bool = False) -> str:
        value = self.line(field, required=required)
        if value and not _EMAIL.fullmatch(value):
            self.fail(field, "Bitte eine Adresse wie name@example.com eintragen.")
        return value

    def day(self, field: str, *, required: bool = True) -> date | None:
        value = self.line(field, required=required)
        if not value:
            return None
        try:
            # fromisoformat allein nähme auch 20270101 und Kalenderwochen
            day = date.fromisoformat(value) if _DAY.fullmatch(value) else None
        except ValueError:
            day = None
        if day is None:
            self.fail(field, "Bitte ein gültiges Datum eintragen.")
        elif not MIN_YEAR <= day.year <= MAX_YEAR:
            self.fail(field, f"Bitte ein Jahr von {MIN_YEAR} bis {MAX_YEAR} eintragen.")
        return day

    def number(self, field: str, low: int, high: int) -> int | None:
        """Ganze Zahl."""
        value = self.line(field, required=True)
        # Erst das Muster: int() nähme auch „1_000“, „+5“ und andere Ziffern
        if _NUMBER.fullmatch(value) and low <= int(value) <= high:
            return int(value)
        self.fail(field, f"Bitte eine ganze Zahl von {low} bis {high} eintragen.")
        return None

    def decimal(self, field: str, *, places: int, low: Decimal, high: Decimal) -> Decimal | None:
        """Komma oder Punkt trennt die Nachkommastellen; Tausenderpunkte gibt es nicht."""
        value = self.line(field, required=True).replace("−", "-")
        if field in self.errors:
            return None
        if not _DECIMAL.fullmatch(value) or _LOOKS_LIKE_THOUSANDS.fullmatch(value):
            self.fail(field, "Bitte eine Zahl wie 9,90 eintragen, ohne Tausenderpunkt.")
            return None
        number = Decimal(value.replace(",", ".")) + 0  # macht aus -0 eine 0
        if -number.as_tuple().exponent > places:
            self.fail(field, f"Bitte höchstens {places} Nachkommastellen eintragen.")
        elif not low <= number <= high:
            limits = " bis ".join(f"{limit:f}".replace(".", ",") for limit in (low, high))
            self.fail(field, f"Bitte eine Zahl von {limits} eintragen.")
        else:
            return number
        return None

    def period(self) -> tuple[date | None, date | None]:
        starts_on, ends_on = self.day("starts_on"), self.day("ends_on")
        days_valid = not self.errors.keys() & {"starts_on", "ends_on"}
        if days_valid and ends_on < starts_on:
            self.fail("ends_on", "Das Ende darf nicht vor dem Beginn liegen.")
        return starts_on, ends_on

    def postcode(self) -> str:
        value = self.line("postcode", required=True)
        if value and not _POSTCODE.fullmatch(value):
            # Geht vor: Was hier falsch ist, sagt diese Meldung am besten
            self.errors["postcode"] = "Bitte fünf Ziffern eintragen."
        return value


def parse_school(form: Mapping[str, str]) -> tuple[SchoolContent | None, dict[str, str]]:
    read = FormReader(form)
    content = SchoolContent(
        name=read.name(),
        city=read.line("city"),
        state=read.line("state"),
        contact_name=read.line("contact_name"),
        contact_email=read.email("contact_email"),
        note=read.text("note"),
    )
    if content.state and content.state not in STATES:
        read.fail("state", "Bitte ein Bundesland aus der Liste wählen.")
    return (None if read.errors else content), read.errors


def parse_billing(form: Mapping[str, str]) -> tuple[BillingContent | None, dict[str, str]]:
    read = FormReader(form, printable=True)
    content = BillingContent(
        name=read.name(),
        street=read.line("street", required=True),
        postcode=read.postcode(),
        city=read.line("city", required=True),
        address_extra=read.line("address_extra"),
        email=read.email("email"),
        order_reference=read.line("order_reference"),
        route_id=read.line("route_id"),
        accepts_electronic=form.get("accepts_electronic") == "on",
    )
    if content.route_id:
        if not _ROUTE_ID.fullmatch(content.route_id):
            read.fail("route_id", "Bitte eine Leitweg-ID wie 04011000-12345-03 eintragen.")
        elif not route_id_is_valid(content.route_id):
            read.fail("route_id", "Die Prüfziffer der Leitweg-ID stimmt nicht.")
    return (None if read.errors else content), read.errors


def parse_license(form: Mapping[str, str]) -> tuple[SchoolLicense | None, dict[str, str]]:
    read = FormReader(form)
    seats = read.number("seats", 1, MAX_SEATS)
    starts_on, ends_on = read.period()
    if read.errors:
        return None, read.errors
    return SchoolLicense(seats=seats, starts_on=starts_on, ends_on=ends_on), {}


def parse_agreement(form: Mapping[str, str], today: date) -> tuple[date | None, dict[str, str]]:
    """Leer heißt: noch kein Vertrag."""
    read = FormReader(form)
    day = read.day("agreement_on", required=False)
    if day is not None and day > today:
        read.fail("agreement_on", "Das Datum darf nicht in der Zukunft liegen.")
    return (None if read.errors else day), read.errors
