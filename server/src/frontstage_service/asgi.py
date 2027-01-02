"""Einstiegspunkt nur für Uvicorn; Tests importieren dieses Modul nie, sondern main.create_app."""

import os

from .access_log import hide_invite_tokens
from .main import create_app
from .settings import Settings

hide_invite_tokens()
app = create_app(Settings.from_env(os.environ))
