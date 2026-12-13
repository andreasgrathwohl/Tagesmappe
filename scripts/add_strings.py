#!/usr/bin/env python3
"""Neue deutsche Oberflächentexte in `Frontstage/Resources/Localizable.xcstrings` eintragen.

Warum: Die Textdatei ist eine große JSON-Datei, die Xcode selbst schreibt. Zeilenweise Merges oder Handarbeit darin
zerstören leicht die Struktur (fehlende Kommas, doppelte Schlüssel). Dieses Skript liest die Datei als JSON, hängt die
neuen Schlüssel an und schreibt sie im Format von Xcode zurück: zwei Leerzeichen Einzug, `" : "` zwischen Schlüssel
und Wert, Umlaute unverändert, Zeilenumbruch am Ende.

Reihenfolge: Die Datei ist nicht sortiert, sondern in Einfügereihenfolge; neue Schlüssel stehen hinten. Das Skript
behält die vorhandene Reihenfolge bei und hängt an. Ein Sortieren (etwa `sort_keys=True`) würde die ganze Datei
umstellen und jeden Diff unlesbar machen. Auch das Zeilenende (LF oder CRLF) der vorhandenen Datei bleibt erhalten.

Eingabe ist eine JSON-Datei `{"schluessel": "Deutscher Text", ...}`; Schlüssel englisch (ADR-0009). Jeder Eintrag
bekommt Sprache `de`, Zustand `translated`. Existiert ein Schlüssel schon, bricht das Skript ab und ändert nichts.

Aufruf:
  python scripts/add_strings.py neue-texte.json
  python scripts/add_strings.py neue-texte.json --catalog Frontstage/Resources/Localizable.xcstrings
Nur Standardbibliothek, ab Python 3.9.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

DEFAULT_CATALOG = Path(__file__).resolve().parent.parent / "Frontstage" / "Resources" / "Localizable.xcstrings"


def load_new_strings(path: Path) -> dict[str, str]:
    """Liest die Eingabedatei und prüft, dass sie nur Text-Paare enthält."""
    # utf-8-sig: Windows-Editoren (und PowerShell 5.1) schreiben gern ein BOM an den Anfang; json.loads lehnte es ab.
    try:
        text = path.read_text(encoding="utf-8-sig")
    except OSError as error:
        raise ValueError(f"Eingabedatei nicht lesbar: {path} ({error.strerror or error})") from error
    except UnicodeDecodeError as error:
        raise ValueError(f"Eingabedatei ist kein UTF-8: {path}") from error
    try:
        data = json.loads(text)
    except json.JSONDecodeError as error:
        raise ValueError(f"Eingabedatei ist kein gültiges JSON: {path} ({error})") from error
    if not isinstance(data, dict) or not data:
        raise ValueError("Eingabe muss ein nicht leeres JSON-Objekt {\"key\": \"Text\"} sein.")
    for key, value in data.items():
        if not key.strip():
            raise ValueError("Leerer Schlüssel in der Eingabe.")
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"Schlüssel {key!r}: Wert muss ein nicht leerer Text sein.")
    return data


def add_strings(catalog_text: str, new_strings: dict[str, str]) -> str:
    """Gibt den Katalogtext mit den angehängten Schlüsseln zurück (mit `\\n` als Zeilenende)."""
    catalog = json.loads(catalog_text)
    strings = catalog.get("strings")
    if not isinstance(strings, dict):
        raise ValueError("Katalog hat keinen Abschnitt \"strings\".")
    existing = sorted(key for key in new_strings if key in strings)
    if existing:
        raise ValueError("Schlüssel gibt es schon: " + ", ".join(existing))
    for key, value in new_strings.items():
        strings[key] = {
            "localizations": {
                "de": {
                    "stringUnit": {
                        "state": "translated",
                        "value": value,
                    }
                }
            }
        }
    return json.dumps(catalog, indent=2, ensure_ascii=False, separators=(",", " : ")) + "\n"


def main(argv: list[str] | None = None) -> int:
    # Windows-Konsolen schreiben sonst in der ANSI-Codepage; Umlaute der Meldungen kämen verstümmelt an.
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="Neue Texte in Localizable.xcstrings eintragen.")
    parser.add_argument("input", type=Path, help="JSON-Datei {\"key\": \"Deutscher Text\", ...}")
    parser.add_argument("--catalog", type=Path, default=DEFAULT_CATALOG, help="Pfad zu Localizable.xcstrings")
    args = parser.parse_args(argv)

    # newline="" liest und schreibt Zeilenenden unverändert; so bleibt LF oder CRLF der Arbeitskopie erhalten.
    with open(args.catalog, encoding="utf-8", newline="") as handle:
        raw = handle.read()
    newline = "\r\n" if "\r\n" in raw else "\n"
    try:
        new_strings = load_new_strings(args.input)
        result = add_strings(raw.replace("\r\n", "\n"), new_strings)
    except (ValueError, json.JSONDecodeError) as error:
        print(f"FEHLER: {error}", file=sys.stderr)
        return 1

    with open(args.catalog, "w", encoding="utf-8", newline="") as handle:
        handle.write(result.replace("\n", newline))
    print(f"{len(new_strings)} Schlüssel eingetragen: {', '.join(new_strings)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
