"""Jinja2-Umgebung der Verwaltung (Autoescape für HTML ist aktiv)."""

from hashlib import sha256
from pathlib import Path

from fastapi import Request
from fastapi.templating import Jinja2Templates

from ..db import open_connection
from ..invoices.models import euro, german_number
from ..invoices.repository import InvoiceRepository
from ..models import FeedbackFilter, FeedbackStatus
from ..repository import FeedbackRepository
from ..schools.forms import max_length
from ..schools.models import berlin_today, german_day

TEMPLATE_DIR = Path(__file__).resolve().parent.parent / "templates"
STATIC_DIR = Path(__file__).resolve().parent.parent / "static" / "admin"


def _asset_version() -> str:
    """Kennung des Inhalts: Nach einem Update zeigt kein Browser die neue Seite mit altem Stil."""
    content = b"".join((STATIC_DIR / name).read_bytes() for name in ("admin.css", "admin.js"))
    return sha256(content).hexdigest()[:12]


def _navigation(request: Request) -> dict[str, object]:
    """Zähler der Navigation als Funktion: Nur Seiten mit Navigation fragen die Datenbank."""

    def navigation_counts() -> dict[str, tuple[int, str]]:
        """Zahl und Wort je Bereich; ohne etwas zu entschlüsseln."""
        state = request.app.state
        connection = open_connection(state.settings.data_dir)
        try:
            repository = FeedbackRepository(connection, state.clock, state.cipher)
            invoices = InvoiceRepository(connection, state.clock, state.cipher)
            return {
                "feedback": (
                    repository.list(FeedbackFilter(status=FeedbackStatus.new), limit=0, offset=0)[1],
                    "neu",
                ),
                "invoices": (invoices.overdue(berlin_today(state.clock()))[0], "überfällig"),
            }
        finally:
            connection.close()

    return {"navigation_counts": navigation_counts}


templates = Jinja2Templates(directory=TEMPLATE_DIR, context_processors=[_navigation])
# Global, weil importierte Makros den Kontext der Seite nicht sehen
templates.env.globals["max_length"] = max_length
templates.env.globals["asset_version"] = _asset_version()
# Beträge und Zahlen überall wie auf dem Beleg
templates.env.filters["euro"] = euro
templates.env.filters["german_number"] = german_number
templates.env.filters["german_day"] = german_day
