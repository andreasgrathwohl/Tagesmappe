"""Verschlüsselung ruhender Daten (ADR-0031, E7): AES-256-GCM aus ``cryptography``.

Rahmen: ``FSV1`` + Nonce (12 Byte) + Geheimtext samt Prüfwert; als Text ``fsv1:`` + base64. Der ``context``
(Kennung und Spalte bzw. Position) geht als Zusatzdaten ein: An eine andere Stelle kopierte Werte lassen sich
nicht öffnen. Fehlermeldungen nennen nie Schlüssel oder Inhalte.
"""

import base64
import hmac
import os
from uuid import UUID

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

KEY_LENGTH = 32
# Keine PNG- oder JPEG-Datei beginnt so: Daran ist eine verschlüsselte Bilddatei sicher zu erkennen.
MAGIC = b"FSV1"
TEXT_PREFIX = "fsv1:"
_NONCE_LENGTH = 12
SECOND_FACTOR_CONTEXT = "second_factor:secret"
# Die Sicherung ist als Ganzes verschlüsselt (backup.py)
BACKUP_CONTEXT = "backup"


class DecryptionError(Exception):
    """Ein gespeicherter Wert lässt sich nicht öffnen (falscher Schlüssel, falsche Stelle, verändert)."""


def feedback_context(feedback_id: UUID | str, column: str) -> str:
    return f"feedback:{feedback_id}:{column}"


def attachment_context(feedback_id: UUID | str, position: int) -> str:
    return f"attachment:{feedback_id}:{position}"


def school_context(school_id: UUID | str) -> str:
    return f"school:{school_id}:content"


def billing_context(party_id: UUID | str) -> str:
    return f"billing:{party_id}:content"


def school_request_context(request_id: UUID | str) -> str:
    return f"school_request:{request_id}:content"


def billing_settings_context(column: str) -> str:
    return f"billing_settings:{column}"


def order_context(order_id: UUID | str, column: str) -> str:
    return f"order:{order_id}:{column}"


def invoice_context(invoice_id: UUID | str, column: str) -> str:
    return f"invoice:{invoice_id}:{column}"


def delivery_context(delivery_id: UUID | str) -> str:
    return f"delivery:{delivery_id}:fingerprint"


def admin_context(admin_id: UUID | str, column: str) -> str:
    return f"admin:{admin_id}:{column}"


def admin_link_context(link_id: UUID | str) -> str:
    return f"admin_link:{link_id}:content"


class ContentCipher:
    def __init__(self, key: bytes) -> None:
        # AESGCM nähme auch 16 oder 24 Byte an; hier gilt nur AES-256.
        if len(key) != KEY_LENGTH:
            raise ValueError(f"Der Schlüssel muss genau {KEY_LENGTH} Byte lang sein.")
        self._aead = AESGCM(key)
        # Eigener Schlüssel: Der für AES-GCM dient nie zugleich einem anderen Verfahren
        self._digest_key = hmac.digest(key, b"frontstage:digest", "sha256")

    def encrypt(self, plain: bytes, context: str) -> bytes:
        nonce = os.urandom(_NONCE_LENGTH)
        return MAGIC + nonce + self._aead.encrypt(nonce, plain, context.encode())

    def decrypt(self, blob: bytes, context: str) -> bytes:
        start = len(MAGIC) + _NONCE_LENGTH
        if blob.startswith(MAGIC) and len(blob) > start:
            try:
                return self._aead.decrypt(blob[len(MAGIC) : start], blob[start:], context.encode())
            except InvalidTag:
                pass
        raise DecryptionError(f"Inhalt lässt sich nicht entschlüsseln ({context}).")

    def digest(self, plain: bytes, context: str) -> bytes:
        """Gleicher Inhalt, gleicher Abdruck (32 Byte); ohne den Schlüssel lässt sich kein Inhalt prüfen."""
        return hmac.digest(self._digest_key, context.encode() + b"\0" + plain, "sha256")

    def encrypt_text(self, value: str, context: str) -> str:
        return TEXT_PREFIX + base64.b64encode(self.encrypt(value.encode(), context)).decode("ascii")

    def decrypt_text(self, value: str, context: str) -> str:
        if value.startswith(TEXT_PREFIX):
            try:
                blob = base64.b64decode(value[len(TEXT_PREFIX) :], validate=True)
            except ValueError:
                pass
            else:
                return self.decrypt(blob, context).decode()
        raise DecryptionError(f"Inhalt lässt sich nicht entschlüsseln ({context}).")
