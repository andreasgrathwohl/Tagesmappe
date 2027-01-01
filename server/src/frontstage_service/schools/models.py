"""Schulen, Abrechnungsparteien und Lizenzregeln.

Reine Regeln ohne I/O: Der Zustand einer Lizenz hängt nur vom Kalendertag in Berlin ab.
"""

from dataclasses import dataclass
from datetime import date, datetime, timedelta
from enum import StrEnum
from uuid import UUID

from ..repository import BERLIN

# Nachlauf nach dem letzten Lizenztag, in dem die Schule noch lesen und exportieren darf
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


@dataclass(frozen=True)
class BillingContent:
    """Rechnungsempfänger. ``address`` ist mehrzeilig; ``route_id`` ist die Leitweg-ID."""

    name: str
    address: str
    email: str = ""
    order_reference: str = ""
    route_id: str = ""
    accepts_electronic: bool = False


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
