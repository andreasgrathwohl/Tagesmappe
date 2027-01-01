"""Baut die Anleitungsseiten der Startseite (`landing/anleitung/…`) aus den Abschnitten unter `guide/`.

Warum ein Bauschritt: Kopf, Themenliste und Fuß stehen auf jeder Seite. Von Hand kopiert laufen sie
auseinander, sobald ein Thema dazukommt. Die Abschnitte in `guide/<name>.html` enthalten nur den Inhalt
einer Seite; das Gerüst steht in `guide/layout.html`. Das Ergebnis wird eingecheckt – der Dienst liefert
weiter nur statische Dateien aus, und `tests/test_guide.py` prüft, dass die eingecheckten Seiten zum Bau
passen.

Der Bauschritt setzt außerdem die **Versionsmarke** an Stil-, Skript- und Bilddateien, auf allen Seiten der
Startseite: aus `/assets/site.css` wird `/assets/site.css?v=<Prüfsumme>`. Ohne sie halten der vorgeschaltete
Zwischenspeicher (Cloudflare) und der Browser eine alte Stildatei noch Stunden nach einer Auslieferung fest,
während die Seiten schon neu sind – Abbildungen erscheinen dann als ungestalteter Text (2026-12-17). Mit der
Marke ändert sich die Adresse, sobald sich die Datei ändert. Wer eine Datei unter `landing/assets/` ändert,
baut deshalb neu.

Aufruf im Ordner `server/`: `uv run python tools/build_guide.py`
"""

from __future__ import annotations

import hashlib
import re
from dataclasses import dataclass
from html import escape
from pathlib import Path

SERVER = Path(__file__).resolve().parents[1]
SOURCE = SERVER / "guide"
LANDING = SERVER / "landing"
TARGET = LANDING / "anleitung"
ASSETS = LANDING / "assets"
# Von Hand gepflegte Seiten: Hier wird nur die Versionsmarke nachgeführt, sonst nichts.
STAMPED = ["index.html", "impressum/index.html", "datenschutz/index.html", "schule/index.html"]

_ASSET_REF = re.compile(r'(?<=")/assets/([\w./-]+\.(?:css|js|webp))(?:\?v=[0-9a-f]*)?(?=")')


def asset_version(name: str) -> str:
    """Kurze Prüfsumme des Inhalts. Zeilenenden angeglichen: Git darf unter Windows CRLF auschecken."""
    content = (ASSETS / name).read_bytes().replace(b"\r\n", b"\n")
    return hashlib.sha256(content).hexdigest()[:10]


def stamp_assets(html: str) -> str:
    """Hängt an jeden Verweis auf eine Stil- oder Skriptdatei die Versionsmarke (ersetzt eine vorhandene)."""
    return _ASSET_REF.sub(lambda match: f"/assets/{match.group(1)}?v={asset_version(match.group(1))}", html)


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
    return stamp_assets(re.sub(r"\{\{(\w+)\}\}", lambda match: values[match.group(1)], layout))


def outputs() -> dict[Path, str]:
    """Zielpfad relativ zu `landing/anleitung/` und Inhalt jeder Seite."""
    return {Path(page.slug) / "index.html": render(page) for page in PAGES}


def stamped_pages() -> dict[Path, str]:
    """Von Hand gepflegte Seiten (relativ zu `landing/`) mit aktueller Versionsmarke."""
    return {Path(name): stamp_assets((LANDING / name).read_text(encoding="utf-8")) for name in STAMPED}


def main() -> None:
    pages = {TARGET / relative: content for relative, content in outputs().items()}
    pages.update({LANDING / relative: content for relative, content in stamped_pages().items()})
    for path, content in pages.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        # Zeilenenden fest auf LF, damit Bau und eingecheckte Datei auf jedem System gleich sind
        path.write_text(content, encoding="utf-8", newline="\n")
        print(f"geschrieben: {path.relative_to(SERVER)}")


if __name__ == "__main__":
    main()
