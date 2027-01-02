"""Schulen und Rechnungsempfänger: verschlüsselt gespeichert (ADR-0031), Beschädigtes sperrt nichts."""

import json
import sqlite3
from collections.abc import Iterator
from dataclasses import replace
from datetime import date
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

import pytest

from frontstage_service import db as database
from frontstage_service.crypto import ContentCipher, billing_context, school_context
from frontstage_service.db import DATABASE_NAME
from frontstage_service.deps import get_school_repository
from frontstage_service.main import create_app
from frontstage_service.repository import UNREADABLE
from frontstage_service.schools.models import BillingContent, SchoolContent, SchoolLicense
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import Settings, SettingsError

KEY = bytes(range(32))
OTHER_KEY = bytes(range(1, 33))

BILLING = BillingContent(
    name="Musterträger Haselmaus",
    street="Musterweg 1",
    postcode="12345",
    city="Musterstadt",
    email="rechnung@example.com",
    order_reference="B-1",
    route_id="991-00000-00",
    accepts_electronic=True,
)


@pytest.fixture
def data_dir(settings: Settings) -> Path:
    return settings.data_dir


@pytest.fixture
def connection(data_dir: Path) -> Iterator[sqlite3.Connection]:
    connection = database.connect(data_dir)
    yield connection
    connection.close()


@pytest.fixture
def repo(connection, clock) -> SchoolRepository:
    return SchoolRepository(connection, clock, ContentCipher(KEY))


@pytest.fixture
def settings_with_school(settings: Settings, repo: SchoolRepository) -> Settings:
    repo.create_school(SchoolContent(name="Musterschule"))
    return replace(settings, data_key=KEY)


def names(schools) -> list[str]:
    return [school.content.name for school in schools]


def test_round_trip_and_nothing_readable_on_disk(repo, data_dir):
    school = repo.create_school(
        SchoolContent(name="Musterschule Zitronenfalter", contact_email="kontakt@example.com")
    )
    assert repo.get_school(school.id) == school
    party = repo.create_billing_party(BILLING)
    assert repo.get_billing_party(party.id) == party and party.content == BILLING
    raw = b"".join(p.read_bytes() for p in data_dir.glob("frontstage.sqlite3*"))
    assert b"Zitronenfalter" not in raw and b"kontakt@example.com" not in raw
    assert b"Haselmaus" not in raw and b"rechnung@example.com" not in raw


def test_unknown_ids_are_none(repo):
    assert repo.get_school(uuid4()) is None
    assert repo.get_billing_party(uuid4()) is None


def test_update_license_agreement_and_billing_party(repo):
    school = repo.create_school(SchoolContent(name="Musterschule"))
    party = repo.create_billing_party(BILLING)
    content = SchoolContent(name="Musterschule Nord", city="Musterstadt", state="BW", note="Notiz")
    term = SchoolLicense(seats=25, starts_on=date(2026, 9, 1), ends_on=date(2027, 7, 31))
    repo.update_school(school.id, content)
    repo.set_license(school.id, term)
    repo.set_agreement(school.id, date(2026, 10, 1))
    repo.set_billing_party(school.id, party.id)
    stored = repo.get_school(school.id)
    assert (stored.content, stored.license) == (content, term)
    assert (stored.agreement_on, stored.billing_party_id) == (date(2026, 10, 1), party.id)
    repo.set_agreement(school.id, None)
    repo.set_billing_party(school.id, None)
    stored = repo.get_school(school.id)
    assert stored.agreement_on is None and stored.billing_party_id is None
    changed = replace(BILLING, name="Musterträger Süd", accepts_electronic=False)
    repo.update_billing_party(party.id, changed)
    assert repo.get_billing_party(party.id).content == changed


def test_sorted_by_name_ignoring_case(repo):
    for name in ("beta", "Alpha"):
        repo.create_school(SchoolContent(name=name))
        repo.create_billing_party(replace(BILLING, name=name))
    assert names(repo.list_schools()) == ["Alpha", "beta"]
    assert names(repo.list_billing_parties()) == ["Alpha", "beta"]


def test_shared_billing_party_cannot_be_deleted(repo):
    party = repo.create_billing_party(BILLING)
    schools = [repo.create_school(SchoolContent(name=name)) for name in ("A", "B")]
    for school in schools:
        repo.set_billing_party(school.id, party.id)
    with pytest.raises(sqlite3.IntegrityError):
        repo.delete_billing_party(party.id)
    for school in schools:
        repo.delete_school(school.id)
    repo.delete_billing_party(party.id)
    assert repo.list_schools() == [] and repo.list_billing_parties() == []


@pytest.mark.parametrize(
    "plain",
    [None, "kein JSON", "[]", "{}", json.dumps({"name": 5, "address": "x"})],
)
def test_damaged_school_is_listed(repo, connection, plain):
    damaged = repo.create_school(SchoolContent(name="Alpha"))
    repo.create_school(SchoolContent(name="Zulu"))
    value = "fsv1:AAAA"
    if plain is not None:
        value = ContentCipher(KEY).encrypt_text(plain, school_context(damaged.id))
    connection.execute("UPDATE schools SET content = ? WHERE id = ?", (value, str(damaged.id)))
    listed = repo.list_schools()
    assert names(listed) == ["Zulu", UNREADABLE]
    assert [school.damaged for school in listed] == [False, True]
    assert repo.get_school(damaged.id).damaged is True


def test_damaged_billing_party_does_not_block_the_list(repo, connection):
    damaged = repo.create_billing_party(replace(BILLING, name="Alpha"))
    repo.create_billing_party(replace(BILLING, name="Zulu"))
    connection.execute("UPDATE billing_parties SET content = 'fsv1:AAAA' WHERE id = ?", (str(damaged.id),))
    listed = repo.list_billing_parties()
    assert names(listed) == ["Zulu", UNREADABLE]
    assert listed[1].content == BillingContent(name=UNREADABLE)


def test_unknown_keys_are_ignored(repo, connection):
    party = repo.create_billing_party(BILLING)
    plain = json.dumps({"name": "Musterträger", "address": "", "spaeter": 1})
    value = ContentCipher(KEY).encrypt_text(plain, billing_context(party.id))
    connection.execute("UPDATE billing_parties SET content = ?", (value,))
    assert repo.get_billing_party(party.id).content == BillingContent(name="Musterträger")


@pytest.mark.parametrize(
    ("address", "street", "postcode", "city", "extra"),
    [
        ("Musterweg 1\n12345 Musterstadt", "Musterweg 1", "12345", "Musterstadt", ""),
        (
            "Amt für Schulen\nz. Hd. Max Mustermann\n\nMusterweg 1\n12345 Bad Musterstadt\n",
            "Musterweg 1",
            "12345",
            "Bad Musterstadt",
            "Amt für Schulen, z. Hd. Max Mustermann",
        ),
        ("12345 Musterstadt", "", "12345", "Musterstadt", ""),
        ("Musterweg 1\n1234 Musterstadt", "", "", "", "Musterweg 1, 1234 Musterstadt"),
    ],
)
def test_old_address_is_read_into_fields(repo, connection, address, street, postcode, city, extra):
    party = repo.create_billing_party(BILLING)
    plain = json.dumps({"name": "Musterträger", "address": address, "email": "rechnung@example.com"})
    value = ContentCipher(KEY).encrypt_text(plain, billing_context(party.id))
    connection.execute("UPDATE billing_parties SET content = ?", (value,))
    read = repo.get_billing_party(party.id).content
    assert read == BillingContent("Musterträger", street, postcode, city, extra, email="rechnung@example.com")
    repo.update_billing_party(party.id, read)
    (stored,) = connection.execute("SELECT content FROM billing_parties").fetchone()
    saved = json.loads(ContentCipher(KEY).decrypt_text(stored, billing_context(party.id)))
    assert "address" not in saved and saved["address_extra"] == extra
    assert repo.get_billing_party(party.id).content == read


def test_old_address_of_a_wrong_type_counts_as_damaged(repo, connection):
    party = repo.create_billing_party(BILLING)
    plain = json.dumps({"name": "Musterträger", "address": 5})
    value = ContentCipher(KEY).encrypt_text(plain, billing_context(party.id))
    connection.execute("UPDATE billing_parties SET content = ?", (value,))
    assert repo.get_billing_party(party.id).content == BillingContent(name=UNREADABLE)


def test_moved_content_does_not_open(repo, connection):
    first, second = (repo.create_school(SchoolContent(name=name)) for name in ("A", "B"))
    values = dict(connection.execute("SELECT id, content FROM schools").fetchall())
    for target, source in ((first, second), (second, first)):
        connection.execute(
            "UPDATE schools SET content = ? WHERE id = ?", (values[str(source.id)], str(target.id))
        )
    assert [school.damaged for school in repo.list_schools()] == [True, True]


def test_archived_are_listed_separately(repo, clock):
    kept = repo.create_school(SchoolContent(name="A"))
    gone = repo.create_school(SchoolContent(name="B"))
    repo.set_archived(gone.id, True)
    assert names(repo.list_schools()) == ["A"]
    assert names(repo.list_schools(archived=True)) == ["B"]
    assert repo.get_school(gone.id).archived_at == clock.now
    repo.set_archived(gone.id, False)
    assert names(repo.list_schools()) == ["A", "B"]
    assert repo.get_school(kept.id).archived_at is None


def test_block_and_unblock(repo, clock):
    school = repo.create_school(SchoolContent(name="Musterschule"))
    first = clock.now
    repo.set_blocked(school.id, True)
    assert repo.get_school(school.id).blocked_at == first
    clock.now = first.replace(hour=12)
    repo.set_blocked(school.id, True)  # erneutes Sperren behält den ersten Zeitpunkt
    assert repo.get_school(school.id).blocked_at == first
    repo.set_blocked(school.id, False)
    assert repo.get_school(school.id).blocked_at is None


def snapshot(data_dir: Path) -> list[list[tuple]]:
    connection = sqlite3.connect(data_dir / DATABASE_NAME)
    try:
        return [
            connection.execute(f"SELECT * FROM {table}").fetchall()  # noqa: S608
            for table in ("schools", "billing_parties", "second_factor")
        ]
    finally:
        connection.close()


@pytest.mark.parametrize("data_key", [None, OTHER_KEY])
def test_start_refused_when_only_schools_are_sealed(settings_with_school, data_key):
    before = snapshot(settings_with_school.data_dir)
    with pytest.raises(SettingsError, match="DATA_KEY"):
        create_app(replace(settings_with_school, data_key=data_key))
    assert snapshot(settings_with_school.data_dir) == before
    create_app(replace(settings_with_school, data_key=KEY))


@pytest.mark.parametrize("data_key", [None, OTHER_KEY])
@pytest.mark.parametrize("part", ["billing_party", "second_factor"])
def test_start_refused_for_every_sealed_table(settings, repo, connection, data_key, part):
    if part == "billing_party":
        repo.create_billing_party(BILLING)
    else:
        secret = ContentCipher(KEY).encrypt_text("GEHEIMNIS", "second_factor:secret")
        connection.execute(
            "INSERT INTO second_factor (id, secret, last_step, confirmed_at) VALUES (1, ?, 0, 'x')",
            (secret,),
        )
    with pytest.raises(SettingsError, match="DATA_KEY"):
        create_app(replace(settings, data_key=data_key))
    create_app(replace(settings, data_key=KEY))


def test_start_with_wrong_key_leaves_plain_feedback_alone(settings, repo, connection):
    connection.execute(
        "INSERT INTO feedback (id, client_draft_id, reference, received_at, kind, text, app_version,"
        " updated_at) VALUES ('a', 'b', 'REF', '2026-01-01', 'idea', 'Beispieltext', '1.0', '2026-01-01')"
    )
    repo.create_school(SchoolContent(name="Musterschule"))
    before = tuple(connection.execute("SELECT * FROM feedback").fetchone())
    with pytest.raises(SettingsError, match="DATA_KEY"):
        create_app(replace(settings, data_key=OTHER_KEY))
    row = connection.execute("SELECT * FROM feedback").fetchone()
    assert tuple(row) == before and (row["text"], row["sealed"]) == ("Beispieltext", 0)


@pytest.mark.parametrize(
    "term",
    [
        SchoolLicense(0, date(2027, 1, 1), date(2027, 7, 31)),
        SchoolLicense(1001, date(2027, 1, 1), date(2027, 7, 31)),
        SchoolLicense(40, date(2027, 2, 1), date(2027, 1, 31)),
    ],
)
def test_table_rejects_impossible_licenses(repo, term):
    school = repo.create_school(SchoolContent(name="Musterschule"))
    with pytest.raises(sqlite3.IntegrityError, match="CHECK"):
        repo.set_license(school.id, term)
    assert repo.get_school(school.id) == school


def test_billing_party_is_created_and_assigned_together(repo):
    school = repo.create_school(SchoolContent(name="Musterschule"))
    party = repo.create_assigned_billing_party(school.id, BILLING)
    assert repo.list_billing_parties() == [party]
    assert repo.get_school(school.id).billing_party_id == party.id
    assert repo.create_assigned_billing_party(uuid4(), BILLING) is None
    assert repo.list_billing_parties() == [party]


def test_dependency_needs_data_key(settings, clock, connection):
    def request(cipher):
        state = SimpleNamespace(settings=settings, clock=clock, cipher=cipher)
        return SimpleNamespace(app=SimpleNamespace(state=state))

    assert list(get_school_repository(request(None))) == [None]
    provider = get_school_repository(request(ContentCipher(KEY)))
    assert next(provider).list_schools() == []
    provider.close()


def test_existing_database_is_migrated(tmp_path):
    connection = sqlite3.connect(tmp_path / DATABASE_NAME, isolation_level=None)
    for version, script in enumerate(database._MIGRATIONS[:3], start=1):
        connection.executescript(f"BEGIN;\n{script}\nPRAGMA user_version = {version};\nCOMMIT;")
    connection.execute(
        "INSERT INTO feedback (id, client_draft_id, reference, received_at, kind, text, app_version,"
        " updated_at) VALUES ('a', 'b', 'REF', '2026-01-01', 'idea', 'Beispieltext', '1.0', '2026-01-01')"
    )
    connection.close()
    connection = database.connect(tmp_path)
    try:
        assert connection.execute("PRAGMA user_version").fetchone()[0] == 7
        assert connection.execute("SELECT text FROM feedback").fetchone()[0] == "Beispieltext"
        assert connection.execute("SELECT COUNT(*) FROM schools").fetchone()[0] == 0
    finally:
        connection.close()
