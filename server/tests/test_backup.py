"""Tägliche verschlüsselte Sicherung und Rücksicherung (ADR-0034, E7)."""

import asyncio
import base64
import hashlib
import logging
import os
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
from collections.abc import Callable, Iterator
from contextlib import closing
from dataclasses import replace
from datetime import UTC, datetime, timedelta, timezone
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from test_invoice_repository import KEY, OTHER_KEY, issued

from frontstage_service import backup, main, restore_backup
from frontstage_service.backup import BackupError, backup_is_fresh, last_backup, write_backup
from frontstage_service.crypto import BACKUP_CONTEXT, ContentCipher
from frontstage_service.db import DATABASE_NAME, connect, open_connection
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.main import create_app
from frontstage_service.school_requests.repository import SchoolRequestRepository
from frontstage_service.schools.models import SchoolContent
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import Settings

NOW = datetime(2027, 1, 15, 9, 0, 0, tzinfo=UTC)
NAME = "frontstage-20270115-090000.fsb"


@pytest.fixture
def clock(clock):
    clock.now = NOW
    return clock


@pytest.fixture
def cipher() -> ContentCipher:
    return ContentCipher(KEY)


@pytest.fixture
def connection(settings) -> Iterator[sqlite3.Connection]:
    connection = connect(settings.data_dir)
    yield connection
    connection.close()


@pytest.fixture
def invoice(connection, clock, cipher):
    school = SchoolRepository(connection, clock, cipher).create_school(SchoolContent(name="Musterschule"))
    return issued(InvoiceRepository(connection, clock, cipher), school)


@pytest.fixture
def folder(tmp_path) -> Path:
    path = tmp_path / "backup"
    path.mkdir()
    return path


@pytest.fixture
def work(tmp_path, monkeypatch) -> Path:
    """Eigenes Temp-Verzeichnis: Hier darf nach keinem Lauf etwas liegen bleiben."""
    path = tmp_path / "work"
    path.mkdir()
    monkeypatch.setattr(tempfile, "tempdir", str(path))
    return path


def names(folder: Path) -> list[str]:
    return sorted(path.name for path in folder.iterdir())


def named(when: datetime) -> str:
    return f"frontstage-{when:%Y%m%d-%H%M%S}.fsb"


def wait_until(condition: Callable[[], object]) -> None:
    deadline = time.monotonic() + 10
    while not condition():
        assert time.monotonic() < deadline, "Zeit abgelaufen"
        time.sleep(0.01)


def restore(monkeypatch, source: Path, target: Path, key: bytes | None = KEY, *options: str) -> int:
    if key is None:
        monkeypatch.delenv("DATA_KEY", raising=False)
    else:
        monkeypatch.setenv("DATA_KEY", base64.b64encode(key).decode())
    return restore_backup.main([str(source), str(target), *options])


# --- Sichern ---


def test_backup_and_restore_keep_the_invoice(
    connection, cipher, clock, invoice, folder, tmp_path, monkeypatch, capsys
):
    # Steht noch im WAL; eine offene Transaktion daneben gehört nicht in die Sicherung
    data_dir = Path(connection.execute("PRAGMA database_list").fetchone()["file"]).parent
    assert (data_dir / f"{DATABASE_NAME}-wal").stat().st_size > 0
    with closing(open_connection(data_dir)) as writer, closing(open_connection(data_dir)) as source:
        writer.execute("BEGIN IMMEDIATE")
        writer.execute("DELETE FROM audit_log WHERE 0")
        writer.execute("INSERT INTO external_revenue (year, cents) VALUES (2027, 1)")
        path = write_backup(source, cipher, folder, NOW)
        writer.execute("ROLLBACK")
    assert path == folder / NAME
    assert names(folder) == [NAME]

    target = tmp_path / "restored"
    assert restore(monkeypatch, path, target) == 0
    assert names(target) == [DATABASE_NAME]
    assert "Bilder" in capsys.readouterr().out
    with closing(open_connection(target)) as restored:
        repo = InvoiceRepository(restored, clock, cipher)
        assert repo.get_invoice(invoice.id) == invoice
        pdf, xml = (repo.invoice_file(invoice.id, kind) for kind in ("pdf", "xml"))
        row = restored.execute("SELECT pdf_sha256, xml_sha256 FROM invoices").fetchone()
        assert (hashlib.sha256(pdf).hexdigest(), hashlib.sha256(xml).hexdigest()) == tuple(row)
        assert restored.execute("SELECT COUNT(*) FROM external_revenue").fetchone()[0] == 0


def test_backup_file_is_encrypted_and_alone(connection, cipher, invoice, folder, work):
    blob = write_backup(connection, cipher, folder, NOW).read_bytes()
    for plain in (b"SQLite format 3", b"Musterschule", b"Haselmaus", b"RE-2027-0001"):
        assert plain not in blob
    assert cipher.decrypt(blob, BACKUP_CONTEXT).startswith(b"SQLite format 3")
    assert names(folder) == [NAME]
    assert names(work) == []


def test_the_name_is_utc(connection, cipher, folder):
    berlin = datetime(2027, 1, 1, 0, 30, tzinfo=timezone(timedelta(hours=1)))
    assert write_backup(connection, cipher, folder, berlin).name == "frontstage-20261231-233000.fsb"


def test_missing_folder_is_not_created(connection, cipher, tmp_path, work):
    with pytest.raises(BackupError, match="BACKUP_DIR"):
        write_backup(connection, cipher, tmp_path / "fehlt", NOW)
    assert not (tmp_path / "fehlt").exists()
    assert names(work) == []


@pytest.mark.parametrize("step", ["check_database", "_write_synced"])
def test_failed_backup_leaves_nothing_and_prunes_nothing(connection, cipher, folder, work, monkeypatch, step):
    old = [named(NOW - timedelta(days=day)) for day in range(1, 41)]
    for name in old:
        (folder / name).write_bytes(b"alt")

    def fail(*args: object) -> None:
        if step == "_write_synced":
            args[0].write_bytes(b"halb")
        raise OSError(28, "No space left on device")

    monkeypatch.setattr(backup, step, fail)
    with pytest.raises(OSError):
        write_backup(connection, cipher, folder, NOW)
    assert names(folder) == sorted(old)
    assert names(work) == []


def test_damaged_copy_is_not_published(connection, cipher, folder, work, monkeypatch):
    monkeypatch.setattr(backup, "_snapshot", lambda _: b"SQLite format 3\x00" + b"x" * 4096)
    with pytest.raises(BackupError):
        write_backup(connection, cipher, folder, NOW)
    assert names(folder) == []
    assert names(work) == []


def test_only_own_files_are_tidied(connection, cipher, folder):
    foreign = [
        "frontstage-20200101-000000.fsb.bak",
        "frontstage-notiz.fsb",
        "frontstage-20200101-000000.fsb.part.txt",
        "anderes.part",
        "urlaub.jpg",
    ]
    for name in foreign:
        (folder / name).write_bytes(b"fremd")
    (folder / "frontstage-20200101-000000.fsb").mkdir()
    (folder / "frontstage-20261231-000000.fsb.part").write_bytes(b"Rest eines Abbruchs")
    old = [named(NOW - timedelta(days=day)) for day in range(1, 41)]
    for name in old:
        (folder / name).write_bytes(b"alt")

    write_backup(connection, cipher, folder, NOW)

    kept = [NAME, *old[:29]]
    assert names(folder) == sorted([*kept, *foreign, "frontstage-20200101-000000.fsb"])


def test_files_from_the_future_neither_count_nor_push_out(connection, cipher, folder):
    future = [named(NOW + timedelta(days=day)) for day in range(1, 41)]
    for name in future:
        (folder / name).write_bytes(b"falsche Uhr")
    write_backup(connection, cipher, folder, NOW)
    assert names(folder) == sorted([NAME, *future])
    assert last_backup(folder, NOW) == NOW


def fill(folder: Path, whens: list[datetime]) -> list[str]:
    files = [named(when) for when in whens]
    for name in files:
        (folder / name).write_bytes(b"alt")
    return files


def test_newest_two_days_keep_every_file_older_days_one(connection, cipher, folder):
    today = fill(folder, [NOW - timedelta(minutes=i) for i in range(1, 4)])
    yesterday = fill(folder, [NOW - timedelta(days=1, minutes=i) for i in range(3)])
    older: list[str] = []
    newest_per_day: list[str] = []
    # Lücken zählen nicht: 40 Tage mit Sicherung, jeder zweite Kalendertag
    for i in range(40):
        day = NOW - timedelta(days=3 + 2 * i)
        files = fill(folder, [day, day - timedelta(hours=1)])
        newest_per_day.append(files[0])
        older.append(files[1])
    write_backup(connection, cipher, folder, NOW)
    assert names(folder) == sorted([NAME, *today, *yesterday, *newest_per_day[:28]])


def test_a_busy_day_keeps_thirty_and_does_not_push_out_older_days(connection, cipher, folder):
    today = fill(folder, [NOW - timedelta(minutes=i) for i in range(1, 50)])
    yesterday = fill(folder, [NOW - timedelta(days=1, minutes=i) for i in range(3)])
    before = fill(folder, [NOW - timedelta(days=2), NOW - timedelta(days=2, minutes=1)])
    write_backup(connection, cipher, folder, NOW)
    assert names(folder) == sorted([NAME, *today[:29], yesterday[0], before[0]])


# --- Alter der Sicherung ---


def test_last_backup_reads_finished_names_only(folder, tmp_path):
    assert last_backup(tmp_path / "fehlt", NOW) is None
    assert last_backup(folder, NOW) is None
    assert not backup_is_fresh(None, NOW)
    for name in (
        "frontstage-20271399-000000.fsb",
        "frontstage-20270115-085900.fsb.part",
        "frontstage-2027015-085900.fsb",
        named(NOW + timedelta(minutes=6)),
    ):
        (folder / name).write_bytes(b"x")
    assert last_backup(folder, NOW) is None
    (folder / named(NOW - timedelta(days=3))).write_bytes(b"x")
    (folder / named(NOW - timedelta(days=2))).write_bytes(b"x")
    assert last_backup(folder, NOW) == NOW - timedelta(days=2)
    assert backup_is_fresh(last_backup(folder, NOW), NOW)
    assert not backup_is_fresh(last_backup(folder, NOW), NOW + timedelta(seconds=1))
    (folder / named(NOW + timedelta(minutes=5))).write_bytes(b"x")
    assert last_backup(folder, NOW) == NOW + timedelta(minutes=5)


def test_last_backup_without_time_uses_the_clock(folder):
    (folder / "frontstage-20200101-000000.fsb").write_bytes(b"x")
    (folder / "frontstage-29990101-000000.fsb").write_bytes(b"x")
    assert last_backup(folder) == datetime(2020, 1, 1, tzinfo=UTC)


# --- Im Dienst ---


def with_backup(settings: Settings, folder: Path | None, key: bytes | None = KEY) -> Settings:
    return replace(settings, backup_dir=folder, data_key=key)


def start(settings: Settings, clock) -> TestClient:
    return TestClient(create_app(settings, clock=clock), base_url="https://testserver")


def test_backup_dir_comes_from_the_environment(tmp_path):
    env = {"APP_KEY": "a" * 32, "SESSION_SECRET": "s" * 32, "ADMIN_PASSWORD_HASH": "h"}
    assert Settings.from_env(env).backup_dir is None
    assert Settings.from_env(env | {"BACKUP_DIR": "  "}).backup_dir is None
    assert Settings.from_env(env | {"BACKUP_DIR": str(tmp_path)}).backup_dir == tmp_path


def test_service_backs_up_at_start_and_daily(settings, clock, folder, monkeypatch):
    monkeypatch.setattr(main, "PURGE_INTERVAL_SECONDS", 0.01)
    with start(with_backup(settings, folder), clock):
        wait_until(lambda: names(folder) == [NAME])
        clock.now = NOW + timedelta(days=1)
        wait_until(lambda: named(NOW + timedelta(days=1)) in names(folder))


def test_backup_runs_off_the_event_loop(settings, clock, folder, monkeypatch):
    loops = []

    def record(*args: object) -> Path:
        try:
            loops.append(asyncio.get_running_loop())
        except RuntimeError:
            loops.append(None)
        return folder / NAME

    monkeypatch.setattr(main, "write_backup", record)
    with start(with_backup(settings, folder), clock):
        pass
    assert loops == [None]


@pytest.fixture
def stuck(monkeypatch, folder) -> Iterator[tuple[threading.Event, list[int]]]:
    """``write_backup`` hängt beim ersten Aufruf wie an einem nicht erreichbaren Laufwerk."""
    release = threading.Event()
    calls: list[int] = []

    def hang(*args: object) -> Path:
        calls.append(1)
        if len(calls) == 1:
            release.wait(30)
        return folder / NAME

    monkeypatch.setattr(main, "write_backup", hang)
    yield release, calls
    release.set()


def count_purges(monkeypatch) -> list[int]:
    purges: list[int] = []
    monkeypatch.setattr(main, "purge_expired", lambda *a, **k: purges.append(1) or 0)
    return purges


def test_a_stuck_backup_blocks_nothing(settings, clock, folder, monkeypatch, caplog, stuck):
    release, calls = stuck
    monkeypatch.setattr(main, "PURGE_INTERVAL_SECONDS", 0.01)
    monkeypatch.setattr(main, "SHUTDOWN_SECONDS", 0.1)
    purges = count_purges(monkeypatch)
    started = time.monotonic()
    with start(with_backup(settings, folder), clock) as client:
        assert client.get("/healthz").status_code == 200
        wait_until(lambda: len(purges) >= 4)
        assert calls == [1]
        assert "Sicherung übersprungen" in caplog.text
    # Auch das Beenden wartet nicht auf die hängende Sicherung
    assert time.monotonic() - started < 10
    assert not release.is_set()


def test_requests_during_a_run_are_followed_by_exactly_one(settings, clock, folder, stuck):
    release, calls = stuck
    with start(with_backup(settings, folder), clock) as client:
        runner = client.app.state.backup_runner
        wait_until(lambda: calls)
        for _ in range(3):
            client.app.state.backup_runner.request()
        assert calls == [1]
        release.set()
        wait_until(lambda: not runner.running)
        assert calls == [1, 1]
        client.app.state.backup_runner.request()
        wait_until(lambda: not runner.running)
        assert calls == [1, 1, 1]


def idle(client) -> datetime | None:
    """Wann zuletzt gesichert wurde, sobald kein Lauf mehr aussteht."""
    runner = client.app.state.backup_runner
    wait_until(lambda: not runner.running)
    return runner.last_success


def test_runner_remembers_the_last_backup(settings, clock, folder, monkeypatch):
    with start(with_backup(settings, folder), clock) as client:
        assert idle(client) == clock.now
        first = clock.now
        clock.now += timedelta(days=1)
        client.app.state.backup_runner.request()
        assert idle(client) == clock.now != first


def test_runner_learns_about_earlier_backups_when_the_first_run_fails(settings, clock, folder, monkeypatch):
    def fail(*args: object) -> Path:
        raise OSError(28, "No space left on device")

    monkeypatch.setattr(main, "write_backup", fail)
    earlier = clock.now.replace(microsecond=0) - timedelta(hours=5)
    (folder / named(earlier)).write_bytes(b"x")
    with start(with_backup(settings, folder), clock) as client:
        assert idle(client) == earlier


def test_a_failed_run_does_not_count(settings, clock, tmp_path):
    with start(with_backup(settings, tmp_path / "fehlt"), clock) as client:
        assert idle(client) is None
    with start(with_backup(settings, None), clock) as client:
        assert idle(client) is None


def test_reading_a_stuck_folder_blocks_nothing(settings, clock, folder, monkeypatch):
    release = threading.Event()
    monkeypatch.setattr(main, "last_backup", lambda *_: release.wait(30) and None)
    monkeypatch.setattr(main, "SHUTDOWN_SECONDS", 0.1)
    with start(with_backup(settings, folder), clock) as client:
        assert client.get("/healthz").status_code == 200
        assert client.app.state.backup_runner.last_success is None
        release.set()


def test_request_without_backup_folder_does_nothing(settings, clock, monkeypatch):
    monkeypatch.setattr(main, "write_backup", lambda *_: pytest.fail("nicht sichern"))
    with start(with_backup(settings, None), clock) as client:
        client.app.state.backup_runner.request()
        wait_until(lambda: not client.app.state.backup_runner.running)


def test_a_failing_daily_backup_ends_neither_loop_nor_purge(settings, clock, folder, monkeypatch, caplog):
    monkeypatch.setattr(main, "PURGE_INTERVAL_SECONDS", 0.01)
    purges = count_purges(monkeypatch)
    calls: list[int] = []

    def fail(*args: object) -> Path:
        calls.append(1)
        raise OSError(5, "I/O error")

    monkeypatch.setattr(main, "write_backup", fail)
    with start(with_backup(settings, folder), clock) as client:
        wait_until(lambda: len(calls) >= 3 and len(purges) >= 3)
        assert client.get("/healthz").status_code == 200
    assert "Sicherung fehlgeschlagen" in caplog.text


@pytest.mark.parametrize(("with_folder", "key"), [(False, KEY), (True, None)])
def test_without_folder_or_key_nothing_happens(settings, clock, folder, monkeypatch, with_folder, key):
    monkeypatch.setattr(main, "write_backup", lambda *_: pytest.fail("nicht sichern"))
    with start(with_backup(settings, folder if with_folder else None, key), clock) as client:
        assert client.get("/healthz").status_code == 200
    assert names(folder) == []


@pytest.mark.parametrize("kind", ["missing", "file"])
def test_wrong_folder_does_not_stop_the_start(settings, clock, tmp_path, caplog, kind):
    wrong = tmp_path / "Musterschule"
    if kind == "file":
        wrong.write_bytes(b"x")
    with start(with_backup(settings, wrong), clock) as client:
        assert client.get("/healthz").status_code == 200
    records = [r for r in caplog.records if "Sicherung fehlgeschlagen" in r.getMessage()]
    assert records and records[0].levelno == logging.ERROR
    assert "BACKUP_DIR" in records[0].getMessage()
    assert "Musterschule" not in caplog.text


@pytest.mark.parametrize(
    "error", [OSError(13, "Permission denied", "/x/Musterschule"), RuntimeError("Musterschule")]
)
def test_failure_is_logged_without_contents(settings, clock, folder, monkeypatch, caplog, error):
    def fail(*args: object) -> Path:
        raise error

    monkeypatch.setattr(main, "write_backup", fail)
    with start(with_backup(settings, folder), clock) as client:
        assert client.get("/healthz").status_code == 200
    assert "Sicherung fehlgeschlagen" in caplog.text
    assert "Musterschule" not in caplog.text
    assert not any(record.exc_info for record in caplog.records)


# --- Rücksichern ---


@pytest.fixture
def saved(connection, cipher, invoice, folder) -> Path:
    return write_backup(connection, cipher, folder, NOW)


def refused(monkeypatch, capsys, source: Path, target: Path, message: str, key=KEY) -> None:
    before = names(target) if target.is_dir() else None
    assert restore(monkeypatch, source, target, key) == 1
    assert message in capsys.readouterr().err
    assert (names(target) if target.is_dir() else None) == before


def test_wrong_key(saved, tmp_path, monkeypatch, capsys, work):
    refused(monkeypatch, capsys, saved, tmp_path / "ziel", "DATA_KEY", OTHER_KEY)
    assert not (tmp_path / "ziel").exists()
    assert names(work) == []


@pytest.mark.parametrize("key", [None, b"zu kurz"])
def test_missing_or_invalid_key(saved, tmp_path, monkeypatch, capsys, key):
    refused(monkeypatch, capsys, saved, tmp_path / "ziel", "DATA_KEY", key)


@pytest.mark.parametrize("length", [0, 3, 30, -1])
def test_truncated_file(saved, tmp_path, monkeypatch, capsys, length):
    saved.write_bytes(saved.read_bytes()[:length])
    refused(monkeypatch, capsys, saved, tmp_path / "ziel", "Sicherung")
    assert not (tmp_path / "ziel").exists()


def test_foreign_file(tmp_path, monkeypatch, capsys):
    source = tmp_path / "foto.jpg"
    source.write_bytes(b"\xff\xd8 kein Backup")
    refused(monkeypatch, capsys, source, tmp_path / "ziel", "keine Sicherung von Frontstage")


def test_missing_file(tmp_path, monkeypatch, capsys):
    refused(monkeypatch, capsys, tmp_path / "fehlt.fsb", tmp_path / "ziel", "lässt sich nicht lesen")


def test_content_that_is_no_database(cipher, tmp_path, monkeypatch, capsys, work):
    source = tmp_path / NAME
    source.write_bytes(cipher.encrypt(b"keine Datenbank", BACKUP_CONTEXT))
    refused(monkeypatch, capsys, source, tmp_path / "ziel", "beschädigt")
    assert names(work) == []


@pytest.mark.parametrize("suffix", ["", "-wal", "-shm", "-journal"])
def test_target_with_a_database_is_left_alone(saved, tmp_path, monkeypatch, capsys, suffix):
    target = tmp_path / "ziel"
    target.mkdir()
    (target / f"{DATABASE_NAME}{suffix}").write_bytes(b"vorhanden")
    refused(monkeypatch, capsys, saved, target, "liegt schon")
    assert (target / f"{DATABASE_NAME}{suffix}").read_bytes() == b"vorhanden"


def test_failed_write_leaves_the_target_empty(saved, tmp_path, monkeypatch, capsys):
    target = tmp_path / "ziel"
    target.mkdir()

    def fail(*args: object) -> None:
        raise OSError(28, "No space left on device")

    monkeypatch.setattr(os, "replace", fail)
    refused(monkeypatch, capsys, saved, target, "Zielordner")


def sequences(target: Path) -> dict[tuple[str, int], int]:
    with closing(open_connection(target)) as restored:
        rows = restored.execute("SELECT series, year, last FROM number_sequences").fetchall()
    return {(row["series"], row["year"]): row["last"] for row in rows}


def test_restore_reports_the_numbers(saved, tmp_path, monkeypatch, capsys):
    assert restore(monkeypatch, saved, tmp_path / "ziel") == 0
    assert "RE-2027-0001" in capsys.readouterr().out


@pytest.mark.parametrize("was_open", [True, False, None])
def test_restore_switches_the_request_form_off(
    connection, cipher, clock, folder, tmp_path, monkeypatch, capsys, was_open
):
    requests = SchoolRequestRepository(connection, clock, cipher)
    if was_open is not None:
        requests.set_open(was_open)
    source = write_backup(connection, cipher, folder, NOW)
    assert restore(monkeypatch, source, tmp_path / "ziel") == 0
    with closing(open_connection(tmp_path / "ziel")) as restored:
        assert SchoolRequestRepository(restored, clock, cipher).is_open() is False
        # Der Eintrag selbst bleibt: Er sagt, ob das Formular je eingeschaltet war
        rows = restored.execute("SELECT COUNT(*) FROM school_request_settings").fetchone()[0]
    assert rows == (0 if was_open is None else 1)
    out = capsys.readouterr().out
    assert "Das Anfrageformular für Schulen ist ausgeschaltet" in out
    assert "abgelehnte Anfragen" in out and "gelöschte Schulen" in out
    assert requests.is_open() is bool(was_open)  # nur die zurückgespielte Kopie


def test_restore_of_a_backup_without_requests(connection, cipher, folder, tmp_path, monkeypatch, capsys):
    """Stand vor Migration 6."""
    for table in ("school_requests", "school_request_settings"):
        connection.execute(f"DROP TABLE {table}")
    source = write_backup(connection, cipher, folder, NOW)
    assert restore(monkeypatch, source, tmp_path / "ziel") == 0
    assert "Anfrageformular" not in capsys.readouterr().out


def test_last_number_raises_but_never_lowers(connection, saved, tmp_path, monkeypatch, capsys):
    connection.execute("INSERT INTO number_sequences (series, year, last) VALUES ('AN', 2027, 7)")
    source = write_backup(connection, ContentCipher(KEY), saved.parent, NOW)
    target = tmp_path / "ziel"
    options = ["--last-number", "RE-2027-0012", "--last-number", "ST-2027-0002"]
    options += ["--last-number", "AN-2027-0003"]
    assert restore(monkeypatch, source, target, KEY, *options) == 0
    assert sequences(target) == {("RE", 2027): 12, ("ST", 2027): 2, ("AN", 2027): 7}
    out = capsys.readouterr().out
    for number in ("RE-2027-0012", "ST-2027-0002", "AN-2027-0007"):
        assert number in out
    assert names(target) == [DATABASE_NAME]


@pytest.mark.parametrize(
    "options",
    [
        ["--last-number"],
        ["--last-number", "XX-2027-0001"],
        ["--last-number", "RE-27-0001"],
        ["--last-number", "RE-2027-12"],
        ["--last-number", "re-2027-0012"],
        ["--last-number", "RE-2027-0012 "],
        ["--last-number", "RE-2027-9999999999999999999999"],
        ["--last-number", "RE-2027-0012", "--last-number", "kaputt"],
        ["--unbekannt"],
    ],
)
def test_wrong_last_number_writes_nothing(saved, tmp_path, monkeypatch, capsys, options):
    assert restore(monkeypatch, saved, tmp_path / "ziel", KEY, *options) == 1
    assert "Aufruf" in capsys.readouterr().err
    assert not (tmp_path / "ziel").exists()


def test_leftover_of_an_interrupted_restore_is_replaced(saved, tmp_path, monkeypatch):
    target = tmp_path / "ziel"
    target.mkdir()
    (target / f"{DATABASE_NAME}.restore").write_bytes(b"halb")
    assert restore(monkeypatch, saved, target) == 0
    assert names(target) == [DATABASE_NAME]


def test_full_temporary_directory_is_reported(saved, tmp_path, monkeypatch, capsys):
    def fail(*args: object, **kwargs: object) -> None:
        raise OSError(28, "No space left on device")

    monkeypatch.setattr(tempfile, "TemporaryDirectory", fail)
    refused(monkeypatch, capsys, saved, tmp_path / "ziel", "No space left")


def test_wrong_arguments(capsys):
    assert restore_backup.main([]) == 1
    assert "Aufruf" in capsys.readouterr().err


def test_command_line(saved, tmp_path):
    result = subprocess.run(  # noqa: S603
        [sys.executable, "-m", "frontstage_service.restore_backup", str(saved), str(tmp_path / "ziel")],
        env=os.environ | {"DATA_KEY": base64.b64encode(OTHER_KEY).decode(), "PYTHONIOENCODING": "utf-8"},
        capture_output=True,
        encoding="utf-8",
        check=False,
    )
    assert result.returncode == 1
    assert "DATA_KEY" in result.stderr
    assert "Traceback" not in result.stderr
