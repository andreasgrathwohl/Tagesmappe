"""Aufräumen auf Zuruf: ``python -m frontstage_service.purge``."""

import os
from datetime import UTC, datetime

from .attachments import AttachmentStore
from .crypto import ContentCipher
from .db import connect, truncate_wal
from .repository import FeedbackRepository
from .retention import purge_expired
from .school_requests.repository import SchoolRequestRepository
from .schools.models import berlin_today
from .settings import Settings
from .usage_repository import UsageRepository


def main() -> None:
    settings = Settings.from_env(os.environ)
    connection = connect(settings.data_dir)
    try:
        repository = FeedbackRepository(connection, lambda: datetime.now(UTC))
        store = AttachmentStore(settings.data_dir / "attachments")
        count = purge_expired(
            repository, store, now=datetime.now(UTC), retention_days=settings.retention_days
        )
        UsageRepository(connection, lambda: datetime.now(UTC)).purge(datetime.now(UTC))
        if settings.data_key is not None:  # ohne Schlüssel gibt es keine Anfragen
            cipher = ContentCipher(settings.data_key)
            requests = SchoolRequestRepository(connection, lambda: datetime.now(UTC), cipher)
            requests.delete_expired(berlin_today(datetime.now(UTC)))
        # Läuft der Dienst, leert das Schließen das WAL nicht; ist es belegt, holt es sein Aufräumlauf nach
        truncate_wal(connection)
    finally:
        connection.close()
    print(f"{count} Rückmeldungen gelöscht")  # noqa: T201


if __name__ == "__main__":
    main()
