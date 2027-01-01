"""Datensätze der Schulanfragen (reines SQL über stdlib sqlite3); ``content`` ist verschlüsseltes JSON."""

import json
import logging
import sqlite3
from collections.abc import Callable
from dataclasses import asdict, replace
from datetime import date, datetime
from uuid import UUID

from ..crypto import ContentCipher, DecryptionError, school_request_context
from ..db import truncate_wal, write_transaction
from ..repository import _from_iso, _to_iso
from ..schools.models import BillingContent, SchoolContent, berlin_today
from ..schools.repository import SchoolRepository, build_content
from .models import MAX_OPEN_REQUESTS, RequestContent, SchoolRequest, accepted_school_id, retention_ends_on

logger = logging.getLogger(__name__)

# Schulen aus Anfragen ohne Bestellung. Als Bestellung zählt nur ein angenommener Auftrag, ein Beleg oder eine
# Lizenz; Entwürfe, Angebote und Abgelehntes halten die Löschfrist nicht an.
_UNORDERED = """
    FROM schools WHERE request_contact_on IS NOT NULL AND seats IS NULL
    AND NOT EXISTS (
        SELECT 1 FROM orders WHERE school_id = schools.id AND status IN ('confirmed', 'invoiced')
    )
    AND NOT EXISTS (SELECT 1 FROM invoices WHERE school_id = schools.id)
"""
# Rechnungsempfänger ohne Schule: Sie bleiben übrig, wenn die Schule ohne sie gelöscht oder ihr ein anderer
# zugeordnet wurde. Ob so einer aus einer Anfrage stammt, steht nirgends; war das Formular je eingeschaltet,
# gilt er als einer. Aufträge und Belege hängen an der Schule, darum braucht ihn keiner mehr.
_LEFTOVER_PARTIES = """
    FROM billing_parties WHERE EXISTS (SELECT 1 FROM school_request_settings)
    AND NOT EXISTS (SELECT 1 FROM schools WHERE billing_party_id = billing_parties.id)
"""


def _serialize(content: RequestContent) -> str:
    return json.dumps(asdict(content), ensure_ascii=False)


def _parse(plain: str) -> RequestContent:
    data = json.loads(plain)
    if isinstance(data, dict) and data.get("billing") is not None:
        data["billing"] = build_content(BillingContent, data["billing"])
    return build_content(RequestContent, data)


def new_billing_party(content: RequestContent) -> BillingContent | None:
    """Der Empfänger, den das Annehmen anlegt; ``None`` ohne Anschrift.

    Mit „Rechnung per E-Mail“ gilt ohne eigene Adresse die der Ansprechperson.
    """
    billing = content.billing
    if billing is None or not billing.address_lines:
        return None
    if billing.accepts_electronic and not billing.email:
        return replace(billing, email=content.contact_email)
    return billing


def _school_note(content: RequestContent) -> str:
    """Zahl der Codes und Nachricht; die Anfrage selbst gibt es nach dem Annehmen nicht mehr."""
    seats = f"Angefragt: {content.seats} {'Code' if content.seats == 1 else 'Codes'}"
    if content.billing and content.billing.accepts_electronic and not content.billing.address_lines:
        seats += "\nRechnung per E-Mail ist in Ordnung; eine Rechnungsanschrift fehlt noch."
    return f"{seats}\n\n{content.message}" if content.message else seats


def new_school(content: RequestContent) -> SchoolContent:
    """Die Schule, die das Annehmen anlegt."""
    return SchoolContent(
        name=content.school_name,
        city=content.city,
        contact_name=content.contact_name,
        contact_email=content.contact_email,
        note=_school_note(content),
    )


class SchoolRequestRepository:
    """Gehört genau einer Verbindung. Nie zwischen Anfragen teilen."""

    def __init__(
        self, connection: sqlite3.Connection, clock: Callable[[], datetime], cipher: ContentCipher
    ) -> None:
        self._db = connection
        self._clock = clock
        self._cipher = cipher

    # --- Schalter „Anfragen annehmen“ ---

    def is_open(self) -> bool:
        """Ohne Eintrag aus."""
        row = self._db.execute("SELECT is_open FROM school_request_settings").fetchone()
        return row is not None and row["is_open"] == 1

    def set_open(self, is_open: bool) -> None:
        self._db.execute(
            "INSERT INTO school_request_settings (id, is_open) VALUES (1, ?)"
            " ON CONFLICT (id) DO UPDATE SET is_open = excluded.is_open",
            (int(is_open),),
        )

    # --- Anfragen ---

    def _request(self, row: sqlite3.Row) -> SchoolRequest:
        context = school_request_context(row["id"])
        try:
            content = _parse(self._cipher.decrypt_text(row["content"], context))
        except (DecryptionError, UnicodeDecodeError, json.JSONDecodeError, TypeError):
            # Nur die Stelle, nie den Inhalt
            logger.error("Datensatz beschädigt (%s).", context)
            content = None
        return SchoolRequest(
            id=UUID(row["id"]),
            content=content,
            created_at=_from_iso(row["created_at"]),
            last_contact_on=date.fromisoformat(row["last_contact_on"]),
        )

    def list(self) -> list[SchoolRequest]:
        """Älteste zuerst."""
        rows = self._db.execute("SELECT * FROM school_requests ORDER BY created_at, rowid").fetchall()
        return [self._request(row) for row in rows]

    def get(self, request_id: UUID) -> SchoolRequest | None:
        row = self._db.execute("SELECT * FROM school_requests WHERE id = ?", (str(request_id),)).fetchone()
        return self._request(row) if row else None

    def count(self) -> int:
        return self._db.execute("SELECT COUNT(*) FROM school_requests").fetchone()[0]

    def has_data(self) -> bool:
        """Ob es noch Angaben aus Anfragen geben kann, die nicht zu einer Bestellung gehören.

        Dazu zählen auch übrig gebliebene Rechnungsempfänger (``count_leftover_parties``). Lieber sagt die
        Datenschutz-Seite zu viel als zu wenig.
        """
        (found,) = self._db.execute(
            f"SELECT EXISTS (SELECT 1 FROM school_requests) OR EXISTS (SELECT 1 {_UNORDERED})"  # noqa: S608
            f" OR EXISTS (SELECT 1 {_LEFTOVER_PARTIES})"
        ).fetchone()
        return bool(found)

    def count_leftover_parties(self) -> int:
        """Rechnungsempfänger ohne Schule; 0, solange das Formular nie eingeschaltet war."""
        return self._db.execute(f"SELECT COUNT(*) {_LEFTOVER_PARTIES}").fetchone()[0]  # noqa: S608

    def unordered_schools(self) -> dict[UUID, date]:
        """Angenommene Schulen ohne Bestellung mit dem letzten Kontakt, auch archivierte; eilige zuerst."""
        rows = self._db.execute(f"SELECT id, request_contact_on {_UNORDERED} ORDER BY request_contact_on")  # noqa: S608
        return {UUID(row["id"]): date.fromisoformat(row["request_contact_on"]) for row in rows}

    def _is_used(self, request_id: UUID) -> bool:
        """Ob es zu diesem Formular schon eine Anfrage gibt oder die Schule, die daraus wurde."""
        school_id = str(accepted_school_id(request_id))
        return (
            self._db.execute(
                "SELECT EXISTS (SELECT 1 FROM school_requests WHERE id = ?)"
                " OR EXISTS (SELECT 1 FROM schools WHERE id = ?)",
                (str(request_id), school_id),
            ).fetchone()[0]
            == 1
        )

    def _changed_id(self, request_id: UUID, content: RequestContent) -> UUID:
        """Kennung, wenn die des Formulars schon mit anderem Inhalt vergeben ist.

        Aus Formular und Inhalt abgeleitet, damit eine Wiederholung sie ohne Suche wiederfindet; mit dem
        Schlüssel, weil sie lesbar in der Datenbank steht.
        """
        digest = self._cipher.digest(_serialize(content).encode(), f"school_request:{request_id}:changed")
        return UUID(bytes=digest[:16], version=5)

    def is_stored(self, request_id: UUID, content: RequestContent) -> bool:
        """Ob dieses Formular mit diesem Inhalt schon angekommen ist (Neuladen, zweiter Klick).

        Öffnet höchstens einen Datensatz: Wiederholungen dürfen auch bei vielen Anfragen nichts aufhalten.
        """
        first = self.get(request_id)
        if first is not None and first.content == content:
            return True
        return self._is_used(self._changed_id(request_id, content))

    def add(self, request_id: UUID, content: RequestContent) -> bool:
        """``False``, wenn schon ``MAX_OPEN_REQUESTS`` offen sind.

        ``request_id`` ist die Einmal-Kennung des Formulars: Erneutes Absenden legt nichts Zweites an. Mit
        geändertem Inhalt (zurück, korrigiert, erneut gesendet) entsteht eine eigene Anfrage; so geht nichts
        verloren, und niemand überschreibt Vorhandenes.
        """
        with write_transaction(self._db):
            if self.is_stored(request_id, content):
                return True
            if self._is_used(request_id):
                request_id = self._changed_id(request_id, content)
            if self.count() >= MAX_OPEN_REQUESTS:
                return False
            now = self._clock()
            sealed = self._cipher.encrypt_text(_serialize(content), school_request_context(request_id))
            self._db.execute(
                "INSERT INTO school_requests (id, content, created_at, last_contact_on) VALUES (?, ?, ?, ?)",
                (str(request_id), sealed, _to_iso(now), berlin_today(now).isoformat()),
            )
        return True

    def touch(self, request_id: UUID, day: date) -> bool:
        """Letzter Kontakt an diesem Tag; die Löschfrist zählt ab da. ``False`` ohne diese Anfrage."""
        cursor = self._db.execute(
            "UPDATE school_requests SET last_contact_on = ? WHERE id = ?", (day.isoformat(), str(request_id))
        )
        return cursor.rowcount == 1

    def _delete(self, request_id: UUID) -> bool:
        cursor = self._db.execute("DELETE FROM school_requests WHERE id = ?", (str(request_id),))
        return cursor.rowcount == 1

    def delete(self, request_id: UUID) -> bool:
        """``False``, wenn sie schon weg ist."""
        deleted = self._delete(request_id)
        truncate_wal(self._db)  # ist gerade belegt, holt es der tägliche Aufräumlauf nach
        return deleted

    def accept(self, request_id: UUID) -> UUID | None:
        """Macht daraus Schule und Rechnungsempfänger und löscht die Anfrage, alles oder nichts.

        Gibt die Kennung der Schule zurück (``accepted_school_id``); ``None``, wenn die Anfrage schon
        weg oder beschädigt ist.
        """
        schools = SchoolRepository(self._db, self._clock, self._cipher)
        with write_transaction(self._db):
            request = self.get(request_id)
            if request is None or request.content is None:
                return None
            content = request.content
            school = schools.create_school(new_school(content), accepted_school_id(request_id))
            schools.set_request_contact(school.id, request.last_contact_on)
            if (billing := new_billing_party(content)) is not None:
                party = schools.create_billing_party(billing)
                schools.set_billing_party(school.id, party.id)
            self._delete(request_id)
        truncate_wal(self._db)
        return school.id

    def delete_expired(self, today: date) -> int:
        """Löscht, was länger als die Frist ohne Kontakt ist; das WAL leert der Aufrufer."""
        with write_transaction(self._db):
            rows = self._db.execute("SELECT id, last_contact_on FROM school_requests").fetchall()
            expired = [
                UUID(row["id"])
                for row in rows
                if retention_ends_on(date.fromisoformat(row["last_contact_on"])) < today
            ]
            for request_id in expired:
                self._delete(request_id)
        return len(expired)
