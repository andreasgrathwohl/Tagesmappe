"""Startseite der Verwaltung: was zu tun ist (FR-18.6)."""

from datetime import date, timedelta

from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import RepositoryDep, SchoolRepositoryDep, SecondFactorDep
from ..models import FeedbackFilter, FeedbackStatus
from ..schools.models import GRACE_DAYS, LicenseState, School, berlin_today, german_day, license_state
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


def _open_work(schools: list[School], today: date) -> list[dict[str, str]]:
    """Schulen, bei denen etwas zu tun ist: zuerst Lizenzen nach Ende, dann fehlende Angaben nach Name.

    Abgelaufene bleiben stehen, bis die Lizenz verlängert oder die Schule archiviert ist; gesperrte fehlen.
    """
    due, incomplete = [], []
    for school in schools:
        state = license_state(school, today)
        if state is LicenseState.blocked:
            continue
        entry = {"id": str(school.id), "name": school.content.name}
        if state is LicenseState.none:
            incomplete.append(
                {**entry, "what": "Noch keine Lizenz", "state": "none", "label": "unvollständig"}
            )
            continue
        end = school.license.ends_on
        what = ""
        if state is LicenseState.ended:
            what, label = f"Lizenz abgelaufen am {german_day(end)}", "abgelaufen"
        elif state is LicenseState.grace:
            what = f"Lizenz abgelaufen am {german_day(end)}"
            label = f"Nachlauf bis {german_day(end + timedelta(days=GRACE_DAYS))}"
        elif state is LicenseState.active and (end - today).days <= EXPIRY_NOTICE_DAYS:
            what, label, state = f"Lizenz endet am {german_day(end)}", "endet bald", LicenseState.upcoming
        if what:
            due.append((end, {**entry, "what": what, "state": state.value, "label": label}))
            continue
        missing = [
            name
            for name, value in (
                ("Rechnungsempfänger", school.billing_party_id),
                ("Vertrag zur Auftragsverarbeitung", school.agreement_on),
            )
            if value is None
        ]
        if missing:
            what = f"Es fehlt: {' und '.join(missing)}"
            incomplete.append({**entry, "what": what, "state": "none", "label": "unvollständig"})
    due.sort(key=lambda item: item[0])
    return [entry for _end, entry in due] + incomplete


def _next_end(schools: list[School], today: date) -> dict[str, str] | None:
    """Die laufende Lizenz, die als Erste endet."""
    active = [school for school in schools if license_state(school, today) is LicenseState.active]
    if not active:
        return None
    first = min(active, key=lambda school: school.license.ends_on)
    return {"id": str(first.id), "name": first.content.name, "day": german_day(first.license.ends_on)}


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
        "schools": _open_work(listed, today),
        "new_feedback": new_feedback,
        "new_feedback_url": f"{LIST_PATH}?status={FeedbackStatus.new.value}",
        "has_key": request.app.state.cipher is not None,
        "next_end": _next_end(listed, today),
        "may_create_first": schools is not None and factor_enabled and not schools.has_schools(),
        "factor_missing": not factor_enabled,
        "settings_path": SETTINGS_PATH,
    }
    return templates.TemplateResponse(request, "admin/overview.html", context, headers=NO_STORE)
