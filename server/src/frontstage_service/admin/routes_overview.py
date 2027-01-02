"""Startseite der Verwaltung: was zu tun ist (FR-18.6)."""

from datetime import date, timedelta

from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from ..deps import (
    InvoiceRepositoryDep,
    RepositoryDep,
    SchoolRepositoryDep,
    SchoolRequestRepositoryDep,
    SecondFactorDep,
)
from ..invoices.models import REVENUE_LIMITS, TaxMode, euro, reached_revenue_limits
from ..invoices.repository import InvoiceRepository
from ..models import FeedbackFilter, FeedbackStatus
from ..school_requests.models import MAX_OPEN_REQUESTS, retention_ends_on, retention_ends_soon
from ..school_requests.repository import SchoolRequestRepository
from ..schools.models import GRACE_DAYS, LicenseState, School, berlin_today, german_day, license_state
from ..schools.repository import SchoolRepository
from .auth import AdminSessionDep, is_owner
from .csrf import csrf_token
from .order_view import BILLING_SETTINGS_PATH, INVOICES_PATH, backup_problem, small_business_ended
from .routes_feedback import LIST_PATH, NO_STORE
from .routes_invoices import _revenue
from .routes_school_requests import REQUESTS_PATH
from .routes_schools import BILLING_PATH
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


def _plural(count: int, one: str, many: str) -> str:
    return f"{count} {one if count == 1 else many}"


def _open_invoices(request: Request, invoices: InvoiceRepository, today: date) -> list[dict[str, str]]:
    """Was bei Aufträgen und Rechnungen zu tun ist, Dringendes zuerst; je Anlass eine Zeile.

    Was nur ein Inhaber erledigen kann (Einstellungen, Löschen), fehlt für die Mitarbeit.
    """
    found = []
    owner = is_owner(request)

    def add(href: str, title: str, what: str, state: str, label: str) -> None:
        found.append({"href": href, "title": title, "what": what, "state": state, "label": label})

    overdue, open_amount = invoices.overdue(today)
    if overdue:
        title = f"{_plural(overdue, 'Rechnung', 'Rechnungen')} überfällig"
        add(f"{INVOICES_PATH}?state=overdue", title, f"{euro(open_amount)} offen", "overdue", "überfällig")
    # Vor dem ersten Auftrag gibt es nichts, was eine Sicherung voraussetzt
    if owner and (problem := backup_problem(request)) and invoices.has_orders():
        known = request.app.state.backup_runner.last_success is not None
        title = "Die Sicherung ist veraltet" if known else "Die Sicherung fehlt"
        add(problem.href, title, "Ohne sie lässt sich keine Rechnung ausstellen.", "grace", "bald prüfen")
    if unissued := invoices.count_unissued_orders():
        title = f"{_plural(unissued, 'Auftrag', 'Aufträge')} ohne gültige Rechnung"
        add(
            f"{INVOICES_PATH}?state=unissued",
            title,
            "Schon angenommen, die Rechnung steht aus.",
            "confirmed",
            "offen",
        )
    refunds, refund_amount = invoices.refunds_due()
    if refunds:
        name = _plural(refunds, "stornierte Rechnung", "stornierte Rechnungen")
        what = f"{euro(refund_amount)} zu erstatten"
        add(f"{INVOICES_PATH}?state=cancelled", f"{name} mit offener Erstattung", what, "partly", "offen")
    # Bei Regelbesteuerung sagen die Grenzen nichts mehr; die Seite der Rechnungen nennt sie weiter
    if invoices.tax_mode_on(today) == TaxMode.small_business:
        last_year, (small_limit, large_limit) = today.year - 1, REVENUE_LIMITS
        last_total = invoices.received_in(last_year) + invoices.external_revenue(last_year)
        if owner and last_total > small_limit:
            add(
                f"{BILLING_SETTINGS_PATH}/tax-mode",
                f"Steuerart für {today.year} prüfen",
                f"Umsatz {last_year}: {euro(last_total)}, über der Grenze von {euro(small_limit)}. "
                + small_business_ended(today.year),
                "ended",
                "überschritten",
            )
        total = invoices.received_in(today.year) + invoices.external_revenue(today.year)
        if reached := reached_revenue_limits(total):
            exceeded = any(over for _, over in reached)
            limits = " ".join(
                f"{'Über der Grenze' if over else 'Mindestens 80 % der Grenze'} von {euro(limit)}."
                for limit, over in reached
            )
            advice = (
                small_business_ended(today.year)
                if total > large_limit
                else "Sprich mit deinem Steuerberater."
            )
            add(
                f"{INVOICES_PATH}#h-revenue",
                f"Umsatz {today.year}: {euro(total)}",
                f"{limits} {advice}",
                "ended" if exceeded else "grace",
                "überschritten" if exceeded else "bald erreicht",
            )
    if owner and (expired := len(invoices.expired(today))):
        title = f"{_plural(expired, 'Rechnung', 'Rechnungen')} zum Löschen frei"
        add(f"{INVOICES_PATH}?state=expired", title, "Die Aufbewahrung ist abgelaufen.", "none", "abgelaufen")
    return found


def _request_task(requests: SchoolRequestRepository) -> dict[str, str] | None:
    count = requests.count()
    if not count:
        return None
    task = {"href": REQUESTS_PATH, "title": _plural(count, "Anfrage von Schulen", "Anfragen von Schulen")}
    if count >= MAX_OPEN_REQUESTS:
        what = (
            f"Mehr als {MAX_OPEN_REQUESTS} nimmt der Dienst nicht an: Weitere Schulen werden gerade "
            "abgewiesen. Nimm Anfragen an oder lehne sie ab."
        )
        return task | {"what": what, "state": "ended", "label": "voll"}
    return task | {"what": "Noch nicht bearbeitet.", "state": "new", "label": "offen"}


def _leftover_task(requests: SchoolRequestRepository, owner: bool) -> dict[str, str] | None:
    count = requests.count_leftover_parties()
    if not count:
        return None
    return {
        "href": BILLING_PATH,
        "title": f"{count} Rechnungsempfänger ohne Schule",
        "what": "Löschen oder einer Schule zuordnen."
        if owner
        else "Einer Schule zuordnen oder einen Inhaber ums Löschen bitten.",
        "state": "none",
        "label": "übrig",
    }


def _schools_to_delete(
    requests: SchoolRequestRepository, schools: SchoolRepository, today: date, owner: bool
) -> list[dict[str, str]]:
    """Angenommene Schulen ohne Bestellung, deren Löschfrist bald endet oder vorbei ist.

    Auch archivierte und gesperrte: Ihre Daten sind noch da.
    """
    found = []
    what = (
        "Daten löschen oder Kontakt eintragen"
        if owner
        else "Kontakt eintragen oder einen Inhaber ums Löschen bitten"
    )
    for school_id, contact in requests.unordered_schools().items():
        if not retention_ends_soon(contact, today) or (school := schools.get_school(school_id)) is None:
            continue
        end = retention_ends_on(contact)
        over = today > end
        day = f"Die Frist {'endete' if over else 'endet'} am {german_day(end)}."
        found.append(
            {
                "id": str(school_id),
                "name": school.content.name,
                "what": f"Anfrage ohne Bestellung: {what}. {day}",
                "state": "overdue" if over else "grace",
                "label": "überfällig" if over else "bald löschen",
            }
        )
    return found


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
    invoices: InvoiceRepositoryDep,
    requests: SchoolRequestRepositoryDep,
    factor: SecondFactorDep,
) -> Response:
    # Alte Filterlinks zeigen noch hierher; nur die Parameter wandern mit, das Ziel steht fest
    if LIST_PARAMS.intersection(request.query_params):
        return RedirectResponse(f"{LIST_PATH}?{request.url.query}", status_code=303)
    # Nur die Anzahl: dieselbe Abfrage wie die Liste hinter dem Link, ohne Datensätze zu lesen
    _records, new_feedback = repository.list(FeedbackFilter(status=FeedbackStatus.new), limit=0, offset=0)
    today = berlin_today(request.app.state.clock())
    listed = schools.list_schools() if schools else []
    factor_enabled, owner = factor.is_enabled(), is_owner(request)
    to_delete = _schools_to_delete(requests, schools, today, owner) if requests and schools else []
    named = {entry["id"] for entry in to_delete}
    context = {
        "csrf_token": csrf_token(request),
        "logged_in": True,
        "nav": "overview",
        "tasks": _open_invoices(request, invoices, today) if invoices else [],
        "request_task": _request_task(requests) if requests else None,
        "leftover_task": _leftover_task(requests, owner) if requests else None,
        # Jede Schule nur einmal: Dass ihr die Lizenz fehlt, folgt schon aus dem ersten Hinweis
        "schools": to_delete + _open_work([s for s in listed if str(s.id) not in named], today),
        "revenue": _revenue(invoices, today.year) if invoices and invoices.has_invoices() else None,
        "shows_limits": invoices is not None and invoices.tax_mode_on(today) == TaxMode.small_business,
        "invoices_path": INVOICES_PATH,
        "new_feedback": new_feedback,
        "new_feedback_url": f"{LIST_PATH}?status={FeedbackStatus.new.value}",
        "has_key": request.app.state.cipher is not None,
        "next_end": _next_end(listed, today),
        "may_create_first": schools is not None and factor_enabled and not schools.has_schools(),
        "factor_missing": not factor_enabled,
        "has_accounts": factor.has_accounts(),
        "settings_path": SETTINGS_PATH,
    }
    return templates.TemplateResponse(request, "admin/overview.html", context, headers=NO_STORE)
