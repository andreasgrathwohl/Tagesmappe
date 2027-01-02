"""Zweiten Faktor am Server ausschalten: ``python -m frontstage_service.reset_second_factor``.

Für den Fall, dass App und Wiederherstellungscodes verloren sind. Braucht nur ``DATA_DIR``: Auch mit fehlendem
oder falschem ``DATA_KEY`` muss das Zurücksetzen gehen. Sobald es Konten gibt, hilft stattdessen
``reset_admin_access``.
"""

import os
import sqlite3
import sys
from pathlib import Path

from .db import DATABASE_NAME, open_connection
from .settings import Settings


def main() -> int:
    data_dir = Path(os.environ.get("DATA_DIR") or Settings.data_dir)
    # Vorher prüfen: SQLite legte sonst eine leere Datenbank an
    if not (data_dir / DATABASE_NAME).is_file():
        print(f"Keine Datenbank gefunden in {data_dir}. Stimmt DATA_DIR?", file=sys.stderr)
        return 1
    try:
        connection = open_connection(data_dir)
        try:
            if _has_accounts(connection):
                print(
                    "Es gibt Konten, jedes hat seinen eigenen zweiten Faktor. Setz den Zugang eines Inhabers"
                    " zurück mit: python -m frontstage_service.reset_admin_access",
                    file=sys.stderr,
                )
                return 1
            connection.execute("BEGIN IMMEDIATE")
            connection.execute("DELETE FROM second_factor")
            connection.execute("DELETE FROM recovery_codes")
            connection.execute("COMMIT")
        finally:
            connection.close()  # verwirft eine offene Transaktion
    except sqlite3.Error as error:
        print(f"Zweiter Faktor nicht ausgeschaltet, Fehler der Datenbank: {error}", file=sys.stderr)
        return 1
    print("Zweiter Faktor ausgeschaltet.")
    return 0


def _has_accounts(connection: sqlite3.Connection) -> bool:
    """Auch an einer Datenbank, die der Dienst noch nicht auf den neuen Stand gebracht hat."""
    table = connection.execute("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'admins'")
    return bool(table.fetchone() and connection.execute("SELECT 1 FROM admins LIMIT 1").fetchone())


if __name__ == "__main__":
    raise SystemExit(main())
