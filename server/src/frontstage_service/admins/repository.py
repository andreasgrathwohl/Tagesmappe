"""Datensätze der Konten; Name, E-Mail und TOTP-Geheimnis sind verschlüsselt, Codes und Links nur Abdrücke.

Jede Änderung prüft in ihrer Transaktion, ob sie noch erlaubt ist: Zwei gleichzeitige Anfragen können sich
nicht gegenseitig den letzten Inhaber nehmen.
"""

import json
import logging
import secrets
import sqlite3
from collections.abc import Callable, Collection
from datetime import datetime
from hashlib import sha256
from uuid import UUID, uuid4

from ..audit import AuditEntry, read_log, write_log
from ..crypto import ContentCipher, DecryptionError, admin_context, admin_link_context
from ..db import truncate_wal, write_transaction
from ..repository import UNREADABLE, _from_iso, _to_iso
from ..second_factor import (
    matching_step,
    new_recovery_codes,
    recovery_digest,
    secret_from_text,
    secret_to_text,
)
from .models import (
    LINK_LIFETIME,
    MAX_ACCOUNTS,
    SUSPICIOUS_CODES,
    AccessLink,
    AccountsExist,
    Admin,
    EmailTaken,
    LastOwner,
    LinkInvalid,
    LinkKind,
    NotAllowed,
    OwnAccount,
    Role,
    SessionEnded,
    TooManyAccounts,
    WrongCode,
)

logger = logging.getLogger(__name__)


def normalized_email(email: str) -> str:
    return email.strip().casefold()


def token_digest(token: str) -> str:
    # Ohne Schlüssel und Salz genug: Das Token hat 32 Byte Zufall, da gibt es nichts zu erraten
    return sha256(token.encode()).hexdigest()


def _new_session_key() -> str:
    return secrets.token_hex(16)


class AdminRepository:
    """Gehört genau einer Verbindung. Nie zwischen Anfragen teilen.

    ``by`` ist das handelnde Konto, ``None`` ein Befehl am Server. Unbekannte Kennungen werfen
    ``LookupError``.
    """

    def __init__(
        self,
        connection: sqlite3.Connection,
        clock: Callable[[], datetime],
        cipher: ContentCipher,
        session_secret: str,
    ) -> None:
        self._db = connection
        self._clock = clock
        self._cipher = cipher
        self._session_secret = session_secret

    # --- Lesen ---

    def exists(self) -> bool:
        return self._db.execute("SELECT 1 FROM admins LIMIT 1").fetchone() is not None

    def get(self, admin_id: UUID) -> Admin | None:
        row = self._db.execute("SELECT * FROM admins WHERE id = ?", (str(admin_id),)).fetchone()
        return self._admin(row) if row else None

    def list_all(self) -> list[Admin]:
        """Inhaber zuerst, dann nach Name."""
        admins = [self._admin(row) for row in self._db.execute("SELECT * FROM admins").fetchall()]
        return sorted(admins, key=lambda admin: (not admin.is_owner, admin.name.casefold(), str(admin.id)))

    def names(self) -> dict[str, str]:
        return {str(admin.id): admin.name for admin in self.list_all()}

    def find_by_email(self, email: str) -> Admin | None:
        """Entschlüsselt immer alle Konten, damit die Dauer nichts über eine Adresse verrät."""
        wanted = normalized_email(email)
        found = [admin for admin in self.list_all() if normalized_email(admin.email) == wanted]
        return found[0] if wanted and found else None

    def invitations(self) -> list[AccessLink]:
        """Offene Einladungen, älteste zuerst."""
        rows = self._db.execute(
            "SELECT * FROM admin_links WHERE kind = 'invite' AND expires_at > ? ORDER BY created_at, id",
            (self._now(),),
        )
        return [self._link(row) for row in rows.fetchall()]

    def open_resets(self) -> list[AccessLink]:
        """Offene Links zum Zurücksetzen; je Konto höchstens einer."""
        rows = self._db.execute(
            "SELECT * FROM admin_links WHERE kind = 'reset' AND expires_at > ? ORDER BY created_at, id",
            (self._now(),),
        )
        return [self._link(row) for row in rows.fetchall()]

    def is_taken(self, email: str) -> bool:
        """Gehört die Adresse zu einem Konto oder einer offenen Einladung?"""
        wanted = normalized_email(email)
        return self.find_by_email(email) is not None or any(
            normalized_email(link.email) == wanted for link in self.invitations()
        )

    def find_link(self, digest: str) -> AccessLink | None:
        """Der gültige Link zu ``token_digest(token)``; verbraucht ihn nicht."""
        row = self._db.execute(
            "SELECT * FROM admin_links WHERE token_digest = ? AND expires_at > ?", (digest, self._now())
        ).fetchone()
        return self._link(row) if row else None

    def log_entries(self, limit: int, actions: Collection[str]) -> list[AuditEntry]:
        return read_log(self._db, limit, actions=actions)

    # --- Anlegen ---

    def create_first(
        self, name: str, email: str, password_hash: str, secret: bytes, code: str
    ) -> tuple[Admin, list[str]]:
        """Erster Inhaber samt Wiederherstellungscodes; der bisherige zweite Faktor verschwindet dabei."""
        step = self._require_step(secret, code)
        with write_transaction(self._db):
            if self.exists():
                raise AccountsExist
            admin_id, codes = self._insert(name, email, Role.owner, password_hash, secret, step)
            self._db.execute("DELETE FROM second_factor")
            self._db.execute("DELETE FROM recovery_codes")
            self._log("first_account_created", admin_id, admin_id)
        truncate_wal(self._db)
        return self._require(admin_id), codes

    def invite(self, email: str, role: Role, by: UUID) -> str:
        """Gibt das Token zurück; lesbar ist es nur hier."""
        link_id = uuid4()
        content = json.dumps({"email": email.strip()}, ensure_ascii=False)
        with write_transaction(self._db):
            self._require_owner(by)
            self._delete_expired()
            if len(self.list_all()) + len(self.invitations()) >= MAX_ACCOUNTS:
                raise TooManyAccounts
            if self.is_taken(email):
                raise EmailTaken
            sealed = self._cipher.encrypt_text(content, admin_link_context(link_id))
            token = self._insert_link(link_id, LinkKind.invite, None, sealed, role, by)
            self._log("account_invited", link_id, by)
        return token

    def withdraw_invitation(self, link_id: UUID, by: UUID) -> None:
        with write_transaction(self._db):
            self._require_owner(by)
            cursor = self._db.execute(
                "DELETE FROM admin_links WHERE id = ? AND kind = 'invite'", (str(link_id),)
            )
            if cursor.rowcount != 1:
                raise LookupError
            self._log("invitation_withdrawn", link_id, by)
        truncate_wal(self._db)

    def create_reset(self, admin_id: UUID, by: UUID | None) -> str:
        """Link für ein neues Passwort und ein neues Telefon; bis zum Abschluss gilt das Bisherige.

        Ein früherer Link dieses Kontos gilt danach nicht mehr. Vom Server aus wird dabei auch entsperrt.
        """
        with write_transaction(self._db):
            if by is not None:
                self._require_owner(by)
                self._require_other(admin_id, by)
            admin = self._require(admin_id)
            if by is None:
                self._db.execute("UPDATE admins SET blocked_at = NULL WHERE id = ?", (str(admin_id),))
            elif admin.blocked_at is not None:
                raise LookupError
            self._delete_expired()
            self._db.execute("DELETE FROM admin_links WHERE admin_id = ?", (str(admin_id),))
            token = self._insert_link(uuid4(), LinkKind.reset, admin_id, None, None, by)
            self._log("account_reset_at_server" if by is None else "account_reset_created", admin_id, by)
        return token

    def withdraw_reset(self, admin_id: UUID, by: UUID) -> None:
        """Auch am eigenen Konto: Den Link hat ein anderer Inhaber erstellt."""
        with write_transaction(self._db):
            self._require_owner(by)
            if self._db.execute("DELETE FROM admin_links WHERE admin_id = ?", (str(admin_id),)).rowcount == 0:
                raise LookupError
            self._log("account_reset_withdrawn", admin_id, by)

    def accept(
        self, digest: str, name: str, password_hash: str, secret: bytes, code: str, email: str = ""
    ) -> tuple[Admin, list[str]]:
        """Löst einen Link ein: neues Konto oder neuer Zugang.

        Beim neuen Zugang zählen ``name`` und ``email`` nur, wenn die gespeicherten beschädigt sind.
        """
        step = self._require_step(secret, code)
        with write_transaction(self._db):
            link = self.find_link(digest)
            if link is None:
                raise LinkInvalid
            self._db.execute("DELETE FROM admin_links WHERE id = ?", (str(link.id),))
            if link.kind is LinkKind.invite:
                if not link.email or self.find_by_email(link.email):
                    raise LinkInvalid
                admin_id, codes = self._insert(name, link.email, link.role, password_hash, secret, step)
                self._log("invitation_accepted", admin_id, admin_id)
            else:
                admin_id = link.admin_id
                if self._require(admin_id).blocked_at is not None:
                    raise LinkInvalid
                if link.needs_identity:
                    self._replace_identity(admin_id, name, email)
                self._replace_password(admin_id, password_hash)
                self._replace_secret(admin_id, secret, step)
                codes = self._replace_recovery_codes(admin_id)
                self._log("account_reset_done", admin_id, admin_id)
        truncate_wal(self._db)
        return self._require(admin_id), codes

    def delete_expired_links(self) -> int:
        with write_transaction(self._db):
            return self._delete_expired()

    # --- Anmelden und eigenes Konto ---

    def verify_code(self, admin_id: UUID, code: str) -> bool:
        """Prüft und verbraucht einen Einmalcode oder Wiederherstellungscode dieses Kontos."""
        row = self._db.execute(
            "SELECT secret FROM admins WHERE id = ? AND blocked_at IS NULL", (str(admin_id),)
        ).fetchone()
        if row is None:
            return False
        return self._use_totp(admin_id, row["secret"], code) or self._use_recovery_code(admin_id, code)

    def record_login(self, admin_id: UUID) -> None:
        """Einzelne Tippfehler sind damit erledigt. Ab dreien bleibt die Zahl stehen, bis die Person sie
        gesehen oder ihr Passwort geändert hat: Nach der Anmeldung soll der Hinweis ja gerade erscheinen.
        """
        self._db.execute(
            "UPDATE admins SET last_login_at = ?,"
            " failed_codes = CASE WHEN failed_codes < ? THEN 0 ELSE failed_codes END WHERE id = ?",
            (self._now(), SUSPICIOUS_CODES, str(admin_id)),
        )

    def record_failed_code(self, admin_id: UUID) -> None:
        self._db.execute("UPDATE admins SET failed_codes = failed_codes + 1 WHERE id = ?", (str(admin_id),))

    def clear_failed_codes(self, admin_id: UUID) -> None:
        self._db.execute("UPDATE admins SET failed_codes = 0 WHERE id = ?", (str(admin_id),))

    def end_sessions(self, admin_id: UUID) -> None:
        self._renew_session_key(admin_id)

    # ``session_key``: der aus der Sitzung, die ändert. Wurde er inzwischen erneuert, gewinnt das Neuere.

    def change_password(self, admin_id: UUID, password_hash: str, session_key: str) -> Admin:
        with write_transaction(self._db):
            self._require_session(admin_id, session_key)
            self._replace_password(admin_id, password_hash)
            self._log("password_changed", admin_id, admin_id)
        return self._require(admin_id)

    def change_phone(
        self, admin_id: UUID, secret: bytes, code: str, session_key: str
    ) -> tuple[Admin, list[str]]:
        step = self._require_step(secret, code)
        with write_transaction(self._db):
            self._require_session(admin_id, session_key)
            self._replace_secret(admin_id, secret, step)
            codes = self._replace_recovery_codes(admin_id)
            self._end_access(admin_id)
            self._log("phone_changed", admin_id, admin_id)
        return self._require(admin_id), codes

    def renew_recovery_codes(self, admin_id: UUID, session_key: str) -> list[str]:
        """Zehn neue Codes; alle alten gelten nicht mehr."""
        with write_transaction(self._db):
            self._require_session(admin_id, session_key)
            codes = self._replace_recovery_codes(admin_id)
            self._log("recovery_codes_renewed", admin_id, admin_id)
        return codes

    # --- Andere Konten ändern ---

    def set_role(self, admin_id: UUID, role: Role, by: UUID) -> None:
        with write_transaction(self._db):
            admin = self._require_change(admin_id, by)
            if admin.role is role:
                return
            if role is not Role.owner:
                self._require_other_owner(admin_id)
            self._db.execute("UPDATE admins SET role = ? WHERE id = ?", (role.value, str(admin_id)))
            self._end_access(admin_id)
            self._log(f"account_made_{role.value}", admin_id, by)

    def block(self, admin_id: UUID, by: UUID) -> None:
        with write_transaction(self._db):
            if self._require_change(admin_id, by).blocked_at is not None:
                return
            self._require_other_owner(admin_id)
            self._db.execute("UPDATE admins SET blocked_at = ? WHERE id = ?", (self._now(), str(admin_id)))
            self._end_access(admin_id)
            self._log("account_blocked", admin_id, by)

    def unblock(self, admin_id: UUID, by: UUID) -> None:
        with write_transaction(self._db):
            if self._require_change(admin_id, by).blocked_at is None:
                return
            self._db.execute("UPDATE admins SET blocked_at = NULL WHERE id = ?", (str(admin_id),))
            self._log("account_unblocked", admin_id, by)

    def delete(self, admin_id: UUID, by: UUID) -> None:
        with write_transaction(self._db):
            self._require_change(admin_id, by)
            self._require_other_owner(admin_id)
            self._end_access(admin_id)
            self._db.execute("DELETE FROM admins WHERE id = ?", (str(admin_id),))
            self._log("account_deleted", admin_id, by)
        truncate_wal(self._db)

    # --- Bausteine; die schreibenden nur in einer Transaktion ---

    def _now(self) -> str:
        return _to_iso(self._clock())

    def _log(self, action: str, subject: UUID, by: UUID | None) -> None:
        write_log(self._db, self._clock(), action, str(subject), by)

    def _open(self, value: str, context: str) -> dict[str, str]:
        """Leer bei einem beschädigten Datensatz; die Meldung nennt nur die Stelle."""
        try:
            data = json.loads(self._cipher.decrypt_text(value, context))
        except (DecryptionError, ValueError):
            data = None
        if isinstance(data, dict) and all(isinstance(text, str) for text in data.values()):
            return data
        logger.error("Datensatz beschädigt (%s).", context)
        return {}

    def _admin(self, row: sqlite3.Row) -> Admin:
        content = self._open(row["content"], admin_context(row["id"], "content"))
        return Admin(
            id=UUID(row["id"]),
            name=content.get("name", UNREADABLE),
            email=content.get("email", ""),
            role=Role(row["role"]),
            password_hash=row["password_hash"],
            session_key=row["session_key"],
            blocked_at=_from_iso(row["blocked_at"]) if row["blocked_at"] else None,
            created_at=_from_iso(row["created_at"]),
            last_login_at=_from_iso(row["last_login_at"]) if row["last_login_at"] else None,
            failed_codes=row["failed_codes"],
        )

    def _link(self, row: sqlite3.Row) -> AccessLink:
        if row["admin_id"]:
            admin = self._require(UUID(row["admin_id"]))
            name, email, role = admin.name, admin.email, admin.role
        else:
            email = self._open(row["content"], admin_link_context(row["id"])).get("email", "")
            name, role = "", Role(row["role"])
        return AccessLink(
            id=UUID(row["id"]),
            kind=LinkKind(row["kind"]),
            admin_id=UUID(row["admin_id"]) if row["admin_id"] else None,
            email=email,
            role=role,
            expires_at=_from_iso(row["expires_at"]),
            name=name,
        )

    def _require(self, admin_id: UUID) -> Admin:
        admin = self.get(admin_id)
        if admin is None:
            raise LookupError
        return admin

    def _require_step(self, secret: bytes, code: str) -> int:
        step = matching_step(secret, code, self._clock())
        if step is None:
            raise WrongCode
        return step

    def _require_session(self, admin_id: UUID, session_key: str) -> None:
        row = self._db.execute(
            "SELECT 1 FROM admins WHERE id = ? AND session_key = ? AND blocked_at IS NULL",
            (str(admin_id), session_key),
        ).fetchone()
        if row is None:
            raise SessionEnded

    def _require_owner(self, by: UUID) -> None:
        row = self._db.execute(
            "SELECT 1 FROM admins WHERE id = ? AND role = 'owner' AND blocked_at IS NULL", (str(by),)
        ).fetchone()
        if row is None:
            raise NotAllowed

    def _require_other(self, admin_id: UUID, by: UUID) -> None:
        if admin_id == by:
            raise OwnAccount

    def _require_change(self, admin_id: UUID, by: UUID) -> Admin:
        self._require_owner(by)
        self._require_other(admin_id, by)
        return self._require(admin_id)

    def _require_other_owner(self, admin_id: UUID) -> None:
        """Außer diesem Konto gibt es noch einen Inhaber, der nicht gesperrt ist."""
        row = self._db.execute(
            "SELECT 1 FROM admins WHERE id <> ? AND role = 'owner' AND blocked_at IS NULL", (str(admin_id),)
        ).fetchone()
        if row is None:
            raise LastOwner

    def _insert(
        self, name: str, email: str, role: Role, password_hash: str, secret: bytes, step: int
    ) -> tuple[UUID, list[str]]:
        admin_id = uuid4()
        self._db.execute(
            "INSERT INTO admins (id, content, role, password_hash, secret, last_step, session_key,"
            " created_at, last_login_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                str(admin_id),
                self._sealed_identity(admin_id, name, email),
                role.value,
                password_hash,
                self._sealed_secret(admin_id, secret),
                step,  # der Code der Einrichtung gilt damit als benutzt
                _new_session_key(),
                self._now(),
                self._now(),  # wer sein Konto anlegt, ist danach angemeldet
            ),
        )
        return admin_id, self._replace_recovery_codes(admin_id)

    def _insert_link(
        self,
        link_id: UUID,
        kind: LinkKind,
        admin_id: UUID | None,
        content: str | None,
        role: Role | None,
        by: UUID | None,
    ) -> str:
        token = secrets.token_urlsafe(32)
        self._db.execute(
            "INSERT INTO admin_links (id, kind, admin_id, content, role, token_digest, expires_at,"
            " created_by, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                str(link_id),
                kind.value,
                str(admin_id) if admin_id else None,
                content,
                role.value if role else None,
                token_digest(token),
                _to_iso(self._clock() + LINK_LIFETIME),
                str(by) if by else None,
                self._now(),
            ),
        )
        return token

    def _delete_expired(self) -> int:
        return self._db.execute("DELETE FROM admin_links WHERE expires_at <= ?", (self._now(),)).rowcount

    def _sealed_identity(self, admin_id: UUID, name: str, email: str) -> str:
        content = json.dumps({"name": name, "email": email.strip()}, ensure_ascii=False)
        return self._cipher.encrypt_text(content, admin_context(admin_id, "content"))

    def _sealed_secret(self, admin_id: UUID, secret: bytes) -> str:
        return self._cipher.encrypt_text(secret_to_text(secret), admin_context(admin_id, "secret"))

    def _renew_session_key(self, admin_id: UUID) -> None:
        self._db.execute(
            "UPDATE admins SET session_key = ? WHERE id = ?", (_new_session_key(), str(admin_id))
        )

    def _end_access(self, admin_id: UUID) -> None:
        """Beendet Sitzungen und offene Links: zu diesem Konto und die, die es selbst ausgestellt hat.

        Ohne das Zweite könnte sich eine Einladung zurücklegen, wer gleich gesperrt wird oder einen fremden
        Zugang nur kurz hatte.
        """
        self._renew_session_key(admin_id)
        self._db.execute("DELETE FROM admin_links WHERE ?1 IN (admin_id, created_by)", (str(admin_id),))

    def _replace_password(self, admin_id: UUID, password_hash: str) -> None:
        self._db.execute(
            "UPDATE admins SET password_hash = ?, failed_codes = 0 WHERE id = ?",
            (password_hash, str(admin_id)),
        )
        self._end_access(admin_id)

    def _replace_identity(self, admin_id: UUID, name: str, email: str) -> None:
        if not (name and email):
            raise LinkInvalid
        if self.is_taken(email):
            raise EmailTaken
        sealed = self._sealed_identity(admin_id, name, email)
        self._db.execute("UPDATE admins SET content = ? WHERE id = ?", (sealed, str(admin_id)))

    def _replace_secret(self, admin_id: UUID, secret: bytes, step: int) -> None:
        self._db.execute(
            "UPDATE admins SET secret = ?, last_step = ? WHERE id = ?",
            (self._sealed_secret(admin_id, secret), step, str(admin_id)),
        )

    def _replace_recovery_codes(self, admin_id: UUID) -> list[str]:
        codes = new_recovery_codes()
        self._db.execute("DELETE FROM admin_recovery_codes WHERE admin_id = ?", (str(admin_id),))
        self._db.executemany(
            "INSERT INTO admin_recovery_codes (admin_id, digest) VALUES (?, ?)",
            [(str(admin_id), recovery_digest(self._session_secret, code)) for code in codes],
        )
        return codes

    def _use_totp(self, admin_id: UUID, sealed: str, code: str) -> bool:
        try:
            secret = secret_from_text(self._cipher.decrypt_text(sealed, admin_context(admin_id, "secret")))
        except (DecryptionError, ValueError):
            # Beschädigter Wert: Einmalcodes gehen nicht mehr, Wiederherstellungscodes schon
            logger.error("Das Geheimnis des zweiten Faktors ist beschädigt (Konto %s).", admin_id)
            return False
        step = matching_step(secret, code, self._clock())
        if step is None:
            return False
        # Bedingung und Änderung in einer Anweisung: Von zwei gleichzeitigen Anfragen kommt nur eine durch
        cursor = self._db.execute(
            "UPDATE admins SET last_step = ? WHERE id = ? AND last_step < ? AND secret = ?"
            " AND blocked_at IS NULL",
            (step, str(admin_id), step, sealed),
        )
        return cursor.rowcount == 1

    def _use_recovery_code(self, admin_id: UUID, code: str) -> bool:
        cursor = self._db.execute(
            "UPDATE admin_recovery_codes SET used_at = ?1 WHERE admin_id = ?2 AND digest = ?3"
            " AND used_at IS NULL AND EXISTS (SELECT 1 FROM admins WHERE id = ?2 AND blocked_at IS NULL)",
            (self._now(), str(admin_id), recovery_digest(self._session_secret, code)),
        )
        return cursor.rowcount == 1
