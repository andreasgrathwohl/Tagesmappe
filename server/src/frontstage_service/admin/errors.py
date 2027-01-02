"""Fehlerseiten der Verwaltung: Klartext und ein Weg zurück statt JSON."""

from http import HTTPStatus

from fastapi import Request
from fastapi.exception_handlers import http_exception_handler, request_validation_exception_handler
from fastapi.exceptions import RequestValidationError
from fastapi.responses import Response
from starlette.exceptions import HTTPException

from .auth import LOGIN_PATH, OwnerRequired, is_logged_in
from .csrf import csrf_token
from .templating import templates

# Bereich nach dem Anfang der Adresse: Navigationseintrag und Liste
AREAS = {
    "/admin/schools": ("schools", "/admin/schools", "Zu den Schulen"),
    "/admin/requests": ("schools", "/admin/requests", "Zu den Anfragen"),
    "/admin/billing": ("schools", "/admin/billing", "Zu den Rechnungsempfängern"),
    "/admin/orders": ("schools", "/admin/schools", "Zu den Schulen"),
    "/admin/invoices": ("invoices", "/admin/invoices", "Zu den Rechnungen"),
    "/admin/settings/billing": ("settings", "/admin/settings/billing", "Zu den Einstellungen für Rechnungen"),
    "/admin/settings/accounts": ("settings", "/admin/settings/accounts", "Zu den Konten"),
    "/admin/account": ("account", "/admin/account", "Zu deinem Konto"),
    "/admin/feedback": ("feedback", "/admin/feedback", "Zu den Rückmeldungen"),
}
HOME = ("overview", "/admin/", "Zur Übersicht")
TEXTS = {
    403: (
        "Nicht gespeichert",
        "Deine Sitzung ist abgelaufen oder die Seite war zu lange offen. "
        "Deine letzte Eingabe wurde nicht gespeichert.",
    ),
    404: ("Nicht gefunden", "Diese Seite gibt es nicht oder nicht mehr."),
}


def _is_page(request: Request) -> bool:
    path = request.url.path
    return (
        path.startswith("/admin/")
        and not path.startswith("/admin/static/")
        and request.headers.get("HX-Request") != "true"
    )


async def admin_validation_error(request: Request, exc: RequestValidationError) -> Response:
    """Eine Kennung in der Adresse, die keine ist, gibt es nicht: dieselbe Seite wie für eine unbekannte."""
    if not _is_page(request):
        return await request_validation_exception_handler(request, exc)
    in_path = any(error["loc"][0] == "path" for error in exc.errors())
    return await admin_http_exception(request, HTTPException(404 if in_path else 422))


async def admin_http_exception(request: Request, exc: HTTPException) -> Response:
    """Nur für Seiten der Verwaltung; htmx, Weiterleitungen und die Schnittstellen behalten ihre Antwort."""
    path = request.url.path
    if exc.status_code < 400 or not _is_page(request):
        return await http_exception_handler(request, exc)
    heading, message = TEXTS.get(exc.status_code, ("Das hat nicht geklappt", "Versuch es noch einmal."))
    # Eigene Meldungen sind deutsch; ohne Angabe setzt Starlette den englischen Namen des Statuscodes ein
    if exc.status_code != 403 and exc.detail != HTTPStatus(exc.status_code).phrase:
        message = exc.detail
    logged_in = is_logged_in(request)
    nav, target, label = next((area for prefix, area in AREAS.items() if path.startswith(prefix)), HOME)
    if isinstance(exc, OwnerRequired):
        heading = exc.detail.rstrip(".")
        message = (
            "Du bist als Mitarbeit angemeldet. Löschen, Einstellungen und Konten sind Inhabern vorbehalten."
            " Geändert wurde nichts."
        )
        if nav == "settings":  # dorthin führt für die Mitarbeit kein Weg
            nav, target, label = HOME
    return templates.TemplateResponse(
        request,
        "admin/error.html",
        {
            "csrf_token": csrf_token(request),
            "logged_in": logged_in,
            "nav": nav,
            "heading": heading,
            "message": message,
            "target": target if logged_in else LOGIN_PATH,
            "target_label": label if logged_in else "Anmelden",
        },
        status_code=exc.status_code,
        headers={**(exc.headers or {}), "Cache-Control": "no-store"},
    )
