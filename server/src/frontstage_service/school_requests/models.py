"""Schulanfragen: reine Regeln ohne I/O."""

from calendar import monthrange
from dataclasses import dataclass
from datetime import date, datetime
from uuid import UUID

from ..schools.models import BillingContent

# Gelöscht wird so viele Monate nach dem letzten Kontakt; steht so in der Datenschutz-Seite
RETENTION_MONTHS = 6
MAX_OPEN_REQUESTS = 200
MAX_MESSAGE = 1000


@dataclass(frozen=True)
class RequestContent:
    """``billing`` ist ``None``, wenn die Schule den Rechnungsempfänger später klärt.

    Hat sie dabei „Rechnung per E-Mail“ angekreuzt, steht dort nur ``accepts_electronic`` ohne Namen und
    Anschrift.
    """

    school_name: str
    city: str
    contact_name: str
    contact_email: str
    seats: int
    billing: BillingContent | None
    message: str = ""


@dataclass(frozen=True)
class SchoolRequest:
    """``content`` ist ``None``, wenn der Datensatz beschädigt ist."""

    id: UUID
    content: RequestContent | None
    created_at: datetime
    last_contact_on: date


def retention_ends_on(last_contact_on: date) -> date:
    """Der letzte Tag, an dem die Daten noch da sein dürfen; fehlt er im Monat, gilt der Monatsletzte."""
    years, month = divmod(last_contact_on.month - 1 + RETENTION_MONTHS, 12)
    year, month = last_contact_on.year + years, month + 1
    return date(year, month, min(last_contact_on.day, monthrange(year, month)[1]))
