"""Datenmodelle des Rückmeldedienstes (Vertrag mit der App, Teilplan 11 und 12)."""

from dataclasses import dataclass
from datetime import date, datetime
from enum import StrEnum
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator

from .usage_metrics import week_monday


class FeedbackKind(StrEnum):
    idea = "idea"
    issue = "issue"


class FeedbackStatus(StrEnum):
    new = "new"
    in_progress = "inProgress"
    done = "done"
    rejected = "rejected"


class DeviceInfoIn(BaseModel):
    """Geräteangaben, die die App freiwillig mitsendet (Feldnamen wörtlich wie im Vertrag)."""

    model_config = ConfigDict(extra="forbid")

    appVersion: str  # noqa: N815
    build: str
    systemName: str  # noqa: N815
    systemVersion: str  # noqa: N815
    modelIdentifier: str  # noqa: N815
    dataLocation: Literal["iCloud", "oneDrive"]  # noqa: N815
    baseTone: Literal["warm", "system", "cool", "petrol"]  # noqa: N815
    accent: Annotated[str, Field(pattern=r"^#[0-9A-F]{6}$")] | None
    appearanceMode: Literal["system", "light", "dark"]  # noqa: N815
    isUnlocked: bool  # noqa: N815
    languageCode: Annotated[str, Field(max_length=8)]  # noqa: N815


# Rohwert von HelpTopic der App. Bewusst keine feste Liste: Die App bekommt neue Themen schneller als
# der Dienst ein Update, und eine abgelehnte Rückmeldung ginge verloren (0.1.1: Sitzplan, Notenschlüssel
# und Arbeitszeit wurden mit 422 abgelehnt).
# Geprüft wird nur die Form eines Swift-Bezeichners in Kleinbuchstaben-Kamelschreibweise.
HelpTopic = Annotated[str, Field(pattern=r"^[a-z][A-Za-z]{0,39}$")]


class FeedbackIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    clientDraftId: UUID  # noqa: N815
    kind: FeedbackKind
    text: Annotated[str, Field(min_length=1, max_length=10_000)]
    topic: HelpTopic | None
    appVersion: Annotated[str, Field(max_length=32)]  # noqa: N815
    deviceInfo: DeviceInfoIn | None  # noqa: N815

    @field_validator("text")
    @classmethod
    def _text_not_blank(cls, value: str) -> str:
        # Wie die App (canSend): mindestens ein Zeichen außer Leerraum. Gespeichert wird der Text unverändert.
        if not value.strip():
            raise ValueError("Der Text besteht nur aus Leerraum.")
        return value


class UsageIn(BaseModel):
    """Nutzungsdaten einer Woche (ADR-0029). Unbekannte Felder werden abgelehnt, unbekannte Zählernamen beim
    Speichern übergangen: Die App kennt neue Zähler womöglich vor dem Dienst, und ein 422 verlöre die Woche.
    """

    # ``schema`` heißt eine alte Methode von BaseModel; daher anderer Name mit Alias
    model_config = ConfigDict(extra="forbid")

    schema_version: Annotated[Literal[1], Field(alias="schema")]
    batch: UUID
    week: str
    platform: Literal["ipad", "mac", "iphone"]
    appVersion: Annotated[str, Field(pattern=r"^[0-9]{1,3}(\.[0-9]{1,3}){1,2}$")]  # noqa: N815
    counts: Annotated[
        dict[Annotated[str, Field(pattern=r"^[A-Za-z.]{1,64}$")], Literal["1-2", "3-9", "10+"]],
        Field(min_length=1, max_length=100),
    ]

    @field_validator("week")
    @classmethod
    def _week_exists(cls, value: str) -> str:
        week_monday(value)
        return value


class Receipt(BaseModel):
    id: UUID
    reference: str


@dataclass(frozen=True)
class FeedbackRecord:
    id: UUID
    client_draft_id: UUID
    reference: str
    received_at: datetime
    kind: FeedbackKind
    text: str
    topic: str | None
    app_version: str
    device_info: dict | None
    status: FeedbackStatus
    note: str
    attachment_count: int
    updated_at: datetime


@dataclass(frozen=True)
class FeedbackFilter:
    kind: FeedbackKind | None = None
    status: FeedbackStatus | None = None
    since: date | None = None
    until: date | None = None  # einschließlich; Kalendertage in Europe/Berlin
