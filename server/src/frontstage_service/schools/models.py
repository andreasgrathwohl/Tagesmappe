"""Schulen, Rechnungsempfänger und Lizenzregeln.

Reine Regeln ohne I/O; gerechnet wird mit Kalendertagen in Berlin.
"""

from dataclasses import dataclass
from datetime import date, datetime, timedelta
from enum import StrEnum
from uuid import UUID

from ..repository import BERLIN

# Nachlauf: So viele Tage nach dem letzten Lizenztag bleiben die bezahlten Funktionen noch an (mit Hinweis).
GRACE_DAYS = 30


@dataclass(frozen=True)
class SchoolContent:
    """Stammdaten der Schule. ``state`` ist das Kürzel nach ISO 3166-2, z. B. ``BW``, oder leer."""

    name: str
    city: str = ""
    state: str = ""
    contact_name: str = ""
    contact_email: str = ""
    note: str = ""


def german_day(day: date) -> str:
    """Der Tag, wie er überall in der Verwaltung und auf den Belegen steht; auch für ``datetime``."""
    return f"{day:%d.%m.%Y}"


@dataclass(frozen=True)
class BillingContent:
    """Rechnungsempfänger. ``address_extra`` ist die Zusatzzeile; ``route_id`` ist die Leitweg-ID."""

    name: str
    street: str = ""
    postcode: str = ""
    city: str = ""
    address_extra: str = ""
    email: str = ""
    order_reference: str = ""
    route_id: str = ""
    accepts_electronic: bool = False

    @property
    def address_lines(self) -> list[str]:
        """Die Zeilen der Anschrift ohne den Namen; Leeres entfällt."""
        lines = (self.address_extra, self.street, f"{self.postcode} {self.city}".strip())
        return [line for line in lines if line]


@dataclass(frozen=True)
class SchoolLicense:
    """Lizenz mit Plätzen; beide Tage gehören zur Laufzeit."""

    seats: int
    starts_on: date
    ends_on: date


@dataclass(frozen=True)
class BillingParty:
    id: UUID
    content: BillingContent


@dataclass(frozen=True)
class School:
    id: UUID
    content: SchoolContent
    billing_party_id: UUID | None
    license: SchoolLicense | None
    # Vertrag zur Auftragsverarbeitung
    agreement_on: date | None
    blocked_at: datetime | None
    archived_at: datetime | None
    damaged: bool = False
    # Letzter Kontakt der angenommenen Anfrage; ohne Bestellung zählt ab da die Löschfrist
    request_contact_on: date | None = None


class LicenseState(StrEnum):
    none = "none"
    upcoming = "upcoming"
    active = "active"
    grace = "grace"
    ended = "ended"
    blocked = "blocked"


def license_state(school: School, today: date) -> LicenseState:
    """Sperre geht vor; ohne Lizenz und ohne Sperre gilt ``none``."""
    if school.blocked_at is not None:
        return LicenseState.blocked
    if school.license is None:
        return LicenseState.none
    term = school.license
    if today < term.starts_on:
        return LicenseState.upcoming
    if today <= term.ends_on:
        return LicenseState.active
    if today <= term.ends_on + timedelta(days=GRACE_DAYS):
        return LicenseState.grace
    return LicenseState.ended


def default_license_end(start: date) -> date:
    """Der nächste 31. Juli; fällt der Start auf den 31. Juli selbst, gilt dieser Tag."""
    this_year = date(start.year, 7, 31)
    if start <= this_year:
        return this_year
    return date(start.year + 1, 7, 31)


def berlin_today(now: datetime) -> date:
    """Kalendertag in Berlin; der Tageswechsel folgt der Zeitzone, nicht UTC."""
    return now.astimezone(BERLIN).date()
