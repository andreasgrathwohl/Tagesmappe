"""Datensätze der Schulen und Rechnungsempfänger (reines SQL über stdlib sqlite3).

``content`` ist immer verschlüsseltes JSON (ADR-0031); was SQL ordnen oder prüfen muss, steht in eigenen
Spalten.
"""

import json
import logging
import re
import sqlite3
from collections.abc import Callable
from dataclasses import asdict, fields
from datetime import date, datetime
from uuid import UUID, uuid4

from ..crypto import ContentCipher, DecryptionError, billing_context, school_context
from ..db import truncate_wal, write_transaction
from ..repository import UNREADABLE, _from_iso, _to_iso
from .models import BillingContent, BillingParty, School, SchoolContent, SchoolLicense

logger = logging.getLogger(__name__)


def _split_address(address: object) -> dict[str, str]:
    """Die frühere mehrzeilige Anschrift in Felder; ohne PLZ-Zeile am Ende landet alles im Zusatz."""
    if not isinstance(address, str):
        raise TypeError("Falscher Feldtyp.")
    lines = [line.strip() for line in address.split("\n") if line.strip()]
    place = re.fullmatch(r"([0-9]{5}) (.+)", lines[-1]) if lines else None
    street = postcode = city = ""
    if place:
        postcode, city = place.groups()
        lines.pop()
        street = lines.pop() if lines else ""
    # Das Feld ist im Formular einzeilig; ein Eingabefeld verschluckt Umbrüche
    return {"street": street, "postcode": postcode, "city": city, "address_extra": ", ".join(lines)}


def build_content[T](kind: type[T], data: object) -> T:
    """Aus gelesenem JSON. Unbekannte Schlüssel entfallen; Fehlendes und falsche Typen: ``TypeError``."""
    if not isinstance(data, dict):
        raise TypeError("Kein Objekt.")
    if kind is BillingContent and "address" in data:
        data |= _split_address(data["address"])
    values = {field.name: data[field.name] for field in fields(kind) if field.name in data}
    if any(not isinstance(values[f.name], f.type) for f in fields(kind) if f.name in values):
        raise TypeError("Falscher Feldtyp.")
    return kind(**values)


def _order(content: SchoolContent | BillingContent) -> tuple[bool, str]:
    """Nach Name ohne Rücksicht auf Groß/Klein; Beschädigte ans Ende."""
    return content.name == UNREADABLE, content.name.casefold()


class SchoolRepository:
    """Gehört genau einer Verbindung. Nie zwischen Anfragen teilen."""

    def __init__(
        self, connection: sqlite3.Connection, clock: Callable[[], datetime], cipher: ContentCipher
    ) -> None:
        self._db = connection
        self._clock = clock
        self._cipher = cipher

    def _seal(self, content: SchoolContent | BillingContent, context: str) -> str:
        return self._cipher.encrypt_text(json.dumps(asdict(content), ensure_ascii=False), context)

    def _open[T: (SchoolContent, BillingContent)](self, kind: type[T], value: str, context: str) -> T | None:
        """``None``, wenn der Datensatz beschädigt ist; die Meldung nennt nur die Stelle."""
        try:
            return build_content(kind, json.loads(self._cipher.decrypt_text(value, context)))
        except (DecryptionError, UnicodeDecodeError, json.JSONDecodeError, TypeError):
            logger.error("Datensatz beschädigt (%s).", context)
            return None

    # --- Schulen ---

    def _school(self, row: sqlite3.Row) -> School:
        content = self._open(SchoolContent, row["content"], school_context(row["id"]))
        license = None
        if row["seats"] is not None:
            license = SchoolLicense(
                seats=row["seats"],
                starts_on=date.fromisoformat(row["starts_on"]),
                ends_on=date.fromisoformat(row["ends_on"]),
            )
        return School(
            id=UUID(row["id"]),
            content=content or SchoolContent(name=UNREADABLE),
            billing_party_id=UUID(row["billing_party_id"]) if row["billing_party_id"] else None,
            license=license,
            agreement_on=date.fromisoformat(row["agreement_on"]) if row["agreement_on"] else None,
            blocked_at=_from_iso(row["blocked_at"]) if row["blocked_at"] else None,
            archived_at=_from_iso(row["archived_at"]) if row["archived_at"] else None,
            damaged=content is None,
            request_contact_on=(
                date.fromisoformat(row["request_contact_on"]) if row["request_contact_on"] else None
            ),
        )

    def list_schools(self, *, archived: bool = False) -> list[School]:
        condition = "IS NOT NULL" if archived else "IS NULL"
        rows = self._db.execute(f"SELECT * FROM schools WHERE archived_at {condition}")  # noqa: S608
        return sorted((self._school(row) for row in rows), key=lambda school: _order(school.content))

    def has_schools(self) -> bool:
        """Auch archivierte zählen."""
        return self._db.execute("SELECT 1 FROM schools LIMIT 1").fetchone() is not None

    def has_data(self) -> bool:
        """Ob etwas zu Schulen oder Bestellungen gespeichert ist (Abschnitt der Datenschutz-Seite)."""
        (found,) = self._db.execute(
            "SELECT EXISTS (SELECT 1 FROM schools) OR EXISTS (SELECT 1 FROM billing_parties)"
            " OR EXISTS (SELECT 1 FROM orders) OR EXISTS (SELECT 1 FROM invoices)"
        ).fetchone()
        return bool(found)

    def get_school(self, school_id: UUID) -> School | None:
        row = self._db.execute("SELECT * FROM schools WHERE id = ?", (str(school_id),)).fetchone()
        return self._school(row) if row else None

    def create_school(self, content: SchoolContent, school_id: UUID | None = None) -> School:
        """``school_id`` nur, wenn die Kennung schon feststeht (Annehmen einer Anfrage)."""
        school_id = school_id or uuid4()
        now = _to_iso(self._clock())
        self._db.execute(
            "INSERT INTO schools (id, content, created_at, updated_at) VALUES (?, ?, ?, ?)",
            (str(school_id), self._seal(content, school_context(school_id)), now, now),
        )
        school = self.get_school(school_id)
        assert school is not None  # noqa: S101
        return school

    def _update_school(self, school_id: UUID, assignments: str, *values: object) -> bool:
        """``False``, wenn es die Schule nicht gibt."""
        # assignments kommt nur aus dem eigenen Code, nie von außen
        cursor = self._db.execute(
            f"UPDATE schools SET {assignments}, updated_at = ? WHERE id = ?",  # noqa: S608
            (*values, _to_iso(self._clock()), str(school_id)),
        )
        return cursor.rowcount == 1

    def update_school(self, school_id: UUID, content: SchoolContent) -> None:
        self._update_school(school_id, "content = ?", self._seal(content, school_context(school_id)))

    def set_license(self, school_id: UUID, license: SchoolLicense | None) -> None:
        """``None`` entfernt die Lizenz."""
        values = (None, None, None)
        if license is not None:
            values = (license.seats, license.starts_on.isoformat(), license.ends_on.isoformat())
        self._update_school(school_id, "seats = ?, starts_on = ?, ends_on = ?", *values)

    def set_agreement(self, school_id: UUID, day: date | None) -> None:
        self._update_school(school_id, "agreement_on = ?", day.isoformat() if day else None)

    def set_request_contact(self, school_id: UUID, day: date | None) -> None:
        self._update_school(school_id, "request_contact_on = ?", day.isoformat() if day else None)

    def _set_mark(self, school_id: UUID, column: str, marked: bool) -> None:
        """Zeitstempel setzen oder löschen; erneutes Setzen behält den ersten Zeitpunkt."""
        if marked:
            self._update_school(school_id, f"{column} = COALESCE({column}, ?)", _to_iso(self._clock()))
        else:
            self._update_school(school_id, f"{column} = NULL")

    def set_blocked(self, school_id: UUID, blocked: bool) -> None:
        self._set_mark(school_id, "blocked_at", blocked)

    def set_archived(self, school_id: UUID, archived: bool) -> None:
        self._set_mark(school_id, "archived_at", archived)

    def delete_school(self, school_id: UUID, *, party_id: UUID | None = None) -> bool:
        """Samt ihren Aufträgen; ``sqlite3.IntegrityError`` mit Rechnung, dann bleibt alles.

        ``party_id``: Diesen Empfänger mitlöschen. Er bleibt (``False``), wenn er nicht oder nicht allein zu
        dieser Schule gehört.
        """
        with write_transaction(self._db):
            # Aufträge und Rechnungen nennen nur die Schule; ohne andere Schule braucht ihn also nichts mehr
            shared = self._db.execute(
                "SELECT COUNT(*) FILTER (WHERE id = ?1) <> 1 OR COUNT(*) <> 1 FROM schools"
                " WHERE billing_party_id = ?2",
                (str(school_id), str(party_id)),
            ).fetchone()[0]
            self._db.execute("DELETE FROM orders WHERE school_id = ?", (str(school_id),))
            self._db.execute("DELETE FROM schools WHERE id = ?", (str(school_id),))
            deletes_party = party_id is not None and not shared
            if deletes_party:
                self._db.execute("DELETE FROM billing_parties WHERE id = ?", (str(party_id),))
        truncate_wal(self._db)  # ist gerade belegt, holt es der tägliche Aufräumlauf nach
        return deletes_party

    def set_billing_party(self, school_id: UUID, party_id: UUID | None) -> bool:
        """``False`` ohne diese Schule; ``sqlite3.IntegrityError`` ohne diesen Empfänger."""
        return self._update_school(school_id, "billing_party_id = ?", str(party_id) if party_id else None)

    # --- Rechnungsempfänger ---

    def _billing_party(self, row: sqlite3.Row) -> BillingParty:
        content = self._open(BillingContent, row["content"], billing_context(row["id"]))
        return BillingParty(id=UUID(row["id"]), content=content or BillingContent(name=UNREADABLE))

    def list_billing_parties(self) -> list[BillingParty]:
        rows = self._db.execute("SELECT * FROM billing_parties")
        return sorted((self._billing_party(row) for row in rows), key=lambda party: _order(party.content))

    def has_billing_parties(self) -> bool:
        return self._db.execute("SELECT 1 FROM billing_parties LIMIT 1").fetchone() is not None

    def get_billing_party(self, party_id: UUID) -> BillingParty | None:
        row = self._db.execute("SELECT * FROM billing_parties WHERE id = ?", (str(party_id),)).fetchone()
        return self._billing_party(row) if row else None

    def is_party_older(self, school_id: UUID) -> bool:
        """Ob es den Empfänger der Schule schon vor ihr gab; dann kam er nicht mit ihrer Anfrage."""
        row = self._db.execute(
            "SELECT billing_parties.created_at < schools.created_at FROM schools"
            " JOIN billing_parties ON billing_parties.id = billing_party_id WHERE schools.id = ?",
            (str(school_id),),
        ).fetchone()
        return row is not None and row[0] == 1

    def create_billing_party(self, content: BillingContent) -> BillingParty:
        party_id = uuid4()
        now = _to_iso(self._clock())
        self._db.execute(
            "INSERT INTO billing_parties (id, content, created_at, updated_at) VALUES (?, ?, ?, ?)",
            (str(party_id), self._seal(content, billing_context(party_id)), now, now),
        )
        return BillingParty(id=party_id, content=content)

    def create_assigned_billing_party(self, school_id: UUID, content: BillingContent) -> BillingParty | None:
        """Anlegen und der Schule zuordnen; ``None`` ohne diese Schule, dann bleibt auch kein Empfänger."""
        self._db.execute("BEGIN IMMEDIATE")
        try:
            party = self.create_billing_party(content)
            assigned = self.set_billing_party(school_id, party.id)
            self._db.execute("COMMIT" if assigned else "ROLLBACK")
        except BaseException:
            self._db.execute("ROLLBACK")
            raise
        return party if assigned else None

    def update_billing_party(self, party_id: UUID, content: BillingContent) -> None:
        self._db.execute(
            "UPDATE billing_parties SET content = ?, updated_at = ? WHERE id = ?",
            (self._seal(content, billing_context(party_id)), _to_iso(self._clock()), str(party_id)),
        )

    def delete_billing_party(self, party_id: UUID) -> None:
        """``sqlite3.IntegrityError``, solange eine Schule darauf zeigt (auch eine archivierte)."""
        self._db.execute("DELETE FROM billing_parties WHERE id = ?", (str(party_id),))
        truncate_wal(self._db)
