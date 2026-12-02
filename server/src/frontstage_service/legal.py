"""Anbieterangaben für Impressum und Datenschutz.

Name, Anschrift und Kontakt des Betreibers stehen nicht im Repository, sondern kommen aus der Umgebung
(LEGAL_NAME, LEGAL_ADDRESS, LEGAL_EMAIL, LEGAL_PHONE). Die Seiten unter landing/ tragen an diesen Stellen
erkennbare Platzhalter in `<span data-legal="…">`; hier werden sie beim Ausliefern ersetzt. Fehlt eine
Pflichtangabe, bleibt der Entwurf-Hinweis der Seite stehen.
"""

from __future__ import annotations

import re
from html import escape

from .settings import Settings

_SPAN = re.compile(r'<span data-legal="(name|address|email|phone)">.*?</span>', re.S)
_DRAFT_NOTE = re.compile(r'<p class="draft-note"[^>]*>.*?</p>\s*', re.S)
_OPTIONAL = re.compile(r'<p data-legal-optional="(\w+)">.*?</p>\s*', re.S)
# Zeilen der Anschrift: in der Umgebungsvariable durch | oder Zeilenumbruch getrennt
_ADDRESS_SPLIT = re.compile(r"\s*(?:\||\r?\n)\s*")


def _values(settings: Settings) -> dict[str, str]:
    """Fertiges HTML je Angabe; leer, wenn nicht gesetzt. Alles aus der Umgebung wird maskiert."""
    address_lines = [line for line in _ADDRESS_SPLIT.split(settings.legal_address.strip()) if line]
    email = escape(settings.legal_email.strip(), quote=True)
    return {
        "name": escape(settings.legal_name.strip()),
        "address": "<br>".join(escape(line) for line in address_lines),
        "email": f'<a href="mailto:{email}">{email}</a>' if email else "",
        "phone": escape(settings.legal_phone.strip()),
    }


def legal_details_complete(settings: Settings) -> bool:
    """Pflichtangaben nach § 5 DDG: Name, Anschrift, E-Mail. Die Telefonnummer ist freiwillig."""
    values = _values(settings)
    return all(values[key] for key in ("name", "address", "email"))


def render_legal_page(source: str, settings: Settings) -> str:
    values = _values(settings)

    # Freiwillige Absätze (Telefon) entfallen ganz, wenn die Angabe fehlt – kein Platzhalter bleibt stehen.
    def keep_optional(match: re.Match[str]) -> str:
        return match.group(0) if values.get(match.group(1)) else ""

    def fill(match: re.Match[str]) -> str:
        return values[match.group(1)] or match.group(0)

    page = _SPAN.sub(fill, _OPTIONAL.sub(keep_optional, source))
    if legal_details_complete(settings):
        page = _DRAFT_NOTE.sub("", page)
    return page
