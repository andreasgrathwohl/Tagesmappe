"""Datensätze der Schulanfragen (reines SQL über stdlib sqlite3); ``content`` ist verschlüsseltes JSON."""

import json
import logging
import sqlite3
from collections.abc import Callable
from dataclasses import asdict, replace
from datetime import date, datetime
from uuid import UUID, uuid4

from ..crypto import ContentCipher, DecryptionError, school_request_context
from ..db import truncate_wal, write_transaction
from ..repository import _from_iso, _to_iso
from ..schools.models import BillingContent, SchoolContent, berlin_today
from ..schools.repository import SchoolRepository, build_content
from .models import MAX_OPEN_REQUESTS, RequestContent, SchoolRequest, retention_ends_on

logger = logging.getLogger(__name__)


def _parse(plain: str) -> RequestContent:
    data = json.loads(plain)
    if isinstance(data, dict) and data.get("billing") is not None:
        data["billing"] = build_content(BillingContent, data["billing"])
    return build_content(RequestContent, data)


def _billing_party(content: RequestContent) -> BillingContent | None:
    """``None`` ohne Anschrift. Mit „Rechnung per E-Mail“ gilt ohne eigene Adresse die der Ansprechperson."""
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
        """Ob es noch Angaben aus Anfragen gibt, deren Löschfrist ohne Bestellung läuft.

        Auch angenommene zählen, solange die Schule weder Auftrag noch Lizenz hat.
        """
        (found,) = self._db.execute(
            "SELECT EXISTS (SELECT 1 FROM school_requests) OR EXISTS ("
            " SELECT 1 FROM schools WHERE request_contact_on IS NOT NULL AND seats IS NULL"
            " AND NOT EXISTS (SELECT 1 FROM orders WHERE school_id = schools.id))"
        ).fetchone()
        return bool(found)

    def is_stored(self, request_id: UUID, content: RequestContent) -> bool:
        """Ob dieses Formular mit diesem Inhalt schon angekommen ist (Neuladen, zweiter Klick)."""
        return self.get(request_id) is not None and any(request.content == content for request in self.list())

    def add(self, request_id: UUID, content: RequestContent) -> bool:
        """``False``, wenn schon ``MAX_OPEN_REQUESTS`` offen sind.

        ``request_id`` ist die Einmal-Kennung des Formulars: Erneutes Absenden legt nichts Zweites an. Mit
        geändertem Inhalt (zurück, korrigiert, erneut gesendet) entsteht eine eigene Anfrage; so geht nichts
        verloren, und niemand überschreibt Vorhandenes.
        """
        with write_transaction(self._db):
            if self.is_stored(request_id, content):
                return True
            if self.get(request_id) is not None:
                request_id = uuid4()
            if self.count() >= MAX_OPEN_REQUESTS:
                return False
            now = self._clock()
            sealed = self._cipher.encrypt_text(
                json.dumps(asdict(content), ensure_ascii=False), school_request_context(request_id)
            )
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

        Gibt die Kennung der Schule zurück; ``None``, wenn die Anfrage schon weg oder beschädigt ist.
        """
        schools = SchoolRepository(self._db, self._clock, self._cipher)
        with write_transaction(self._db):
            request = self.get(request_id)
            if request is None or request.content is None:
                return None
            content = request.content
            school = schools.create_school(
                SchoolContent(
                    name=content.school_name,
                    city=content.city,
                    contact_name=content.contact_name,
                    contact_email=content.contact_email,
                    note=_school_note(content),
                )
            )
            schools.set_request_contact(school.id, request.last_contact_on)
            if (billing := _billing_party(content)) is not None:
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
