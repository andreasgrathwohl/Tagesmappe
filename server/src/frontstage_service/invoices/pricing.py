"""Preisstaffel der Jahreslizenz und die daraus vorgeschlagenen Positionen.

Jeder Stufenpreis gilt nur für die Codes in seiner Stufe. Eine Nachbestellung kostet so viel, als wäre
alles zusammen bestellt worden.
"""

from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from decimal import Decimal

from .models import LineItem, cent


@dataclass(frozen=True)
class PriceTier:
    """Netto je Code bis zum ``up_to``-ten Code; ``None`` heißt ohne Obergrenze."""

    up_to: int | None
    price: Decimal


DEFAULT_TIERS = (
    PriceTier(10, Decimal("9.90")),
    PriceTier(30, Decimal("7.90")),
    PriceTier(60, Decimal("5.90")),
    PriceTier(None, Decimal("4.90")),
)
DEFAULT_MINIMUM = Decimal("99.00")
# An diesen Namen erkennt ``surcharge_in`` die Positionen wieder, auch nach dem Bearbeiten
SURCHARGE_NAME = "Zuschlag bis zum Mindestbetrag"
CREDIT_NAME = "Anrechnung Mindestbetrag"


def _tier_lines(tiers: Sequence[PriceTier], first: int, last: int) -> list[LineItem]:
    """Je Stufe eine Position für die Codes Nummer ``first`` bis ``last``."""
    lines = []
    lower = 0
    for tier in tiers:
        start = max(first, lower + 1)
        end = last if tier.up_to is None else min(last, tier.up_to)
        if start <= end:
            codes = f"Code {start}" if start == end else f"Codes {start} bis {end}"
            name = f"Jahreslizenz Frontstage Schule, {codes}"
            lines.append(LineItem(name, Decimal(end - start + 1), tier.price))
        lower = tier.up_to
    return lines


def suggest_lines(
    tiers: Sequence[PriceTier],
    minimum: Decimal,
    seats: int,
    *,
    billed_seats: int = 0,
    billed_surcharge: Decimal = Decimal(0),
) -> tuple[tuple[LineItem, ...], Decimal]:
    """Positionen für ``seats`` zusätzliche Codes und der neue Zuschlag (negativ bei Anrechnung).

    ``billed_seats`` und ``billed_surcharge`` sind im laufenden Zeitraum schon berechnet:
    ``billed_surcharge`` ist die Summe ALLER früheren Zuschläge dieses Zeitraums, Anrechnungen mit
    ihrem Minus, nicht nur der Zuschlag der letzten Rechnung (``InvoiceRepository.billed``).
    """
    total = billed_seats + seats
    lines = _tier_lines(tiers, billed_seats + 1, total)
    tier_total = sum((line.net for line in _tier_lines(tiers, 1, total)), Decimal(0))
    surcharge = cent(max(minimum - tier_total, Decimal(0)) - billed_surcharge)
    if surcharge > 0:
        lines.append(LineItem(SURCHARGE_NAME, Decimal(1), surcharge))
    elif surcharge < 0:
        # Menge −1 statt negativem Preis: den verbietet die E-Rechnung (BR-27)
        lines.append(LineItem(CREDIT_NAME, Decimal(-1), -surcharge))
    return tuple(lines), surcharge


def surcharge_in(lines: Iterable[LineItem]) -> Decimal:
    """Zuschlag (negativ: Anrechnung) in den Positionen; die nächste Bestellung rechnet ihn an."""
    return cent(sum((line.net for line in lines if line.name in (SURCHARGE_NAME, CREDIT_NAME)), Decimal(0)))
