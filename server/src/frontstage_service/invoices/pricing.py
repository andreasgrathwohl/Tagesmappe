"""Preisstaffel der Jahreslizenz und die daraus vorgeschlagenen Positionen.

Jeder Stufenpreis gilt nur für die Codes in seiner Stufe. Eine Nachbestellung kostet so viel, als wäre
alles zusammen bestellt worden.
"""

from collections.abc import Sequence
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
) -> tuple[LineItem, ...]:
    """Positionen für ``seats`` zusätzliche Codes, bei Bedarf mit Zuschlag oder Anrechnung.

    ``billed_seats`` und ``billed_surcharge`` sind im laufenden Zeitraum schon berechnet:
    ``billed_surcharge`` ist die Summe ALLER bezahlten Zuschläge dieses Zeitraums nach Rabatt, Anrechnungen
    mit ihrem Minus, nicht nur der Zuschlag der letzten Rechnung (``InvoiceRepository.billed``).
    """
    total = billed_seats + seats
    lines = _tier_lines(tiers, billed_seats + 1, total)
    tier_total = sum((line.net for line in _tier_lines(tiers, 1, total)), Decimal(0))
    surcharge = cent(max(minimum - tier_total, Decimal(0)) - billed_surcharge)
    if surcharge > 0:
        lines.append(LineItem("Zuschlag bis zum Mindestbetrag", Decimal(1), surcharge, is_surcharge=True))
    elif surcharge < 0:
        # Menge −1 statt negativem Preis: den verbietet die E-Rechnung (BR-27)
        lines.append(LineItem("Anrechnung Mindestbetrag", Decimal(-1), -surcharge, is_surcharge=True))
    return tuple(lines)
