"""Seite „Nutzung“ der Verwaltung und ihre Ausfuhr (FR-18.4). Zeigt nur, was ``usage_report`` freigibt."""

from datetime import date
from urllib.parse import urlencode

from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, Response

from ..deps import UsageRepositoryDep
from ..repository import BERLIN
from ..schools.models import german_day
from ..usage_metrics import iso_week, week_monday
from ..usage_report import (
    DEFAULT_SEGMENT,
    FEW_MISSING,
    MIN_DEVICES,
    PRELIMINARY_WEEKS,
    SEGMENT_LABELS,
    SEGMENTS,
    build_history,
    build_report,
)
from ..usage_repository import UsageRepository
from .auth import AdminSessionDep
from .csrf import csrf_token
from .export import usage_csv
from .routes_feedback import NO_STORE, _is_htmx
from .templating import templates

router = APIRouter(prefix="/admin/usage", tags=["admin"])


def _today(request: Request) -> date:
    return request.app.state.clock().astimezone(BERLIN).date()


def _week_label(week: str) -> str:
    monday = week_monday(week)
    sunday = date.fromordinal(monday.toordinal() + 6)
    return f"KW {int(week[-2:])} · {monday:%d.%m.} bis {german_day(sunday)}"


def _selection(
    repository: UsageRepository, week: str | None, segment: str | None, today: date
) -> tuple[list[str], str | None, str]:
    """Wochen mit Daten, gewählte Woche und Auswahl; Ungültiges fällt auf die Vorgabe zurück.

    Vorgabe ist die letzte abgeschlossene Woche: Aus der laufenden kommt höchstens Vereinzeltes.
    """
    weeks = repository.weeks()
    chosen_segment = segment if segment in SEGMENTS else DEFAULT_SEGMENT
    if week in weeks:
        return weeks, week, chosen_segment
    finished = [candidate for candidate in weeks if candidate < iso_week(today)]
    return weeks, next(iter(finished or weeks), None), chosen_segment


@router.get("", response_class=HTMLResponse)
def usage_page(
    request: Request,
    _: AdminSessionDep,
    repository: UsageRepositoryDep,
    week: str | None = None,
    segment: str | None = None,
) -> Response:
    today = _today(request)
    weeks, chosen, chosen_segment = _selection(repository, week, segment, today)
    report = history = None
    if chosen is not None:
        report = build_report(repository, week=chosen, segment=chosen_segment, today=today)
        history = build_history(repository, last_week=chosen, segment=chosen_segment)
    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "usage",
        "week_options": [(value, _week_label(value)) for value in weeks],
        "segment_options": SEGMENT_LABELS,
        "week": chosen,
        "week_label": _week_label(chosen) if chosen else "",
        "segment": chosen_segment,
        "report": report,
        "history": history,
        "min_devices": MIN_DEVICES,
        "few_missing": FEW_MISSING,
        "preliminary_weeks": PRELIMINARY_WEEKS,
        "export_query": urlencode({"week": chosen or "", "segment": chosen_segment}),
    }
    context["partial"] = _is_htmx(request)
    template = "admin/_usage.html" if context["partial"] else "admin/usage.html"
    return templates.TemplateResponse(request, template, context, headers=NO_STORE)


@router.get("/export.csv")
def usage_export(
    request: Request,
    _: AdminSessionDep,
    repository: UsageRepositoryDep,
    week: str | None = None,
    segment: str | None = None,
) -> Response:
    today = _today(request)
    _weeks, chosen, chosen_segment = _selection(repository, week, segment, today)
    history = build_history(repository, last_week=chosen or iso_week(today), segment=chosen_segment)
    headers = {
        **NO_STORE,
        "Content-Disposition": f'attachment; filename="frontstage-nutzung-{today.isoformat()}.csv"',
    }
    body = usage_csv(history, SEGMENT_LABELS[chosen_segment])
    return Response(body, media_type="text/csv; charset=utf-8", headers=headers)
