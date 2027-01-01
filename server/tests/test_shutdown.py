"""Beenden, während das Aufräumen noch läuft: Die geteilte Verbindung darf ihm nicht unter den Füßen zugehen.

Die Läufe hängen an einem ``Event`` und fassen SQLite dabei nicht an. Schlösse der Dienst die Verbindung zu
früh, schlüge also der Test fehl, ohne dass der Prozess abstürzen könnte.
"""

import asyncio
import sqlite3
import threading
import time
from collections.abc import Iterator
from dataclasses import replace

import pytest

from frontstage_service import main
from frontstage_service.main import create_app

KEY = bytes(range(32))
# Lang genug, dass ein Beenden ohne Warten in dieser Zeit sicher fertig wäre
MOMENT = 0.3


class Purge:
    """``purge_expired``, das ab dem Lauf ``hang_at`` bis ``release`` hängt."""

    def __init__(self) -> None:
        self.hang_at = 1
        self.calls = 0
        self.started = threading.Event()
        self.release = threading.Event()
        self.threads: list[threading.Thread] = []

    def __call__(self, *args: object, **options: object) -> int:
        self.calls += 1
        self.threads.append(threading.current_thread())
        if self.calls >= self.hang_at:
            self.started.set()
            self.release.wait(30)
        return 0


@pytest.fixture
def purge(monkeypatch) -> Iterator[Purge]:
    purge = Purge()
    monkeypatch.setattr(main, "purge_expired", purge)
    yield purge
    purge.release.set()


@pytest.fixture
def backups(monkeypatch, tmp_path) -> list[int]:
    """Zählt die Sicherungen, ohne welche zu schreiben."""
    calls: list[int] = []

    def record(*args: object):
        calls.append(1)
        return tmp_path / "sicherung"

    monkeypatch.setattr(main, "write_backup", record)
    return calls


@pytest.fixture
def app(settings, clock, tmp_path, purge, backups):
    app = create_app(replace(settings, data_key=KEY, backup_dir=tmp_path), clock=clock)
    yield app
    purge.release.set()
    for thread in purge.threads:
        thread.join(10)
    app.state.connection.close()


def is_open(app) -> bool:
    try:
        app.state.connection.execute("SELECT 1")
    except sqlite3.ProgrammingError:
        return False
    return True


async def until(event: threading.Event) -> None:
    deadline = time.monotonic() + 10
    while not event.is_set():
        assert time.monotonic() < deadline, "Zeit abgelaufen"
        await asyncio.sleep(0.01)


def run(scenario, purge: Purge) -> None:
    async def guarded() -> None:
        try:
            await scenario()
        finally:
            # Sonst wartete ``asyncio.run`` bei einem Fehlschlag auf den hängenden Lauf
            purge.release.set()

    asyncio.run(guarded())


def test_shutdown_waits_for_the_running_purge(app, purge, backups, monkeypatch):
    monkeypatch.setattr(main, "PURGE_INTERVAL_SECONDS", 0.01)
    purge.hang_at = 2

    async def scenario() -> None:
        service = app.router.lifespan_context(app)
        await service.__aenter__()
        await until(purge.started)
        leaving = asyncio.create_task(service.__aexit__(None, None, None))
        await asyncio.sleep(MOMENT)
        assert is_open(app) and not leaving.done()
        purge.release.set()
        await leaving
        assert not is_open(app)

    run(scenario, purge)
    # Nach dem Lauf folgt weder der nächste noch seine Sicherung
    assert (purge.calls, len(backups)) == (2, 1)


def test_connection_stays_open_when_the_purge_does_not_end(app, purge, monkeypatch, caplog):
    monkeypatch.setattr(main, "PURGE_INTERVAL_SECONDS", 0.01)
    monkeypatch.setattr(main, "SHUTDOWN_SECONDS", MOMENT)
    purge.hang_at = 2

    async def scenario() -> None:
        service = app.router.lifespan_context(app)
        await service.__aenter__()
        await until(purge.started)
        await asyncio.wait_for(service.__aexit__(None, None, None), 10)
        assert is_open(app) and not purge.release.is_set()

    run(scenario, purge)
    assert "Aufräumen läuft noch" in caplog.text
    # Ein solcher Thread hält das Ende des Prozesses nicht auf
    assert all(thread.daemon for thread in purge.threads)


def test_aborted_start_waits_for_the_first_purge(app, purge, backups):
    async def scenario() -> None:
        starting = asyncio.create_task(app.router.lifespan_context(app).__aenter__())
        await until(purge.started)
        starting.cancel()
        await asyncio.sleep(MOMENT)
        assert is_open(app) and not starting.done()
        purge.release.set()
        with pytest.raises(asyncio.CancelledError):
            await starting
        assert not is_open(app)

    run(scenario, purge)
    assert (purge.calls, backups) == (1, [])


def test_nothing_starts_after_the_shutdown(app, purge, backups):
    purge.release.set()

    async def scenario() -> None:
        async with app.router.lifespan_context(app):
            pass

    run(scenario, purge)
    before = purge.calls, len(backups)
    app.state.run_purge()
    app.state.backup_runner.run()
    app.state.backup_runner.request()
    assert not app.state.backup_runner.running
    assert (purge.calls, len(backups)) == before
