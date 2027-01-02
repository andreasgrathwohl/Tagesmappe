"""Jinja2-Umgebung der Verwaltung (Autoescape für HTML ist aktiv)."""

from hashlib import sha256
from pathlib import Path
from urllib.parse import quote

from fastapi import Request
from fastapi.templating import Jinja2Templates

from ..db import open_connection
from ..invoices.models import euro, german_number
from ..invoices.repository import InvoiceRepository
from ..mail_address import is_mail_address
from ..models import FeedbackFilter, FeedbackStatus
from ..repository import FeedbackRepository
from ..school_requests.repository import SchoolRequestRepository
from ..schools.forms import max_length
from ..schools.models import berlin_today, german_day
from .auth import current_admin, is_owner

TEMPLATE_DIR = Path(__file__).resolve().parent.parent / "templates"
STATIC_DIR = Path(__file__).resolve().parent.parent / "static" / "admin"


def _asset_version() -> str:
    """Kennung des Inhalts: Nach einem Update zeigt kein Browser die neue Seite mit altem Stil."""
    content = b"".join((STATIC_DIR / name).read_bytes() for name in ("admin.css", "admin.js"))
    return sha256(content).hexdigest()[:12]


def mail_link(address: str) -> str:
    """Ziel eines ``mailto:``-Links; leer, wenn es keine einzelne Adresse ist.

    Vor dem @ sind auch ``?`` und ``&`` erlaubt: Ohne Kodierung setzte eine fremde Adresse damit Betreff oder
    weitere Empfänger.
    """
    return f"mailto:{quote(address, safe='@')}" if is_mail_address(address) else ""


def _navigation(request: Request) -> dict[str, object]:
    """Zähler der Navigation als Funktion: Nur Seiten mit Navigation fragen die Datenbank."""

    def navigation_counts() -> dict[str, tuple[int, str]]:
        """Zahl und Wort je Bereich; ohne etwas zu entschlüsseln."""
        state = request.app.state
        connection = open_connection(state.settings.data_dir)
        try:
            repository = FeedbackRepository(connection, state.clock, state.cipher)
            invoices = InvoiceRepository(connection, state.clock, state.cipher)
            requests = SchoolRequestRepository(connection, state.clock, state.cipher).count()
            return {
                "schools": (requests, "Anfrage" if requests == 1 else "Anfragen"),
                "feedback": (
                    repository.list(FeedbackFilter(status=FeedbackStatus.new), limit=0, offset=0)[1],
                    "neu",
                ),
                "invoices": (invoices.overdue(berlin_today(state.clock()))[0], "überfällig"),
            }
        finally:
            connection.close()

    return {"navigation_counts": navigation_counts}


def _account(request: Request) -> dict[str, object]:
    """``me``: angemeldetes Konto, ``None`` beim gemeinsamen Passwort; ``may_manage``: darf alles."""
    return {"me": current_admin(request), "may_manage": is_owner(request)}


templates = Jinja2Templates(directory=TEMPLATE_DIR, context_processors=[_navigation, _account])
# Global, weil importierte Makros den Kontext der Seite nicht sehen
templates.env.globals["max_length"] = max_length
templates.env.globals["asset_version"] = _asset_version()
# Beträge und Zahlen überall wie auf dem Beleg
templates.env.filters["euro"] = euro
templates.env.filters["german_number"] = german_number
templates.env.filters["german_day"] = german_day
templates.env.filters["mail_link"] = mail_link
