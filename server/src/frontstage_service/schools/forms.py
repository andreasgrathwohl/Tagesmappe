"""Formulare der Schulverwaltung prüfen: reine Funktionen, Fehler als ``{Feldname: Meldung}``."""

import re
from collections.abc import Mapping
from datetime import date

from ..invoices.models import route_id_is_valid
from ..repository import UNREADABLE
from .models import BillingContent, SchoolContent, SchoolLicense

MAX_LINE = 200
MAX_EMAIL = 254
MAX_NOTE = 5000
MAX_SEATS = 1000
# Textfelder, die von MAX_LINE abweichen; gilt für die Prüfung und für ``maxlength`` in den Vorlagen
_LIMITS = {"contact_email": MAX_EMAIL, "email": MAX_EMAIL, "note": MAX_NOTE}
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


def max_length(field: str) -> int:
    return _LIMITS.get(field, MAX_LINE)


class _Reader:
    """Liest Felder und sammelt je Feld die erste Meldung."""

    def __init__(self, form: Mapping[str, str]) -> None:
        self._form = form
        self.errors: dict[str, str] = {}

    def fail(self, field: str, message: str) -> None:
        self.errors.setdefault(field, message)

    def _checked(self, field: str, value: str, required: bool) -> str:
        limit = max_length(field)
        if required and not value:
            self.fail(field, MISSING)
        elif len(value) > limit:
            self.fail(field, f"Bitte höchstens {limit} Zeichen eintragen.")
        return value

    def text(self, field: str, *, required: bool = False) -> str:
        """Mehrzeilig; Zeilenumbrüche werden zu ``\\n``."""
        value = self._form.get(field, "").replace("\r\n", "\n").replace("\r", "\n").strip()
        return self._checked(field, value, required)

    def line(self, field: str, *, required: bool = False) -> str:
        value = " ".join(self._form.get(field, "").splitlines()).strip()
        return self._checked(field, value, required)

    def name(self) -> str:
        value = self.line("name", required=True)
        # Der Platzhalter für Beschädigtes darf nie zum Inhalt werden
        if value == UNREADABLE:
            self.fail("name", "Bitte den richtigen Namen eintragen.")
        return value

    def email(self, field: str) -> str:
        value = self.line(field)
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


def parse_school(form: Mapping[str, str]) -> tuple[SchoolContent | None, dict[str, str]]:
    read = _Reader(form)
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
    read = _Reader(form)
    content = BillingContent(
        name=read.name(),
        street=read.line("street", required=True),
        postcode=read.line("postcode", required=True),
        city=read.line("city", required=True),
        address_extra=read.line("address_extra"),
        email=read.email("email"),
        order_reference=read.line("order_reference"),
        route_id=read.line("route_id"),
        accepts_electronic=form.get("accepts_electronic") == "on",
    )
    if content.postcode and not _POSTCODE.fullmatch(content.postcode):
        read.fail("postcode", "Bitte fünf Ziffern eintragen.")
    if content.route_id:
        if not _ROUTE_ID.fullmatch(content.route_id):
            read.fail("route_id", "Bitte eine Leitweg-ID wie 04011000-12345-03 eintragen.")
        elif not route_id_is_valid(content.route_id):
            read.fail("route_id", "Die Prüfziffer der Leitweg-ID stimmt nicht.")
    return (None if read.errors else content), read.errors


def parse_license(form: Mapping[str, str]) -> tuple[SchoolLicense | None, dict[str, str]]:
    read = _Reader(form)
    seats = read.line("seats", required=True)
    # Erst das Muster: int() nähme auch „1_000“, „+5“ und andere Ziffern
    if seats and not (_NUMBER.fullmatch(seats) and 1 <= int(seats) <= MAX_SEATS):
        read.fail("seats", f"Bitte eine ganze Zahl von 1 bis {MAX_SEATS} eintragen.")
    starts_on = read.day("starts_on")
    ends_on = read.day("ends_on")
    days_valid = not read.errors.keys() & {"starts_on", "ends_on"}
    if days_valid and ends_on < starts_on:
        read.fail("ends_on", "Das Ende darf nicht vor dem Beginn liegen.")
    if read.errors:
        return None, read.errors
    return SchoolLicense(seats=int(seats), starts_on=starts_on, ends_on=ends_on), {}


def parse_agreement(form: Mapping[str, str], today: date) -> tuple[date | None, dict[str, str]]:
    """Leer heißt: noch kein Vertrag."""
    read = _Reader(form)
    day = read.day("agreement_on", required=False)
    if day is not None and day > today:
        read.fail("agreement_on", "Das Datum darf nicht in der Zukunft liegen.")
    return (None if read.errors else day), read.errors
