"""Tägliche verschlüsselte Sicherung der Datenbank nach ``BACKUP_DIR`` (ADR-0034, E7).

Eine Sicherung ist eine Datei ``frontstage-JJJJMMTT-HHMMSS.fsb`` (Zeit in UTC): die ganze Datenbank samt
Belegen, als Ganzes mit ``DATA_KEY`` verschlüsselt. Bilder der Rückmeldungen sind nicht enthalten. Den Weg
zurück geht ``restore_backup``.

Speicher: AES-GCM arbeitet hier über den ganzen Inhalt auf einmal. Beim Schreiben und Prüfen liegen die
Datenbank und ihre verschlüsselte Fassung zugleich im Arbeitsspeicher, dazu die Kopie im temporären
Verzeichnis (im Container ein tmpfs) – zusammen rund das Dreifache der Datenbankgröße.
"""

import logging
import os
import re
import sqlite3
import tempfile
from contextlib import closing, suppress
from datetime import UTC, datetime, timedelta
from pathlib import Path

from .crypto import BACKUP_CONTEXT, ContentCipher

logger = logging.getLogger(__name__)

# Alle Dateien der neuesten FULL_DAYS Tage (höchstens FULL_FILES), davor je Tag die neueste, DAYS Tage weit
FULL_DAYS = 2
FULL_FILES = 30
DAYS = 30
MAX_AGE = timedelta(days=2)
# So weit darf ein Dateiname in der Zukunft liegen (abweichende Uhren), bevor er nicht mehr zählt
FUTURE_TOLERANCE = timedelta(minutes=5)

# [0-9] statt \d: nur die eigenen Namen, keine Ziffern anderer Schriften
_FINISHED = re.compile(r"frontstage-([0-9]{8}-[0-9]{6})\.fsb")
_PARTIAL = re.compile(_FINISHED.pattern + r"\.part")
_STAMP = "%Y%m%d-%H%M%S"


class BackupError(Exception):
    """Sicherung nicht möglich; die Meldung ist deutsch, für den Betreiber und ohne Inhalte."""


def write_backup(connection: sqlite3.Connection, cipher: ContentCipher, folder: Path, now: datetime) -> Path:
    """Sichert die Datenbank hinter ``connection`` nach ``folder`` und gibt die neue Datei zurück.

    Auch während geschrieben wird entsteht ein stimmiger Stand. Erst unter ``.part`` geschrieben, wieder
    gelesen, entschlüsselt und mit ``PRAGMA integrity_check`` geprüft; nur dann bekommt die Datei ihren Namen
    und ältere fallen weg. ``folder`` wird nicht angelegt: Ein Tippfehler in ``BACKUP_DIR`` oder ein
    fehlendes Laufwerk soll auffallen.
    """
    if not folder.is_dir():
        raise BackupError("Den Ordner aus BACKUP_DIR gibt es nicht.")
    path = folder / f"frontstage-{now.astimezone(UTC).strftime(_STAMP)}.fsb"
    part = path.with_name(path.name + ".part")
    _remove_leftovers(folder)
    try:
        _write_synced(part, cipher.encrypt(_snapshot(connection), BACKUP_CONTEXT))
        _verify(part, cipher)
        os.replace(part, path)
    finally:
        # Nach dem Umbenennen gibt es die Datei nicht mehr; ein Fehler hier darf den ersten nicht verdecken
        with suppress(OSError):
            part.unlink()
    _prune(folder, path, now)
    return path


def _snapshot(connection: sqlite3.Connection) -> bytes:
    """Stimmige Kopie über die Backup-Schnittstelle von SQLite, samt allem, was noch im WAL steht.

    Die unverschlüsselte Kopie liegt nur in einem eigenen temporären Verzeichnis (unter Linux nur für den
    Dienst lesbar), nie im Sicherungsordner; sie verschwindet auch bei Fehlern.
    """
    with tempfile.TemporaryDirectory(prefix="frontstage-backup-") as work:
        copy = Path(work) / "snapshot.sqlite3"
        # ``with connection`` schlösse die Verbindung nicht; Windows löscht keine offene Datei
        with closing(sqlite3.connect(copy)) as target:
            connection.backup(target)
            # Die Kopie erbt den WAL-Modus; so bleibt sie eine einzige Datei
            target.execute("PRAGMA journal_mode = DELETE")
        return copy.read_bytes()


def _write_synced(path: Path, data: bytes) -> None:
    with path.open("wb") as file:
        file.write(data)
        file.flush()
        os.fsync(file.fileno())


def _verify(path: Path, cipher: ContentCipher) -> None:
    plain = cipher.decrypt(path.read_bytes(), BACKUP_CONTEXT)
    with tempfile.TemporaryDirectory(prefix="frontstage-backup-") as work:
        copy = Path(work) / "check.sqlite3"
        copy.write_bytes(plain)
        check_database(copy)


def check_database(path: Path) -> None:
    """``BackupError``, wenn die Datei keine unversehrte Datenbank ist."""
    try:
        with closing(sqlite3.connect(path)) as connection:
            result = connection.execute("PRAGMA integrity_check").fetchall()
    except sqlite3.DatabaseError as error:
        raise BackupError("Die Datenbank in der Sicherung ist beschädigt.") from error
    if result != [("ok",)]:
        raise BackupError("Die Datenbank in der Sicherung ist beschädigt.")


def _remove_leftovers(folder: Path) -> None:
    """Reste abgebrochener Läufe, nur nach dem eigenen Namensmuster."""
    for path in folder.iterdir():
        if _PARTIAL.fullmatch(path.name) and path.is_file():
            _remove(path)


def _remove(path: Path) -> None:
    try:
        path.unlink()
    except OSError as error:
        logger.warning("Alte Sicherung nicht gelöscht: %s (%s)", path.name, error.strerror)


def _finished(folder: Path) -> list[tuple[datetime, Path]]:
    """Fertige Sicherungen mit dem Zeitpunkt aus ihrem Namen, älteste zuerst."""
    found = []
    for path in folder.iterdir():
        match = _FINISHED.fullmatch(path.name)
        if match is None:
            continue
        try:
            when = datetime.strptime(match[1], _STAMP).replace(tzinfo=UTC)
        except ValueError:
            continue
        if path.is_file():
            found.append((when, path))
    return sorted(found)


def _prune(folder: Path, current: Path, now: datetime) -> None:
    """Behält nach Kalendertagen (UTC), nicht nach Zahl: Viele Läufe an einem Tag verdrängen keine älteren.

    Gezählt werden nur Tage mit Sicherung. Von den ``DAYS`` neuesten bleibt je Tag die neueste Datei, von den
    ``FULL_DAYS`` neuesten darunter alle, zusammen höchstens ``FULL_FILES``. ``current`` bleibt immer.

    Dateien aus der Zukunft (falsch gestellte Uhr) zählen nicht mit und bleiben liegen: Sie dürfen keine
    richtige Sicherung verdrängen.
    """
    limit = now + FUTURE_TOLERANCE
    found = [(when, path) for when, path in _finished(folder) if when <= limit]
    newest_per_day = {when.date(): path for when, path in found}  # aufsteigend: die letzte gewinnt
    days = sorted(newest_per_day, reverse=True)
    full = set(days[:FULL_DAYS])
    keep = {current, *(newest_per_day[day] for day in days[:DAYS])}
    keep.update([path for when, path in found if when.date() in full][-FULL_FILES:])
    for _, path in found:
        if path not in keep:
            _remove(path)


def last_backup(folder: Path, now: datetime | None = None) -> datetime | None:
    """Zeitpunkt der jüngsten fertigen Sicherung in UTC, gelesen aus dem Dateinamen.

    ``None``, wenn es keine gibt oder der Ordner nicht lesbar ist. Fremde oder unsinnige Namen zählen nicht,
    ebenso wenig Zeitpunkte mehr als ``FUTURE_TOLERANCE`` nach ``now`` (Vorgabe: jetzt).
    """
    limit = (now or datetime.now(UTC)) + FUTURE_TOLERANCE
    try:
        return max((when for when, _ in _finished(folder) if when <= limit), default=None)
    except OSError:
        return None


def backup_is_fresh(latest: datetime | None, now: datetime) -> bool:
    """Ob die letzte Sicherung höchstens zwei Tage alt ist (Bedingung zum Ausstellen).

    ``latest`` kommt in einer Anfrage aus ``BackupRunner.last_success``, nie aus dem Ordner: Ein hängendes
    Laufwerk hielte sie sonst fest.
    """
    return latest is not None and now - latest <= MAX_AGE
