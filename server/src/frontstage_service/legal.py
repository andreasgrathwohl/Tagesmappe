"""Anbieterangaben für Impressum und Datenschutz.

Name, Anschrift und Kontakt des Betreibers stehen nicht im Repository, sondern kommen aus der Umgebung
(LEGAL_NAME, LEGAL_ADDRESS, LEGAL_EMAIL, LEGAL_PHONE). Die Seiten unter landing/ tragen an diesen Stellen
erkennbare Platzhalter in `<span data-legal="…">`; hier werden sie beim Ausliefern ersetzt. Fehlt eine
Pflichtangabe, bleibt der Entwurf-Hinweis der Seite stehen.

Dazu Abschnitte, die nur gelten, wenn der Dienst das Beschriebene wirklich tut (``ALL_SECTIONS``): Was
zwischen ``<!-- requests:off -->`` und ``<!-- /requests:off -->`` steht, gilt ohne, was in
``<template data-if="requests">`` steht, mit. Von mehreren Namen, durch Leerzeichen getrennt, genügt einer.
Ein ``template`` in einem anderen geht nicht, ein Kommentarpaar darin schon.
Als bloße Datei geöffnet zeigt die Seite die Fassung ohne.
"""

from __future__ import annotations

import re
from html import escape

from .settings import Settings

# ``requests``: Das Formular ist eingeschaltet. ``request_data``: Es kann Angaben aus Anfragen geben, auch
# noch nach dem Ausschalten. ``schools``: Es ist etwas zu Schulen oder Bestellungen gespeichert, nicht
# schon mit ``DATA_KEY``. ``backup``: tägliche Sicherung.
ALL_SECTIONS = frozenset({"requests", "request_data", "schools", "backup"})

_SPAN = re.compile(r'<span data-legal="(name|address|email|phone)">.*?</span>', re.S)
_DRAFT_NOTE = re.compile(r'<p class="draft-note"[^>]*>.*?</p>\s*', re.S)
_OPTIONAL = re.compile(r'<p data-legal-optional="(\w+)">.*?</p>\s*', re.S)
_SECTION_OFF = re.compile(r"<!-- ([\w ]+):off -->(.*?)<!-- /\1:off -->", re.S)
_SECTION_ON = re.compile(r'<template data-if="([\w ]+)">(.*?)</template>', re.S)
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


def active_sections(
    settings: Settings, *, requests_open: bool, has_request_data: bool, has_order_data: bool
) -> frozenset[str]:
    """Die Abschnitte, die jetzt gelten."""
    if settings.data_key is None:  # ohne Schlüssel weder Schulen noch Anfragen noch Sicherung
        return frozenset()
    sections = set()
    if has_order_data:
        sections.add("schools")
    if requests_open:
        sections.add("requests")
    if requests_open or has_request_data:
        sections.add("request_data")
    if settings.backup_dir is not None:
        sections.add("backup")
    return frozenset(sections)


def select_sections(source: str, sections: frozenset[str]) -> str:
    def applies(names: str) -> bool:
        return not sections.isdisjoint(names.split())

    page = _SECTION_OFF.sub(lambda match: "" if applies(match[1]) else match[2], source)
    return _SECTION_ON.sub(lambda match: match[2] if applies(match[1]) else "", page)


def legal_page(settings: Settings, page: str, sections: frozenset[str] = frozenset()) -> str:
    """Impressum oder Datenschutz, fertig zum Ausliefern.

    ``ALL_SECTIONS`` zeigt den ganzen Text unabhängig davon, was eingeschaltet ist.
    """
    source = (settings.landing_dir / page / "index.html").read_text(encoding="utf-8")
    return render_legal_page(select_sections(source, sections), settings)


def legal_text(settings: Settings, page: str, sections: frozenset[str]) -> str:
    """Nur der Inhalt von ``legal_page`` ohne Kopf und Fuß, zum Einbetten; fertiges HTML."""
    return re.search(r"<main[^>]*>(.*)</main>", legal_page(settings, page, sections), re.S)[1]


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
