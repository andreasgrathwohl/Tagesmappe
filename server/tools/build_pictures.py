"""Schneidet die Bildschirmfotos der Beispielschule zu und schreibt sie als WebP für die Startseite.

Quelle ist ein Lauf von `ci.yml` mit der Eingabe `werbebilder` (Beispielschule:
`Frontstage/App/DebugShowcase.swift`). Der Simulator dreht nicht ins Querformat: Auf dem hochkanten iPad-Foto
belegt die App deshalb nur den oberen Teil in 4:3, das Bild des Smartboards liegt dort mittig in 16:9. Beide
Ausschnitte stehen unten als Rechteck.

Am Mac gibt es jedes Fenster zweimal: als Foto des Bildschirms (vollständig, 1280 × 800) und von der App
selbst gezeichnet (doppelt so scharf, aber ohne die Seitenleiste, deren Durchschein erst das System malt).
`mac_window` setzt beides zusammen; die Lage des Fensters im Foto ist nachgemessen.

Aufruf im Ordner `server/`:
    gh run download <Lauf> -D <Ordner>
    uv run python tools/build_pictures.py <Ordner>
"""

from __future__ import annotations

import sys
from dataclasses import dataclass
from pathlib import Path

from PIL import Image

TARGET = Path(__file__).resolve().parents[1] / "landing" / "assets" / "bilder"
QUALITY = 82

Box = tuple[int, int, int, int]
PAD: Box = (0, 0, 2064, 1548)
BOARD: Box = (0, 193, 2064, 1354)
WINDOW: Box = (320, 111, 1600, 911)
SIDEBAR = 150


@dataclass(frozen=True)
class Picture:
    target: str
    source: str
    size: tuple[int, int]
    box: Box | None = None


PICTURES = [
    Picture("ipad-stunde", "ipad-controlRoom.png", (1600, 1200), PAD),
    Picture("ipad-tag", "ipad-dayView.png", (1600, 1200), PAD),
    Picture("ipad-arbeitsblatt", "ipad-worksheet.png", (1600, 1200), PAD),
    Picture("ipad-tafel", "ipad-drawing.png", (1600, 1200), PAD),
    Picture("ipad-sitzplan", "ipad-seatingClass.png", (1600, 1200), PAD),
    Picture("ipad-arbeitszeit", "ipad-workTime.png", (1600, 1200), PAD),
    Picture("board-klassenbildschirm", "ipad-boardScreen.png", (1600, 900), BOARD),
    Picture("board-arbeitsblatt", "ipad-boardWorksheet.png", (1600, 900), BOARD),
    Picture("board-tafel", "ipad-boardDrawing.png", (1600, 900), BOARD),
    Picture("mac-vorbereiten", "mac-preparation.png", (1600, 1000)),
    Picture("mac-jahresplan", "mac-coursePlan.png", (1600, 1000)),
]


def find(folder: Path, name: str) -> Path:
    matches = sorted(folder.rglob(name))
    if not matches:
        raise SystemExit(f"{name} fehlt unter {folder}")
    return matches[0]


def mac_window(folder: Path, source: str) -> Image.Image:
    with Image.open(find(folder, source)) as photo:
        window = photo.convert("RGB").crop(WINDOW)
    window = window.resize((window.width * 2, window.height * 2), Image.Resampling.LANCZOS)
    with Image.open(find(folder, source.replace(".png", "@2x.png"))) as drawn:
        content = drawn.convert("RGB").crop((SIDEBAR * 2, 0, drawn.width, drawn.height))
    window.paste(content, (SIDEBAR * 2, 0))
    return window


def clean_pad(image: Image.Image, source: str) -> None:
    """Entfernt zwei Reste des Simulators; an der Oberfläche der App selbst ändert sich nichts.

    1. Das Datum der Statusleiste: Es zeigt den Tag des CI-Laufs, die App den Beispieltag.
    2. Den Hinweis auf den schreibgeschützten Ordner: Er gilt nur für die Beispieldatei im Programmpaket.
    """
    left, right = 134, 334
    for y in range(8, 58):
        start, end = image.getpixel((left, y)), image.getpixel((right, y))
        for x in range(left + 1, right):
            part = (x - left) / (right - left)
            image.putpixel((x, y), tuple(round(a + (b - a) * part) for a, b in zip(start, end, strict=True)))
    if source == "ipad-worksheet.png":
        image.paste((242, 242, 247), (0, 146, image.width, 218))


def crop(folder: Path, picture: Picture) -> Image.Image:
    """Ausschnitt in voller Auflösung; die Werbung (`build_marketing.py`) nimmt ihn ungeschrumpft."""
    if picture.source.startswith("mac-"):
        return mac_window(folder, picture.source)
    with Image.open(find(folder, picture.source)) as image:
        result = image.convert("RGB")
    if picture.box:
        result = result.crop(picture.box)
    if picture.box == PAD:
        clean_pad(result, picture.source)
    return result


def main(folder: Path) -> None:
    TARGET.mkdir(parents=True, exist_ok=True)
    for picture in PICTURES:
        path = TARGET / f"{picture.target}.webp"
        crop(folder, picture).resize(picture.size, Image.Resampling.LANCZOS).save(
            path, "WEBP", quality=QUALITY, method=6
        )
        print(f"{path.name}: {path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    main(Path(sys.argv[1]))
