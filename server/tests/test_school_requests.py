"""Schulanfragen: Regeln, verschlüsselte Ablage, Annehmen und Löschfrist."""

import json
import logging
import sqlite3
import threading
from collections.abc import Iterator
from contextlib import closing
from dataclasses import asdict, replace
from datetime import UTC, date, datetime, timedelta
from pathlib import Path
from types import SimpleNamespace
from uuid import UUID, uuid4

import pytest

from frontstage_service import db as database
from frontstage_service import main, purge
from frontstage_service.crypto import ContentCipher, billing_context, school_context, school_request_context
from frontstage_service.db import DATABASE_NAME
from frontstage_service.deps import get_school_request_repository
from frontstage_service.main import create_app
from frontstage_service.repository import UNREADABLE
from frontstage_service.school_requests.forms import parse_request
from frontstage_service.school_requests.models import (
    MAX_MESSAGE,
    MAX_OPEN_REQUESTS,
    RETENTION_MONTHS,
    RequestContent,
    accepted_school_id,
    retention_ends_on,
)
from frontstage_service.school_requests.repository import SchoolRequestRepository
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import SettingsError

KEY = bytes(range(32))
OTHER_KEY = bytes(range(1, 33))
TODAY = date(2026, 11, 16)  # Tag der Testuhr

BILLING = BillingContent(
    name="Schulträger Musterstadt",
    address_extra="Schulamt",
    street="Musterweg 1",
    postcode="12345",
    city="Musterstadt",
    route_id="04011000-12345-03",
    accepts_electronic=True,
)
CONTENT = RequestContent(
    school_name="Musterschule Zitronenfalter",
    city="Musterstadt",
    contact_name="Max Mustermann",
    contact_email="kontakt@example.com",
    seats=40,
    billing=BILLING,
    message="Bitte ein Angebot.\nDanke!",
)
FORM = {
    "school_name": "Musterschule Zitronenfalter",
    "city": "Musterstadt",
    "contact_name": "Max Mustermann",
    "contact_email": "kontakt@example.com",
    "seats": "40",
    "billing_name": "Schulträger Musterstadt",
    "billing_address_extra": "Schulamt",
    "billing_street": "Musterweg 1",
    "billing_postcode": "12345",
    "billing_city": "Musterstadt",
    "billing_route_id": "04011000-12345-03",
    "billing_accepts_electronic": "on",
    "message": "Bitte ein Angebot.\r\nDanke!",
}
NO_BILLING = {key: value for key, value in FORM.items() if not key.startswith("billing_")}


@pytest.fixture
def data_dir(settings) -> Path:
    return settings.data_dir


@pytest.fixture
def connection(data_dir) -> Iterator[sqlite3.Connection]:
    with closing(database.connect(data_dir)) as connection:
        yield connection


@pytest.fixture
def repo(connection, clock) -> SchoolRequestRepository:
    return SchoolRequestRepository(connection, clock, ContentCipher(KEY))


@pytest.fixture
def schools(connection, clock) -> SchoolRepository:
    return SchoolRepository(connection, clock, ContentCipher(KEY))


def add(repo: SchoolRequestRepository, content: RequestContent = CONTENT) -> UUID:
    request_id = uuid4()
    assert repo.add(request_id, content)
    return request_id


def damage(connection: sqlite3.Connection, request_id: UUID) -> None:
    connection.execute("UPDATE school_requests SET content = 'kaputt' WHERE id = ?", (str(request_id),))


# --- Formular ---


def test_valid_form():
    assert parse_request(FORM) == (CONTENT, {})


@pytest.mark.parametrize(
    "extra",
    [{}, {"billing_name": "  ", "billing_street": "\u200b"}],
)
def test_empty_billing_means_to_be_clarified_later(extra):
    content, errors = parse_request(NO_BILLING | extra)
    assert errors == {} and content == replace(CONTENT, billing=None)


def test_tick_without_billing_party_is_kept():
    content, errors = parse_request(NO_BILLING | {"billing_accepts_electronic": "on"})
    assert errors == {} and content.billing == BillingContent(name="", accepts_electronic=True)


def test_partial_billing_reports_missing_fields_with_prefix():
    content, errors = parse_request(NO_BILLING | {"billing_name": "Schulträger Musterstadt"})
    assert content is None
    assert set(errors) == {"billing_street", "billing_postcode", "billing_city"}


def test_required_fields():
    content, errors = parse_request({})
    assert content is None
    assert set(errors) == {"school_name", "city", "contact_name", "contact_email", "seats"}


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("school_name", "x" * 201),
        ("school_name", "Musterschule 😀"),
        ("school_name", UNREADABLE),
        ("city", "Muster\u3164stadt"),
        ("contact_name", "Max 😀"),
        ("contact_email", "ohne-at"),
        # Dorthin ließe sich keine Rechnung schicken (mail_address.py)
        ("contact_email", "mäx@example.com"),
        ("contact_email", "<x>@example.com"),
        ("contact_email", "a" * 250 + "@example.com"),
        ("seats", "0"),
        ("seats", "1001"),
        ("seats", "vierzig"),
        ("message", "x" * (MAX_MESSAGE + 1)),
        ("billing_name", "Träger 😀"),
        ("billing_name", UNREADABLE),
        ("billing_street", "x" * 201),
        ("billing_postcode", "1234"),
        ("billing_route_id", "04011000-12345-04"),
        ("billing_route_id", "abc"),
    ],
)
def test_error_at_the_field(field, value):
    content, errors = parse_request(FORM | {field: value})
    assert content is None and set(errors) == {field}


def test_message_limit_is_named():
    assert str(MAX_MESSAGE) in parse_request(FORM | {"message": "x" * 6000})[1]["message"]
    assert parse_request(FORM | {"message": "x" * MAX_MESSAGE})[1] == {}


def test_breaks_and_invisible_characters_are_cleaned():
    content, errors = parse_request(
        FORM | {"school_name": "Muster\u200bschule\r\nNord", "message": "Gut 👍\x00\u202e\x0bDanke"}
    )
    assert errors == {}
    assert content.school_name == "Musterschule Nord"
    # Die Nachricht steht auf keinem Beleg: Emoji sind dort erlaubt
    assert content.message == "Gut 👍\nDanke"


@pytest.mark.parametrize("field", ["message", "school_name", "billing_name"])
def test_lone_surrogate_is_removed(repo, field):
    """Mit ``charset=utf-7`` kommt so etwas durch; speichern ließe es sich nicht."""
    content, errors = parse_request(FORM | {field: FORM[field] + "\ud800"})
    assert (content, errors) == (CONTENT, {})
    assert repo.add(uuid4(), content)


# --- Ablage ---


def test_round_trip_and_nothing_readable_on_disk(repo, data_dir, clock):
    request_id = add(repo)
    stored = repo.get(request_id)
    assert (stored.id, stored.content) == (request_id, CONTENT)
    assert (stored.created_at, stored.last_contact_on) == (clock.now, TODAY)
    without = replace(CONTENT, billing=None, message="")
    assert repo.get(add(repo, without)).content == without
    raw = b"".join(p.read_bytes() for p in data_dir.glob("frontstage.sqlite3*"))
    for text in (b"Zitronenfalter", b"Mustermann", b"kontakt@example.com", b"Musterweg", b"Angebot"):
        assert text not in raw


def test_contact_day_is_the_day_in_berlin(repo, clock):
    clock.now = datetime(2026, 11, 16, 23, 30, tzinfo=UTC)
    assert repo.get(add(repo)).last_contact_on == date(2026, 11, 17)


def test_list_is_oldest_first(repo, clock):
    later = add(repo)
    clock.now -= timedelta(hours=1)
    earlier = add(repo)
    assert [request.id for request in repo.list()] == [earlier, later]


def test_unknown_id(repo):
    assert repo.get(uuid4()) is None
    assert repo.accept(uuid4()) is None
    assert repo.delete(uuid4()) is False
    assert repo.touch(uuid4(), TODAY) is False


def test_switch_is_off_until_set(repo):
    assert repo.is_open() is False
    repo.set_open(True)
    repo.set_open(True)
    assert repo.is_open() is True
    repo.set_open(False)
    assert repo.is_open() is False


def test_repeated_submit_stores_one_request(repo):
    request_id = add(repo)
    assert repo.add(request_id, CONTENT) is True
    assert repo.count() == 1


def test_changed_resubmit_loses_nothing_and_is_stored_once(repo):
    """„Zurück“, korrigieren, erneut senden: Die Kennung des Formulars ist dann schon vergeben."""
    request_id = add(repo)
    changed = replace(CONTENT, seats=50)
    assert repo.add(request_id, changed) and repo.add(request_id, changed)
    assert sorted(request.content.seats for request in repo.list()) == [40, 50]
    assert repo.get(request_id).content == CONTENT


def test_repeated_submit_opens_at_most_one_record(repo, monkeypatch):
    """Sonst legt ein Absender mit Wiederholungen das Formular für alle lahm."""
    request_id, changed = add(repo), replace(CONTENT, seats=50)
    repo.add(request_id, changed)
    for _ in range(20):
        add(repo)
    opened = []
    original = ContentCipher.decrypt_text
    monkeypatch.setattr(
        ContentCipher, "decrypt_text", lambda *args: opened.append(args[2]) or original(*args)
    )
    for content, known in ((CONTENT, True), (changed, True), (replace(CONTENT, seats=60), False)):
        opened.clear()
        assert repo.is_stored(request_id, content) is known
        assert opened == [school_request_context(request_id)]
    opened.clear()
    assert repo.is_stored(uuid4(), CONTENT) is False
    assert opened == []


def test_resubmit_after_accepting_arrives_once(repo):
    request_id = add(repo)
    repo.accept(request_id)
    for _ in range(2):
        assert repo.add(request_id, CONTENT)
    assert repo.count() == 1
    # Auch diese zweite ist angenommen: Derselbe Inhalt ist damit erledigt
    assert repo.accept(repo.list()[0].id)
    assert repo.add(request_id, CONTENT) and repo.count() == 0


def test_id_of_a_changed_resubmit_says_nothing_about_the_content(repo, connection, clock):
    request_id, changed = add(repo), replace(CONTENT, seats=50)
    other = SchoolRequestRepository(connection, clock, ContentCipher(OTHER_KEY))
    assert repo._changed_id(request_id, changed) != other._changed_id(request_id, changed)  # noqa: SLF001


def test_limit(repo, connection):
    first = add(repo)
    for _ in range(MAX_OPEN_REQUESTS - 1):
        add(repo)
    assert repo.add(uuid4(), CONTENT) is False
    assert repo.add(first, CONTENT) is True  # schon gespeichert
    assert repo.add(first, replace(CONTENT, seats=1)) is False
    assert repo.count() == MAX_OPEN_REQUESTS == 200
    repo.delete(first)
    assert repo.add(uuid4(), CONTENT) is True


def test_damaged_request_blocks_nothing_and_logs_no_content(repo, connection, schools, caplog):
    request_id, other = add(repo), add(repo)
    damage(connection, request_id)
    with caplog.at_level(logging.DEBUG):
        assert repo.get(request_id).content is None
        assert {request.id for request in repo.list()} == {request_id, other}
        assert repo.accept(request_id) is None
    assert "Musterschule" not in caplog.text and "kaputt" not in caplog.text
    assert repo.count() == 2 and schools.list_schools() == []
    assert repo.delete(request_id) is True


@pytest.mark.parametrize("change", [{"seats": "40"}, {"billing": {"name": 1}}, {"billing": "x"}])
def test_wrong_types_count_as_damaged(repo, connection, change):
    request_id = add(repo)
    cipher, context = ContentCipher(KEY), school_request_context(request_id)
    value = connection.execute("SELECT content FROM school_requests").fetchone()[0]
    data = json.loads(cipher.decrypt_text(value, context)) | change
    connection.execute(
        "UPDATE school_requests SET content = ?", (cipher.encrypt_text(json.dumps(data), context),)
    )
    assert repo.get(request_id).content is None


@pytest.mark.parametrize("data_key", [None, OTHER_KEY])
def test_start_refused_without_the_fitting_key(settings, repo, data_key):
    request_id = add(repo)
    with pytest.raises(SettingsError, match="DATA_KEY"):
        create_app(replace(settings, data_key=data_key))
    assert repo.get(request_id).content == CONTENT
    create_app(replace(settings, data_key=KEY))


def test_dependency_needs_data_key(settings, clock, connection):
    def request(cipher):
        state = SimpleNamespace(settings=settings, clock=clock, cipher=cipher)
        return SimpleNamespace(app=SimpleNamespace(state=state))

    assert list(get_school_request_repository(request(None))) == [None]
    provider = get_school_request_repository(request(ContentCipher(KEY)))
    assert next(provider).list() == []
    provider.close()


# --- Annehmen ---


def test_accept_creates_school_and_billing_party(repo, schools, clock):
    request_id = add(repo)
    repo.touch(request_id, date(2026, 12, 1))
    school = schools.get_school(repo.accept(request_id))
    assert school.content == SchoolContent(
        name=CONTENT.school_name,
        city="Musterstadt",
        contact_name="Max Mustermann",
        contact_email="kontakt@example.com",
        note="Angefragt: 40 Codes\n\nBitte ein Angebot.\nDanke!",
    )
    assert school.request_contact_on == date(2026, 12, 1)
    (party,) = schools.list_billing_parties()
    # Häkchen ohne eigene Adresse: Rechnungen gehen an die Ansprechperson
    assert (
        party.content == replace(BILLING, email="kontakt@example.com") and school.billing_party_id == party.id
    )
    assert repo.count() == 0 and repo.accept(request_id) is None


@pytest.mark.parametrize(
    "billing",
    [replace(BILLING, accepts_electronic=False), replace(BILLING, email="rechnung@example.com")],
)
def test_accept_fills_in_no_email_without_tick_and_replaces_none(repo, schools, billing):
    repo.accept(add(repo, replace(CONTENT, billing=billing)))
    (party,) = schools.list_billing_parties()
    assert party.content == billing


def test_tick_without_address_is_noted_at_the_school(repo, schools):
    content, _ = parse_request(NO_BILLING | {"billing_accepts_electronic": "on"})
    request_id = add(repo, content)
    assert repo.get(request_id).content == content
    school = schools.get_school(repo.accept(request_id))
    assert schools.list_billing_parties() == []
    assert school.content.note == (
        "Angefragt: 40 Codes\nRechnung per E-Mail ist in Ordnung; eine Rechnungsanschrift fehlt noch."
        "\n\nBitte ein Angebot.\nDanke!"
    )


@pytest.mark.parametrize("billing", [None, BillingContent(name="Schulträger Musterstadt")])
def test_accept_without_address_creates_no_billing_party(repo, schools, billing):
    school_id = repo.accept(add(repo, replace(CONTENT, billing=billing, message="", seats=1)))
    school = schools.get_school(school_id)
    assert school.billing_party_id is None and schools.list_billing_parties() == []
    assert school.content.note == "Angefragt: 1 Code"


def test_failed_accept_changes_nothing(repo, schools, connection):
    request_id = add(repo)
    connection.execute(
        "CREATE TEMP TRIGGER fail BEFORE DELETE ON school_requests BEGIN SELECT RAISE(ABORT, 'x'); END"
    )
    with pytest.raises(sqlite3.IntegrityError):
        repo.accept(request_id)
    assert repo.get(request_id).content == CONTENT
    assert schools.list_schools() == [] and schools.list_billing_parties() == []


def concurrently(data_dir, clock, action) -> list[object]:
    """``action`` zweimal wirklich gleichzeitig, je Thread mit eigener Verbindung."""
    barrier = threading.Barrier(2)
    results: list[object] = []

    def work() -> None:
        with closing(database.open_connection(data_dir)) as own:
            repo = SchoolRequestRepository(own, clock, ContentCipher(KEY))
            barrier.wait(5)
            try:
                results.append(action(repo))
            except Exception as error:  # noqa: BLE001
                results.append(error)

    threads = [threading.Thread(target=work) for _ in range(2)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join(20)
    return results


def test_two_concurrent_accepts_create_one_school(repo, schools, data_dir, clock):
    for _ in range(10):
        request_id = add(repo)
        before = len(schools.list_schools())
        results = concurrently(data_dir, clock, lambda own, id=request_id: own.accept(id))
        assert len(results) == 2 and results.count(None) == 1
        (school_id,) = [result for result in results if result is not None]
        assert schools.get_school(school_id) is not None
        assert len(schools.list_schools()) == len(schools.list_billing_parties()) == before + 1


def test_two_concurrent_submits_store_one_request(repo, data_dir, clock):
    request_id = uuid4()
    assert concurrently(data_dir, clock, lambda own: own.add(request_id, CONTENT)) == [True, True]
    assert repo.count() == 1


# --- Löschfrist ---


@pytest.mark.parametrize(
    ("contact", "last_day"),
    [
        (date(2026, 11, 16), date(2027, 5, 16)),
        (date(2026, 8, 31), date(2027, 2, 28)),
        (date(2027, 8, 31), date(2028, 2, 29)),
        (date(2026, 6, 30), date(2026, 12, 30)),
        (date(2026, 12, 31), date(2027, 6, 30)),
    ],
)
def test_expires_the_day_after_six_months(repo, contact, last_day):
    assert RETENTION_MONTHS == 6 and retention_ends_on(contact) == last_day
    request_id = add(repo)
    assert repo.touch(request_id, contact) is True
    assert repo.delete_expired(last_day) == 0
    assert repo.get(request_id).last_contact_on == contact
    assert repo.delete_expired(last_day + timedelta(days=1)) == 1
    assert repo.count() == 0


def test_contact_postpones_deletion_of_this_request_only(repo):
    kept, expired = add(repo), add(repo)
    repo.touch(kept, TODAY + timedelta(days=100))
    assert repo.delete_expired(date(2027, 5, 17)) == 1
    assert repo.get(kept) is not None and repo.get(expired) is None


def test_daily_run_deletes_expired_requests_also_from_the_wal(settings, clock):
    app = create_app(replace(settings, data_key=KEY), clock=clock)
    try:
        repo = SchoolRequestRepository(app.state.connection, clock, app.state.cipher)
        add(repo)
        clock.now = datetime(2027, 5, 16, 9, tzinfo=UTC)
        app.state.run_purge()
        assert repo.count() == 1
        clock.now = datetime(2027, 5, 16, 22, 30, tzinfo=UTC)  # in Berlin schon der 17.
        app.state.run_purge()
        assert repo.count() == 0
        assert (settings.data_dir / f"{DATABASE_NAME}-wal").stat().st_size == 0
    finally:
        app.state.connection.close()


def test_purge_command_deletes_expired_requests(settings, monkeypatch, repo, capsys):
    request_id, kept = add(repo), add(repo)
    repo.touch(request_id, date(2020, 1, 1))
    repo.touch(kept, date(2100, 1, 1))
    monkeypatch.setattr(
        purge.Settings, "from_env", classmethod(lambda cls, env: replace(settings, data_key=KEY))
    )
    purge.main()
    assert [request.id for request in repo.list()] == [kept]


def test_rejecting_removes_content_from_the_wal(repo, connection, data_dir):
    request_id = add(repo)
    sealed = connection.execute("SELECT content FROM school_requests").fetchone()[0].encode()
    wal = data_dir / f"{DATABASE_NAME}-wal"
    assert sealed[:200] in wal.read_bytes()
    assert repo.delete(request_id) is True
    assert sealed[:200] not in wal.read_bytes()
    assert sealed[:200] not in (data_dir / DATABASE_NAME).read_bytes()


def _broken(*_args, **_kwargs):
    raise OSError(13, "Permission denied")


@pytest.mark.parametrize("step", ["purge_expired", "UsageRepository"])
def test_daily_run_deletes_requests_although_another_step_fails(settings, clock, monkeypatch, caplog, step):
    app = create_app(replace(settings, data_key=KEY), clock=clock)
    try:
        repo = SchoolRequestRepository(app.state.connection, clock, app.state.cipher)
        add(repo)
        app.state.school_request_limiter.record("192.0.2.1")
        clock.now = datetime(2027, 6, 1, 9, tzinfo=UTC)
        monkeypatch.setattr(main, step, _broken)
        app.state.run_purge()
        assert repo.count() == 0
        assert (settings.data_dir / f"{DATABASE_NAME}-wal").stat().st_size == 0
        assert app.state.school_request_limiter.tracked_keys() == 0
        assert caplog.text.count("Aufräumen fehlgeschlagen") == 1 and "Permission denied" in caplog.text
    finally:
        app.state.connection.close()


def test_wal_is_emptied_although_deleting_requests_fails(settings, clock, monkeypatch, caplog):
    app = create_app(replace(settings, data_key=KEY), clock=clock)
    try:
        add(SchoolRequestRepository(app.state.connection, clock, app.state.cipher))
        monkeypatch.setattr(SchoolRequestRepository, "delete_expired", _broken)
        app.state.run_purge()
        assert (settings.data_dir / f"{DATABASE_NAME}-wal").stat().st_size == 0
        assert "Aufräumen fehlgeschlagen" in caplog.text
    finally:
        app.state.connection.close()


def test_purge_command_goes_on_after_an_error_and_reports_it(
    settings, monkeypatch, repo, connection, data_dir, capsys, caplog
):
    repo.touch(add(repo), date(2020, 1, 1))
    monkeypatch.setattr(
        purge.Settings, "from_env", classmethod(lambda cls, env: replace(settings, data_key=KEY))
    )
    monkeypatch.setattr(purge, "purge_expired", _broken)
    with pytest.raises(SystemExit) as stopped:
        purge.main()
    assert stopped.value.code == 1
    assert repo.count() == 0
    assert (data_dir / f"{DATABASE_NAME}-wal").stat().st_size == 0
    assert "Rückmeldungen gelöscht" not in capsys.readouterr().out
    assert "Permission denied" in caplog.text


def test_purge_command_removes_content_from_the_wal(settings, monkeypatch, repo, connection, data_dir):
    """``connection`` bleibt offen wie im laufenden Dienst; sonst leerte schon das Schließen das WAL."""
    request_id = add(repo)
    sealed = connection.execute("SELECT content FROM school_requests").fetchone()[0].encode()
    wal = data_dir / f"{DATABASE_NAME}-wal"
    repo.touch(request_id, date(2020, 1, 1))
    assert sealed[:200] in wal.read_bytes()
    monkeypatch.setattr(
        purge.Settings, "from_env", classmethod(lambda cls, env: replace(settings, data_key=KEY))
    )
    purge.main()
    assert repo.count() == 0
    assert sealed[:200] not in wal.read_bytes()
    assert sealed[:200] not in (data_dir / DATABASE_NAME).read_bytes()


# --- Migration ---


def test_migration_from_version_5_keeps_all_data(tmp_path, clock):
    old, new = tmp_path / "alt", tmp_path / "neu"
    old.mkdir()
    cipher = ContentCipher(KEY)
    school_id, party_id, order_id = uuid4(), uuid4(), uuid4()
    rows = {
        "billing_parties": {
            "id": str(party_id),
            "content": cipher.encrypt_text(json.dumps(asdict(BILLING)), billing_context(party_id)),
            "created_at": "2026-09-01T08:00:00.000000Z",
            "updated_at": "2026-09-02T08:00:00.000000Z",
        },
        "schools": {
            "id": str(school_id),
            "content": cipher.encrypt_text('{"name": "Musterschule"}', school_context(school_id)),
            "billing_party_id": str(party_id),
            "seats": 40,
            "starts_on": "2026-09-01",
            "ends_on": "2027-07-31",
            "agreement_on": "2026-09-03",
            "blocked_at": "2026-10-01T08:00:00.000000Z",
            "archived_at": None,
            "created_at": "2026-09-01T08:00:00.000000Z",
            "updated_at": "2026-10-01T08:00:00.000000Z",
        },
        "orders": {
            "id": str(order_id),
            "school_id": str(school_id),
            "status": "confirmed",
            "content": "verschlüsselt",
            "quote_number": "AN-2026-0001",
            "quoted_on": "2026-08-20",
            "quote_valid_until": "2026-09-20",
            "quote_tax_mode": "small_business",
            "quote_pdf": b"%PDF",
            "confirmed_on": "2026-09-01",
            "granted": 1,
            "created_at": "2026-08-20T08:00:00.000000Z",
            "updated_at": "2026-09-01T08:00:00.000000Z",
            "revision": 3,
        },
    }
    with closing(sqlite3.connect(old / DATABASE_NAME, isolation_level=None)) as connection:
        for version, script in enumerate(database._MIGRATIONS[:5], start=1):
            connection.executescript(f"BEGIN;\n{script}\nPRAGMA user_version = {version};\nCOMMIT;")
        for table, row in rows.items():
            marks = ", ".join("?" * len(row))
            connection.execute(
                f"INSERT INTO {table} ({', '.join(row)}) VALUES ({marks})",  # noqa: S608
                tuple(row.values()),
            )
    query = "SELECT type, name, sql FROM sqlite_master ORDER BY type, name"
    with closing(database.connect(old)) as migrated, closing(database.connect(new)) as fresh:
        assert migrated.execute("PRAGMA user_version").fetchone()[0] == 7
        assert [tuple(r) for r in migrated.execute(query)] == [tuple(r) for r in fresh.execute(query)]
        rows["schools"]["request_contact_on"] = None
        for table, row in rows.items():
            stored = migrated.execute(f"SELECT * FROM {table}").fetchall()  # noqa: S608
            assert [dict(r) for r in stored] == [row]
        assert migrated.execute("PRAGMA foreign_key_check").fetchall() == []
        schools = SchoolRepository(migrated, clock, cipher)
        school = schools.get_school(school_id)
        assert school.content == SchoolContent(name="Musterschule") and school.request_contact_on is None
        assert school.license == SchoolLicense(40, date(2026, 9, 1), date(2027, 7, 31))
        assert schools.get_billing_party(party_id).content == BILLING
        repo = SchoolRequestRepository(migrated, clock, cipher)
        assert repo.is_open() is False and repo.count() == 0


def test_request_contact_can_be_set_and_removed(schools):
    school = schools.create_school(SchoolContent(name="Musterschule"))
    assert school.request_contact_on is None
    schools.set_request_contact(school.id, TODAY)
    assert schools.get_school(school.id).request_contact_on == TODAY
    schools.set_request_contact(school.id, None)
    assert schools.get_school(school.id).request_contact_on is None


def test_resubmit_after_accepting_never_reuses_the_school(repo, schools):
    request_id = add(repo)
    school_id = repo.accept(request_id)
    assert school_id == accepted_school_id(request_id) != request_id
    # Das Formular war noch offen und wird noch zweimal abgeschickt
    assert repo.add(request_id, CONTENT) and repo.add(request_id, CONTENT)
    (again,) = repo.list()
    assert again.id != request_id
    assert repo.accept(again.id) not in (None, school_id)
    assert len(schools.list_schools()) == 2


@pytest.mark.parametrize("archived", [False, True])
def test_party_is_deleted_along_only_if_nobody_else_uses_it(repo, schools, archived):
    school = schools.get_school(repo.accept(add(repo)))
    other = schools.create_school(SchoolContent(name="Musterschule Nord"))
    schools.set_billing_party(other.id, school.billing_party_id)
    schools.set_archived(other.id, archived)
    assert schools.delete_school(school.id, party_id=school.billing_party_id) is False
    assert schools.get_school(school.id) is None
    assert schools.delete_school(other.id, party_id=school.billing_party_id) is True
    assert schools.list_billing_parties() == []


def test_foreign_party_is_never_deleted_along(repo, schools):
    school_id = repo.accept(add(repo))
    unused = schools.create_billing_party(BILLING)
    assert schools.delete_school(school_id, party_id=unused.id) is False
    assert len(schools.list_billing_parties()) == 2


def test_failed_deletion_keeps_school_and_party(repo, schools, connection):
    school = schools.get_school(repo.accept(add(repo)))
    connection.execute(
        "CREATE TEMP TRIGGER stop BEFORE DELETE ON billing_parties BEGIN SELECT RAISE(ABORT, 'x'); END"
    )
    with pytest.raises(sqlite3.IntegrityError):
        schools.delete_school(school.id, party_id=school.billing_party_id)
    assert schools.get_school(school.id) == school
