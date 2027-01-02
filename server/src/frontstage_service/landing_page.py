"""Startseite: Einladung zum Testen über TestFlight.

Der öffentliche TestFlight-Link steht nicht im Repository, sondern kommt aus der Umgebung (TESTFLIGHT_URL).
`landing/index.html` trägt beide Fassungen: die Blöcke zwischen `<!-- tf:off -->` und `<!-- /tf:off -->`
gelten ohne Link („Bald im App Store“), die in `<template data-tf="on">` mit Link. Hier bleibt beim Ausliefern
genau eine Fassung stehen. Als bloße Datei geöffnet zeigt die Seite die Fassung ohne Link, denn der Inhalt
eines `<template>` wird nicht dargestellt.

Dazu der Preis im Abschnitt für Schulen: Er kommt aus der Staffel der Einstellungen.
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from decimal import Decimal
from html import escape

from .invoices.models import euro
from .invoices.pricing import PriceTier

# Nur der öffentliche Link von Apple; alles andere gilt als nicht gesetzt
# (kein beliebiges Ziel aus der Umgebung).
_TESTFLIGHT_URL = re.compile(r"https://testflight\.apple\.com/join/[A-Za-z0-9]{4,16}")
_OFF = re.compile(r"<!-- tf:off -->.*?<!-- /tf:off -->\n?", re.S)
_ON = re.compile(r'<template data-tf="on">(.*?)</template>\n?', re.S)
PLACEHOLDER = "{{TESTFLIGHT_URL}}"
PRICE_PLACEHOLDER = "{{SCHOOL_PRICE}}"


def valid_testflight_url(raw: str) -> str:
    """Der Link, wenn er die Form des öffentlichen TestFlight-Links hat; sonst leer."""
    value = raw.strip()
    return value if _TESTFLIGHT_URL.fullmatch(value) else ""


def render_landing_index(source: str, testflight_url: str) -> str:
    url = valid_testflight_url(testflight_url)
    if not url:
        return _ON.sub("", source)
    page = _OFF.sub("", source)
    return _ON.sub(lambda match: match.group(1), page).replace(PLACEHOLDER, escape(url, quote=True))


def _steps(tiers: Sequence[PriceTier], cheapest: Decimal) -> str:
    """Was die erste Stufe kostet und ab wann der niedrigste Preis gilt; leer, wenn er für alle gilt."""
    if all(tier.price == cheapest for tier in tiers):
        return ""
    index = next(n for n, tier in enumerate(tiers) if tier.price == cheapest)
    if index == 0:
        seats = tiers[0].up_to
        return f"Das gilt für die {'erste Lehrkraft' if seats == 1 else f'ersten {seats} Lehrkräfte'}."
    count, price = tiers[0].up_to, euro(tiers[0].price)
    start = (
        f"Die erste Lehrkraft kostet {price}"
        if count == 1
        else f"Die ersten {count} Lehrkräfte kosten je {price}"
    )
    first = tiers[index - 1].up_to + 1
    to_the_end = all(tier.price == cheapest for tier in tiers[index:])
    seats = f"ab der {first}." if to_the_end else f"von der {first}. bis zur {tiers[index].up_to}."
    return f"{start}, {seats} sind es je {euro(cheapest)}."


def school_price(tiers: Sequence[PriceTier], minimum: Decimal) -> str:
    """Niedrigster Preis der Staffel als fertiges HTML, mit dem, was ihn einschränkt."""
    cheapest = min(tier.price for tier in tiers)
    steps = _steps(tiers, cheapest)
    amount = f"ab {euro(cheapest)}" if steps else euro(cheapest)
    least = f"Der Mindestbetrag je Rechnung ist {euro(minimum)} netto." if minimum else ""
    detail = " ".join(filter(None, (steps, least, '<a href="/schule/anfrage/#preise">Alle Preise</a>')))
    html = (
        f'    <p class="school-price rv-rise d2"><strong>{amount}</strong> netto je Lehrkraft und Schuljahr'
        f'</p>\n    <p class="rv-rise d2">{detail}</p>'
    )
    return html.replace(" €", "\u00a0€")


def fill_school_price(page: str, price: str) -> str:
    """``price`` leer: Der Abschnitt steht ohne Preis da."""
    return page.replace(PRICE_PLACEHOLDER, price)
