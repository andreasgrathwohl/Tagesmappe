"""Konten im Betrieb: Verlauf mit Person, Notfallbefehl und Rücksicherung (FR-18.10)."""

import base64
import os
import re
from contextlib import closing
from dataclasses import replace

import pytest
from accounts import PASSWORD, add_owner, add_person, admins_of, log_in, logged_in, new_browser
from test_invoice_repository import issued

from frontstage_service import reset_admin_access, reset_second_factor, restore_backup
from frontstage_service.admins.models import Role
from frontstage_service.backup import write_backup
from frontstage_service.db import open_connection
from frontstage_service.invoices.repository import InvoiceRepository
from frontstage_service.schools.models import SchoolContent
from frontstage_service.schools.repository import SchoolRepository


@pytest.fixture
def settings(settings):
    return replace(settings, data_key=os.urandom(32))


@pytest.fixture
def owner(client, clock):
    return add_owner(client.app, clock)


@pytest.fixture
def boss(client, clock, owner):
    return log_in(client.app, clock, owner)


@pytest.fixture
def server(settings, monkeypatch):
    """Umgebung eines Befehls am Server."""
    monkeypatch.setenv("DATA_DIR", str(settings.data_dir))
    monkeypatch.setenv("DATA_KEY", base64.b64encode(settings.data_key).decode())


# --- Verlauf ---


def test_invoice_history_names_the_person(client, clock, owner, boss):
    person = add_person(client.app, clock, owner)
    state = client.app.state
    school = SchoolRepository(state.connection, clock, state.cipher).create_school(
        SchoolContent(name="Musterschule")
    )
    invoice = issued(InvoiceRepository(state.connection, clock, state.cipher, lambda: person.id), school)
    path = f"/admin/invoices/{invoice.id}"
    assert "Uhr · Erika Muster" in boss.get(path).text
    admins_of(client.app).delete(person.id, owner.id)
    page = boss.get(path).text
    assert "Uhr · gelöschtes Konto" in page and "Erika Muster" not in page


def test_settings_history_names_the_person(client, clock, owner, boss):
    state = client.app.state
    InvoiceRepository(state.connection, clock, state.cipher, lambda: owner.id).set_due_days(30)
    assert "Uhr · Max Mustermann" in boss.get("/admin/settings/billing").text
    dump = "\n".join(
        tuple(map(str, row)).__str__() for row in state.connection.execute("SELECT * FROM audit_log")
    )
    assert str(owner.id) in dump and "Mustermann" not in dump and "max@" not in dump


# --- Notfallbefehl ---


def test_emergency_link_for_the_only_owner(client, clock, owner, boss, server, capsys):
    client.app.state.connection.execute("UPDATE admins SET blocked_at = '2027-01-01T00:00:00+00:00'")
    assert reset_admin_access.main([]) == 0
    path = re.search(r"^/admin/invite/\S{43}$", capsys.readouterr().out, re.MULTILINE).group()
    assert admins_of(client.app).get(owner.id).blocked_at is None
    page = new_browser(client.app).get(path, follow_redirects=True)
    assert page.status_code == 200 and "Zugang erneuern" in page.text
    assert (
        "am Server erstellt: Max Mustermann"
        in log_in(client.app, clock, owner).get("/admin/settings/accounts").text
    )


def test_emergency_link_asks_which_owner(client, clock, owner, server, capsys):
    add_person(client.app, clock, owner, Role.owner)
    add_person(client.app, clock, owner, email="uwe@example.com")
    assert reset_admin_access.main([]) == 1
    output = capsys.readouterr()
    assert "--email" in output.err and "@example.com" not in output.err.replace("name@example.com", "")
    for wrong in ("uwe@example.com", "niemand@example.com"):  # Mitarbeit zählt nicht
        assert reset_admin_access.main(["--email", wrong]) == 1
    assert capsys.readouterr().out == ""
    assert reset_admin_access.main(["--email", "ERIKA@example.com"]) == 0
    assert "/admin/invite/" in capsys.readouterr().out


def test_emergency_command_explains_itself(client, server, tmp_path, monkeypatch, capsys):
    assert reset_admin_access.main([]) == 1
    assert "noch keine Konten" in capsys.readouterr().err
    assert reset_admin_access.main(["max@example.com"]) == 1
    assert "Aufruf" in capsys.readouterr().err
    monkeypatch.delenv("DATA_KEY")
    assert reset_admin_access.main([]) == 1
    assert "DATA_KEY fehlt" in capsys.readouterr().err
    monkeypatch.setenv("DATA_DIR", str(tmp_path / "leer"))
    assert reset_admin_access.main([]) == 1
    assert "Keine Datenbank gefunden" in capsys.readouterr().err and not (tmp_path / "leer").exists()


def test_old_command_points_to_the_new_one(client, owner, server, capsys):
    assert reset_second_factor.main() == 1
    output = capsys.readouterr()
    assert output.out == "" and "reset_admin_access" in output.err


# --- Rücksicherung ---


def test_restore_blocks_staff_and_open_links(client, clock, owner, boss, server, tmp_path, capsys):
    person, admins = add_person(client.app, clock, owner), admins_of(client.app)
    admins.invite("uwe@example.com", Role.owner, owner.id)
    before = admins.get(owner.id)
    state, folder = client.app.state, tmp_path / "sicherung"
    folder.mkdir()
    path = write_backup(state.connection, state.cipher, folder, clock())
    assert restore_backup.main([str(path), str(tmp_path / "ziel")]) == 0
    output = capsys.readouterr().out
    assert "Konten: 1 Inhaber, 1 Mitarbeit." in output and "Mustermann" not in output
    with closing(open_connection(tmp_path / "ziel")) as restored:
        admins._db = restored
        assert admins.get(person.id).blocked_at is not None
        after = admins.get(owner.id)
        assert after.blocked_at is None and after.session_key != before.session_key
        assert restored.execute("SELECT COUNT(*) FROM admin_links").fetchone()[0] == 0
    assert logged_in(boss) and PASSWORD not in output  # der laufende Dienst bleibt unberührt


@pytest.mark.parametrize("old", [True, False])
def test_restore_without_accounts(client, clock, server, tmp_path, capsys, old):
    state = client.app.state
    if old:  # Sicherung aus der Zeit vor den Konten
        for table in ("admin_links", "admin_recovery_codes", "admins"):
            state.connection.execute(f"DROP TABLE {table}")
    (tmp_path / "sicherung").mkdir()
    path = write_backup(state.connection, state.cipher, tmp_path / "sicherung", clock())
    assert restore_backup.main([str(path), str(tmp_path / "ziel")]) == 0
    assert "keine Konten" in capsys.readouterr().out
