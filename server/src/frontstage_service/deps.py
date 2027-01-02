"""Abhängigkeiten der Routen: was ``create_app`` in ``app.state`` ablegt, dazu die Verbindung je Anfrage."""

from collections.abc import Iterator
from typing import Annotated
from uuid import UUID

from fastapi import Depends, Request

from .admin.auth import current_admin
from .admins.repository import AdminRepository
from .attachments import AttachmentStore
from .db import open_connection
from .invoices.repository import InvoiceRepository
from .ratelimit import SlidingWindowLimiter
from .repository import FeedbackRepository
from .school_requests.repository import SchoolRequestRepository
from .schools.repository import SchoolRepository
from .second_factor import SecondFactor
from .settings import Settings
from .usage_repository import UsageRepository


def get_settings(request: Request) -> Settings:
    return request.app.state.settings


def get_repository(request: Request) -> Iterator[FeedbackRepository]:
    """Je Anfrage eine eigene Verbindung samt Repository; danach geschlossen.

    Eine geteilte Verbindung ließe die Anweisungen paralleler Anfragen in fremde Transaktionen
    laufen: Ein ROLLBACK dort nähme eine bereits bestätigte Änderung mit.
    """
    connection = open_connection(request.app.state.settings.data_dir)
    try:
        yield FeedbackRepository(connection, request.app.state.clock, request.app.state.cipher)
    finally:
        connection.close()


def get_usage_repository(request: Request) -> Iterator[UsageRepository]:
    connection = open_connection(request.app.state.settings.data_dir)
    try:
        yield UsageRepository(connection, request.app.state.clock)
    finally:
        connection.close()


def get_school_repository(request: Request) -> Iterator[SchoolRepository | None]:
    """``None`` ohne ``DATA_KEY``: Schulen werden nie unverschlüsselt gespeichert."""
    cipher = request.app.state.cipher
    if cipher is None:
        yield None
        return
    connection = open_connection(request.app.state.settings.data_dir)
    try:
        yield SchoolRepository(connection, request.app.state.clock, cipher)
    finally:
        connection.close()


def get_school_request_repository(request: Request) -> Iterator[SchoolRequestRepository | None]:
    """``None`` ohne ``DATA_KEY``: Anfragen werden nie unverschlüsselt gespeichert."""
    cipher = request.app.state.cipher
    if cipher is None:
        yield None
        return
    connection = open_connection(request.app.state.settings.data_dir)
    try:
        yield SchoolRequestRepository(connection, request.app.state.clock, cipher)
    finally:
        connection.close()


def _actor(request: Request) -> UUID | None:
    admin = current_admin(request)
    return admin.id if admin else None


def get_invoice_repository(request: Request) -> Iterator[InvoiceRepository | None]:
    """``None`` ohne ``DATA_KEY``: Rechnungen werden nie unverschlüsselt gespeichert."""
    cipher = request.app.state.cipher
    if cipher is None:
        yield None
        return
    connection = open_connection(request.app.state.settings.data_dir)
    try:
        yield InvoiceRepository(connection, request.app.state.clock, cipher, lambda: _actor(request))
    finally:
        connection.close()


def get_second_factor(request: Request) -> Iterator[SecondFactor]:
    """Auch ohne ``DATA_KEY``: Ob der Faktor eingeschaltet ist, muss immer feststellbar sein."""
    state = request.app.state
    connection = open_connection(state.settings.data_dir)
    try:
        yield SecondFactor(connection, state.clock, state.cipher, state.settings.session_secret)
    finally:
        connection.close()


def get_admin_repository(request: Request) -> Iterator[AdminRepository | None]:
    """``None`` ohne ``DATA_KEY``: Namen und Geheimnisse werden nie unverschlüsselt gespeichert."""
    state = request.app.state
    if state.cipher is None:
        yield None
        return
    connection = open_connection(state.settings.data_dir)
    try:
        yield AdminRepository(connection, state.clock, state.cipher, state.settings.session_secret)
    finally:
        connection.close()


def get_attachment_store(request: Request) -> AttachmentStore:
    return request.app.state.attachment_store


def get_limiter(request: Request) -> SlidingWindowLimiter:
    return request.app.state.limiter


SettingsDep = Annotated[Settings, Depends(get_settings)]
RepositoryDep = Annotated[FeedbackRepository, Depends(get_repository)]
UsageRepositoryDep = Annotated[UsageRepository, Depends(get_usage_repository)]
SchoolRepositoryDep = Annotated[SchoolRepository | None, Depends(get_school_repository)]
SchoolRequestRepositoryDep = Annotated[SchoolRequestRepository | None, Depends(get_school_request_repository)]
InvoiceRepositoryDep = Annotated[InvoiceRepository | None, Depends(get_invoice_repository)]
SecondFactorDep = Annotated[SecondFactor, Depends(get_second_factor)]
AdminRepositoryDep = Annotated[AdminRepository | None, Depends(get_admin_repository)]
AttachmentStoreDep = Annotated[AttachmentStore, Depends(get_attachment_store)]
LimiterDep = Annotated[SlidingWindowLimiter, Depends(get_limiter)]


def schools_reachable(schools: SchoolRepository | None, factor: SecondFactor) -> bool:
    """Schulen, Aufträge und Rechnungen: ohne zweiten Faktor nur, wenn es schon eine Schule gibt."""
    return schools is not None and (factor.is_enabled() or schools.has_schools())
