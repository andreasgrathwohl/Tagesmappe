"""Konten, Rollen und Links der Verwaltung."""

from dataclasses import dataclass, field
from datetime import datetime, timedelta
from enum import StrEnum
from uuid import UUID

MAX_ACCOUNTS = 50
LINK_LIFETIME = timedelta(hours=48)


class Role(StrEnum):
    owner = "owner"
    staff = "staff"


class LinkKind(StrEnum):
    invite = "invite"
    reset = "reset"


@dataclass(frozen=True)
class Admin:
    """``name`` und ``email`` nie in Logs; ``email`` ist leer, wenn der Datensatz beschädigt ist."""

    id: UUID
    name: str = field(repr=False)
    email: str = field(repr=False)
    role: Role
    password_hash: str = field(repr=False)
    session_key: str = field(repr=False)
    blocked_at: datetime | None
    created_at: datetime
    last_login_at: datetime | None

    @property
    def is_owner(self) -> bool:
        return self.role is Role.owner


@dataclass(frozen=True)
class AccessLink:
    """Einladung (``email``, ``role``) oder Zurücksetzen eines Kontos (``admin_id``)."""

    id: UUID
    kind: LinkKind
    admin_id: UUID | None
    email: str = field(repr=False)
    role: Role
    expires_at: datetime


class AccountError(Exception):
    """Die Änderung ist nicht erlaubt; gespeichert wurde nichts."""


class AccountsExist(AccountError):
    """Das erste Konto gibt es schon."""


class EmailTaken(AccountError):
    """Die Adresse gehört zu einem Konto oder einer offenen Einladung."""


class TooManyAccounts(AccountError):
    """``MAX_ACCOUNTS`` ist erreicht, offene Einladungen mitgezählt."""


class LastOwner(AccountError):
    """Danach gäbe es keinen Inhaber mehr, der sich anmelden kann."""


class NotAllowed(AccountError):
    """Wer handelt, ist inzwischen kein Inhaber mehr oder gesperrt."""


class OwnAccount(AccountError):
    """Am eigenen Konto geht das nicht."""


class LinkInvalid(AccountError):
    """Unbekannt, abgelaufen, zurückgezogen oder schon benutzt."""


class WrongCode(AccountError):
    """Der Code passt nicht zum neuen Schlüssel."""
