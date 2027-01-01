"""Seiten „Anfragen“ der Verwaltung: ansehen, annehmen und ablehnen (FR-18.9).

Erreichbar über „Schulen“ und die Übersicht. Alles aus einer Anfrage ist fremde Eingabe; Weiterleitungen
nennen nur Kennungen.
"""

from collections.abc import Iterable
from datetime import date
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import SchoolRepositoryDep, SchoolRequestRepositoryDep, SecondFactorDep, schools_reachable
from ..repository import UNREADABLE
from ..school_requests.models import (
    MAX_OPEN_REQUESTS,
    SchoolRequest,
    accepted_school_id,
    retention_ends_on,
    retention_ends_soon,
)
from ..school_requests.repository import SchoolRequestRepository, new_billing_party, new_school
from ..schools.models import berlin_today, german_day
from ..schools.repository import SchoolRepository
from .auth import AdminSessionDep
from .csrf import require_csrf
from .routes_feedback import _uuid_or_404
from .routes_schools import SCHOOLS_PATH, _everyone, _leave_to, _page, _require_factor, _today
from .routes_settings import REQUESTS_SECTION, SETTINGS_PATH

REQUESTS_PATH = "/admin/requests"
router = APIRouter(prefix=REQUESTS_PATH, tags=["admin"])

GONE = (
    "Diese Anfrage gibt es nicht mehr. Sie ist schon abgelehnt oder nach Ablauf der Frist gelöscht, "
    "oder die Schule daraus ist inzwischen gelöscht."
)
SAVED = {"contact": "Gespeichert: heute Kontakt gehabt."}


# --- Zugang ---


def require_requests(
    _: AdminSessionDep,
    schools: SchoolRepositoryDep,
    requests: SchoolRequestRepositoryDep,
    factor: SecondFactorDep,
    rejected: str | None = None,
) -> SchoolRequestRepository:
    """Wie bei den Schulen; ohne zweiten Faktor auch, solange Anfragen da sind oder ankommen können.

    ``rejected``: Nach dem Ablehnen der letzten steht dort die Bestätigung.
    """
    if requests is None:
        raise _leave_to(SCHOOLS_PATH)  # die Liste erklärt den fehlenden DATA_KEY
    needed = requests.count() or requests.is_open() or rejected == "1"
    if not needed and not schools_reachable(schools, factor):
        raise _leave_to(SETTINGS_PATH)
    return requests


RequestsDep = Annotated[SchoolRequestRepository, Depends(require_requests)]


def _accepted_path(request_id: UUID, saved: str = "accepted") -> str:
    return f"{SCHOOLS_PATH}/{accepted_school_id(request_id)}?saved={saved}"


def _request_or_leave(
    requests: SchoolRequestRepository,
    schools: SchoolRepository,
    request_id: str,
    saved: str = "already_accepted",
) -> SchoolRequest:
    """Schon angenommen: weiter zur Schule, die daraus wurde, mit der Meldung ``saved``. Sonst 404."""
    key = _uuid_or_404(request_id)
    if (found := requests.get(key)) is not None:
        return found
    if schools.get_school(accepted_school_id(key)) is not None:
        raise _leave_to(_accepted_path(key, saved))
    raise HTTPException(status_code=404, detail=GONE)


def _readable(found: SchoolRequest) -> SchoolRequest:
    """Eine beschädigte Anfrage lässt sich nur ablehnen; das erklärt ihre Seite."""
    if found.content is None:
        raise _leave_to(f"{REQUESTS_PATH}/{found.id}")
    return found


# --- Anzeige ---


def _name_key(name: str) -> str:
    """Groß und klein geschrieben oder mit anderen Abständen ist es derselbe Name."""
    return " ".join(name.split()).casefold()


def _same_name(requests: Iterable[SchoolRequest], found: SchoolRequest) -> list[SchoolRequest]:
    """Andere Anfragen für eine Schule dieses Namens."""
    if found.content is None:
        return []
    wanted = _name_key(found.content.school_name)
    return [
        other
        for other in requests
        if other.id != found.id and other.content and _name_key(other.content.school_name) == wanted
    ]


def _received(found: SchoolRequest) -> str:
    return german_day(berlin_today(found.created_at))


def _state(found: SchoolRequest, today: date) -> dict[str, str]:
    if found.content is None:
        return {"state_key": "ended", "state": "nicht lesbar"}
    if retention_ends_soon(found.last_contact_on, today):
        return {
            "state_key": "grace",
            "state": f"gespeichert bis {german_day(retention_ends_on(found.last_contact_on))}",
        }
    return {"state_key": "new", "state": "offen"}


def _links(others: Iterable[SchoolRequest]) -> list[dict[str, str]]:
    return [{"id": str(other.id), "received": _received(other)} for other in others]


@router.get("", response_class=HTMLResponse)
def request_list(
    request: Request, _: AdminSessionDep, requests: RequestsDep, rejected: str | None = None
) -> Response:
    """Älteste zuerst."""
    today = _today(request)
    found = requests.list()
    rows = [
        {
            "id": entry.id,
            "name": entry.content.school_name if entry.content else UNREADABLE,
            "city": entry.content.city if entry.content else "",
            "seats": entry.content.seats if entry.content else None,
            "received": _received(entry),
            "same_name": bool(_same_name(found, entry)),
            **_state(entry, today),
        }
        for entry in found
    ]
    return _page(
        request,
        "school_requests.html",
        rows=rows,
        is_open=requests.is_open(),
        full=len(rows) >= MAX_OPEN_REQUESTS,
        limit=MAX_OPEN_REQUESTS,
        rejected=rejected == "1",
        requests_settings=REQUESTS_SECTION,
    )


@router.get("/{request_id}", response_class=HTMLResponse)
def request_detail(
    request: Request,
    request_id: str,
    _: AdminSessionDep,
    requests: RequestsDep,
    schools: SchoolRepositoryDep,
    factor: SecondFactorDep,
    saved: str | None = None,
) -> Response:
    found = _request_or_leave(requests, schools, request_id)
    return _page(
        request,
        "school_request.html",
        entry=found,
        content=found.content,
        received=_received(found),
        keep_until=retention_ends_on(found.last_contact_on),
        same_name=_links(_same_name(requests.list(), found)),
        can_accept=factor.is_enabled(),
        saved=SAVED.get(saved or ""),
        **_state(found, _today(request)),
    )


# --- Aktionen ---


@router.post("/{request_id}/contact", dependencies=[Depends(require_csrf)])
def record_contact(
    request: Request, request_id: str, _: AdminSessionDep, requests: RequestsDep, schools: SchoolRepositoryDep
) -> Response:
    """„Heute Kontakt gehabt“: Die Löschfrist zählt ab heute."""
    found = _readable(_request_or_leave(requests, schools, request_id))
    requests.touch(found.id, _today(request))
    return RedirectResponse(f"{REQUESTS_PATH}/{found.id}?saved=contact", status_code=303)


@router.get("/{request_id}/accept", response_class=HTMLResponse)
def accept_confirmation(
    request: Request,
    request_id: str,
    _: AdminSessionDep,
    requests: RequestsDep,
    schools: SchoolRepositoryDep,
    factor: SecondFactorDep,
) -> Response:
    """Zeigt, was angelegt wird; legt selbst nie etwas an."""
    _require_factor(factor)
    found = _readable(_request_or_leave(requests, schools, request_id))
    school, party = new_school(found.content), new_billing_party(found.content)
    name = _name_key(school.name)
    party_name = _name_key(party.name) if party else None
    return _page(
        request,
        "school_request_accept.html",
        entry=found,
        school=school,
        party=party,
        same_schools=[other for other in _everyone(schools) if _name_key(other.content.name) == name],
        same_parties=[
            other for other in schools.list_billing_parties() if _name_key(other.content.name) == party_name
        ],
        same_requests=_links(_same_name(requests.list(), found)),
        first_data=not schools.has_data(),
    )


@router.post("/{request_id}/accept", dependencies=[Depends(require_csrf)])
def accept_request(
    request_id: str,
    _: AdminSessionDep,
    requests: RequestsDep,
    schools: SchoolRepositoryDep,
    factor: SecondFactorDep,
) -> Response:
    """Ein zweiter Klick führt zur Schule, die der erste angelegt hat."""
    _require_factor(factor)
    found = _readable(_request_or_leave(requests, schools, request_id, saved="accepted"))
    if requests.accept(found.id) is None:
        # Eben hat ein anderer Klick sie angenommen oder abgelehnt
        _readable(_request_or_leave(requests, schools, request_id, saved="accepted"))
    return RedirectResponse(_accepted_path(found.id), status_code=303)


@router.get("/{request_id}/reject", response_class=HTMLResponse)
def reject_confirmation(
    request: Request, request_id: str, _: AdminSessionDep, requests: RequestsDep, schools: SchoolRepositoryDep
) -> Response:
    """Bestätigungsseite; löscht selbst nie."""
    found = _request_or_leave(requests, schools, request_id)
    return _page(
        request, "school_request_reject.html", entry=found, content=found.content, received=_received(found)
    )


@router.post("/{request_id}/reject", dependencies=[Depends(require_csrf)])
def reject_request(
    request_id: str, _: AdminSessionDep, requests: RequestsDep, schools: SchoolRepositoryDep
) -> Response:
    found = _request_or_leave(requests, schools, request_id)
    if not requests.delete(found.id):
        _request_or_leave(requests, schools, request_id)
    return RedirectResponse(f"{REQUESTS_PATH}?rejected=1", status_code=303)
