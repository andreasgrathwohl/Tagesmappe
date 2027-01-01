"""Öffentliches Anfrageformular für Schulen: ohne Konto, ohne Cookie und ohne Skript.

Ohne Sitzung gibt es kein CSRF-Token; stattdessen wird geprüft, von welcher Seite die Anfrage kommt. Nichts
aus einer Anfrage gelangt in Logs oder Weiterleitungen.
"""

import logging
import sqlite3
import threading
from collections.abc import Callable, Mapping, Sequence
from datetime import datetime, timedelta
from decimal import Decimal
from functools import cache
from hashlib import sha256
from math import ceil
from pathlib import Path
from urllib.parse import urlsplit
from uuid import UUID, uuid4

from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response
from fastapi.templating import Jinja2Templates

from ..admin.body_limit import SCHOOL_REQUEST_PATH
from ..admin.routes_schools import FormDep
from ..admin.templating import TEMPLATE_DIR
from ..deps import InvoiceRepositoryDep, SchoolRequestRepositoryDep
from ..invoices.models import euro
from ..invoices.pricing import PriceTier, suggest_lines
from ..invoices.repository import InvoiceRepository
from ..ratelimit import client_key
from ..schools.forms import max_length, printable_text
from .forms import BILLING_PREFIX, parse_request
from .models import MAX_MESSAGE, RequestContent
from .repository import SchoolRequestRepository

logger = logging.getLogger(__name__)

router = APIRouter(include_in_schema=False)

DONE_PATH = f"{SCHOOL_REQUEST_PATH}gesendet/"
NO_STORE = {"Cache-Control": "no-store"}
READ = ["GET", "HEAD"]
# Verstecktes Feld: Nur Programme füllen es aus
TRAP_FIELD = "website"
TRAP_MESSAGE = "Schulanfrage verworfen: verstecktes Feld %d-mal ausgefüllt seit der letzten Zeile"
BUSY_MESSAGE = "Schulanfrage nicht gespeichert: alle Plätze belegt, %d-mal seit der letzten Zeile"
LOG_INTERVAL = timedelta(minutes=1)
# In der Reihenfolge des Formulars; danach richtet sich die Liste der Fehler
LABELS = {
    "school_name": "Name der Schule",
    "city": "Ort",
    "contact_name": "Ansprechperson",
    "contact_email": "E-Mail",
    "seats": "Zahl der Lehrkräfte",
    "billing_name": "Name des Rechnungsempfängers",
    "billing_address_extra": "Adresszusatz",
    "billing_street": "Straße und Hausnummer",
    "billing_postcode": "PLZ",
    "billing_city": "Ort des Rechnungsempfängers",
    "billing_route_id": "Leitweg-ID",
    "message": "Nachricht",
}
# So viele Lehrkräfte hat das Rechenbeispiel unter den Preisen
EXAMPLE_SEATS = 40
# So lange wartet eine Anfrage höchstens auf die Sperre, so viele speichern oder warten höchstens zugleich:
# Hängt die Datenbank, belegten sie sonst alle Threads des Dienstes
LOCK_SECONDS = 2
MAX_STORING = 4
TOO_MANY_SENDER = "Von deinem Anschluss kamen gerade mehrere Anfragen."
TOO_MANY_TOTAL = "Gerade kommen sehr viele Anfragen an."
FULL = "Gerade können wir keine weitere Anfrage annehmen."
BUSY = "Das Speichern hat nicht geklappt. Schick die Anfrage bitte gleich noch einmal ab."


class ThrottledLog:
    """Zählt Treffer und schreibt höchstens eine Zeile je Minute, damit niemand das Log füllt.

    ``message`` bekommt die Zahl der Treffer seit der letzten Zeile.
    """

    def __init__(self, message: str, clock: Callable[[], datetime]) -> None:
        self._message = message
        self._clock = clock
        self._lock = threading.Lock()
        self._count = 0
        self._logged_at: datetime | None = None

    def hit(self) -> None:
        with self._lock:
            self._count += 1
            now = self._clock()
            if self._logged_at is not None and now - self._logged_at < LOG_INTERVAL:
                return
            count, self._count, self._logged_at = self._count, 0, now
        # WARNING, weil der Dienst kein Logging einrichtet: Darunter erscheint nichts
        logger.warning(self._message, count)


def _max_length(field: str) -> int:
    return MAX_MESSAGE if field == "message" else max_length(field.removeprefix(BILLING_PREFIX))


@cache
def _stylesheet(landing_dir: Path) -> str:
    """Adresse mit derselben Versionsmarke wie auf den gebauten Seiten (tools/build_guide.py)."""
    content = (landing_dir / "assets" / "site.css").read_bytes().replace(b"\r\n", b"\n")
    return f"/assets/site.css?v={sha256(content).hexdigest()[:10]}"


# Eigene Umgebung: Die der Verwaltung bringt Navigation und Zähler mit
templates = Jinja2Templates(directory=TEMPLATE_DIR)
templates.env.globals["max_length"] = _max_length
templates.env.globals["labels"] = LABELS
templates.env.filters["euro"] = euro


def requests_open(requests: SchoolRequestRepository | None) -> bool:
    """Ohne ``DATA_KEY`` (``None``) immer zu."""
    return requests is not None and requests.is_open()


def _page(
    request: Request,
    name: str,
    status_code: int = 200,
    headers: dict[str, str] | None = None,
    **context: object,
) -> HTMLResponse:
    context["stylesheet"] = _stylesheet(request.app.state.settings.landing_dir)
    return templates.TemplateResponse(
        request, f"public/{name}", context, status_code=status_code, headers=NO_STORE | (headers or {})
    )


def _price_rows(tiers: Sequence[PriceTier]) -> list[tuple[str, Decimal]]:
    rows = []
    first = 1
    for tier in tiers:
        if tier.up_to is None:
            rows.append((f"ab {first}", tier.price))
            break
        rows.append((str(first) if first == tier.up_to else f"{first} bis {tier.up_to}", tier.price))
        first = tier.up_to + 1
    return rows


def _example(tiers: Sequence[PriceTier], minimum: Decimal) -> str:
    """Rechenweg mit denselben Positionen wie auf der Rechnung."""
    lines = suggest_lines(tiers, minimum, EXAMPLE_SEATS)
    parts = [
        f"{euro(line.net)} bis zum Mindestbetrag"
        if line.is_surcharge
        else f"{line.quantity:f}\u00a0×\u00a0{euro(line.unit_price)}"
        for line in lines
    ]
    way = " und ".join(filter(None, (", ".join(parts[:-1]), parts[-1])))
    total = euro(sum((line.net for line in lines), Decimal(0)))
    return f"Beispiel für {EXAMPLE_SEATS} Lehrkräfte: {way}, zusammen {total} netto im Schuljahr."


def _prices(invoices: InvoiceRepository | None) -> dict[str, object]:
    """Leer, wenn die Preise nicht zu lesen sind: Anfragen geht auch ohne sie."""
    if invoices is None:
        return {}
    try:
        tiers, minimum = invoices.get_pricing()
    except sqlite3.Error:
        logger.warning("Preise für das Anfrageformular nicht lesbar")
        return {}
    return {"prices": _price_rows(tiers), "minimum": minimum, "example": _example(tiers, minimum)}


def _shown(form: Mapping[str, str]) -> dict[str, str]:
    """Eingaben zum Wiederanzeigen, ohne Unsichtbares und einzelne Surrogate (nicht kodierbar)."""
    return {
        field: printable_text(value.replace("\r\n", "\n").replace("\r", "\n"))
        for field, value in form.items()
    }


def _form_page(
    request: Request,
    invoices: InvoiceRepository | None,
    request_id: UUID,
    form: Mapping[str, str],
    *,
    errors: Mapping[str, str] | None = None,
    problem: str = "",
    status_code: int = 200,
    retry_after: int | None = None,
) -> HTMLResponse:
    errors = errors or {}
    return _page(
        request,
        "school_request.html",
        status_code,
        {} if retry_after is None else {"Retry-After": str(retry_after)},
        request_id=request_id,
        values=_shown(form),
        errors={field: errors[field] for field in LABELS if field in errors},
        problem=problem,
        **_prices(invoices),
    )


def _closed(request: Request, *, sent: bool = False) -> HTMLResponse:
    return _page(
        request,
        "school_request_refused.html",
        404,
        heading="Anfragen nehmen wir gerade nicht an",
        text="Deine Eingaben wurden nicht gespeichert." if sent else "",
        retry=False,
    )


def _is_foreign(request: Request) -> bool:
    """Ob eine andere Website das Formular abgeschickt hat.

    ``Sec-Fetch-Site`` setzt der Browser selbst und geht vor; ``Origin`` hilft bei älteren. Verglichen wird
    nur der Name: Hinter dem Tunnel spricht der Dienst http. Fehlt beides, ist es kein heutiger Browser. Dann
    wird angenommen, denn es gibt weder Anmeldung noch Cookie, die eine fremde Seite ausnutzen könnte.
    """
    site = request.headers.get("sec-fetch-site")
    if site is not None:
        return site not in ("same-origin", "none")
    origin = request.headers.get("origin")
    if origin is None:
        return False
    try:
        return urlsplit(origin).netloc.lower() != request.headers.get("host", "").lower()
    except ValueError:
        return True


def _form_id(form: Mapping[str, str]) -> UUID:
    """Die Einmal-Kennung des Formulars; eine unbrauchbare wird ersetzt, damit nichts verloren geht."""
    try:
        return UUID(form.get("request_id", ""))
    except ValueError:
        return uuid4()


def _waiting(seconds: int) -> str:
    minutes = ceil(seconds / 60)
    if minutes > 90:
        duration = f"{ceil(minutes / 60)} Stunden"
    else:
        duration = "einer Minute" if minutes == 1 else f"{minutes} Minuten"
    return f"Versuch es in {duration} noch einmal."


def _sender(request: Request) -> str:
    return client_key(request.client.host if request.client else "unknown")


def _count(request: Request) -> tuple[int, str] | None:
    """Zählt die Anfrage; ``None``, wenn sie gespeichert werden darf, sonst Wartezeit und Meldung."""
    state = request.app.state
    sender = _sender(request)
    if (wait := state.school_request_limiter.check(sender)) is not None:
        return wait, f"{TOO_MANY_SENDER} {_waiting(wait)}"
    if (wait := state.school_request_global_limiter.check("*")) is not None:
        state.school_request_limiter.forget_latest(sender)
        return wait, f"{TOO_MANY_TOTAL} {_waiting(wait)}"
    return None


def _uncount(request: Request) -> None:
    """Nicht gespeichert: zählt nicht."""
    state = request.app.state
    state.school_request_limiter.forget_latest(_sender(request))
    state.school_request_global_limiter.forget_latest("*")


def _store(requests: SchoolRequestRepository, request_id: UUID, content: RequestContent) -> str:
    """Leer, wenn gespeichert; sonst die Meldung."""
    try:
        return "" if requests.add(request_id, content) else FULL
    except sqlite3.OperationalError:
        logger.warning("Schulanfrage nicht gespeichert: Datenbank nicht verfügbar")
        return BUSY


def _accept(
    request: Request, requests: SchoolRequestRepository, request_id: UUID, content: RequestContent
) -> tuple[int, str, int | None] | None:
    """Speichert höchstens einmal; sonst Status, Meldung und Wartezeit.

    Nur unter der Sperre: Der zweite Klick sieht, was der erste gespeichert hat, und zählt nicht.
    """
    if requests.is_stored(request_id, content):
        return None
    if (refusal := _count(request)) is not None:
        wait, problem = refusal
        return 429, problem, wait
    if problem := _store(requests, request_id, content):
        _uncount(request)
        return 503, problem, None
    return None


def _accept_in_turn(
    request: Request, requests: SchoolRequestRepository, request_id: UUID, content: RequestContent
) -> tuple[int, str, int | None] | None:
    """Wie ``_accept``; wer zu lange warten müsste, bekommt ``BUSY``."""
    state = request.app.state
    slots, lock = state.school_request_slots, state.school_request_lock
    if not slots.acquire(blocking=False):
        state.school_request_busy.hit()
        return 503, BUSY, None
    try:
        if not lock.acquire(timeout=LOCK_SECONDS):
            state.school_request_busy.hit()
            return 503, BUSY, None
        try:
            return _accept(request, requests, request_id, content)
        finally:
            lock.release()
    finally:
        slots.release()


@router.api_route(DONE_PATH.rstrip("/"), methods=READ)
def redirect_to_done() -> RedirectResponse:
    return RedirectResponse(DONE_PATH, status_code=308)


@router.api_route(SCHOOL_REQUEST_PATH.rstrip("/"), methods=READ)
def redirect_to_form() -> RedirectResponse:
    return RedirectResponse(SCHOOL_REQUEST_PATH, status_code=308)


@router.api_route(SCHOOL_REQUEST_PATH, methods=READ)
def show_form(
    request: Request, requests: SchoolRequestRepositoryDep, invoices: InvoiceRepositoryDep
) -> Response:
    if not requests_open(requests):
        return _closed(request)
    return _form_page(request, invoices, uuid4(), {})


@router.post(SCHOOL_REQUEST_PATH)
def send_form(
    request: Request, form: FormDep, requests: SchoolRequestRepositoryDep, invoices: InvoiceRepositoryDep
) -> Response:
    # Auch hier: Jemand kann das Formular offen haben, während es ausgeschaltet wird
    if requests is None or not requests.is_open():
        return _closed(request, sent=True)
    if _is_foreign(request):
        return _page(
            request,
            "school_request_refused.html",
            403,
            heading="Nicht gesendet",
            text="Die Anfrage kam nicht von unserer Seite. Füll das Formular bitte hier aus.",
            retry=True,
        )
    request_id = _form_id(form)
    # Jeder Versuch zählt, auch Wiederholungen: Sonst belegte ein Absender allein alle Plätze. Erst nach der
    # Herkunft, damit fremde Seiten niemandes Versuche verbrauchen.
    if (wait := request.app.state.school_request_attempt_limiter.check(_sender(request))) is not None:
        problem = f"{TOO_MANY_SENDER} {_waiting(wait)}"
        return _form_page(
            request, invoices, request_id, form, problem=problem, status_code=429, retry_after=wait
        )
    done = RedirectResponse(DONE_PATH, status_code=303, headers=NO_STORE)
    if form.get(TRAP_FIELD):
        request.app.state.school_request_trap.hit()
        return done
    content, errors = parse_request(form)
    if content is None:
        return _form_page(request, invoices, request_id, form, errors=errors, status_code=422)
    if (refusal := _accept_in_turn(request, requests, request_id, content)) is None:
        return done
    status_code, problem, wait = refusal
    return _form_page(
        request, invoices, request_id, form, problem=problem, status_code=status_code, retry_after=wait
    )


@router.api_route(DONE_PATH, methods=READ)
def show_done(request: Request, requests: SchoolRequestRepositoryDep) -> Response:
    """Auch nach dem Ausschalten: Wer gerade gesendet hat, soll nicht das Gegenteil lesen."""
    return _closed(request) if requests is None else _page(request, "school_request_done.html")
