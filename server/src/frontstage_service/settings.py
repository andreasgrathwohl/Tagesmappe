"""Einstellungen – ausschließlich aus der Umgebung."""

from __future__ import annotations

import base64
from collections.abc import Mapping
from dataclasses import dataclass, field
from pathlib import Path

from .crypto import KEY_LENGTH

MIN_SECRET_LENGTH = 32


class SettingsError(Exception):
    """Fehlende oder ungültige Einstellung; die Meldung ist deutsch und für den Betreiber gedacht."""


def _required(environ: Mapping[str, str], name: str) -> str:
    value = environ.get(name, "").strip()
    if not value:
        raise SettingsError(f"{name} fehlt (Umgebungsvariable nicht gesetzt).")
    return value


def _secret(environ: Mapping[str, str], name: str) -> str:
    value = _required(environ, name)
    if len(value) < MIN_SECRET_LENGTH:
        raise SettingsError(f"{name} ist zu kurz: mindestens {MIN_SECRET_LENGTH} Zeichen erforderlich.")
    return value


def read_data_key(environ: Mapping[str, str]) -> bytes | None:
    """``DATA_KEY`` ist freiwillig; die Meldung nennt nie den Wert."""
    value = environ.get("DATA_KEY", "").strip()
    if not value:
        return None
    try:
        key = base64.b64decode(value, validate=True)
    except ValueError:
        key = b""
    if len(key) != KEY_LENGTH:
        raise SettingsError(
            f"DATA_KEY ist ungültig: erwartet werden genau {KEY_LENGTH} Byte als base64"
            " (openssl rand -base64 32)."
        ) from None
    return key


def _bool(environ: Mapping[str, str], name: str, default: bool) -> bool:
    raw = environ.get(name)
    if raw is None or not raw.strip():
        return default
    value = raw.strip().lower()
    if value in ("true", "1", "yes"):
        return True
    if value in ("false", "0", "no"):
        return False
    raise SettingsError(f"{name} muss true oder false sein, nicht {raw!r}.")


@dataclass(frozen=True)
class Settings:
    app_key: str
    admin_password_hash: str
    session_secret: str
    retention_days: int = 365
    data_dir: Path = Path("/data")
    cookie_secure: bool = True
    # NOINDEX: Suchmaschinen aussperren (Header X-Robots-Tag und robots.txt).
    noindex: bool = False
    # LANDING_DIR: ein aus __file__ abgeleiteter Pfad trägt im Image nicht (nicht editierbare Installation).
    landing_dir: Path = Path("/app/landing")
    # Anbieterangaben für Impressum und Datenschutz (legal.py). Nie im Repository;
    # leer = die Seiten bleiben Entwurf.
    # LEGAL_ADDRESS: Zeilen durch | getrennt, etwa "Musterweg 1|12345 Musterstadt".
    legal_name: str = ""
    legal_address: str = ""
    legal_email: str = ""
    legal_phone: str = ""
    # TESTFLIGHT_URL: öffentlicher TestFlight-Link (https://testflight.apple.com/join/…). Leer oder in anderer
    # Form = die Startseite zeigt „Bald im App Store“ (landing_page.py).
    testflight_url: str = ""
    # DATA_KEY: verschlüsselt Texte und Bilder im Datenvolumen (ADR-0031). Nie in repr oder Log.
    data_key: bytes | None = field(default=None, repr=False)
    # BACKUP_DIR: Ordner für die tägliche verschlüsselte Sicherung (backup.py); leer = aus.
    backup_dir: Path | None = None

    @classmethod
    def from_env(cls, environ: Mapping[str, str]) -> Settings:
        app_key = _secret(environ, "APP_KEY")
        session_secret = _secret(environ, "SESSION_SECRET")
        admin_password_hash = _required(environ, "ADMIN_PASSWORD_HASH")

        raw_days = environ.get("RETENTION_DAYS", "").strip()
        retention_days = 365
        if raw_days:
            try:
                retention_days = int(raw_days)
            except ValueError:
                raise SettingsError(
                    f"RETENTION_DAYS muss eine ganze Zahl sein, nicht {raw_days!r}."
                ) from None
            if retention_days < 1:
                raise SettingsError("RETENTION_DAYS muss mindestens 1 sein.")

        backup_dir = environ.get("BACKUP_DIR", "").strip()
        defaults = cls.__dataclass_fields__
        return cls(
            app_key=app_key,
            admin_password_hash=admin_password_hash,
            session_secret=session_secret,
            retention_days=retention_days,
            data_dir=Path(environ.get("DATA_DIR") or defaults["data_dir"].default),
            cookie_secure=_bool(environ, "COOKIE_SECURE", True),
            noindex=_bool(environ, "NOINDEX", False),
            landing_dir=Path(environ.get("LANDING_DIR") or defaults["landing_dir"].default),
            legal_name=environ.get("LEGAL_NAME", ""),
            legal_address=environ.get("LEGAL_ADDRESS", ""),
            legal_email=environ.get("LEGAL_EMAIL", ""),
            legal_phone=environ.get("LEGAL_PHONE", ""),
            testflight_url=environ.get("TESTFLIGHT_URL", ""),
            data_key=read_data_key(environ),
            backup_dir=Path(backup_dir) if backup_dir else None,
        )
