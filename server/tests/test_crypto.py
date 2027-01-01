"""Verschlüsselung ruhender Daten (ADR-0031, E7): Wer nur das Datenvolumen hat, liest keine Inhalte."""

import base64
import json
import logging
import os
import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager
from dataclasses import replace
from datetime import UTC, datetime
from pathlib import Path
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from test_admin_feedback import PASSWORD, post
from test_api_feedback import feedback_json, make_png, post_feedback

from frontstage_service import db as database
from frontstage_service import sealing
from frontstage_service.attachments import AttachmentStore
from frontstage_service.crypto import ContentCipher, DecryptionError
from frontstage_service.db import DATABASE_NAME
from frontstage_service.images import clean_image
from frontstage_service.main import create_app
from frontstage_service.repository import UNREADABLE, FeedbackRepository
from frontstage_service.retention import purge_expired
from frontstage_service.settings import Settings, SettingsError

KEY = bytes(range(32))
OTHER_KEY = bytes(range(1, 33))

TEXT = "Beispieltext Zitronenfalter"
TOPIC = "quittenmarmelade"
NOTE = "Beispielnotiz Haselmaus"
SYSTEM = "Beispielsystem Wacholder"
MARKERS = (TEXT, TOPIC, NOTE, SYSTEM)

DEVICE_INFO = {
    "appVersion": "0.1.0",
    "build": "1",
    "systemName": SYSTEM,
    "systemVersion": "19.0",
    "modelIdentifier": "iPad14,3",
    "dataLocation": "iCloud",
    "baseTone": "warm",
    "accent": None,
    "appearanceMode": "system",
    "isUnlocked": False,
    "languageCode": "de",
}


@pytest.fixture
def keyed(settings: Settings) -> Settings:
    return replace(settings, data_key=KEY)


@contextmanager
def running(settings: Settings) -> Iterator[TestClient]:
    with TestClient(create_app(settings), base_url="https://testserver", follow_redirects=False) as c:
        yield c


def login(client: TestClient) -> None:
    page = client.get("/admin/login")
    if page.status_code != 200:  # schon angemeldet
        return
    token = page.text.split('name="csrf_token" value="')[1].split('"')[0]
    assert client.post("/admin/login", data={"password": PASSWORD, "csrf_token": token}).status_code == 303


def send(client: TestClient, images: int = 2, **overrides) -> str:
    body = feedback_json(text=TEXT, topic=TOPIC, deviceInfo=DEVICE_INFO)
    body.update(overrides)
    r = post_feedback(client, body, images=[make_png((8 + n, 8)) for n in range(images)])
    assert r.status_code == 201
    return r.json()["id"]


def files(data_dir: Path) -> dict[str, bytes]:
    return {p.relative_to(data_dir).as_posix(): p.read_bytes() for p in data_dir.rglob("*") if p.is_file()}


def assert_no_plaintext(data_dir: Path) -> None:
    for name, data in files(data_dir).items():
        for marker in MARKERS:
            assert marker.encode() not in data, f"{marker!r} steht lesbar in {name}"
        assert b"\x89PNG" not in data, f"lesbares Bild in {name}"


def rows(data_dir: Path) -> list[tuple]:
    connection = sqlite3.connect(data_dir / DATABASE_NAME)
    try:
        return connection.execute("SELECT * FROM feedback ORDER BY id").fetchall()
    finally:
        connection.close()


def assert_readable(client: TestClient, feedback_id: str, note: str = "") -> None:
    login(client)
    detail = client.get(f"/admin/feedback/{feedback_id}").text
    assert TEXT in detail and TOPIC in detail and SYSTEM in detail and note in detail
    assert TEXT in client.get("/admin/feedback").text
    exported = json.loads(client.get("/admin/export.json").content)[0]
    assert (exported["text"], exported["topic"], exported["note"]) == (TEXT, TOPIC, note)
    assert exported["device_info"]["systemName"] == SYSTEM
    assert TEXT in client.get("/admin/export.csv").content.decode("utf-8-sig")
    image = client.get(f"/admin/attachments/{feedback_id}/0")
    assert image.status_code == 200
    assert image.content == clean_image(make_png((8, 8)))[0]
    assert image.headers["content-type"] == "image/png"
    assert image.headers["content-length"] == str(len(image.content))
    assert image.headers["cache-control"] == "private, no-store"


# --- Verfahren ---


def test_cipher_round_trip_with_frame_and_fresh_nonce():
    cipher = ContentCipher(KEY)
    blob = cipher.encrypt(b"abc", "feedback:1:text")
    assert blob[:4] == b"FSV1" and len(blob) == 4 + 12 + 3 + 16
    assert cipher.encrypt(b"abc", "feedback:1:text") != blob
    assert cipher.decrypt(blob, "feedback:1:text") == b"abc"
    sealed = cipher.encrypt_text("Grüße", "feedback:1:note")
    assert sealed.startswith("fsv1:") and base64.b64decode(sealed[5:])[:4] == b"FSV1"
    assert cipher.decrypt_text(sealed, "feedback:1:note") == "Grüße"


def test_cipher_rejects_wrong_key_context_and_changed_byte():
    cipher = ContentCipher(KEY)
    blob = cipher.encrypt(b"abc", "attachment:1:0")
    changed = blob[:-1] + bytes([blob[-1] ^ 1])
    for other, data, context in (
        (ContentCipher(OTHER_KEY), blob, "attachment:1:0"),
        (cipher, blob, "attachment:2:0"),
        (cipher, blob, "attachment:1:1"),
        (cipher, changed, "attachment:1:0"),
        (cipher, b"\x89PNG", "attachment:1:0"),
        (cipher, b"FSV1", "attachment:1:0"),
    ):
        with pytest.raises(DecryptionError):
            other.decrypt(data, context)
    for value in ("Klartext", "fsv1:kein base64!", "fsv1:"):
        with pytest.raises(DecryptionError):
            cipher.decrypt_text(value, "attachment:1:0")


@pytest.mark.parametrize("length", [0, 16, 24, 31, 33])
def test_cipher_needs_32_bytes(length):
    with pytest.raises(ValueError):
        ContentCipher(b"k" * length)


# --- Einstellung ---

BASE = {"APP_KEY": "k" * 32, "SESSION_SECRET": "s" * 32, "ADMIN_PASSWORD_HASH": "$argon2id$dummy"}


def test_data_key_from_env_and_never_in_repr():
    encoded = base64.b64encode(KEY).decode()
    settings = Settings.from_env({**BASE, "DATA_KEY": f" {encoded}\n"})
    assert settings.data_key == KEY
    assert "data_key" not in repr(settings) and encoded not in repr(settings)
    assert Settings.from_env(BASE).data_key is None
    assert Settings.from_env({**BASE, "DATA_KEY": "  "}).data_key is None


@pytest.mark.parametrize(
    "value",
    ["zu kurz", base64.b64encode(b"k" * 16).decode(), base64.b64encode(b"k" * 33).decode(), "ä" * 44],
)
def test_invalid_data_key_is_a_settings_error_without_the_value(value):
    with pytest.raises(SettingsError, match="DATA_KEY") as error:
        Settings.from_env({**BASE, "DATA_KEY": value})
    assert value not in str(error.value)
    assert error.value.__cause__ is None and error.value.__suppress_context__


# --- Neuer Bestand ---


def test_stored_content_is_unreadable_but_served_unchanged(keyed):
    with running(keyed) as client:
        feedback_id = send(client)
        assert_no_plaintext(keyed.data_dir)
        assert_readable(client, feedback_id)
        assert post(client, f"/admin/feedback/{feedback_id}/edit", status="new", note=NOTE).status_code == 303
        assert_no_plaintext(keyed.data_dir)
        assert_readable(client, feedback_id, note=NOTE)
    assert_no_plaintext(keyed.data_dir)
    stored = files(keyed.data_dir)
    assert stored[f"attachments/{feedback_id}/0.png"].startswith(b"FSV1")
    assert stored[f"attachments/{feedback_id}/1.png"].startswith(b"FSV1")


def test_filter_columns_stay_readable(keyed):
    with running(keyed) as client:
        feedback_id = send(client, images=1)
    connection = sqlite3.connect(keyed.data_dir / DATABASE_NAME)
    row = connection.execute(
        "SELECT id, kind, status, app_version, attachment_count, sealed, text, topic, note, device_info"
        " FROM feedback"
    ).fetchone()
    connection.close()
    assert row[:6] == (feedback_id, "idea", "new", "1.0", 1, 1)
    assert all(value.startswith("fsv1:") for value in row[6:])


def test_staging_files_are_encrypted(tmp_path):
    store = AttachmentStore(tmp_path, ContentCipher(KEY))
    feedback_id = uuid4()
    target = store.save(feedback_id, 0, b"\x89PNG-Beispiel", "png")
    assert ".staging" in target.parts and target.read_bytes().startswith(b"FSV1")
    store.publish(feedback_id)
    assert store.read(feedback_id, 0) == (b"\x89PNG-Beispiel", ".png")
    assert store.read(feedback_id, 1) is None


def test_swapped_values_and_files_are_rejected(keyed):
    with running(keyed) as client:
        first = send(client, images=2)
        second = send(client, images=1)
        app = client.app
        connection = app.state.connection
        connection.execute(
            "UPDATE feedback SET text = (SELECT text FROM feedback WHERE id = ?) WHERE id = ?",
            (first, second),
        )
        assert app.state.repository.get(UUID(second)).text == UNREADABLE
        connection.execute("UPDATE feedback SET text = note, note = text WHERE id = ?", (first,))
        record = app.state.repository.get(UUID(first))
        assert (record.text, record.note) == (UNREADABLE, UNREADABLE)
        folder = keyed.data_dir / "attachments"
        (folder / second / "0.png").write_bytes((folder / first / "0.png").read_bytes())
        with pytest.raises(DecryptionError):
            app.state.attachment_store.read(UUID(second), 0)
        (folder / first / "1.png").write_bytes((folder / first / "0.png").read_bytes())
        with pytest.raises(DecryptionError):
            app.state.attachment_store.read(UUID(first), 1)


# --- Ohne Schlüssel ---


def test_without_key_everything_works_as_before_with_a_warning(settings, caplog):
    with caplog.at_level(logging.WARNING), running(settings) as client:
        feedback_id = send(client)
        assert_readable(client, feedback_id)
    assert [r for r in caplog.records if "DATA_KEY" in r.getMessage()]
    stored = files(settings.data_dir)
    assert stored[f"attachments/{feedback_id}/0.png"].startswith(b"\x89PNG")
    # Gegenprobe zur Rohsuche: Ohne Schlüssel findet sie den Text
    assert any(TEXT.encode() in data for data in stored.values())


def test_user_text_that_looks_sealed_is_ordinary_text(settings, keyed):
    looks_sealed = "fsv1:" + base64.b64encode(b"FSV1" + b"x" * 40).decode()
    with running(settings) as client:
        first = send(client, text=looks_sealed, images=0)
    # Ohne Schlüssel kein Startabbruch, obwohl der Text wie verschlüsselt aussieht
    with running(settings) as client:
        assert client.app.state.repository.get(UUID(first)).text == looks_sealed
    with running(keyed) as client:
        second = send(client, text=looks_sealed, images=0)
        for feedback_id in (first, second):
            assert client.app.state.repository.get(UUID(feedback_id)).text == looks_sealed
    assert not any(looks_sealed.encode() in data for data in files(keyed.data_dir).values())


# --- Start mit falschem oder fehlendem Schlüssel ---


@pytest.mark.parametrize("data_key", [None, OTHER_KEY])
@pytest.mark.parametrize("sealed_part", ["both", "rows", "files"])
def test_start_refused_and_nothing_changed(keyed, data_key, sealed_part):
    with running(keyed) as client:
        send(client, images=0 if sealed_part == "rows" else 1)
    if sealed_part == "files":
        connection = sqlite3.connect(keyed.data_dir / DATABASE_NAME)
        connection.execute("DELETE FROM feedback")
        connection.commit()
        connection.close()
    before = (rows(keyed.data_dir), files(keyed.data_dir / "attachments"))
    with pytest.raises(SettingsError, match="DATA_KEY"):
        create_app(replace(keyed, data_key=data_key))
    assert (rows(keyed.data_dir), files(keyed.data_dir / "attachments")) == before


def test_one_damaged_value_does_not_block_the_list(keyed):
    with running(keyed) as client:
        damaged = send(client, images=0)
        intact = send(client, images=1)
        client.app.state.connection.execute(
            "UPDATE feedback SET text = 'fsv1:AAAA', device_info = 'fsv1:AAAA' WHERE id = ?", (damaged,)
        )
        login(client)
        page = client.get("/admin/feedback")
        assert page.status_code == 200
        assert UNREADABLE in page.text
        assert TEXT in page.text
        assert_readable(client, intact)


def test_one_damaged_value_does_not_count_as_wrong_key(keyed):
    with running(keyed) as client:
        send(client, images=1)
        send(client, images=1)
        client.app.state.connection.execute(
            "UPDATE feedback SET text = 'fsv1:AAAA' WHERE rowid = (SELECT MIN(rowid) FROM feedback)"
        )
    create_app(keyed)


# --- Umstellung des Bestands ---


@contextmanager
def legacy_data(data_dir: Path) -> Iterator[str]:
    """Bestand im Stand vor der Verschlüsselung (Schema 2), samt gelöschten Zeilen in Datei und WAL.

    Die Verbindung bleibt offen, damit das WAL während der Umstellung stehen bleibt.
    """
    data_dir.mkdir(parents=True)
    connection = sqlite3.connect(data_dir / DATABASE_NAME, isolation_level=None)
    connection.execute("PRAGMA journal_mode = WAL")
    connection.execute("PRAGMA secure_delete = OFF")
    for version, script in enumerate(database._MIGRATIONS[:2], start=1):
        connection.executescript(f"BEGIN;\n{script}\nPRAGMA user_version = {version};\nCOMMIT;")
    feedback_id = str(uuid4())
    ids = [feedback_id, *(str(uuid4()) for _ in range(40))]
    for index, row_id in enumerate(ids):
        connection.execute(
            "INSERT INTO feedback (id, client_draft_id, reference, received_at, kind, text, topic,"
            " app_version, device_info, status, note, attachment_count, updated_at)"
            " VALUES (?, ?, ?, '2099-01-01T00:00:00.000000Z', 'idea', ?, ?, '1.0', ?, 'new', ?, ?,"
            " '2099-01-01T00:00:00.000000Z')",
            (
                row_id,
                str(uuid4()),
                f"REF{index:05}",
                TEXT if index == 0 else f"{TEXT} {index} " + "x" * 500,
                TOPIC,
                json.dumps(DEVICE_INFO),
                NOTE,
                2 if index == 0 else 0,
            ),
        )
    connection.execute("DELETE FROM feedback WHERE id != ?", (feedback_id,))
    folder = data_dir / "attachments" / feedback_id
    folder.mkdir(parents=True)
    for position in (0, 1):
        (folder / f"{position}.png").write_bytes(clean_image(make_png((8 + position, 8)))[0])
    staging = data_dir / "attachments" / ".staging" / str(uuid4())
    staging.mkdir(parents=True)
    (staging / "0.png").write_bytes(make_png())
    try:
        yield feedback_id
    finally:
        connection.close()


def test_migration_encrypts_old_data_and_leaves_no_remnants(keyed):
    with legacy_data(keyed.data_dir) as feedback_id:
        assert TEXT.encode() in (keyed.data_dir / (DATABASE_NAME + "-wal")).read_bytes()
        with running(keyed) as client:
            assert_no_plaintext(keyed.data_dir)
            assert_readable(client, feedback_id, note=NOTE)
    assert_no_plaintext(keyed.data_dir)


def test_remnants_of_deleted_rows_vanish_even_without_rows_to_convert(keyed):
    with legacy_data(keyed.data_dir) as feedback_id:
        connection = sqlite3.connect(keyed.data_dir / DATABASE_NAME, isolation_level=None)
        connection.execute("PRAGMA secure_delete = OFF")
        connection.execute("DELETE FROM feedback WHERE id = ?", (feedback_id,))
        connection.close()
        create_app(keyed)
        for name, data in files(keyed.data_dir).items():
            assert TEXT.encode() not in data, name


def test_second_start_changes_nothing(keyed):
    with legacy_data(keyed.data_dir):
        pass
    with running(keyed):
        pass
    before = files(keyed.data_dir)
    mtimes = {p: p.stat().st_mtime_ns for p in keyed.data_dir.rglob("*") if p.is_file()}
    with running(keyed):
        pass
    after = files(keyed.data_dir)
    assert {n: d for n, d in after.items() if not n.endswith("-shm")} == {
        n: d for n, d in before.items() if not n.endswith("-shm")
    }
    assert all(p.stat().st_mtime_ns == t for p, t in mtimes.items() if p.exists() and p.suffix == ".png")


def test_abort_while_converting_attachments_is_repeatable(keyed, monkeypatch):
    with legacy_data(keyed.data_dir) as feedback_id:
        real_replace = os.replace
        calls = []

        def failing(source, target):
            calls.append(target)
            if len(calls) == 2:
                raise OSError("Abbruch")
            real_replace(source, target)

        monkeypatch.setattr(os, "replace", failing)
        with pytest.raises(OSError, match="Abbruch"):
            create_app(keyed)
        monkeypatch.setattr(os, "replace", real_replace)
        stored = files(keyed.data_dir / "attachments")
        assert sum(d.startswith(b"FSV1") for n, d in stored.items() if not n.endswith(".tmp")) == 1
        # Gemischter Bestand: ohne Schlüssel kein Start mehr
        with pytest.raises(SettingsError):
            create_app(replace(keyed, data_key=None))
        with running(keyed) as client:
            assert not list(keyed.data_dir.rglob("*.tmp"))
            assert_no_plaintext(keyed.data_dir)
            assert_readable(client, feedback_id, note=NOTE)


def test_abort_before_vacuum_is_caught_up_at_the_next_start(keyed, monkeypatch):
    with legacy_data(keyed.data_dir):
        real_scrub = sealing._scrub

        def failing(connection):
            raise OSError("Abbruch")

        monkeypatch.setattr(sealing, "_scrub", failing)
        with pytest.raises(OSError, match="Abbruch"):
            create_app(keyed)
        monkeypatch.setattr(sealing, "_scrub", real_scrub)
        create_app(keyed)
        assert_no_plaintext(keyed.data_dir)


def test_data_written_without_key_is_sealed_at_the_next_start(settings, keyed):
    with running(keyed):
        pass
    with running(settings) as client:
        feedback_id = send(client)
    with running(keyed) as client:
        assert_no_plaintext(keyed.data_dir)
        assert_readable(client, feedback_id)


def test_key_and_content_never_reach_the_log(settings, keyed, caplog):
    with caplog.at_level(logging.DEBUG):
        with running(settings) as client:
            send(client)
        with running(keyed) as client:
            send(client)
        with pytest.raises(SettingsError) as error:
            create_app(replace(keyed, data_key=OTHER_KEY))
    logged = caplog.text + str(error.value)
    for secret in (*MARKERS, base64.b64encode(KEY).decode(), base64.b64encode(OTHER_KEY).decode()):
        assert secret not in logged


def test_every_connection_deletes_securely(tmp_path):
    database.connect(tmp_path).close()
    connection = database.open_connection(tmp_path)
    assert connection.execute("PRAGMA secure_delete").fetchone()[0] == 1
    connection.close()


def test_purge_needs_no_key(keyed, settings):
    with running(keyed) as client:
        send(client, images=1)
    connection = database.connect(settings.data_dir)
    try:
        repository = FeedbackRepository(connection, lambda: datetime.now(UTC))
        store = AttachmentStore(settings.data_dir / "attachments")
        assert purge_expired(repository, store, now=datetime.now(UTC), retention_days=365) == 0
        assert len(store.published_ids()) == 1
    finally:
        connection.close()
