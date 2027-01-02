"""Seiten „Schulen“ der Verwaltung: Schulen, Rechnungsempfänger und Lizenzen (FR-18.5).

Weiterleitungen nennen nur Kennungen, nie Namen: Adressen landen in Logs und im Verlauf.
"""

import re
import sqlite3
from collections.abc import Mapping
from dataclasses import asdict
from datetime import date, timedelta
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import (
    InvoiceRepositoryDep,
    SchoolRepositoryDep,
    SchoolRequestRepositoryDep,
    SecondFactorDep,
    schools_reachable,
)
from ..repository import UNREADABLE
from ..school_requests.models import retention_ends_on, retention_ends_soon
from ..school_requests.repository import SchoolRequestRepository
from ..schools.forms import STATES, parse_agreement, parse_billing, parse_license, parse_school
from ..schools.models import (
    GRACE_DAYS,
    BillingParty,
    LicenseState,
    School,
    berlin_today,
    default_license_end,
    german_day,
    license_state,
)
from ..schools.repository import SchoolRepository
from .auth import AdminSessionDep, OwnerSessionDep
from .csrf import csrf_token, require_csrf
from .order_view import order_rows
from .routes_feedback import NO_STORE, _uuid_or_404
from .routes_settings import PRIVACY_PREVIEW_PATH, SETTINGS_PATH
from .templating import templates

SCHOOLS_PATH = "/admin/schools"
BILLING_PATH = "/admin/billing"
router = APIRouter(prefix="/admin", tags=["admin"])

# Auswahl „kein Empfänger“; ein fehlendes Feld soll die Zuordnung nicht lösen
NO_PARTY = "none"
STATE_LABELS = {
    LicenseState.active: "Gültig",
    LicenseState.upcoming: "Beginnt noch",
    LicenseState.grace: "Im Nachlauf",
    LicenseState.ended: "Abgelaufen",
    LicenseState.none: "Keine Lizenz",
    LicenseState.blocked: "Gesperrt",
}
# So viele Aufträge zeigt die Seite einer Schule von sich aus
RECENT_ORDERS = 5
# Ab so vielen Schulen lohnen sich Suche und Filter über der Liste
FILTER_FROM = 10
# Was eine gerade ausgeführte Aktion wieder aufhebt
UNDO = {"block": "unblock", "archive": "restore"}
SAVED = {
    "created": "Die Schule ist angelegt.",
    "accepted": "Angelegt.",  # den nächsten Schritt nennt die Seite
    "already_accepted": "Diese Anfrage ist schon angenommen. Das ist die Schule daraus.",
    "contact": "Gespeichert: heute Kontakt gehabt.",
    "school": "Gespeichert: Angaben zur Schule.",
    "license": "Gespeichert: Lizenz.",
    "billing": "Gespeichert: Rechnungsempfänger.",
    "agreement": "Gespeichert: Vertrag zur Auftragsverarbeitung.",
    "block": "Die Schule ist gesperrt.",
    "unblock": "Die Sperre ist aufgehoben.",
    "archive": "Die Schule ist archiviert.",
    "restore": "Die Schule ist wiederhergestellt.",
    "order_deleted": "Der Entwurf ist gelöscht.",
}
DELETED = {
    "1": "Die Schule wurde gelöscht.",
    "with_party": "Die Schule und ihr Rechnungsempfänger wurden gelöscht.",
    "party_kept": "Die Schule wurde gelöscht. Ihr Rechnungsempfänger bleibt gespeichert; "
    "du findest ihn unter Rechnungsempfänger.",
    "billing": "Der Rechnungsempfänger wurde gelöscht.",
}
# Erste Zeile der Notiz, die das Annehmen einer Anfrage schreibt (school_requests/repository.py)
_REQUESTED_SEATS = re.compile(r"Angefragt: ([0-9]{1,4}) Codes?\b")


# --- Zugang ---


def _leave_to(path: str) -> HTTPException:
    return HTTPException(status_code=303, headers={"Location": path})


def require_schools(
    _: AdminSessionDep, schools: SchoolRepositoryDep, factor: SecondFactorDep
) -> SchoolRepository:
    """Lesen und Ändern: ohne zweiten Faktor nur, wenn es schon eine Schule gibt."""
    if schools is None:
        raise _leave_to(SCHOOLS_PATH)  # die Liste erklärt den fehlenden DATA_KEY
    if not schools_reachable(schools, factor):
        raise _leave_to(SETTINGS_PATH)
    return schools


SchoolsDep = Annotated[SchoolRepository, Depends(require_schools)]


def _billing_reachable(schools: SchoolRepository, factor: SecondFactorDep) -> bool:
    return schools_reachable(schools, factor) or schools.has_billing_parties()


def require_billing(
    _: AdminSessionDep, schools: SchoolRepositoryDep, factor: SecondFactorDep
) -> SchoolRepository:
    """Auflisten und Löschen: auch übrig gebliebene Empfänger ohne Schule müssen sich entfernen lassen."""
    if schools is None:
        raise _leave_to(SCHOOLS_PATH)
    if not _billing_reachable(schools, factor):
        raise _leave_to(SETTINGS_PATH)
    return schools


BillingDep = Annotated[SchoolRepository, Depends(require_billing)]


def _require_factor(factor: SecondFactorDep) -> None:
    """Anlegen: nie ohne zweiten Faktor."""
    if not factor.is_enabled():
        raise _leave_to(SETTINGS_PATH)


async def form_values(request: Request) -> dict[str, str]:
    """Alle Textfelder; Starlette hält das Formular, das schon ``require_csrf`` gelesen hat."""
    form = await request.form()
    return {key: value for key, value in form.items() if isinstance(value, str)}


FormDep = Annotated[dict[str, str], Depends(form_values)]


def _no_school() -> HTTPException:
    return HTTPException(status_code=404, detail="Schule nicht gefunden.")


def _no_party() -> HTTPException:
    return HTTPException(status_code=404, detail="Rechnungsempfänger nicht gefunden.")


def _school_or_404(schools: SchoolRepository, school_id: str) -> School:
    school = schools.get_school(_uuid_or_404(school_id))
    if school is None:
        raise _no_school()
    return school


def _party_or_404(schools: SchoolRepository, party_id: str) -> BillingParty:
    party = schools.get_billing_party(_uuid_or_404(party_id))
    if party is None:
        raise _no_party()
    return party


# --- Anzeige ---


def _today(request: Request) -> date:
    return berlin_today(request.app.state.clock())


def _state_text(school: School, today: date) -> str:
    state = license_state(school, today)
    if state is LicenseState.blocked:
        return "gesperrt"
    if state is LicenseState.none:
        return "keine Lizenz"
    term = school.license
    return {
        LicenseState.upcoming: f"beginnt am {german_day(term.starts_on)}",
        LicenseState.active: f"gültig bis {german_day(term.ends_on)}",
        LicenseState.grace: f"Nachlauf bis {german_day(term.ends_on + timedelta(days=GRACE_DAYS))}",
        LicenseState.ended: f"abgelaufen am {german_day(term.ends_on)}",
    }[state]


def _page(
    request: Request,
    template: str,
    *,
    errors: Mapping[str, str] | None = None,
    status_code: int = 200,
    **context: object,
) -> Response:
    return templates.TemplateResponse(
        request,
        f"admin/{template}",
        {
            "csrf_token": csrf_token(request),
            "logged_in": True,
            "nav": "schools",
            "settings_path": SETTINGS_PATH,
            "privacy_preview_path": PRIVACY_PREVIEW_PATH,
            "errors": errors or {},
            **context,
        },
        status_code=422 if errors else status_code,
        headers=NO_STORE,
    )


def _running(request: Request, school: School) -> bool:
    """Gilt die Lizenz gerade noch, auch im Nachlauf?"""
    return license_state(school, _today(request)) in (LicenseState.active, LicenseState.grace)


def _requested_seats(school: School) -> str:
    """Zahl der Codes aus der Anfrage, sonst leer; sie steht nur in der Notiz."""
    found = _REQUESTED_SEATS.match(school.content.note) if school.request_contact_on else None
    return found[1] if found else ""


def _unordered_since(requests: SchoolRequestRepository | None, school: School) -> date | None:
    """Letzter Kontakt, wenn die Schule aus einer Anfrage stammt und nichts bestellt hat."""
    return requests.unordered_schools().get(school.id) if requests else None


def _saved(school: School, what: str) -> Response:
    return RedirectResponse(f"{SCHOOLS_PATH}/{school.id}?saved={what}", status_code=303)


# --- Schulen ---


@router.get("/schools", response_class=HTMLResponse)
def school_list(
    request: Request,
    _: AdminSessionDep,
    schools: SchoolRepositoryDep,
    factor: SecondFactorDep,
    requests: SchoolRequestRepositoryDep,
    archived: str | None = None,
    deleted: str | None = None,
    q: str = "",
    state: str = "",
) -> Response:
    show_archived = archived == "1"
    today = _today(request)
    wanted = state if state in {key.value for key in STATE_LABELS} else ""
    search = " ".join(q.split())[:100]
    rows = [
        {
            "id": school.id,
            "name": school.content.name,
            "city": school.content.city,
            "seats": school.license.seats if school.license else None,
            "state": _state_text(school, today),
            "state_key": license_state(school, today).value,
        }
        for school in (schools.list_schools(archived=show_archived) if schools else [])
    ]
    everything = len(rows)
    needle = search.casefold()
    rows = [
        row
        for row in rows
        if (not wanted or row["state_key"] == wanted) and needle in f"{row['name']} {row['city']}".casefold()
    ]
    return _page(
        request,
        "schools.html",
        rows=rows,
        search=search,
        wanted=wanted,
        filtered=bool(search or wanted),
        show_filters=everything >= FILTER_FROM or bool(search or wanted),
        state_labels={key.value: label for key, label in STATE_LABELS.items()},
        archived=show_archived,
        any_school=schools is not None and schools.has_schools(),
        deleted=DELETED.get(deleted or ""),
        has_key=schools is not None,
        billing_reachable=schools is not None and _billing_reachable(schools, factor),
        factor_enabled=factor.is_enabled(),
        request_count=requests.count() if requests else 0,
        requests_open=requests is not None and requests.is_open(),
    )


def _new_school_page(
    request: Request,
    schools: SchoolRepository,
    values: Mapping[str, str],
    errors: Mapping[str, str] | None = None,
) -> Response:
    return _page(
        request,
        "school_form.html",
        errors=errors,
        school=None,
        values=values,
        states=STATES,
        first_data=not schools.has_data(),
    )


@router.get("/schools/new", response_class=HTMLResponse)
def new_school(
    request: Request, _: AdminSessionDep, schools: SchoolsDep, factor: SecondFactorDep
) -> Response:
    _require_factor(factor)
    return _new_school_page(request, schools, {})


@router.post("/schools/new", dependencies=[Depends(require_csrf)])
def create_school(
    request: Request, _: AdminSessionDep, schools: SchoolsDep, factor: SecondFactorDep, form: FormDep
) -> Response:
    _require_factor(factor)
    content, errors = parse_school(form)
    if content is None:
        return _new_school_page(request, schools, form, errors)
    return _saved(schools.create_school(content), "created")


@router.get("/schools/{school_id}", response_class=HTMLResponse)
def school_detail(
    request: Request,
    school_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    invoices: InvoiceRepositoryDep,
    factor: SecondFactorDep,
    requests: SchoolRequestRepositoryDep,
    saved: str | None = None,
    orders: str | None = None,
) -> Response:
    school = _school_or_404(schools, school_id)
    today = _today(request)
    all_orders = invoices.list_orders(school.id) if invoices else []
    shown_orders = all_orders if orders == "all" else all_orders[:RECENT_ORDERS]
    party = schools.get_billing_party(school.billing_party_id) if school.billing_party_id else None
    contact = _unordered_since(requests, school)
    return _page(
        request,
        "school.html",
        # Nur solange der Hinweis gilt
        delete_until=retention_ends_on(contact) if contact and retention_ends_soon(contact, today) else None,
        today=today,
        just_accepted=saved == "accepted",
        requested_seats=_requested_seats(school),
        school=school,
        state=_state_text(school, today),
        state_key=license_state(school, today).value,
        state_name=STATES.get(school.content.state, ""),
        license_days=f"{german_day(school.license.starts_on)} bis {german_day(school.license.ends_on)}"
        if school.license
        else "",
        blocked_since=german_day(berlin_today(school.blocked_at)) if school.blocked_at else "",
        archived_since=german_day(berlin_today(school.archived_at)) if school.archived_at else "",
        party=party,
        party_is_older=schools.is_party_older(school.id),
        agreement_day=german_day(school.agreement_on) if school.agreement_on else "",
        saved=SAVED.get(saved or ""),
        undo=UNDO.get(saved or ""),
        orders=order_rows(invoices, shown_orders, today) if invoices else [],
        order_count=len(all_orders),
        # Neues anlegen geht nie ohne zweiten Faktor
        can_order=party is not None and factor.is_enabled() and school.archived_at is None,
    )


@router.get("/schools/{school_id}/edit", response_class=HTMLResponse)
def edit_school(request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    school = _school_or_404(schools, school_id)
    # Der Platzhalter für Beschädigtes ist kein Inhalt und steht darum nie im Formular
    values = {} if school.damaged else asdict(school.content)
    return _page(request, "school_form.html", school=school, values=values, states=STATES)


@router.post("/schools/{school_id}/edit", dependencies=[Depends(require_csrf)])
def update_school(
    request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep, form: FormDep
) -> Response:
    school = _school_or_404(schools, school_id)
    content, errors = parse_school(form)
    if content is None:
        return _page(request, "school_form.html", errors=errors, school=school, values=form, states=STATES)
    schools.update_school(school.id, content)
    return _saved(school, "school")


@router.get("/schools/{school_id}/license", response_class=HTMLResponse)
def edit_license(request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    school = _school_or_404(schools, school_id)
    if school.license:
        values = asdict(school.license)
    else:
        today = _today(request)
        values = {"starts_on": today, "ends_on": default_license_end(today)}
    return _page(
        request, "license_form.html", school=school, values=values, running=_running(request, school)
    )


@router.post("/schools/{school_id}/license", dependencies=[Depends(require_csrf)])
def update_license(
    request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep, form: FormDep
) -> Response:
    school = _school_or_404(schools, school_id)
    term, errors = parse_license(form)
    if term is None:
        return _page(
            request,
            "license_form.html",
            errors=errors,
            school=school,
            values=form,
            running=_running(request, school),
        )
    schools.set_license(school.id, term)
    return _saved(school, "license")


def _agreement_page(
    request: Request, school: School, values: Mapping[str, object], errors: Mapping[str, str] | None = None
) -> Response:
    today = _today(request).isoformat()
    return _page(request, "agreement_form.html", errors=errors, school=school, values=values, today=today)


@router.get("/schools/{school_id}/agreement", response_class=HTMLResponse)
def edit_agreement(request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    school = _school_or_404(schools, school_id)
    return _agreement_page(request, school, {"agreement_on": school.agreement_on or ""})


@router.post("/schools/{school_id}/agreement", dependencies=[Depends(require_csrf)])
def update_agreement(
    request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep, form: FormDep
) -> Response:
    school = _school_or_404(schools, school_id)
    day, errors = parse_agreement(form, _today(request))
    if errors:
        return _agreement_page(request, school, form, errors)
    schools.set_agreement(school.id, day)
    return _saved(school, "agreement")


@router.get("/schools/{school_id}/block", response_class=HTMLResponse)
def block_confirmation(request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    """Bestätigungsseite; sperrt selbst nie."""
    return _page(request, "school_block.html", school=_school_or_404(schools, school_id))


@router.post("/schools/{school_id}/block", dependencies=[Depends(require_csrf)])
def block_school(school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    school = _school_or_404(schools, school_id)
    schools.set_blocked(school.id, True)
    return _saved(school, "block")


@router.post("/schools/{school_id}/unblock", dependencies=[Depends(require_csrf)])
def unblock_school(school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    school = _school_or_404(schools, school_id)
    schools.set_blocked(school.id, False)
    return _saved(school, "unblock")


@router.post("/schools/{school_id}/archive", dependencies=[Depends(require_csrf)])
def archive_school(school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    school = _school_or_404(schools, school_id)
    schools.set_archived(school.id, True)
    return _saved(school, "archive")


@router.post("/schools/{school_id}/restore", dependencies=[Depends(require_csrf)])
def restore_school(school_id: str, _: AdminSessionDep, schools: SchoolsDep) -> Response:
    school = _school_or_404(schools, school_id)
    schools.set_archived(school.id, False)
    return _saved(school, "restore")


@router.post("/schools/{school_id}/contact", dependencies=[Depends(require_csrf)])
def record_contact(
    request: Request,
    school_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    requests: SchoolRequestRepositoryDep,
) -> Response:
    """„Heute Kontakt gehabt“: verschiebt die Löschfrist einer angenommenen Anfrage ohne Bestellung."""
    school = _school_or_404(schools, school_id)
    if _unordered_since(requests, school) is None:
        return RedirectResponse(f"{SCHOOLS_PATH}/{school.id}", status_code=303)  # inzwischen bestellt
    schools.set_request_contact(school.id, _today(request))
    return _saved(school, "contact")


def _leftover_party(
    schools: SchoolRepository, requests: SchoolRequestRepository | None, school: School
) -> BillingParty | None:
    """Der Empfänger einer Schule aus einer Anfrage ohne Bestellung: Ohne sie bliebe er nur übrig."""
    if school.billing_party_id is None or _unordered_since(requests, school) is None:
        return None
    return schools.get_billing_party(school.billing_party_id)


def _school_delete(
    request: Request,
    schools: SchoolRepository,
    requests: SchoolRequestRepository | None,
    school: School,
    errors: Mapping[str, str] | None = None,
    *,
    has_invoice: bool = False,
    refused: bool = False,
) -> Response:
    """Mit Rechnung bleibt nur das Archivieren: Belege sind acht Jahre aufzubewahren."""
    party = _leftover_party(schools, requests, school)
    return _page(
        request,
        "school_delete.html",
        errors=errors,
        status_code=409 if refused else 200,
        has_invoice=has_invoice,
        refused=refused,
        school=school,
        party=party,
        party_is_older=schools.is_party_older(school.id),
        party_users=[user for user in _users(schools, party) if user.id != school.id] if party else [],
        state=_state_text(school, _today(request)),
        state_key=license_state(school, _today(request)).value,
        running=_running(request, school),
        agreement_day=german_day(school.agreement_on) if school.agreement_on else "",
    )


@router.get("/schools/{school_id}/delete", response_class=HTMLResponse)
def delete_confirmation(
    request: Request,
    school_id: str,
    _: OwnerSessionDep,
    schools: SchoolsDep,
    invoices: InvoiceRepositoryDep,
    requests: SchoolRequestRepositoryDep,
) -> Response:
    """Bestätigungsseite; löscht selbst nie."""
    school = _school_or_404(schools, school_id)
    has_invoice = invoices is not None and invoices.has_invoices(school.id)
    return _school_delete(request, schools, requests, school, has_invoice=has_invoice)


@router.post("/schools/{school_id}/delete", dependencies=[Depends(require_csrf)])
def delete_school(
    request: Request,
    school_id: str,
    _: OwnerSessionDep,
    schools: SchoolsDep,
    invoices: InvoiceRepositoryDep,
    requests: SchoolRequestRepositoryDep,
    form: FormDep,
) -> Response:
    """``delete_party`` ist die Kennung des Empfängers, den die Seite zum Mitlöschen angeboten hat."""
    school = _school_or_404(schools, school_id)
    if invoices is not None and invoices.has_invoices(school.id):
        return _school_delete(request, schools, requests, school, has_invoice=True, refused=True)
    if _running(request, school) and form.get("confirm") != "on":
        message = "Setz das Häkchen, wenn du die Schule trotz laufender Lizenz löschen willst."
        return _school_delete(request, schools, requests, school, {"confirm": message})
    wanted = form.get("delete_party")
    party = _leftover_party(schools, requests, school) if wanted else None
    party_id = party.id if party and str(party.id) == wanted else None
    try:
        party_deleted = schools.delete_school(school.id, party_id=party_id)
    except sqlite3.IntegrityError:
        # Eben noch eine Rechnung ausgestellt
        return _school_delete(request, schools, requests, school, has_invoice=True, refused=True)
    # Eben kann ihn auch jemand von Hand gelöscht haben
    party_kept = not party_deleted and wanted in {str(party.id) for party in schools.list_billing_parties()}
    result = "with_party" if party_deleted else "party_kept" if party_kept else "1"
    return RedirectResponse(f"{SCHOOLS_PATH}?deleted={result}", status_code=303)


# --- Rechnungsempfänger ---


def _billing_choice(
    request: Request,
    schools: SchoolRepository,
    factor: SecondFactorDep,
    school: School,
    *,
    values: Mapping[str, str] | None = None,
    errors: Mapping[str, str] | None = None,
) -> Response:
    return _page(
        request,
        "billing_form.html",
        errors=errors,
        school=school,
        party=None,
        parties=schools.list_billing_parties(),
        no_party=NO_PARTY,
        factor_enabled=factor.is_enabled(),
        values=values or {},
    )


@router.get("/schools/{school_id}/billing", response_class=HTMLResponse)
def choose_billing_party(
    request: Request, school_id: str, _: AdminSessionDep, schools: SchoolsDep, factor: SecondFactorDep
) -> Response:
    return _billing_choice(request, schools, factor, _school_or_404(schools, school_id))


@router.post("/schools/{school_id}/billing", dependencies=[Depends(require_csrf)])
def set_billing_party(
    request: Request,
    school_id: str,
    _: AdminSessionDep,
    schools: SchoolsDep,
    factor: SecondFactorDep,
    form: FormDep,
) -> Response:
    """Zwei Formulare auf einer Seite; ``action`` sagt, welches abgeschickt wurde."""
    school = _school_or_404(schools, school_id)
    action = form.get("action")
    if action == "assign":
        wanted = form.get("party_id", "")
        party_id = None if wanted == NO_PARTY else _party_or_404(schools, wanted).id
        try:
            assigned = schools.set_billing_party(school.id, party_id)
        except sqlite3.IntegrityError:
            raise _no_party() from None  # inzwischen gelöscht
    elif action == "create":
        _require_factor(factor)
        content, errors = parse_billing(form)
        if content is None:
            return _billing_choice(request, schools, factor, school, values=form, errors=errors)
        assigned = schools.create_assigned_billing_party(school.id, content) is not None
    else:
        raise HTTPException(status_code=400, detail="Unbekannte Aktion.")
    if not assigned:
        raise _no_school()  # inzwischen gelöscht
    return _saved(school, "billing")


def _everyone(schools: SchoolRepository) -> list[School]:
    """Alle Schulen, archivierte zuletzt."""
    return schools.list_schools() + schools.list_schools(archived=True)


def _users(schools: SchoolRepository, party: BillingParty) -> list[School]:
    """Alle Schulen mit diesem Empfänger, archivierte zuletzt."""
    return [school for school in _everyone(schools) if school.billing_party_id == party.id]


def _origin(users: list[School], school_id: str | None) -> School | None:
    """Wohin es zurückgeht: die genannte Schule, wenn sie den Empfänger benutzt, sonst die Empfängerliste."""
    return next((school for school in users if str(school.id) == school_id), None)


def _billing_edit(
    request: Request,
    party: BillingParty,
    users: list[School],
    origin: School | None,
    values: Mapping[str, object],
    errors: Mapping[str, str] | None = None,
) -> Response:
    return _page(
        request,
        "billing_form.html",
        errors=errors,
        school=origin,
        party=party,
        users=users,
        damaged=party.content.name == UNREADABLE,
        values=values,
    )


@router.get("/billing", response_class=HTMLResponse)
def billing_list(
    request: Request,
    _: AdminSessionDep,
    schools: BillingDep,
    factor: SecondFactorDep,
    deleted: str | None = None,
    saved: str | None = None,
) -> Response:
    everyone = _everyone(schools)
    rows = [
        {
            "id": party.id,
            "name": party.content.name,
            "address": party.content.street or next(iter(party.content.address_lines), ""),
            "users": [school for school in everyone if school.billing_party_id == party.id],
        }
        for party in schools.list_billing_parties()
    ]
    return _page(
        request,
        "billing.html",
        rows=rows,
        message=DELETED.get(deleted or "") or (SAVED["billing"] if saved == "billing" else ""),
        can_edit=factor.is_enabled() or bool(everyone),  # wie ``require_schools``
    )


@router.get("/billing/{party_id}/edit", response_class=HTMLResponse)
def edit_billing_party(
    request: Request, party_id: str, _: AdminSessionDep, schools: SchoolsDep, school: str | None = None
) -> Response:
    party = _party_or_404(schools, party_id)
    users = _users(schools, party)
    values = {} if party.content.name == UNREADABLE else asdict(party.content)
    return _billing_edit(request, party, users, _origin(users, school), values)


@router.post("/billing/{party_id}/edit", dependencies=[Depends(require_csrf)])
def update_billing_party(
    request: Request, party_id: str, _: AdminSessionDep, schools: SchoolsDep, form: FormDep
) -> Response:
    party = _party_or_404(schools, party_id)
    users = _users(schools, party)
    origin = _origin(users, form.get("school"))
    content, errors = parse_billing(form)
    if content is None:
        return _billing_edit(request, party, users, origin, form, errors)
    schools.update_billing_party(party.id, content)
    if origin:
        return _saved(origin, "billing")
    return RedirectResponse(f"{BILLING_PATH}?saved=billing", status_code=303)


def _billing_delete(
    request: Request, schools: SchoolRepository, party: BillingParty, *, refused: bool = False
) -> Response:
    return _page(
        request,
        "billing_delete.html",
        status_code=409 if refused else 200,
        party=party,
        users=_users(schools, party),
        refused=refused,
    )


@router.get("/billing/{party_id}/delete", response_class=HTMLResponse)
def billing_delete_confirmation(
    request: Request, party_id: str, _: OwnerSessionDep, schools: BillingDep
) -> Response:
    """Bestätigungsseite; löscht selbst nie."""
    return _billing_delete(request, schools, _party_or_404(schools, party_id))


@router.post("/billing/{party_id}/delete", dependencies=[Depends(require_csrf)])
def delete_billing_party(
    request: Request, party_id: str, _: OwnerSessionDep, schools: BillingDep
) -> Response:
    party = _party_or_404(schools, party_id)
    try:
        # Ob ihn noch eine Schule benutzt, entscheidet die Datenbank: So zählt auch eine Zuordnung von eben
        schools.delete_billing_party(party.id)
    except sqlite3.IntegrityError:
        return _billing_delete(request, schools, party, refused=True)
    # Nach dem letzten Empfänger kann die Liste ohne zweiten Faktor nicht mehr erreichbar sein
    target = BILLING_PATH if schools.has_billing_parties() else SCHOOLS_PATH
    return RedirectResponse(f"{target}?deleted=billing", status_code=303)
