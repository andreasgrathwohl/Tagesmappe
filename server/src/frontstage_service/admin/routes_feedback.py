"""Routen der Verwaltung: Liste, Detail, Bearbeitungsstand, Notiz, Löschen, Bilder."""

from datetime import datetime
from math import ceil
from typing import Annotated
from urllib.parse import parse_qsl, urlencode
from uuid import UUID

from fastapi import APIRouter, Depends, Form, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import AttachmentStoreDep, RepositoryDep
from ..models import FeedbackFilter, FeedbackKind, FeedbackRecord, FeedbackStatus
from ..repository import BERLIN, MAX_NOTE_LENGTH, FeedbackRepository
from ..schools.models import german_day
from .auth import AdminSessionDep, OwnerSessionDep
from .csrf import csrf_token, require_csrf
from .export import to_csv, to_json
from .filters import parse_filter
from .templating import templates

router = APIRouter(prefix="/admin", tags=["admin"])

# Die Liste; /admin/ ist die Übersicht (routes_overview.py)
LIST_PATH = "/admin/feedback"
PAGE_SIZE = 50
# Höchste angenommene Seitenzahl; riesige Werte sprengen sonst den Zahlenbereich von SQLite
MAX_PAGE = 1_000_000
PREVIEW_LENGTH = 100
NO_STORE = {"Cache-Control": "no-store"}

KIND_LABELS = {FeedbackKind.idea: "Idee", FeedbackKind.issue: "Hinweis"}
STATUS_LABELS = {
    FeedbackStatus.new: "Neu",
    FeedbackStatus.in_progress: "In Arbeit",
    FeedbackStatus.done: "Erledigt",
    FeedbackStatus.rejected: "Verworfen",
}
MEDIA_TYPES = {".png": "image/png", ".jpg": "image/jpeg"}
# Geräteangaben in der Reihenfolge des Vertrags (DeviceInfoIn), Begriffe nach dem Glossar im PRD
DEVICE_INFO_LABELS = {
    "appVersion": "App-Version",
    "build": "Build",
    "systemName": "System",
    "systemVersion": "Systemversion",
    "modelIdentifier": "Gerätemodell",
    "dataLocation": "Datenort",
    "baseTone": "Grundton",
    "accent": "Akzentfarbe",
    "appearanceMode": "Hell/Dunkel",
    "isUnlocked": "Freigeschaltet",
    "languageCode": "Sprache",
}


def _local(value: datetime) -> datetime:
    return value.astimezone(BERLIN)


def _device_rows(device_info: dict | None) -> list[tuple[str, object]] | None:
    """Beschriftete Zeilen; Wahrheitswerte als Ja/Nein, unbekannte Schlüssel unverändert am Ende."""
    if not device_info:
        return None

    def shown(value: object) -> object:
        if isinstance(value, bool):
            return "Ja" if value else "Nein"
        return value

    known = [
        (label, shown(device_info[key])) for key, label in DEVICE_INFO_LABELS.items() if key in device_info
    ]
    unknown = [
        (key, shown(value)) for key, value in sorted(device_info.items()) if key not in DEVICE_INFO_LABELS
    ]
    return known + unknown


def _preview(text: str) -> str:
    flat = " ".join(text.split())
    return flat if len(flat) <= PREVIEW_LENGTH else flat[:PREVIEW_LENGTH].rstrip() + "…"


def _row(record: FeedbackRecord) -> dict:
    local = _local(record.received_at)
    return {
        "id": record.id,
        "date": german_day(local),
        "time": local.strftime("%H:%M"),
        "kind": KIND_LABELS[record.kind],
        "status": STATUS_LABELS[record.status],
        "status_key": record.status.value,
        "topic": record.topic,
        "images": record.attachment_count,
        "preview": _preview(record.text),
    }


def _uuid_or_404(value: str) -> UUID:
    try:
        return UUID(value)
    except ValueError:
        raise HTTPException(status_code=404) from None


def _page_number(value: str | None) -> int:
    try:
        return min(MAX_PAGE, max(1, int(value))) if value else 1
    except ValueError:
        return 1


def _list_params(feedback_filter: FeedbackFilter) -> dict[str, str]:
    """Die gesetzten Filter als Parameter der Liste."""
    values = {
        "kind": feedback_filter.kind.value if feedback_filter.kind else "",
        "status": feedback_filter.status.value if feedback_filter.status else "",
        "since": feedback_filter.since.isoformat() if feedback_filter.since else "",
        "until": feedback_filter.until.isoformat() if feedback_filter.until else "",
    }
    return {key: value for key, value in values.items() if value}


def _list_query(feedback_filter: FeedbackFilter, page: int) -> str:
    return urlencode(_list_params(feedback_filter) | ({"page": str(page)} if page > 1 else {}))


def _back_query(value: str | None) -> str:
    """Auswahl der Liste, aus der man kam; neu gebaut, damit nur bekannte Werte in die Adresse gelangen."""
    given = dict(parse_qsl(value or ""))
    wanted = parse_filter(*(given.get(key) for key in ("kind", "status", "since", "until")))
    return _list_query(wanted, _page_number(given.get("page")))


def _with_query(path: str, **params: str) -> str:
    query = urlencode({key: value for key, value in params.items() if value})
    return f"{path}?{query}" if query else path


def _is_htmx(request: Request) -> bool:
    # Bei Verlaufswiederherstellung (Zurück-Taste ohne Snapshot) sendet htmx 2
    # zusätzlich HX-Request, erwartet aber eine vollständige Seite.
    if request.headers.get("HX-History-Restore-Request") == "true":
        return False
    return request.headers.get("HX-Request") == "true"


@router.get("/feedback", response_class=HTMLResponse)
def feedback_list(
    request: Request,
    _: AdminSessionDep,
    repository: RepositoryDep,
    kind: str | None = None,
    status: str | None = None,
    since: str | None = None,
    until: str | None = None,
    page: str | None = None,
    deleted: str | None = None,
) -> Response:
    feedback_filter = parse_filter(kind, status, since, until)
    wanted = _page_number(page)
    records, total = repository.list(feedback_filter, limit=PAGE_SIZE, offset=(wanted - 1) * PAGE_SIZE)
    pages = max(1, ceil(total / PAGE_SIZE))
    if wanted > pages:  # Seite hinter dem Ende: letzte Seite zeigen
        wanted = pages
        records, total = repository.list(feedback_filter, limit=PAGE_SIZE, offset=(wanted - 1) * PAGE_SIZE)

    active = _list_params(feedback_filter)

    def page_url(number: int) -> str:
        query = _list_query(feedback_filter, number)
        return LIST_PATH + (f"?{query}" if query else "")

    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "feedback",
        "rows": [_row(r) for r in records],
        "total": total,
        "filtered": bool(active),
        "active": active,
        "page": wanted,
        "pages": pages,
        "prev_url": page_url(wanted - 1) if wanted > 1 else None,
        "next_url": page_url(wanted + 1) if wanted < pages else None,
        "export_query": urlencode(active),
        "back": _list_query(feedback_filter, wanted),
        "kind_labels": {k.value: v for k, v in KIND_LABELS.items()},
        "status_labels": {k.value: v for k, v in STATUS_LABELS.items()},
        "deleted": deleted if deleted and len(deleted) <= 16 and deleted.isalnum() else None,
    }
    context["partial"] = _is_htmx(request)
    template = "admin/_table.html" if context["partial"] else "admin/list.html"
    return templates.TemplateResponse(request, template, context, headers=NO_STORE)


def _export_response(
    request: Request, repository: FeedbackRepository, feedback_filter: FeedbackFilter, extension: str
) -> Response:
    # limit=-1: in SQLite „ohne Grenze“; die Ausfuhr kennt keine Seiten.
    records, _ = repository.list(feedback_filter, limit=-1, offset=0)
    if extension == "csv":
        body, media_type = to_csv(records), "text/csv; charset=utf-8"
    else:
        body, media_type = to_json(records), "application/json"
    day = _local(request.app.state.clock()).strftime("%Y-%m-%d")
    headers = {
        **NO_STORE,
        "Content-Disposition": f'attachment; filename="frontstage-rueckmeldungen-{day}.{extension}"',
    }
    return Response(body, media_type=media_type, headers=headers)


@router.get("/export.csv")
def export_csv(
    request: Request,
    _: AdminSessionDep,
    repository: RepositoryDep,
    kind: str | None = None,
    status: str | None = None,
    since: str | None = None,
    until: str | None = None,
) -> Response:
    return _export_response(request, repository, parse_filter(kind, status, since, until), "csv")


@router.get("/export.json")
def export_json(
    request: Request,
    _: AdminSessionDep,
    repository: RepositoryDep,
    kind: str | None = None,
    status: str | None = None,
    since: str | None = None,
    until: str | None = None,
) -> Response:
    return _export_response(request, repository, parse_filter(kind, status, since, until), "json")


def _record_or_404(repository: RepositoryDep, feedback_id: str) -> FeedbackRecord:
    record = repository.get(_uuid_or_404(feedback_id))
    if record is None:
        raise HTTPException(status_code=404, detail="Rückmeldung nicht gefunden.")
    return record


@router.get("/feedback/{feedback_id}", response_class=HTMLResponse)
def feedback_detail(
    request: Request,
    feedback_id: str,
    _: AdminSessionDep,
    repository: RepositoryDep,
    store: AttachmentStoreDep,
    saved: str | None = None,
    back: str | None = None,
) -> Response:
    record = _record_or_404(repository, feedback_id)
    positions = [int(p.stem) for p in store.paths(record.id)]
    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "feedback",
        "record": record,
        # Beim Veröffentlichen verlorene Bilder sonst unsichtbar (api.py, _store)
        "missing": max(0, record.attachment_count - len(positions)),
        "received": _local(record.received_at).strftime("%d.%m.%Y, %H:%M Uhr"),
        "kind": KIND_LABELS[record.kind],
        "status_labels": {k.value: v for k, v in STATUS_LABELS.items()},
        "positions": positions,
        "device_info": _device_rows(record.device_info),
        "max_note": MAX_NOTE_LENGTH,
        "saved": saved == "1",
        "back": _back_query(back),
    }
    return templates.TemplateResponse(request, "admin/detail.html", context, headers=NO_STORE)


@router.post("/feedback/{feedback_id}/edit", dependencies=[Depends(require_csrf)])
def update_feedback(
    feedback_id: str,
    _: AdminSessionDep,
    repository: RepositoryDep,
    status: Annotated[str, Form()] = "",
    note: Annotated[str | None, Form()] = None,
    back: Annotated[str, Form()] = "",
) -> Response:
    """Stand und Notiz zusammen: So geht beim Speichern des einen nie das andere verloren."""
    record = _record_or_404(repository, feedback_id)
    try:
        new_status = FeedbackStatus(status)
    except ValueError:
        raise HTTPException(status_code=400, detail="Unbekannter Bearbeitungsstand.") from None
    text = record.note if note is None else note.replace("\r\n", "\n")
    if len(text) > MAX_NOTE_LENGTH:
        raise HTTPException(
            status_code=400, detail=f"Die Notiz darf höchstens {MAX_NOTE_LENGTH} Zeichen lang sein."
        )
    repository.set_status(record.id, new_status)
    repository.set_note(record.id, text)
    target = _with_query(f"{LIST_PATH}/{record.id}", saved="1", back=_back_query(back))
    return RedirectResponse(target, status_code=303)


@router.get("/feedback/{feedback_id}/delete", response_class=HTMLResponse)
def delete_confirmation(
    request: Request,
    feedback_id: str,
    _: OwnerSessionDep,
    repository: RepositoryDep,
    back: str | None = None,
) -> Response:
    """Bestätigungsseite; funktioniert ohne JavaScript und löscht selbst nie."""
    record = _record_or_404(repository, feedback_id)
    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "feedback",
        "record": record,
        "back": _back_query(back),
    }
    return templates.TemplateResponse(request, "admin/delete.html", context, headers=NO_STORE)


@router.post("/feedback/{feedback_id}/delete", dependencies=[Depends(require_csrf)])
def delete_feedback(
    feedback_id: str,
    _: OwnerSessionDep,
    repository: RepositoryDep,
    store: AttachmentStoreDep,
    back: Annotated[str, Form()] = "",
) -> Response:
    record = _record_or_404(repository, feedback_id)
    with repository.transaction():
        repository.delete(record.id)
    repository.scrub_deleted()
    store.delete_all(record.id)  # nach dem COMMIT, wie im Aufräumlauf
    target = _with_query(LIST_PATH, **dict(parse_qsl(_back_query(back))), deleted=record.reference)
    return RedirectResponse(target, status_code=303)


@router.get("/attachments/{feedback_id}/{position}")
def attachment(
    feedback_id: str,
    position: str,
    _: AdminSessionDep,
    repository: RepositoryDep,
    store: AttachmentStoreDep,
) -> Response:
    record = _record_or_404(repository, feedback_id)
    try:
        number = int(position)
    except ValueError:
        raise HTTPException(status_code=404) from None
    # Entschlüsselt nur im Speicher; ein Bild ist höchstens wenige MiB groß
    image = store.read(record.id, number)
    if image is None:
        raise HTTPException(status_code=404)
    content, suffix = image
    return Response(
        content,
        media_type=MEDIA_TYPES.get(suffix, "application/octet-stream"),
        headers={"Cache-Control": "private, no-store"},
    )
