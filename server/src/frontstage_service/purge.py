"""Aufräumen auf Zuruf: ``python -m frontstage_service.purge``.

Jeder Schritt läuft, auch wenn ein früherer scheitert; dann endet das Kommando mit Fehlercode 1.
"""

import os
from datetime import UTC, datetime

from .attachments import AttachmentStore
from .crypto import ContentCipher
from .db import connect, truncate_wal
from .repository import FeedbackRepository
from .retention import purge_expired, run_all
from .school_requests.repository import SchoolRequestRepository
from .schools.models import berlin_today
from .settings import Settings
from .usage_repository import UsageRepository


def main() -> None:
    settings = Settings.from_env(os.environ)
    connection = connect(settings.data_dir)

    def clock() -> datetime:
        return datetime.now(UTC)

    def purge_feedback() -> None:
        store = AttachmentStore(settings.data_dir / "attachments")
        repository = FeedbackRepository(connection, clock)
        count = purge_expired(repository, store, now=clock(), retention_days=settings.retention_days)
        print(f"{count} Rückmeldungen gelöscht")  # noqa: T201

    def purge_requests() -> None:
        if settings.data_key is not None:  # ohne Schlüssel gibt es keine Anfragen
            cipher = ContentCipher(settings.data_key)
            SchoolRequestRepository(connection, clock, cipher).delete_expired(berlin_today(clock()))

    try:
        succeeded = run_all(
            [
                ("Rückmeldungen", purge_feedback),
                ("Nutzungsdaten", lambda: UsageRepository(connection, clock).purge(clock())),
                ("Schulanfragen", purge_requests),
                # Läuft der Dienst, leert das Schließen das WAL nicht; ist es belegt, holt es sein
                # Aufräumlauf nach
                ("WAL", lambda: truncate_wal(connection)),
            ]
        )
    finally:
        connection.close()
    if not succeeded:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
