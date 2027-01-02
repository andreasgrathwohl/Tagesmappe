"""Sicherung zurückspielen: ``python -m frontstage_service.restore_backup <datei> <zielordner>``.

Braucht nur ``DATA_KEY``. Im Zielordner darf noch keine Datenbank liegen; bei jedem Fehler bleibt dort nichts
zurück. Das Anfrageformular für Schulen ist danach immer ausgeschaltet, Konten der Mitarbeit sind gesperrt und
offene Einladungen gelöscht.

``--last-number RE-2027-0012`` (mehrfach möglich; RE, ST, AN) hebt den Nummernkreis des Jahres auf mindestens
diese Nummer, wenn nach der Sicherung noch Belege ausgestellt wurden; gesenkt wird er nie.

Die Datei wird im Ganzen in den Arbeitsspeicher gelesen und entschlüsselt (siehe ``backup``).
"""

import os
import re
import sqlite3
import sys
import tempfile
from contextlib import closing, suppress
from datetime import UTC, datetime
from pathlib import Path

from .backup import BackupError, check_database
from .crypto import BACKUP_CONTEXT, MAGIC, ContentCipher, DecryptionError
from .db import DATABASE_NAME
from .repository import _to_iso
from .settings import SettingsError, read_data_key

_USAGE = (
    "Aufruf: python -m frontstage_service.restore_backup <datei> <zielordner>"
    " [--last-number RE-2027-0012] (Reihen RE, ST, AN; mehrfach möglich)"
)
# Höchstens neun Stellen: passt sicher in eine Zahl der Datenbank
_NUMBER = re.compile(r"(RE|ST|AN)-([0-9]{4})-([0-9]{4,9})")

Number = tuple[str, int, int]  # Reihe, Jahr, laufende Nummer
# Auch Reste ohne Datenbank zählen: SQLite spielte ein fremdes WAL in die zurückgespielte Datei ein
_SUFFIXES = ("", "-wal", "-shm", "-journal")


def main(argv: list[str] | None = None) -> int:
    arguments = sys.argv[1:] if argv is None else argv
    parsed = _parse(arguments)
    if parsed is None:
        print(_USAGE, file=sys.stderr)
        return 1
    source, folder, numbers = parsed
    try:
        sequences, has_requests, accounts = _restore(source, folder, numbers)
    except (BackupError, SettingsError) as error:
        print(error, file=sys.stderr)
        return 1
    except OSError as error:  # etwa kein Platz im temporären Verzeichnis
        print(f"Rücksicherung fehlgeschlagen: {error.strerror}.", file=sys.stderr)
        return 1
    print(
        "Sicherung zurückgespielt. Bilder der Rückmeldungen sind nicht Teil der Sicherung."
        " Danach erneut löschen, was seit der Sicherung gelöscht wurde: Rückmeldungen auf Anfrage,"
        " abgelehnte Anfragen, gelöschte Schulen und Rechnungsempfänger."
    )
    if has_requests:
        print(
            "Das Anfrageformular für Schulen ist ausgeschaltet. Erst das Gelöschte nachholen, dann bei Bedarf"
            " unter Einstellungen neu einschalten."
        )
    if accounts is None:
        print("In dieser Sicherung gibt es keine Konten. Es gilt das Passwort aus ADMIN_PASSWORD_HASH.")
    else:
        owners, staff = accounts
        print(
            f"Konten: {owners} Inhaber, {staff} Mitarbeit. Wer nach der Sicherung gesperrt oder herabgestuft"
            " wurde, steht wieder drin wie vorher. Darum sind alle Konten der Mitarbeit gesperrt, offene"
            " Einladungen gelöscht und alle abgemeldet. Prüf unter Einstellungen, Konten zuerst die Inhaber,"
            " dann entsperre die Mitarbeit. Es gelten wieder die Passwörter, Telefone und"
            " Wiederherstellungscodes von damals: Erneuere deine Codes unter Mein Konto."
        )
    if not sequences:
        print("In der Datenbank ist noch keine Nummer vergeben.")
    for series, year, last in sequences:
        print(f"Nummernkreis {series} {year}: zuletzt vergeben {series}-{year}-{last:04d}")
    return 0


def _parse(arguments: list[str]) -> tuple[Path, Path, list[Number]] | None:
    """``None`` bei falschem Aufruf; geprüft wird alles, bevor irgendetwas geschrieben wird."""
    paths: list[str] = []
    numbers: list[Number] = []
    rest = iter(arguments)
    for argument in rest:
        if argument == "--last-number":
            match = _NUMBER.fullmatch(next(rest, ""))
            if match is None:
                return None
            numbers.append((match[1], int(match[2]), int(match[3])))
        elif argument.startswith("--"):
            return None
        else:
            paths.append(argument)
    if len(paths) != 2:
        return None
    return Path(paths[0]), Path(paths[1]), numbers


def _restore(
    source: Path, folder: Path, numbers: list[Number]
) -> tuple[list[Number], bool, tuple[int, int] | None]:
    """Nummernkreise, ob es das Anfrageformular schon gibt, Zahl der Inhaber und der Mitarbeit."""
    key = read_data_key(os.environ)
    if key is None:
        raise SettingsError("DATA_KEY fehlt: ohne den Schlüssel lässt sich die Sicherung nicht öffnen.")
    target = folder / DATABASE_NAME
    _require_empty(target)
    plain = _decrypt(source, ContentCipher(key))
    # Erst außerhalb des Ziels prüfen und anpassen: Im Ziel liegt nur die fertige Datenbank
    with tempfile.TemporaryDirectory(prefix="frontstage-restore-") as work:
        copy = Path(work) / DATABASE_NAME
        copy.write_bytes(plain)
        check_database(copy)
        sequences = _raise_numbers(copy, numbers)
        has_requests = _close_requests(copy)
        accounts = _secure_accounts(copy)
        _place(copy.read_bytes(), target)
    return sequences, has_requests, accounts


def _raise_numbers(database: Path, numbers: list[Number]) -> list[Number]:
    try:
        with closing(sqlite3.connect(database)) as connection:
            with connection:  # eine Transaktion
                connection.executemany(
                    "INSERT INTO number_sequences (series, year, last) VALUES (?, ?, ?)"
                    " ON CONFLICT (series, year) DO UPDATE SET last = max(last, excluded.last)",
                    numbers,
                )
            return connection.execute(
                "SELECT series, year, last FROM number_sequences ORDER BY year, series"
            ).fetchall()
    except sqlite3.Error as error:
        raise BackupError("Die Nummernkreise der Sicherung lassen sich nicht lesen.") from error


def _close_requests(database: Path) -> bool:
    """Schaltet das Anfrageformular aus; ``False``, wenn die Sicherung älter ist als das Formular.

    Wer es nach der Sicherung ausgeschaltet hat, soll es nicht unbemerkt wieder offen haben.
    """
    try:
        with closing(sqlite3.connect(database)) as connection, connection:
            found = connection.execute(
                "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'school_request_settings'"
            ).fetchone()
            if found:
                connection.execute("UPDATE school_request_settings SET is_open = 0")
            return found is not None
    except sqlite3.Error as error:
        raise BackupError("Das Anfrageformular in der Sicherung lässt sich nicht ausschalten.") from error


def _secure_accounts(database: Path) -> tuple[int, int] | None:
    """Sperrt die Mitarbeit, löscht offene Links und beendet alle Sitzungen; ``None`` ohne Konten.

    Wer seit der Sicherung gesperrt oder gelöscht wurde, soll nicht unbemerkt wieder hineinkommen. Inhaber
    bleiben offen, sonst käme niemand mehr hinein.
    """
    try:
        with closing(sqlite3.connect(database)) as connection, connection:
            table = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'admins'"
            if not connection.execute(table).fetchone():
                return None
            connection.execute("DELETE FROM admin_links")
            connection.execute("UPDATE admins SET session_key = lower(hex(randomblob(16)))")
            connection.execute(
                "UPDATE admins SET blocked_at = coalesce(blocked_at, ?) WHERE role <> 'owner'",
                (_to_iso(datetime.now(UTC)),),
            )
            owners, total = connection.execute(
                "SELECT total(role = 'owner'), count(*) FROM admins"
            ).fetchone()
            return (int(owners), total - int(owners)) if total else None
    except sqlite3.Error as error:
        raise BackupError("Die Konten der Sicherung lassen sich nicht sperren.") from error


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
        # Rest eines abgebrochenen Laufs; ohne Datenbank daneben gehört er zu nichts
        part.unlink(missing_ok=True)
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
