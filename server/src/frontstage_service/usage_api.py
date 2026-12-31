"""Annahme der Nutzungsdaten aus der App (ADR-0029)."""

import hmac
import logging
import sqlite3

from fastapi import APIRouter, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import Response
from pydantic import ValidationError

from .api import _disk_low, _error, _too_many
from .deps import SettingsDep, UsageRepositoryDep
from .models import UsageIn
from .ratelimit import client_key
from .repository import BERLIN
from .usage_metrics import iso_week, shifted

router = APIRouter(prefix="/api/v1", tags=["usage"])
logger = logging.getLogger("frontstage_service.usage")

MAX_USAGE_BYTES = 8_192
MAX_WEEKS_BACK = 2


@router.post("/usage")
async def receive_usage(request: Request, settings: SettingsDep, repository: UsageRepositoryDep) -> Response:
    """Prüft, addiert und vergisst. 204 heißt „gezählt“, auch bei einer Wiederholung.

    Protokolliert wird nie der Inhalt, auch nicht der einer abgelehnten Sendung.
    """
    given = request.headers.get("X-Frontstage-App-Key", "").encode()
    if not hmac.compare_digest(given, settings.app_key.encode()):
        return _error(401, "Ungültiger Schlüssel.")

    # Eigene Begrenzer: Am Montagmorgen senden viele Geräte, oft hinter derselben Schuladresse. Das darf
    # nie das Kontingent der Rückmeldungen verbrauchen.
    sender = client_key(request.client.host if request.client else "unknown")
    wait = request.app.state.usage_limiter.check(sender)
    if wait is None:
        wait = request.app.state.usage_global_limiter.check("*")
    if wait is not None:
        return _too_many(wait)
    if _disk_low(settings.data_dir):
        return _error(507, "Speicher voll.")

    raw_length = request.headers.get("content-length")
    if raw_length is None:
        return _error(411, "Die Angabe der Länge fehlt.")
    if not raw_length.isdecimal():
        return _error(422, "Ungültige Anfrage.")
    if int(raw_length) > MAX_USAGE_BYTES:
        return _error(413, "Die Anfrage ist zu groß.")

    try:
        usage = UsageIn.model_validate_json(await request.body())
    except ValidationError:
        return _error(422, "Ungültige Nutzungsdaten.")
    # Die laufende Woche ist erlaubt: Anderswo kann sie nach Ortszeit schon vorbei sein.
    current = iso_week(request.app.state.clock().astimezone(BERLIN).date())
    if not shifted(current, -MAX_WEEKS_BACK) <= usage.week <= current:
        return _error(422, "Diese Woche wird nicht angenommen.")

    try:
        await run_in_threadpool(repository.add, usage)
    except sqlite3.OperationalError:
        logger.warning("usage storage failed")
        return _error(503, "Vorübergehend nicht verfügbar.", {"Retry-After": "30"})
    return Response(status_code=204)
