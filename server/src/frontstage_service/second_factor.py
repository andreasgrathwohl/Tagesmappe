"""Zweiter Faktor: TOTP nach RFC 6238 und Wiederherstellungscodes (FR-18.7).

``SecondFactor`` gehört zur Anmeldung mit dem gemeinsamen Passwort, solange es keine Konten gibt. Die
Funktionen davor benutzen auch die Konten (admins/repository.py).

Das Geheimnis liegt verschlüsselt in ``second_factor`` (höchstens eine Zeile; es gibt sie nur, wenn der Faktor
eingeschaltet ist), die Wiederherstellungscodes nur als HMAC. Nichts davon gehört in Logs oder Meldungen.
"""

import base64
import hmac
import logging
import secrets
import sqlite3
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from datetime import datetime

from cryptography.hazmat.primitives.hashes import SHA1
from cryptography.hazmat.primitives.twofactor.totp import TOTP

from .crypto import SECOND_FACTOR_CONTEXT, ContentCipher, DecryptionError
from .repository import REFERENCE_ALPHABET, _to_iso

logger = logging.getLogger(__name__)

SECRET_LENGTH = 20
STEP_SECONDS = 30
DIGITS = 6
# Abweichung der Uhren: ein Schritt vor und zurück
DRIFT_STEPS = 1
RECOVERY_CODE_COUNT = 10
RECOVERY_CODE_LENGTH = 8


def new_secret() -> bytes:
    return secrets.token_bytes(SECRET_LENGTH)


def _totp(secret: bytes) -> TOTP:
    # SHA-1 ist hier unbedenklich (HMAC) und das Einzige, was alle Authenticator-Apps beherrschen
    return TOTP(secret, DIGITS, SHA1(), STEP_SECONDS)  # noqa: S303


def provisioning_uri(secret: bytes, account: str = "Verwaltung") -> str:
    """Inhalt des QR-Codes; enthält das Geheimnis. ``account`` steht in der App neben „Frontstage“."""
    return _totp(secret).get_provisioning_uri(account, "Frontstage")


def _without_spaces(code: str) -> str:
    return "".join(code.split())


def secret_to_text(secret: bytes) -> str:
    return base64.b32encode(secret).decode("ascii")


def secret_from_text(text: str) -> bytes:
    """Wirft ``ValueError`` bei einem unbrauchbaren Text."""
    return base64.b32decode(text)


def matching_step(secret: bytes, code: str, now: datetime) -> int | None:
    """Zeitschritt, zu dem der Code passt. Vergleicht immer alle, damit die Dauer nichts verrät."""
    given = _without_spaces(code)
    if len(given) != DIGITS or not (given.isascii() and given.isdigit()):
        return None
    totp = _totp(secret)
    current = int(now.timestamp()) // STEP_SECONDS
    found = None
    for step in range(current - DRIFT_STEPS, current + DRIFT_STEPS + 1):
        if hmac.compare_digest(totp.generate(step * STEP_SECONDS), given.encode()):
            found = step
    return found


def new_recovery_codes() -> list[str]:
    codes: set[str] = set()
    while len(codes) < RECOVERY_CODE_COUNT:
        raw = "".join(secrets.choice(REFERENCE_ALPHABET) for _ in range(RECOVERY_CODE_LENGTH))
        codes.add(f"{raw[:4]}-{raw[4:]}")
    return list(codes)


def recovery_digest(session_secret: str, code: str) -> str:
    normalized = _without_spaces(code).replace("-", "").upper()
    return hmac.new(session_secret.encode(), normalized.encode(), "sha256").hexdigest()


class SecondFactor:
    """Gehört genau einer Verbindung. Nie zwischen Anfragen teilen.

    Ohne ``cipher`` (kein ``DATA_KEY``) lässt sich nur der Stand lesen; jeder Code wird abgewiesen.
    """

    def __init__(
        self,
        connection: sqlite3.Connection,
        clock: Callable[[], datetime],
        cipher: ContentCipher | None,
        session_secret: str,
    ) -> None:
        self._db = connection
        self._clock = clock
        self._cipher = cipher
        self._session_secret = session_secret

    @contextmanager
    def _transaction(self) -> Iterator[None]:
        self._db.execute("BEGIN IMMEDIATE")
        try:
            yield
        except BaseException:
            self._db.execute("ROLLBACK")
            raise
        self._db.execute("COMMIT")

    def has_accounts(self) -> bool:
        """Dann gilt dieser Faktor nicht mehr: Jedes Konto hat seinen eigenen."""
        return self._db.execute("SELECT 1 FROM admins LIMIT 1").fetchone() is not None

    def is_enabled(self) -> bool:
        """Auch wahr, sobald es Konten gibt: Ein Konto ohne zweiten Faktor entsteht nie."""
        return self._db.execute("SELECT 1 FROM second_factor").fetchone() is not None or self.has_accounts()

    def enable(self, secret: bytes, code: str) -> list[str] | None:
        """Schaltet ein und gibt die zehn Wiederherstellungscodes zurück, die nur hier lesbar sind.

        ``None`` bei falschem Code. Auch, wenn schon ein Faktor aktiv ist: Er wird nie ersetzt.
        """
        if self._cipher is None:
            return None
        step = matching_step(secret, code, self._clock())
        if step is None:
            return None
        sealed = self._cipher.encrypt_text(secret_to_text(secret), SECOND_FACTOR_CONTEXT)
        with self._transaction():
            if self.is_enabled():
                return None
            # Der Code der Einrichtung gilt damit als benutzt
            self._db.execute(
                "INSERT INTO second_factor (id, secret, last_step, confirmed_at) VALUES (1, ?, ?, ?)",
                (sealed, step, _to_iso(self._clock())),
            )
            return self._replace_recovery_codes()

    def verify(self, code: str) -> bool:
        """Prüft und verbraucht einen Einmalcode oder Wiederherstellungscode."""
        row = self._db.execute("SELECT secret FROM second_factor").fetchone()
        if row is None or self._cipher is None:
            return False
        return self._use_totp(row["secret"], code) or self._use_recovery_code(code)

    def renew_recovery_codes(self) -> list[str]:
        """Zehn neue Codes; alle alten gelten nicht mehr."""
        with self._transaction():
            return self._replace_recovery_codes()

    def disable(self) -> None:
        with self._transaction():
            self._db.execute("DELETE FROM second_factor")
            self._db.execute("DELETE FROM recovery_codes")

    def _use_totp(self, sealed: str, code: str) -> bool:
        try:
            secret = secret_from_text(self._cipher.decrypt_text(sealed, SECOND_FACTOR_CONTEXT))
        except (DecryptionError, ValueError):
            # Beschädigter Wert: Einmalcodes gehen nicht mehr, Wiederherstellungscodes schon
            logger.error("Das Geheimnis des zweiten Faktors ist beschädigt.")
            return False
        step = matching_step(secret, code, self._clock())
        if step is None:
            return False
        # Bedingung und Änderung in einer Anweisung: Von zwei gleichzeitigen Anfragen kommt nur eine durch.
        # ``secret`` gehört dazu, falls der Faktor inzwischen neu eingerichtet wurde.
        cursor = self._db.execute(
            "UPDATE second_factor SET last_step = ? WHERE last_step < ? AND secret = ?", (step, step, sealed)
        )
        return cursor.rowcount == 1

    def _use_recovery_code(self, code: str) -> bool:
        cursor = self._db.execute(
            "UPDATE recovery_codes SET used_at = ? WHERE digest = ? AND used_at IS NULL"
            " AND EXISTS (SELECT 1 FROM second_factor)",
            (_to_iso(self._clock()), recovery_digest(self._session_secret, code)),
        )
        return cursor.rowcount == 1

    def _replace_recovery_codes(self) -> list[str]:
        codes = new_recovery_codes()
        self._db.execute("DELETE FROM recovery_codes")
        self._db.executemany(
            "INSERT INTO recovery_codes (digest) VALUES (?)",
            [(recovery_digest(self._session_secret, code),) for code in codes],
        )
        return codes
