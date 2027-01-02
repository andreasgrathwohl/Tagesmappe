"""Konten der Verwaltung ohne Weboberfläche: Anlegen, Links, Rollen, Sperren, Codes (FR-18.10)."""

import logging
import sqlite3
import threading
from collections.abc import Iterator
from datetime import timedelta
from uuid import UUID, uuid4

import pytest
from cryptography.hazmat.primitives.hashes import SHA1
from cryptography.hazmat.primitives.twofactor.totp import TOTP

from frontstage_service import db as database
from frontstage_service.admins.models import (
    AccountsExist,
    Admin,
    EmailTaken,
    LastOwner,
    LinkInvalid,
    NotAllowed,
    OwnAccount,
    Role,
    TooManyAccounts,
    WrongCode,
)
from frontstage_service.admins.repository import AdminRepository, token_digest
from frontstage_service.attachments import AttachmentStore
from frontstage_service.crypto import ContentCipher
from frontstage_service.db import connect, open_connection
from frontstage_service.repository import UNREADABLE
from frontstage_service.sealing import prepare_storage
from frontstage_service.second_factor import SecondFactor, new_secret, secret_to_text
from frontstage_service.settings import SettingsError

KEY = b"k" * 32
SESSION_SECRET = "test-session-secret-" + "y" * 20
NAME, EMAIL = "Max Mustermann", "max@example.com"


def totp(secret: bytes, clock, *, ago: int = 0) -> str:
    return TOTP(secret, 6, SHA1(), 30).generate(clock().timestamp() - ago).decode()  # noqa: S303


@pytest.fixture
def data_dir(tmp_path):
    return tmp_path / "accounts"


@pytest.fixture
def connection(data_dir) -> Iterator[sqlite3.Connection]:
    connection = connect(data_dir)
    yield connection
    connection.close()


@pytest.fixture
def repo(connection, clock) -> AdminRepository:
    return AdminRepository(connection, clock, ContentCipher(KEY), SESSION_SECRET)


@pytest.fixture
def secret() -> bytes:
    return new_secret()


@pytest.fixture
def owner(repo, clock, secret) -> Admin:
    return repo.create_first(NAME, EMAIL, "hash-1", secret, totp(secret, clock))[0]


def joined(
    repo, clock, owner: Admin, email: str, role: Role = Role.staff, name: str = "Erika Muster"
) -> Admin:
    secret = new_secret()
    digest = token_digest(repo.invite(email, role, owner.id))
    return repo.accept(digest, name, "hash-2", secret, totp(secret, clock))[0]


def log_of(connection) -> list[tuple[str, str, str | None]]:
    return [tuple(row) for row in connection.execute("SELECT action, subject, actor FROM audit_log")]


# --- Erstes Konto ---


def test_first_account_is_an_owner_and_replaces_the_old_factor(repo, connection, clock, secret):
    old, old_secret = SecondFactor(connection, clock, ContentCipher(KEY), SESSION_SECRET), new_secret()
    assert old.enable(old_secret, totp(old_secret, clock))
    assert not old.has_accounts()

    admin, codes = repo.create_first(NAME, f" {EMAIL} ", "hash-1", secret, totp(secret, clock))

    assert (admin.name, admin.email, admin.role, admin.blocked_at) == (NAME, EMAIL, Role.owner, None)
    assert len(set(codes)) == 10
    assert connection.execute("SELECT COUNT(*) FROM second_factor").fetchone()[0] == 0
    assert connection.execute("SELECT COUNT(*) FROM recovery_codes").fetchone()[0] == 0
    assert old.is_enabled() and old.has_accounts() and not old.verify(totp(old_secret, clock, ago=-30))
    assert log_of(connection) == [("first_account_created", str(admin.id), str(admin.id))]


def test_first_account_needs_the_right_code(repo, secret):
    with pytest.raises(WrongCode):
        repo.create_first(NAME, EMAIL, "hash-1", secret, "abc")
    assert not repo.exists()


def test_two_first_accounts_at_once_give_one(repo, data_dir, clock):
    barrier, results = threading.Barrier(2), []

    def create(email: str) -> None:
        own = open_connection(data_dir)
        try:
            secret = new_secret()
            barrier.wait()
            AdminRepository(own, clock, ContentCipher(KEY), SESSION_SECRET).create_first(
                NAME, email, "hash", secret, totp(secret, clock)
            )
            results.append("created")
        except AccountsExist:
            results.append("exists")
        finally:
            own.close()

    threads = [threading.Thread(target=create, args=(f"{n}@example.com",)) for n in range(2)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sorted(results) == ["created", "exists"]
    assert len(repo.list_all()) == 1


def test_nothing_readable_is_stored(repo, connection, owner, clock, secret):
    token = repo.invite("erika@example.com", Role.staff, owner.id)
    dump = "\n".join(connection.iterdump())
    for plain in (NAME, EMAIL, "erika@", token, secret_to_text(secret)):
        assert plain not in dump
    assert NAME not in repr(owner) and EMAIL not in repr(owner) and "hash-1" not in repr(owner)


# --- Codes ---


def test_code_works_once(repo, owner, clock, secret):
    assert not repo.verify_code(owner.id, totp(secret, clock))  # schon beim Einrichten benutzt
    clock.now += timedelta(seconds=30)
    assert repo.verify_code(owner.id, totp(secret, clock))
    assert not repo.verify_code(owner.id, totp(secret, clock))


def test_recovery_codes_belong_to_one_account(repo, clock, secret):
    owner, codes = repo.create_first(NAME, EMAIL, "hash-1", secret, totp(secret, clock))
    staff = joined(repo, clock, owner, "erika@example.com")
    assert not repo.verify_code(staff.id, codes[0])
    assert repo.verify_code(owner.id, codes[0].lower().replace("-", " "))
    assert not repo.verify_code(owner.id, codes[0])
    new = repo.renew_recovery_codes(owner.id, owner.session_key)
    assert not repo.verify_code(owner.id, codes[1])
    assert repo.verify_code(owner.id, new[0])


def test_blocked_account_accepts_no_code(repo, owner, clock):
    secret = new_secret()
    digest = token_digest(repo.invite("erika@example.com", Role.staff, owner.id))
    staff, codes = repo.accept(digest, "Erika Muster", "hash", secret, totp(secret, clock))
    repo.block(staff.id, owner.id)
    clock.now += timedelta(seconds=30)
    assert not repo.verify_code(staff.id, totp(secret, clock))
    assert not repo.verify_code(staff.id, codes[0])


# --- Einladungen ---


def test_invitation_creates_the_account_once(repo, owner, clock, connection):
    token = repo.invite("erika@example.com", Role.staff, owner.id)
    assert len(token) >= 43
    link = repo.find_link(token_digest(token))
    assert (link.email, link.role) == ("erika@example.com", Role.staff)
    secret = new_secret()
    with pytest.raises(WrongCode):
        repo.accept(token_digest(token), "Erika Muster", "hash", secret, "000")
    staff, codes = repo.accept(token_digest(token), "Erika Muster", "hash", secret, totp(secret, clock))
    assert (staff.name, staff.role, len(codes)) == ("Erika Muster", Role.staff, 10)
    with pytest.raises(LinkInvalid):
        repo.accept(token_digest(token), "Erika Muster", "hash", secret, totp(secret, clock))
    assert [action for action, *_ in log_of(connection)][-2:] == ["account_invited", "invitation_accepted"]


def test_link_used_twice_at_once_gives_one_account(repo, owner, clock, data_dir):
    digest = token_digest(repo.invite("erika@example.com", Role.staff, owner.id))
    barrier, results = threading.Barrier(2), []

    def accept() -> None:
        own = open_connection(data_dir)
        try:
            secret = new_secret()
            barrier.wait()
            AdminRepository(own, clock, ContentCipher(KEY), SESSION_SECRET).accept(
                digest, "Erika Muster", "hash", secret, totp(secret, clock)
            )
            results.append("created")
        except LinkInvalid:
            results.append("invalid")
        finally:
            own.close()

    threads = [threading.Thread(target=accept) for _ in range(2)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sorted(results) == ["created", "invalid"]
    assert len(repo.list_all()) == 2


def test_link_expires_after_48_hours(repo, owner, clock):
    digest = token_digest(repo.invite("erika@example.com", Role.staff, owner.id))
    clock.now += timedelta(hours=48) - timedelta(seconds=1)
    assert repo.find_link(digest) is not None
    clock.now += timedelta(seconds=1)
    assert repo.find_link(digest) is None
    assert repo.invitations() == []
    assert repo.delete_expired_links() == 1


@pytest.mark.parametrize("email", ["MAX@Example.com", " max@example.com "])
def test_taken_address_in_other_spelling(repo, owner, email):
    with pytest.raises(EmailTaken):
        repo.invite(email, Role.staff, owner.id)


def test_address_of_an_open_invitation_is_taken_until_withdrawn(repo, owner):
    repo.invite("erika@example.com", Role.staff, owner.id)
    with pytest.raises(EmailTaken):
        repo.invite("Erika@Example.com", Role.owner, owner.id)
    repo.withdraw_invitation(repo.invitations()[0].id, owner.id)
    repo.invite("Erika@Example.com", Role.owner, owner.id)
    with pytest.raises(LookupError):
        repo.withdraw_invitation(uuid4(), owner.id)


def test_at_most_fifty_accounts_and_invitations(repo, owner):
    for number in range(49):
        repo.invite(f"person{number}@example.com", Role.staff, owner.id)
    with pytest.raises(TooManyAccounts):
        repo.invite("zuviel@example.com", Role.staff, owner.id)


# --- Zurücksetzen ---


def test_reset_replaces_password_phone_and_codes_only_when_done(repo, owner, clock, connection):
    staff = joined(repo, clock, owner, "erika@example.com")
    first = token_digest(repo.create_reset(staff.id, owner.id))
    digest = token_digest(repo.create_reset(staff.id, owner.id))
    assert repo.find_link(first) is None  # nur der neueste gilt
    assert repo.get(staff.id) == staff

    secret = new_secret()
    changed, codes = repo.accept(digest, "", "hash-neu", secret, totp(secret, clock))

    assert (changed.id, changed.name, changed.email) == (staff.id, staff.name, staff.email)
    assert changed.password_hash == "hash-neu"
    assert changed.session_key != staff.session_key
    assert repo.verify_code(staff.id, codes[0])
    assert log_of(connection)[-1] == ("account_reset_done", str(staff.id), str(staff.id))


def test_new_password_ends_open_reset(repo, owner, clock):
    staff = joined(repo, clock, owner, "erika@example.com")
    digest = token_digest(repo.create_reset(staff.id, owner.id))
    repo.change_password(staff.id, "hash-neu", repo.get(staff.id).session_key)
    assert repo.find_link(digest) is None


def test_reset_at_the_server_unblocks(repo, owner, clock, connection):
    second = joined(repo, clock, owner, "erika@example.com", Role.owner)
    repo.block(second.id, owner.id)
    with pytest.raises(LookupError):
        repo.create_reset(second.id, owner.id)
    assert repo.find_link(token_digest(repo.create_reset(second.id, None)))
    assert repo.get(second.id).blocked_at is None
    assert log_of(connection)[-1] == ("account_reset_at_server", str(second.id), None)


# --- Rollen, Sperren, Löschen ---


def test_last_owner_stays(repo, owner, clock, connection):
    second = joined(repo, clock, owner, "erika@example.com", Role.owner)
    repo.block(owner.id, second.id)
    # ``second`` ist jetzt der letzte; gesperrte Inhaber zählen nicht
    for change in (
        lambda by: repo.set_role(second.id, Role.staff, by),
        lambda by: repo.block(second.id, by),
        lambda by: repo.delete(second.id, by),
    ):
        with pytest.raises(NotAllowed):
            change(owner.id)
        with pytest.raises(OwnAccount):
            change(second.id)
    with pytest.raises(LastOwner):
        repo._require_other_owner(second.id)


def test_two_owners_demote_each_other_at_once(repo, owner, clock, data_dir):
    second = joined(repo, clock, owner, "erika@example.com", Role.owner)
    barrier, results = threading.Barrier(2), []

    def demote(target: UUID, by: UUID) -> None:
        own = open_connection(data_dir)
        try:
            barrier.wait()
            AdminRepository(own, clock, ContentCipher(KEY), SESSION_SECRET).set_role(target, Role.staff, by)
            results.append("done")
        except NotAllowed:
            results.append("refused")
        finally:
            own.close()

    threads = [
        threading.Thread(target=demote, args=pair) for pair in ((second.id, owner.id), (owner.id, second.id))
    ]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sorted(results) == ["done", "refused"]
    assert [admin.role for admin in repo.list_all()] == [Role.owner, Role.staff]


@pytest.mark.parametrize("change", ["block", "role", "delete"])
def test_changes_end_sessions_and_own_links(repo, owner, clock, change):
    second = joined(repo, clock, owner, "erika@example.com", Role.owner)
    stashed = token_digest(repo.invite("reserve@example.com", Role.owner, second.id))
    reset = token_digest(repo.create_reset(second.id, owner.id))
    other = token_digest(repo.invite("otto@example.com", Role.staff, owner.id))
    {
        "block": lambda: repo.block(second.id, owner.id),
        "role": lambda: repo.set_role(second.id, Role.staff, owner.id),
        "delete": lambda: repo.delete(second.id, owner.id),
    }[change]()
    after = repo.get(second.id)
    assert after is None if change == "delete" else after.session_key != second.session_key
    assert repo.find_link(stashed) is None
    assert repo.find_link(reset) is None
    assert repo.find_link(other) is not None
    assert repo.get(owner.id).session_key == owner.session_key


def test_deleting_removes_codes_but_keeps_the_log(repo, owner, clock, connection):
    staff = joined(repo, clock, owner, "erika@example.com")
    repo.delete(staff.id, owner.id)
    assert connection.execute("SELECT COUNT(*) FROM admin_recovery_codes").fetchone()[0] == 10
    assert ("invitation_accepted", str(staff.id), str(staff.id)) in log_of(connection)


# --- Beschädigtes und Schlüssel ---


def test_damaged_account_stays_listed_and_out_of_the_log(repo, owner, clock, connection, caplog):
    staff = joined(repo, clock, owner, "erika@example.com")
    connection.execute("UPDATE admins SET content = 'fsv1:AAAA' WHERE id = ?", (str(staff.id),))
    with caplog.at_level(logging.DEBUG):
        damaged = repo.get(staff.id)
    assert (damaged.name, damaged.email) == (UNREADABLE, "")
    assert repo.find_by_email("") is None
    assert "erika" not in caplog.text.casefold()
    repo.delete(staff.id, owner.id)


def test_contents_are_bound_to_their_account(repo, owner, clock, connection):
    staff = joined(repo, clock, owner, "erika@example.com")
    connection.execute(
        "UPDATE admins SET content = (SELECT content FROM admins WHERE id = ?) WHERE id = ?",
        (str(owner.id), str(staff.id)),
    )
    assert repo.get(staff.id).name == UNREADABLE


@pytest.mark.parametrize("cipher", [None, ContentCipher(b"x" * 32)])
def test_start_refuses_a_missing_or_wrong_key(repo, owner, connection, tmp_path, cipher):
    with pytest.raises(SettingsError, match="DATA_KEY"):
        prepare_storage(connection, AttachmentStore(tmp_path / "attachments", cipher), cipher)


def test_migration_keeps_the_log_and_the_old_factor(tmp_path, clock):
    folder = tmp_path / "old"
    folder.mkdir()
    old = open_connection(folder)
    for version, script in enumerate(database._MIGRATIONS[:6], start=1):
        old.executescript(f"BEGIN;\n{script}\nPRAGMA user_version = {version};\nCOMMIT;")
    old.execute("INSERT INTO audit_log (at, action, subject) VALUES ('2027-01-01', 'x', 'RE-2027-0001')")
    old.execute("INSERT INTO second_factor VALUES (1, 'fsv1:x', 1, '2027-01-01')")
    old.close()
    migrated = connect(folder)
    try:
        assert log_of(migrated) == [("x", "RE-2027-0001", None)]
        factor = SecondFactor(migrated, clock, None, SESSION_SECRET)
        assert factor.is_enabled() and not factor.has_accounts()
        with pytest.raises(sqlite3.IntegrityError, match="unveränderbar"):
            migrated.execute("UPDATE audit_log SET actor = 'y'")
    finally:
        migrated.close()
