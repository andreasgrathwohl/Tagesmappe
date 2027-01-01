"""Sicherung zurückspielen: ``python -m frontstage_service.restore_backup <datei> <zielordner>``.

Braucht nur ``DATA_KEY``. Im Zielordner darf noch keine Datenbank liegen; bei jedem Fehler bleibt dort nichts
zurück. Die Datei wird im Ganzen in den Arbeitsspeicher gelesen und entschlüsselt (siehe ``backup``).
"""

import os
import sys
import tempfile
from contextlib import suppress
from pathlib import Path

from .backup import BackupError, check_database
from .crypto import BACKUP_CONTEXT, MAGIC, ContentCipher, DecryptionError
from .db import DATABASE_NAME
from .settings import SettingsError, read_data_key

_USAGE = "Aufruf: python -m frontstage_service.restore_backup <datei> <zielordner>"
# Auch Reste ohne Datenbank zählen: SQLite spielte ein fremdes WAL in die zurückgespielte Datei ein
_SUFFIXES = ("", "-wal", "-shm", "-journal")


def main(argv: list[str] | None = None) -> int:
    arguments = sys.argv[1:] if argv is None else argv
    if len(arguments) != 2:
        print(_USAGE, file=sys.stderr)
        return 1
    try:
        _restore(Path(arguments[0]), Path(arguments[1]))
    except (BackupError, SettingsError) as error:
        print(error, file=sys.stderr)
        return 1
    except OSError as error:  # etwa kein Platz im temporären Verzeichnis
        print(f"Rücksicherung fehlgeschlagen: {error.strerror}.", file=sys.stderr)
        return 1
    print(
        "Sicherung zurückgespielt. Bilder der Rückmeldungen sind nicht Teil der Sicherung."
        " Danach auf Anfrage Gelöschtes erneut löschen."
    )
    return 0


def _restore(source: Path, folder: Path) -> None:
    key = read_data_key(os.environ)
    if key is None:
        raise SettingsError("DATA_KEY fehlt: ohne den Schlüssel lässt sich die Sicherung nicht öffnen.")
    target = folder / DATABASE_NAME
    _require_empty(target)
    plain = _decrypt(source, ContentCipher(key))
    # Erst außerhalb des Ziels prüfen
    with tempfile.TemporaryDirectory(prefix="frontstage-restore-") as work:
        copy = Path(work) / DATABASE_NAME
        copy.write_bytes(plain)
        check_database(copy)
    _place(plain, target)


def _require_empty(target: Path) -> None:
    for suffix in _SUFFIXES:
        # lexists: auch ein Link ins Leere ist belegt
        if os.path.lexists(target.with_name(target.name + suffix)):
            raise BackupError(
                f"Im Zielordner liegt schon eine Datenbank ({target.name}{suffix}). Nichts verändert."
            )


def _decrypt(source: Path, cipher: ContentCipher) -> bytes:
    try:
        blob = source.read_bytes()
    except OSError as error:
        raise BackupError(f"Die Datei lässt sich nicht lesen: {error.strerror}.") from error
    if not blob.startswith(MAGIC):
        raise BackupError("Das ist keine Sicherung von Frontstage (oder die Datei ist leer).")
    try:
        return cipher.decrypt(blob, BACKUP_CONTEXT)
    except DecryptionError as error:
        raise BackupError(
            "Die Sicherung lässt sich nicht öffnen: Der DATA_KEY passt nicht, oder die Datei ist"
            " unvollständig oder verändert."
        ) from error


def _place(plain: bytes, target: Path) -> None:
    """Erst unter eigenem Namen schreiben: Unter dem Namen der Datenbank liegt nie eine halbe Datei."""
    part = target.with_name(target.name + ".restore")
    try:
        target.parent.mkdir(parents=True, exist_ok=True)
        # O_EXCL legt nur neu an; 0o600: nur der Dienst liest die Datenbank
        flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0)
        descriptor = os.open(part, flags, 0o600)
        try:
            with os.fdopen(descriptor, "wb") as file:
                file.write(plain)
                file.flush()
                os.fsync(file.fileno())
            os.replace(part, target)
        finally:
            with suppress(OSError):
                part.unlink()
    except OSError as error:
        raise BackupError(f"Im Zielordner lässt sich nicht schreiben: {error.strerror}.") from error


if __name__ == "__main__":
    raise SystemExit(main())
