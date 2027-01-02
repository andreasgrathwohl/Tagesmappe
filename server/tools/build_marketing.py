"""Baut das Werbematerial unter `werbung/`: Store-Bilder, Beiträge für soziale Netze, Flyer, Plakat, Linkvorschau.

Alle Motive stehen unten als Liste und nutzen Farben, Schrift und Kapsel der Startseite. Die Bilder der App kommen
ungeschrumpft aus demselben Ordner wie bei `build_pictures.py`. Gezeichnet wird mit Chrome ohne Fenster.

Aufruf im Ordner `server/`:
    uv run --with segno python tools/build_marketing.py <Ordner mit den CI-Fotos> [Motiv …]
Mit Motiven (etwa `app-store/kopfzeile`) entstehen nur diese.
"""

# CSS und Motivliste: eine Regel oder ein Motiv je Zeile liest sich besser als umbrochen.
# ruff: noqa: E501

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from html import escape
from pathlib import Path

import segno
from build_pictures import PICTURES, Picture, crop
from PIL import Image

SERVER = Path(__file__).resolve().parents[1]
ASSETS = SERVER / "landing" / "assets"
TARGET = SERVER.parent / "werbung"
SITE = "https://frontstage.grathwohl.dev/"
SITE_TEXT = "frontstage.grathwohl.dev"
SCHOOL_PATH = "schule/"
# Kennzeichnung im Store: Bezahltes muss im Bild als solches erkennbar sein (App Review Guideline 2.3.2).
PAID = "Mit Abo oder Einmalkauf"

EXTRA = [
    Picture("mac-uebersicht", "mac-overview.png", (1600, 1000)),
    Picture("mac-arbeitszeit", "mac-workTime.png", (1600, 1000)),
    Picture("phone-heute", "iphone-show-clock-running.png", (1206, 2622)),
    Picture("phone-auswertung", "iphone-show-report.png", (1206, 2622)),
    Picture("phone-klassen", "iphone-show-report-end.png", (1206, 2622)),
]

CSS = """
@font-face { font-family: "Page"; src: url("FONT") format("woff2"); font-weight: 400 800; }
* { box-sizing: border-box; margin: 0; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
@page { size: WIDTH HEIGHT; margin: 0; }
html { background: #0b3f49; }
html, body { width: WIDTH; height: HEIGHT; overflow: hidden; }
body { --u: calc(WIDTH / 100); position: relative; font-family: "Page", sans-serif; background: #0b3f49; color: #fbf8f2; }
body.paper { background: #f5f7f4; color: #0d2327; }
body.tint { background: #dbe7e4; color: #0d2327; }
body.night { background: #06242a; }
h1 { font-weight: 700; letter-spacing: -.03em; line-height: 1; }
img { display: block; }
.shape { position: absolute; border-radius: 99em; background: #ffc94a; }
.pad, .board, .mac { position: absolute; background: #171c1e; }
.pad { padding: calc(var(--w) * .014); border-radius: calc(var(--w) * .036); width: var(--w); }
.pad img { width: 100%; border-radius: calc(var(--w) * .022); }
.board { padding: calc(var(--w) * .012) calc(var(--w) * .012) calc(var(--w) * .028); border-radius: calc(var(--w) * .014); width: var(--w); }
.board img { width: 100%; border-radius: calc(var(--w) * .006); }
.mac { width: var(--w); border-radius: calc(var(--w) * .022); overflow: hidden; background: none; }
.mac img { width: 100%; }
.phone { position: absolute; width: var(--w); padding: calc(var(--w) * .03); border-radius: calc(var(--w) * .16); background: #171c1e; }
.phone img { width: 100%; border-radius: calc(var(--w) * .13); }
.brand { display: flex; align-items: center; font-weight: 700; letter-spacing: -.03em; }
.brand img { border-radius: 22.5%; }
.paid { font-weight: 600; opacity: .8; }
"""


@dataclass(frozen=True)
class Motif:
    name: str  # Datei unter werbung/, ohne Endung
    size: tuple[int, int]  # Pixel; bei PDF Millimeter
    body: str
    tone: str = ""
    css: str = ""
    pdf: bool = False
    extra: dict[str, str] = field(default_factory=dict)


def device(kind: str, picture: str, style: str) -> str:
    return f'<div class="{kind}" style="{style}"><img src="{picture}.png" alt=""></div>'


def store(
    name: str,
    title: str,
    devices: str,
    *,
    tone: str = "",
    size: tuple[int, int] = (2752, 2064),
    paid: str = "",
) -> Motif:
    """Store-Bild: eine Zeile oben, darunter groß die App."""
    note = f'<p class="paid">{paid}</p>' if paid else ""
    css = """
    .head { position: absolute; left: calc(var(--u) * 4); right: calc(var(--u) * 4); top: calc(var(--u) * 3.6);
      display: flex; justify-content: space-between; align-items: baseline; gap: calc(var(--u) * 3); }
    h1 { font-size: calc(var(--u) * 5.1); } .paid { font-size: calc(var(--u) * 1.5); white-space: nowrap; }
    """
    return Motif(
        f"app-store/{name}",
        size,
        f'<div class="head"><h1>{escape(title)}</h1>{note}</div>{devices}',
        tone,
        css,
    )


def phone(name: str, title: str, picture: str, *, tone: str = "") -> Motif:
    """Store-Bild fürs iPhone, hochkant: zwei Zeilen oben, darunter das Gerät."""
    css = "h1 { position: absolute; left: calc(var(--u) * 7); top: calc(var(--u) * 9); font-size: calc(var(--u) * 11.4); }"
    body = f"<h1>{title}</h1>" + device("phone", picture, at(86, 7, 39))
    return Motif(f"app-store/{name}", (1206, 2622), body, tone, css)


def social(name: str, title: str, devices: str, *, tone: str = "") -> Motif:
    css = """
    h1 { position: absolute; left: 72px; right: 60px; top: 76px; font-size: 104px; }
    .brand { position: absolute; left: 72px; bottom: 60px; gap: 20px; font-size: 42px; } .brand img { width: 68px; }
    .url { position: absolute; right: 72px; bottom: 76px; font-size: 30px; font-weight: 600; }
    """
    body = (
        f"<h1>{title}</h1>{devices}"
        f'<p class="brand"><img src="icon.svg" alt=""><span>Frontstage</span></p><p class="url">{SITE_TEXT}</p>'
    )
    return Motif(f"social/{name}", (1080, 1350), body, tone, css)


PRINT_CSS = """
h1 { position: absolute; left: calc(var(--u) * 7); top: calc(var(--u) * 7); font-size: calc(var(--u) * 11.9); }
.lead { position: absolute; left: calc(var(--u) * 7); width: calc(var(--u) * 78); top: calc(var(--u) * 33);
  font-size: calc(var(--u) * 3.9); line-height: 1.3; }
.facts { position: absolute; left: calc(var(--u) * 7); right: calc(var(--u) * 7); display: grid;
  grid-template-columns: repeat(3, 1fr); gap: calc(var(--u) * 4); font-size: calc(var(--u) * 2.75); line-height: 1.36; }
.facts strong { display: block; margin-bottom: calc(var(--u) * 1); font-size: calc(var(--u) * 3.6); line-height: 1.12; }
.foot { position: absolute; left: 0; right: -1mm; bottom: -1mm; display: flex; align-items: center; justify-content: space-between;
  padding: calc(var(--u) * 4) calc(var(--u) * 7); background: #ffc94a; color: #1f1a14; }
.foot .brand { font-size: calc(var(--u) * 6); gap: calc(var(--u) * 2.4); } .foot .brand img { width: calc(var(--u) * 10); }
.foot p + p { margin-top: calc(var(--u) * 1.6); font-size: calc(var(--u) * 2.9); font-weight: 600; }
.foot .qr { width: calc(var(--u) * 19); padding: calc(var(--u) * 1.4); border-radius: calc(var(--u) * 2); background: #fff; }
"""


def foot(path: str = "", qr: str = "qr") -> str:
    return (
        '<div class="foot"><div><p class="brand"><img src="icon.svg" alt=""><span>Frontstage</span></p>'
        f"<p>Für iPad und Mac<br>{SITE_TEXT}{'/' if path else ''}{path}</p></div>"
        f'<img class="qr" src="{qr}.svg" alt=""></div>'
    )


U = "calc(var(--u) * {})"


def at(w: float, left: float, top: float) -> str:
    """Breite, Abstand von links und von oben in Hundertsteln der Motivbreite."""
    return f"--w: {U.format(w)}; left: {U.format(left)}; top: {U.format(top)};"


def shape(left: float, top: float, w: float, h: float) -> str:
    return (
        f'<div class="shape" style="left: {U.format(left)}; top: {U.format(top)}; '
        f'width: {U.format(w)}; height: {U.format(h)}"></div>'
    )


MAC = (2880, 1800)
MOTIFS = [
    store(
        "ipad-1-smartboard",
        "Ein Tipp, und die Klasse sieht es.",
        shape(38, 12, 80, 50)
        + device("board", "board-arbeitsblatt", at(60, 37, 12.5))
        + device("pad", "ipad-arbeitsblatt", at(58, 4, 29)),
        paid=f"Timer: {PAID[0].lower()}{PAID[1:]}",
    ),
    store(
        "ipad-2-tag", "Ein Blick, und der Tag steht.", device("pad", "ipad-tag", at(92, 4, 12.5)), tone="tint"
    ),
    store(
        "ipad-3-tafel",
        "Die Tafel ist im iPad.",
        device("pad", "ipad-tafel", at(92, 4, 12.5)),
        tone="night",
        paid=PAID,
    ),
    store(
        "ipad-4-klassenbildschirm",
        "Alle wissen, was zu tun ist.",
        device("board", "board-klassenbildschirm", at(92, 4, 14)),
        tone="tint",
        paid=PAID,
    ),
    store("ipad-5-sitzplan", "Wer sitzt wo?", device("pad", "ipad-sitzplan", at(92, 4, 12.5)), tone="paper"),
    store(
        "ipad-6-arbeitszeit",
        "Wie viel arbeitest du wirklich?",
        device("pad", "ipad-arbeitszeit", at(92, 4, 12.5)),
    ),
    store(
        "mac-1-vorbereiten",
        "Die Woche liegt bereit.",
        device("mac", "mac-vorbereiten", at(84, 8, 12)),
        size=MAC,
    ),
    store(
        "mac-2-jahresplan",
        "Das Schuljahr, Woche für Woche.",
        device("mac", "mac-jahresplan", at(84, 8, 12)),
        tone="tint",
        size=MAC,
    ),
    store(
        "mac-3-uebersicht",
        "Alles Wichtige auf einen Blick.",
        device("mac", "mac-uebersicht", at(84, 8, 12)),
        tone="night",
        size=MAC,
    ),
    phone("iphone-1-heute", "Arbeitszeit,<br>mit einem Tipp.", "phone-heute"),
    phone("iphone-2-auswertung", "Wie viel arbeitest<br>du wirklich?", "phone-auswertung", tone="tint"),
    phone("iphone-3-klassen", "Und für welche<br>Klasse?", "phone-klassen"),
    # Kopfzeile der Produktseite und Bild in den Suchergebnissen (iOS und iPadOS 27). Apple beschneidet je nach Gerät;
    # sicher ist nur die Mitte: Kopfzeile 1646 × 661 ab (1097, 493), Suche 2168 × 1030 ab (836, 765). Dort liegt alles
    # Wichtige. Kein Preis, keine Adresse; das iPad verdeckt den Timer am Smartboard (bezahlt, sonst mit Hinweis).
    Motif(
        "app-store/kopfzeile",
        (3840, 1646),
        shape(46, 7.5, 70, 29)
        + device("board", "board-arbeitsblatt", at(28, 28.6, 12.6))
        + device("pad", "ipad-tag", at(22.6, 48.8, 13)),
    ),
    Motif(
        "app-store/suche",
        (3840, 2560),
        shape(44, 33, 80, 38)
        + "<h1>Ein Tipp, und<br>die Klasse sieht es.</h1>"
        + device("board", "board-arbeitsblatt", at(44, 21.8, 33.5))
        + device("pad", "ipad-tag", at(30.4, 47.8, 35)),
        css="h1 { position: absolute; left: calc(var(--u) * 21.8); top: calc(var(--u) * 20.4); font-size: calc(var(--u) * 5.8); }",
    ),
    social(
        "01-smartboard",
        "Ein Tipp, und<br>die Klasse sieht es.",
        shape(30, 40, 90, 52)
        + device("board", "board-arbeitsblatt", at(74, 20, 34))
        + device("pad", "ipad-arbeitsblatt", at(66, 6.7, 60)),
    ),
    social(
        "02-tafel", "Die Tafel<br>ist im iPad.", device("pad", "ipad-tafel", at(86.6, 6.7, 36)), tone="night"
    ),
    social(
        "03-arbeitszeit",
        "Wie viel arbeitest<br>du wirklich?",
        device("pad", "ipad-arbeitszeit", at(98, 6.7, 34)),
        tone="tint",
    ),
    social(
        "04-sitzplan",
        "Neuer Sitzplan?<br>Erledigt.",
        device("pad", "ipad-sitzplan", at(98, 6.7, 34)),
        tone="paper",
    ),
    Motif(
        "social/linkvorschau",
        (1200, 630),
        shape(52, 6, 70, 40)
        + '<h1>Die App für<br>deinen<br>Schultag.</h1><p class="brand"><img src="icon.svg" alt=""><span>Frontstage</span></p>'
        + device("board", "board-klassenbildschirm", at(52, 45, 5))
        + device("pad", "ipad-tag", at(29, 40, 28.5)),
        css="h1 { position: absolute; left: 60px; top: 60px; font-size: 92px; } "
        ".brand { position: absolute; left: 60px; bottom: 56px; gap: 18px; font-size: 44px; } .brand img { width: 68px; }",
    ),
    Motif(
        "flyer-a5",
        (148, 210),
        "<h1>Die App für<br>deinen Schultag.</h1>"
        '<p class="lead">Frontstage legt dir zu jeder Stunde das passende Material bereit. Ein Tipp am iPad, und die Klasse '
        "sieht es am Smartboard.</p>"
        + device("board", "board-arbeitsblatt", at(50, 43, 51))
        + device("pad", "ipad-arbeitsblatt", at(42, 7, 56.5))
        + '<div class="facts" style="top: calc(var(--u) * 92)">'
        "<p><strong>Nichts suchen</strong>Dein Material liegt bei der Stunde, zu der es gehört.</p>"
        "<p><strong>Bleibt privat</strong>Die Klasse sieht nur, was du freigibst.</p>"
        "<p><strong>Kostenlos</strong>Der Alltag kostet nichts, nur Extras wie die Tafel.</p></div>" + foot(),
        css=PRINT_CSS,
        pdf=True,
    ),
    # Für Schulleitungen. Kein Preis auf Papier: Die Staffel steht auf der Website und kann sich ändern.
    Motif(
        "flyer-schulen-a5",
        (148, 210),
        "<h1>Für das ganze<br>Kollegium.</h1>"
        '<p class="lead">Frontstage legt Lehrkräften zu jeder Stunde das passende Material bereit. Ein Tipp am iPad, und die '
        "Klasse sieht es am Smartboard.</p>"
        + device("board", "board-arbeitsblatt", at(50, 43, 49))
        + device("pad", "ipad-tag", at(42, 7, 53))
        + '<div class="facts" style="top: calc(var(--u) * 87.4)">'
        "<p><strong>Eine Rechnung</strong>Jahreslizenz statt einzelner Käufe. Staffelpreise auf der Website.</p>"
        "<p><strong>Wenig Daten</strong>Schülerinnen und Schüler haben kein Konto. Für Noten gibt es kein Feld.</p>"
        "<p><strong>Zum Prüfen</strong>Datenblatt und Vorlagen für die Genehmigung auf der Website.</p></div>"
        '<p class="status">Fassung für Schulen in Vorbereitung. Anfragen sind unverbindlich.</p>'
        + foot(SCHOOL_PATH, "qr-schule"),
        tone="tint",
        css=PRINT_CSS
        + ".lead { width: calc(var(--u) * 86); } .status { position: absolute; left: calc(var(--u) * 7); top: calc(var(--u) * 110.2); font-size: calc(var(--u) * 2.6); font-weight: 700; }",
        pdf=True,
    ),
    Motif(
        "plakat-a3",
        (297, 420),
        "<h1>Ein Tipp, und<br>die Klasse sieht es.</h1>"
        + shape(28, 40, 90, 54)
        + device("board", "board-arbeitsblatt", at(76, 17, 37))
        + device("pad", "ipad-arbeitsblatt", at(62, 7, 62))
        + foot(),
        css=PRINT_CSS + "h1 { font-size: calc(var(--u) * 11.2); }",
        pdf=True,
    ),
]


def chrome() -> str:
    candidates = [os.environ.get("CHROME", ""), shutil.which("google-chrome"), shutil.which("chromium")]
    candidates.append(r"C:\Program Files\Google\Chrome\Application\chrome.exe")
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    raise SystemExit("Chrome nicht gefunden; Pfad in CHROME setzen")


def render(motif: Motif, work: Path, browser: str) -> str:
    unit = "mm" if motif.pdf else "px"
    width, height = (f"{value}{unit}" for value in motif.size)
    css = (CSS + motif.css).replace("FONT", "Page.woff2").replace("WIDTH", width).replace("HEIGHT", height)
    page = work / f"{motif.name.replace('/', '-')}.html"
    page.write_text(
        f'<!doctype html><html lang="de"><meta charset="utf-8"><style>{css}</style>'
        f'<body class="{motif.tone}">{motif.body}</body></html>',
        encoding="utf-8",
    )
    target = TARGET / f"{motif.name}.{'pdf' if motif.pdf else 'png'}"
    target.parent.mkdir(parents=True, exist_ok=True)
    output = (
        ["--no-pdf-header-footer", f"--print-to-pdf={target}"]
        if motif.pdf
        else [f"--window-size={motif.size[0]},{motif.size[1]}", f"--screenshot={target}"]
    )
    subprocess.run(  # noqa: S603 - fester Aufruf, Pfade stammen aus diesem Skript
        [
            browser,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            "--force-device-scale-factor=1",
            "--virtual-time-budget=5000",
            f"--user-data-dir={work / ('profil-' + page.stem)}",
            *output,
            page.as_uri(),
        ],
        check=True,
        capture_output=True,
        timeout=90,
    )
    if not motif.pdf:
        with Image.open(target) as image:
            if image.size != motif.size:
                raise SystemExit(f"{target.name}: {image.size} statt {motif.size}")
            # Der Store lehnt Bilder mit Transparenz ab.
            image.convert("RGB").save(target, optimize=True)
    return f"{target.relative_to(TARGET)}: {target.stat().st_size // 1024} KB"


def main(folder: Path, names: list[str]) -> None:
    motifs = [motif for motif in MOTIFS if not names or motif.name in names]
    browser = chrome()
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as name:
        work = Path(name)
        for picture in [*PICTURES, *EXTRA]:
            crop(folder, picture).save(work / f"{picture.target}.png")
        shutil.copy(ASSETS / "icon.svg", work)
        shutil.copy(ASSETS / "fonts" / "BricolageGrotesque.woff2", work / "Page.woff2")
        for file, address in (("qr", SITE), ("qr-schule", SITE + SCHOOL_PATH)):
            segno.make(address, error="m").save(work / f"{file}.svg", border=0, dark="#0d2327")
        # Vier Fenster zugleich: schnell, ohne den Rechner zu belegen.
        with ThreadPoolExecutor(4) as pool:
            for line in pool.map(lambda motif: render(motif, work, browser), motifs):
                print(line)
    # Die Startseite nennt die Vorschau als `og:image`.
    shutil.copy(TARGET / "social" / "linkvorschau.png", ASSETS / "bilder")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    main(Path(sys.argv[1]), sys.argv[2:])
