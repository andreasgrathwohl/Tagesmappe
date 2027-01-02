"""Beim Start: Schlüssel gegen den Bestand prüfen und Klartextbestand verschlüsseln.

Ob eine Zeile verschlüsselt ist, sagt allein die Spalte ``sealed`` (nie der Text, den jemand schickt); bei
Dateien die Kennung am Anfang. Die Umstellung ist nach einem Abbruch wiederholbar.
"""

import logging
import sqlite3
from collections.abc import Callable, Iterator
from functools import partial

from .attachments import AttachmentStore
from .crypto import (
    SECOND_FACTOR_CONTEXT,
    ContentCipher,
    DecryptionError,
    admin_context,
    admin_link_context,
    billing_context,
    billing_settings_context,
    feedback_context,
    invoice_context,
    order_context,
    school_context,
    school_request_context,
)
from .db import truncate_wal
from .repository import SEALED_COLUMNS
from .settings import SettingsError

logger = logging.getLogger(__name__)


def prepare_storage(
    connection: sqlite3.Connection, attachments: AttachmentStore, cipher: ContentCipher | None
) -> None:
    """Einmal beim Start, nach ``db.connect`` und vor der ersten Anfrage.

    Wirft ``SettingsError``, bevor etwas geändert wird, wenn Verschlüsseltes da ist und der Schlüssel fehlt
    oder nicht passt.
    """
    _require_fitting_key(_sealed_values(connection, cipher), cipher)
    _require_fitting_key(_sealed_files(attachments), cipher)
    if cipher is None:
        logger.warning("DATA_KEY ist nicht gesetzt: Rückmeldungen werden unverschlüsselt gespeichert.")
        # Was jetzt im Klartext entsteht, muss die nächste Umstellung wieder gründlich entfernen.
        connection.execute("DELETE FROM scrubbed")
        return
    records = _seal_rows(connection, cipher)
    images = attachments.seal_existing()
    # Ohne Vermerk (erster Start mit Schlüssel oder Abbruch vor dem Aufräumen) können noch Klartextreste
    # in freien Seiten und im WAL liegen, auch wenn keine Zeile mehr umzustellen ist.
    scrubbed = connection.execute("SELECT 1 FROM scrubbed").fetchone()
    if records or images or not scrubbed:
        _scrub(connection)
    if records or images:
        logger.warning("Bestand verschlüsselt: %d Rückmeldungen, %d Bilder", records, images)


def _require_fitting_key(attempts: Iterator[Callable[[], object]], cipher: ContentCipher | None) -> None:
    """Passt der Schlüssel, öffnet er wenigstens einen Wert; ein einzelner beschädigter zählt nicht."""
    found = False
    for attempt in attempts:
        found = True
        if cipher is None:
            raise SettingsError(
                "DATA_KEY fehlt, aber es liegen bereits verschlüsselte Daten vor. Den bisherigen Schlüssel"
                " setzen; der Dienst startet nicht und hat nichts verändert."
            )
        try:
            attempt()
            return
        except DecryptionError:
            continue
    if found:
        raise SettingsError(
            "DATA_KEY passt nicht zu den verschlüsselten Daten. Den bisherigen Schlüssel setzen; der Dienst"
            " startet nicht und hat nichts verändert."
        )


def _sealed_values(
    connection: sqlite3.Connection, cipher: ContentCipher | None
) -> Iterator[Callable[[], object]]:
    for row in connection.execute("SELECT * FROM feedback WHERE sealed = 1"):
        for column in SEALED_COLUMNS:
            if row[column] is not None:
                context = feedback_context(row["id"], column)
                yield _attempt(cipher, row[column], context)
    # Diese Tabellen sind immer verschlüsselt, auch ohne Spalte ``sealed``
    for row in connection.execute("SELECT id, content FROM schools"):
        yield _attempt(cipher, row["content"], school_context(row["id"]))
    for row in connection.execute("SELECT id, content FROM billing_parties"):
        yield _attempt(cipher, row["content"], billing_context(row["id"]))
    for row in connection.execute("SELECT id, content FROM school_requests"):
        yield _attempt(cipher, row["content"], school_request_context(row["id"]))
    for row in connection.execute("SELECT secret FROM second_factor"):
        yield _attempt(cipher, row["secret"], SECOND_FACTOR_CONTEXT)
    for row in connection.execute("SELECT id, content, secret FROM admins"):
        for column in ("content", "secret"):
            yield _attempt(cipher, row[column], admin_context(row["id"], column))
    for row in connection.execute("SELECT id, content FROM admin_links WHERE content IS NOT NULL"):
        yield _attempt(cipher, row["content"], admin_link_context(row["id"]))
    for row in connection.execute("SELECT seller, pricing FROM billing_settings"):
        for column in ("seller", "pricing"):
            if row[column] is not None:
                yield _attempt(cipher, row[column], billing_settings_context(column))
    for row in connection.execute("SELECT id, content, quote_pdf FROM orders"):
        for column in ("content", "quote_pdf"):
            if row[column] is not None:
                yield _attempt(cipher, row[column], order_context(row["id"], column))
    for row in connection.execute("SELECT id, content, pdf, xml FROM invoices"):
        for column in ("content", "pdf", "xml"):
            yield _attempt(cipher, row[column], invoice_context(row["id"], column))


def _attempt(cipher: ContentCipher | None, value: str | bytes, context: str) -> Callable[[], object]:
    if cipher is None:
        # Ohne Schlüssel wird der Versuch nie aufgerufen, nur gezählt
        return lambda: None
    decrypt = cipher.decrypt if isinstance(value, bytes) else cipher.decrypt_text
    return partial(decrypt, value, context)


def _sealed_files(attachments: AttachmentStore) -> Iterator[Callable[[], object]]:
    for feedback_id, position, path in attachments.sealed_files():
        yield partial(attachments.open_file, feedback_id, position, path)


def _seal_rows(connection: sqlite3.Connection, cipher: ContentCipher) -> int:
    """Alle Klartextzeilen in einer Transaktion; gibt ihre Anzahl zurück."""
    assignments = ", ".join(f"{column} = ?" for column in SEALED_COLUMNS)
    connection.execute("BEGIN IMMEDIATE")
    try:
        rows = connection.execute("SELECT * FROM feedback WHERE sealed = 0").fetchall()
        for row in rows:
            values = [
                None
                if row[column] is None
                else cipher.encrypt_text(row[column], feedback_context(row["id"], column))
                for column in SEALED_COLUMNS
            ]
            connection.execute(
                f"UPDATE feedback SET {assignments}, sealed = 1 WHERE id = ?",  # noqa: S608
                (*values, row["id"]),
            )
        if rows:
            # In derselben Transaktion: Bricht danach etwas ab, holt der nächste Start das Aufräumen nach
            connection.execute("DELETE FROM scrubbed")
        connection.execute("COMMIT")
    except BaseException:
        connection.execute("ROLLBACK")
        raise
    return len(rows)


def _scrub(connection: sqlite3.Connection) -> None:
    """Entfernt Klartextreste aus Datenbankdatei und WAL (``VACUUM`` schreibt im WAL-Modus durchs WAL)."""
    if truncate_wal(connection):
        connection.execute("VACUUM")
        if truncate_wal(connection):
            connection.execute("INSERT OR IGNORE INTO scrubbed (done) VALUES (1)")
            return
    logger.warning("Datenbank war belegt: Klartextreste werden beim nächsten Start entfernt.")
