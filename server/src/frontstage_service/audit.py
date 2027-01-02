"""Protokoll ``audit_log``: wer wann was getan hat, nur mit Nummern und Kennungen, nie mit Namen."""

import json
import sqlite3
from collections.abc import Collection
from dataclasses import dataclass
from datetime import datetime
from uuid import UUID

from .repository import _from_iso, _to_iso


@dataclass(frozen=True)
class AuditEntry:
    at: datetime
    action: str
    subject: str
    # Kennung des Kontos; leer aus der Zeit vor den Konten und bei Befehlen am Server
    actor: str | None = None


def write_log(
    connection: sqlite3.Connection, now: datetime, action: str, subject: str, actor: UUID | None
) -> None:
    """``subject`` ist eine Nummer oder Kennung, nie ein Name, Betrag oder eine Adresse."""
    connection.execute(
        "INSERT INTO audit_log (at, action, subject, actor) VALUES (?, ?, ?, ?)",
        (_to_iso(now), action, subject, str(actor) if actor else None),
    )


def read_log(
    connection: sqlite3.Connection,
    limit: int,
    *,
    subject: str | None = None,
    actions: Collection[str] | None = None,
) -> list[AuditEntry]:
    """Neueste zuerst; ``actions`` beschränkt auf diese Vorgänge."""
    rows = connection.execute(
        "SELECT at, action, subject, actor FROM audit_log WHERE (?1 IS NULL OR subject = ?1)"
        " AND (?2 IS NULL OR action IN (SELECT value FROM json_each(?2)))"
        " ORDER BY id DESC LIMIT ?3",
        (subject, None if actions is None else json.dumps(list(actions)), limit),
    )
    return [AuditEntry(_from_iso(row["at"]), row["action"], row["subject"], row["actor"]) for row in rows]
