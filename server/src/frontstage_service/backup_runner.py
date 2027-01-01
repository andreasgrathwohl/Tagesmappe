"""Sicherungen im eigenen Thread, höchstens eine zur selben Zeit.

Ein nicht erreichbares Laufwerk kann eine Sicherung beliebig lange festhalten. Darum wartet niemand auf sie,
und sie läuft in einem ``daemon``-Thread: Anders als die Threads von ``asyncio.to_thread`` hält der das
Beenden des Prozesses nicht auf.
"""

from __future__ import annotations

import logging
import threading
from collections.abc import Callable
from datetime import datetime
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from fastapi import FastAPI

logger = logging.getLogger(__name__)


class BackupRunner:
    """Eine je App. Alle Methoden dürfen aus jedem Thread kommen."""

    def __init__(self, job: Callable[[], None]) -> None:
        # ``job`` meldet seine Fehler selbst
        self._job = job
        self._lock = threading.Lock()
        self._thread: threading.Thread | None = None
        self._again = False
        self._closed = False
        self._last_success: datetime | None = None

    @property
    def running(self) -> bool:
        with self._lock:
            return self._thread is not None

    @property
    def last_success(self) -> datetime | None:
        """Zeitpunkt der letzten fertigen Sicherung, aus dem Speicher; ``None``, solange keine bekannt ist."""
        with self._lock:
            return self._last_success

    def succeeded(self, when: datetime) -> None:
        """Meldet ``job``, sobald eine Sicherung fertig ist oder er eine frühere gefunden hat."""
        with self._lock:
            self._last_success = when

    def run(self) -> None:
        """Planmäßiger Lauf; entfällt, wenn noch einer läuft (oder hängt)."""
        with self._lock:
            if not self._start():
                logger.warning("Sicherung übersprungen: Die vorige läuft noch.")

    def request(self) -> None:
        """Nach einer Änderung: Läuft schon eine Sicherung, folgt danach genau eine weitere."""
        with self._lock:
            if not self._start():
                self._again = True

    def close(self, timeout: float) -> None:
        """Beim Beenden: höchstens ``timeout`` Sekunden auf die laufende Sicherung warten (blockiert)."""
        with self._lock:
            self._closed = True
            thread = self._thread
        if thread is not None:
            thread.join(timeout)
            if thread.is_alive():
                logger.warning("Sicherung läuft noch und wird abgebrochen.")

    def _start(self) -> bool:
        """``False``, wenn schon eine läuft. Nur mit gehaltener Sperre."""
        if self._thread is not None:
            return False
        if not self._closed:
            self._thread = threading.Thread(target=self._work, name="backup", daemon=True)
            self._thread.start()
        return True

    def _work(self) -> None:
        finished = False
        try:
            while not finished:
                self._job()
                with self._lock:
                    finished = self._closed or not self._again
                    self._again = False
                    # Noch unter derselben Sperre: Ein Wunsch direkt danach startet einen neuen Thread
                    if finished:
                        self._thread = None
        finally:
            if not finished:
                with self._lock:
                    self._thread = None


async def request_backup(app: FastAPI) -> None:
    """Sicherung anstoßen, ohne auf sie zu warten (nach Ausstellen und Stornieren).

    Ohne ``BACKUP_DIR`` oder ``DATA_KEY`` passiert nichts. Aus synchronem Code:
    ``app.state.backup_runner.request()``.
    """
    app.state.backup_runner.request()
