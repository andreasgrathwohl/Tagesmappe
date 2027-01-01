"""Startseite der Verwaltung: was zu tun ist (FR-18.6)."""

from datetime import date

from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import RepositoryDep, SchoolRepositoryDep, SecondFactorDep
from ..models import FeedbackFilter, FeedbackStatus
from ..schools.models import LicenseState, School, berlin_today, license_state
from .auth import AdminSessionDep
from .csrf import csrf_token
from .routes_feedback import LIST_PATH, NO_STORE
from .routes_settings import SETTINGS_PATH
from .templating import templates

router = APIRouter(prefix="/admin", tags=["admin"])

# So viele Tage vor dem letzten Lizenztag erscheint die Schule
EXPIRY_NOTICE_DAYS = 30
# Parameter der Liste, die bis zum Umzug unter /admin/ lag
LIST_PARAMS = frozenset({"kind", "status", "since", "until", "page", "deleted"})


def _expiring(schools: list[School], today: date) -> list[dict[str, str]]:
    """Nicht archivierte, nicht gesperrte Schulen, deren Lizenz bald endet oder im Nachlauf ist."""
    due = []
    for school in schools:
        state = license_state(school, today)
        soon = state is LicenseState.active and (school.license.ends_on - today).days <= EXPIRY_NOTICE_DAYS
        if soon or state is LicenseState.grace:
            due.append((school, soon))
    # Das früheste Ende ist das dringendste; bei Gleichstand bleibt die Reihenfolge nach Name
    due.sort(key=lambda entry: entry[0].license.ends_on)
    return [
        {
            "id": str(school.id),
            "name": school.content.name,
            "state": "upcoming" if soon else "grace",
            "label": "endet bald" if soon else "im Nachlauf",
            "what": f"Lizenz {'endet' if soon else 'abgelaufen'} am {school.license.ends_on:%d.%m.%Y}",
        }
        for school, soon in due
    ]


def _next_end(schools: list[School], today: date) -> dict[str, str] | None:
    """Die laufende Lizenz, die als Erste endet."""
    active = [school for school in schools if license_state(school, today) is LicenseState.active]
    if not active:
        return None
    first = min(active, key=lambda school: school.license.ends_on)
    return {"id": str(first.id), "name": first.content.name, "day": f"{first.license.ends_on:%d.%m.%Y}"}


@router.get("/", response_class=HTMLResponse)
def overview(
    request: Request,
    _: AdminSessionDep,
    repository: RepositoryDep,
    schools: SchoolRepositoryDep,
    factor: SecondFactorDep,
) -> Response:
    # Alte Filterlinks zeigen noch hierher; nur die Parameter wandern mit, das Ziel steht fest
    if LIST_PARAMS.intersection(request.query_params):
        return RedirectResponse(f"{LIST_PATH}?{request.url.query}", status_code=303)
    # Nur die Anzahl: dieselbe Abfrage wie die Liste hinter dem Link, ohne Datensätze zu lesen
    _records, new_feedback = repository.list(FeedbackFilter(status=FeedbackStatus.new), limit=0, offset=0)
    today = berlin_today(request.app.state.clock())
    listed = schools.list_schools() if schools else []
    factor_enabled = factor.is_enabled()
    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "overview",
        "schools": _expiring(listed, today),
        "new_feedback": new_feedback,
        "new_feedback_url": f"{LIST_PATH}?status={FeedbackStatus.new.value}",
        "has_key": request.app.state.cipher is not None,
        "next_end": _next_end(listed, today),
        "may_create_first": schools is not None and factor_enabled and not schools.has_schools(),
        "factor_missing": not factor_enabled,
        "settings_path": SETTINGS_PATH,
    }
    return templates.TemplateResponse(request, "admin/overview.html", context, headers=NO_STORE)
