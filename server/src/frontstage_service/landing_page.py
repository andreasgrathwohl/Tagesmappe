"""Startseite: Einladung zum Testen über TestFlight.

Der öffentliche TestFlight-Link steht nicht im Repository, sondern kommt aus der Umgebung (TESTFLIGHT_URL).
`landing/index.html` trägt beide Fassungen: die Blöcke zwischen `<!-- tf:off -->` und `<!-- /tf:off -->`
gelten ohne Link („Bald im App Store“), die in `<template data-tf="on">` mit Link. Hier bleibt beim Ausliefern
genau eine Fassung stehen. Als bloße Datei geöffnet zeigt die Seite die Fassung ohne Link, denn der Inhalt
eines `<template>` wird nicht dargestellt.
"""

from __future__ import annotations

import re
from html import escape

# Nur der öffentliche Link von Apple; alles andere gilt als nicht gesetzt
# (kein beliebiges Ziel aus der Umgebung).
_TESTFLIGHT_URL = re.compile(r"https://testflight\.apple\.com/join/[A-Za-z0-9]{4,16}")
_OFF = re.compile(r"<!-- tf:off -->.*?<!-- /tf:off -->\n?", re.S)
_ON = re.compile(r'<template data-tf="on">(.*?)</template>\n?', re.S)
PLACEHOLDER = "{{TESTFLIGHT_URL}}"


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
