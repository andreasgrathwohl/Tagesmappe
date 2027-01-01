"""Lädt die Prüfwerkzeuge für ``check.py`` nach ``server/.einvoice-check/tools``.

Jede Datei muss zur festgehaltenen SHA-256 passen, auch eine schon vorhandene; sonst bricht der Lauf ab.
Aufruf im Ordner ``server/``: ``uv run python tools/einvoice_check/fetch_tools.py``
"""

import hashlib
import shutil
import urllib.request
import zipfile
from pathlib import Path

TOOLS = Path(__file__).resolve().parents[2] / ".einvoice-check" / "tools"
MUSTANG = TOOLS / "Mustang-CLI-2.27.0.jar"
KOSIT = TOOLS / "validator-1.6.3-standalone.jar"
VERAPDF = TOOLS / "greenfield-apps-1.28.2.jar"
KOSIT_ARCHIVE = TOOLS / "xrechnung-3.0.2-validator-configuration-2026-08-31.zip"
# Hierhin wird KOSIT_ARCHIVE entpackt
KOSIT_CONFIG = TOOLS / "xrechnung-konfiguration"

_GITHUB = "https://github.com"
DOWNLOADS = (
    (
        MUSTANG,
        f"{_GITHUB}/ZUGFeRD/mustangproject/releases/download/core-2.27.0/{MUSTANG.name}",
        "731ec37f62048202ca28b0d05c4e66ec96363acd547ae0c39fec1d979a83bb70",
    ),
    (
        KOSIT,
        f"{_GITHUB}/itplr-kosit/validator/releases/download/v1.6.3/{KOSIT.name}",
        "799e64befca97d4080e03608c80b85dd5a5ecc5f4ae4f35d1116ec2855b9a7c9",
    ),
    (
        KOSIT_ARCHIVE,
        f"{_GITHUB}/itplr-kosit/validator-configuration-xrechnung/releases/download/v2026-08-31/"
        f"{KOSIT_ARCHIVE.name}",
        "2530cd107c414511c5d0462ec10f886910395abfca820db82e83d70bf01221a8",
    ),
    (
        VERAPDF,
        f"https://repo1.maven.org/maven2/org/verapdf/apps/greenfield-apps/1.28.2/{VERAPDF.name}",
        "687d4d8bcfec48c9f7e931cf78ed061f1eeccfba55d4cdc000ba9b4d8aa46ce6",
    ),
)


def fetch(path: Path, url: str, expected: str) -> None:
    if path.exists():
        content = path.read_bytes()
    else:
        with urllib.request.urlopen(url, timeout=120) as response:  # noqa: S310 – feste https-Adressen
            content = response.read()
    actual = hashlib.sha256(content).hexdigest()
    if actual != expected:
        raise SystemExit(f"Prüfsumme falsch: {path.name} hat {actual}, erwartet ist {expected}")
    # Erst nach der Prüfung schreiben: eine falsche Datei bleibt nie liegen
    if not path.exists():
        path.write_bytes(content)
    print(f"ok {path.name}")


def main() -> None:
    TOOLS.mkdir(parents=True, exist_ok=True)
    for download in DOWNLOADS:
        fetch(*download)
    # Immer neu entpacken: geprüft ist nur das Archiv
    shutil.rmtree(KOSIT_CONFIG, ignore_errors=True)
    with zipfile.ZipFile(KOSIT_ARCHIVE) as archive:
        archive.extractall(KOSIT_CONFIG)


if __name__ == "__main__":
    main()
