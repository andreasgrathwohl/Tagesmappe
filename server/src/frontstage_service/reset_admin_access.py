"""Zugang eines Inhabers am Server zurücksetzen: ``python -m frontstage_service.reset_admin_access``.

Für den Fall, dass kein Inhaber mehr hineinkommt. Gibt einen Link aus, mit dem die Person ein neues Passwort
setzt und ihr Telefon neu verbindet, und entsperrt ihr Konto. Bei mehreren Inhabern sagt ``--email``, welches
Konto gemeint ist. Braucht ``DATA_DIR`` und ``DATA_KEY``; der Dienst kann dabei laufen.
"""

import os
import sqlite3
import sys
from contextlib import closing
from datetime import UTC, datetime
from pathlib import Path

from .admins.models import Admin
from .admins.repository import AdminRepository, normalized_email
from .crypto import ContentCipher
from .db import DATABASE_NAME, open_connection
from .settings import Settings, SettingsError, read_data_key

_USAGE = "Aufruf: python -m frontstage_service.reset_admin_access [--email name@example.com]"


class _Refused(Exception):
    """Nichts verändert; die Meldung nennt keine Adressen, sie landet leicht in einem Protokoll."""


def main(argv: list[str] | None = None) -> int:
    arguments = sys.argv[1:] if argv is None else argv
    if arguments and (len(arguments) != 2 or arguments[0] != "--email"):
        print(_USAGE, file=sys.stderr)
        return 1
    try:
        token = _reset(arguments[1] if arguments else "")
    except (_Refused, SettingsError) as error:
        print(error, file=sys.stderr)
        return 1
    except sqlite3.Error as error:
        print(f"Zugang nicht zurückgesetzt, Fehler der Datenbank: {error}", file=sys.stderr)
        return 1
    print("Öffne diesen Link im Browser, mit der Adresse deines Dienstes davor:")
    print(f"/admin/invite/{token}")
    print("Er gilt 48 Stunden und nur einmal. Bis dahin gelten Passwort und Telefon von bisher.")
    return 0


def _reset(email: str) -> str:
    data_dir = Path(os.environ.get("DATA_DIR") or Settings.data_dir)
    # Vorher prüfen: SQLite legte sonst eine leere Datenbank an
    if not (data_dir / DATABASE_NAME).is_file():
        raise _Refused(f"Keine Datenbank gefunden in {data_dir}. Stimmt DATA_DIR?")
    key = read_data_key(os.environ)
    if key is None:
        raise SettingsError("DATA_KEY fehlt: ohne den Schlüssel lassen sich die Konten nicht lesen.")
    with closing(open_connection(data_dir)) as connection:
        # Das Sitzungsgeheimnis braucht nur, wer Wiederherstellungscodes prüft oder ausgibt
        admins = AdminRepository(connection, lambda: datetime.now(UTC), ContentCipher(key), "")
        return admins.create_reset(_choose(admins.list_all(), email).id, by=None)


def _choose(accounts: list[Admin], email: str) -> Admin:
    if not accounts:
        raise _Refused(
            "Es gibt noch keine Konten. Es gilt das Passwort aus ADMIN_PASSWORD_HASH; den zweiten Faktor"
            " schaltet python -m frontstage_service.reset_second_factor aus."
        )
    owners = [admin for admin in accounts if admin.is_owner]
    if email:
        owners = [admin for admin in owners if normalized_email(admin.email) == normalized_email(email)]
        if not owners:
            raise _Refused("Zu dieser Adresse gibt es keinen Inhaber. Nichts verändert.")
    if len(owners) != 1:
        raise _Refused(f"Es gibt mehrere Inhaber. Sag mit --email, wer gemeint ist.\n{_USAGE}")
    return owners[0]


if __name__ == "__main__":
    raise SystemExit(main())
