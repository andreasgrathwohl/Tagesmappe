"""Jinja2-Umgebung der Verwaltung (Autoescape für HTML ist aktiv)."""

from pathlib import Path

from fastapi.templating import Jinja2Templates

from ..schools.forms import max_length

TEMPLATE_DIR = Path(__file__).resolve().parent.parent / "templates"
STATIC_DIR = Path(__file__).resolve().parent.parent / "static" / "admin"

templates = Jinja2Templates(directory=TEMPLATE_DIR)
# Global, weil importierte Makros den Kontext der Seite nicht sehen
templates.env.globals["max_length"] = max_length
