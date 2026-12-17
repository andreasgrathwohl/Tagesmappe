"""Baut die Anleitungsseiten der Startseite (`landing/anleitung/…`) aus den Abschnitten unter `guide/`.

Warum ein Bauschritt: Kopf, Themenliste und Fuß stehen auf jeder Seite. Von Hand kopiert laufen sie
auseinander, sobald ein Thema dazukommt. Die Abschnitte in `guide/<name>.html` enthalten nur den Inhalt
einer Seite; das Gerüst steht in `guide/layout.html`. Das Ergebnis wird eingecheckt – der Dienst liefert
weiter nur statische Dateien aus, und `tests/test_guide.py` prüft, dass die eingecheckten Seiten zum Bau
passen.

Aufruf im Ordner `server/`: `uv run python tools/build_guide.py`
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from html import escape
from pathlib import Path

SERVER = Path(__file__).resolve().parents[1]
SOURCE = SERVER / "guide"
TARGET = SERVER / "landing" / "anleitung"


@dataclass(frozen=True)
class Page:
    slug: str  # Ordner unter /anleitung/; leer für die Übersicht
    source: str  # Datei unter guide/
    title: str  # Überschrift und Eintrag der Themenliste
    description: str  # Meta-Beschreibung und Zeile in der Übersicht

    @property
    def url(self) -> str:
        return f"/anleitung/{self.slug}/" if self.slug else "/anleitung/"


PAGES = [
    Page(
        "",
        "index.html",
        "Anleitung",
        "Schritt für Schritt durch Frontstage: vom Stundenplan bis zum Sitzplan.",
    ),
    Page(
        "erste-schritte",
        "erste-schritte.html",
        "Erste Schritte",
        "Stundenplan, Zeitraster, Schuljahr und Ferien eintragen und den Materialordner freigeben.",
    ),
    Page(
        "heute",
        "heute.html",
        "Heute im Unterricht",
        "Den Tag lesen, eine Stunde öffnen, Material zeigen und mit dem Stift hineinschreiben.",
    ),
    Page(
        "smartboard",
        "smartboard.html",
        "Smartboard und Tafel",
        "Das Smartboard verbinden, Klassenbildschirm und Timer nutzen und an der Tafel schreiben.",
    ),
    Page(
        "sitzplan",
        "sitzplan.html",
        "Klassenliste und Sitzplan",
        "Namen eintragen, einen Sitzplan aufbauen, Sitzregeln setzen und den Plan der Klasse zeigen.",
    ),
    Page(
        "vorbereiten",
        "vorbereiten.html",
        "Vorbereiten und Jahresplan",
        "Material den Stunden der Woche zuordnen, Vertretung und Ausfall eintragen und das Schuljahr planen.",
    ),
    Page(
        "arbeitszeit",
        "arbeitszeit.html",
        "Arbeitszeit",
        "Arbeitszeit starten, nachtragen und auswerten – auch über Widget, Menüleiste und Siri.",
    ),
    Page(
        "daten-und-geraete",
        "daten-und-geraete.html",
        "Daten, Geräte und Kauf",
        "Datenort wählen, ein zweites Gerät koppeln, Kauf, Erscheinungsbild, Hilfe und Rückmeldung.",
    ),
]

_H2 = re.compile(r'<h2 id="([a-z0-9-]+)">(.*?)</h2>', re.S)
_TAG = re.compile(r"<[^>]+>")


def _topic_list(current: Page) -> str:
    items = []
    for page in PAGES:
        mark = ' aria-current="page"' if page == current else ""
        label = "Übersicht" if not page.slug else escape(page.title)
        items.append(f'    <li><a href="{page.url}"{mark}>{label}</a></li>')
    return "\n".join(items)


def _on_this_page(body: str) -> str:
    """Sprungliste aus den Zwischenüberschriften; entfällt bei weniger als drei."""
    heads = _H2.findall(body)
    if len(heads) < 3:
        return ""
    links = "\n".join(f'    <li><a href="#{anchor}">{_TAG.sub("", text)}</a></li>' for anchor, text in heads)
    title = '  <p class="guide-toc__title" id="auf-dieser-seite">Auf dieser Seite</p>'
    items = f'  <ul role="list">\n{links}\n  </ul>'
    return f'<nav class="guide-toc" aria-labelledby="auf-dieser-seite">\n{title}\n{items}\n</nav>\n'


def _pager(current: Page) -> str:
    index = PAGES.index(current)
    parts = []
    if index > 0:
        before = PAGES[index - 1]
        label = "Übersicht" if not before.slug else escape(before.title)
        parts.append(f'  <a class="guide-pager__prev" href="{before.url}"><span>Zurück</span>{label}</a>')
    if index < len(PAGES) - 1:
        after = PAGES[index + 1]
        parts.append(
            f'  <a class="guide-pager__next" href="{after.url}"><span>Weiter</span>{escape(after.title)}</a>'
        )
    return '<nav class="guide-pager" aria-label="Weitere Themen">\n' + "\n".join(parts) + "\n</nav>"


def _overview() -> str:
    """Themenliste der Übersicht: Titel als Verweis, darunter worum es geht."""
    rows = [
        f'  <li><a href="{page.url}">{escape(page.title)}</a><p>{escape(page.description)}</p></li>'
        for page in PAGES
        if page.slug
    ]
    return '<ol class="guide-topics" role="list">\n' + "\n".join(rows) + "\n</ol>"


def render(page: Page) -> str:
    layout = (SOURCE / "layout.html").read_text(encoding="utf-8")
    body = (SOURCE / page.source).read_text(encoding="utf-8").strip()
    body = body.replace("<!-- themen -->", _overview())
    lead_end = body.find("</p>") + len("</p>")  # die Sprungliste steht nach dem Einleitungssatz
    body = body[:lead_end] + "\n" + _on_this_page(body) + body[lead_end:].lstrip("\n")
    title = "Anleitung – Frontstage" if not page.slug else f"{page.title} – Anleitung für Frontstage"
    values = {
        "title": escape(title),
        "description": escape(page.description, quote=True),
        "topics": _topic_list(page),
        "body": body.rstrip() + "\n",
        "pager": _pager(page),
        # Der Verweis „Anleitung“ im Kopf zeigt auf die Übersicht; dort ist er die aktuelle Seite.
        "overview_current": "" if page.slug else ' aria-current="page"',
    }
    return re.sub(r"\{\{(\w+)\}\}", lambda match: values[match.group(1)], layout)


def outputs() -> dict[Path, str]:
    """Zielpfad relativ zu `landing/anleitung/` und Inhalt jeder Seite."""
    return {Path(page.slug) / "index.html": render(page) for page in PAGES}


def main() -> None:
    for relative, content in outputs().items():
        path = TARGET / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        # Zeilenenden fest auf LF, damit Bau und eingecheckte Datei auf jedem System gleich sind
        path.write_text(content, encoding="utf-8", newline="\n")
        print(f"geschrieben: {path.relative_to(SERVER)}")


if __name__ == "__main__":
    main()
