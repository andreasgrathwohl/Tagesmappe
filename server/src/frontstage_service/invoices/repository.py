"""Aufträge, Belege, Zahlungen und Protokoll (reines SQL über stdlib sqlite3, ADR-0034).

Inhalte und Dateien liegen nur verschlüsselt vor. Jede Änderung läuft in ``BEGIN IMMEDIATE``: Zustand prüfen,
Nummer ziehen, Beleg erzeugen und protokollieren gelingen zusammen oder gar nicht.
"""

import hashlib
import json
import logging
import sqlite3
from collections.abc import Callable, Collection, Sequence
from dataclasses import asdict, fields, replace
from datetime import date, datetime, timedelta
from decimal import Decimal
from typing import Literal
from uuid import UUID, uuid4

from ..crypto import (
    ContentCipher,
    DecryptionError,
    billing_settings_context,
    delivery_context,
    invoice_context,
    order_context,
)
from ..db import truncate_wal, write_transaction
from ..repository import _from_iso, _to_iso
from ..schools.models import BillingContent, SchoolLicense, berlin_today, german_day
from ..schools.repository import SchoolRepository
from .models import (
    AuditEntry,
    Delivery,
    DeliveryKind,
    DeliveryState,
    Invoice,
    InvoiceDocument,
    InvoiceKind,
    LicenseGrant,
    LicensePreview,
    LineItem,
    Order,
    OrderContent,
    OrderStatus,
    Payment,
    RenderedInvoice,
    Seller,
    TaxMode,
    cent,
    latest_delivery,
    license_fingerprint,
    replayed_license,
    retention_until,
    totals,
)
from .pricing import DEFAULT_MINIMUM, DEFAULT_TIERS, PriceTier

logger = logging.getLogger(__name__)

DEFAULT_DUE_DAYS = 30
# Weit über mail.TIME_LIMIT: Ob der Dienst mittendrin endete oder der Versand hängt, ist dann nicht bekannt
SENDING_LIMIT = timedelta(minutes=2)
# Gegenstand im Protokoll, wenn es um keine Nummer geht
_SETTINGS = "billing_settings"

# Ohne pdf und xml: Listen sollen die Dateien nicht laden
_INVOICES = """
    SELECT i.id, i.number, i.kind, i.order_id, i.school_id, i.cancels_id, i.issued_on, i.due_on, i.tax_mode,
        i.net_cents, i.tax_cents, i.gross_cents, i.content, i.retention_until, i.created_at,
        c.id AS cancelled_by_id,
        (SELECT COALESCE(SUM(cents), 0) FROM payments WHERE invoice_id = i.id) AS paid_cents
    FROM invoices i LEFT JOIN invoices c ON c.cancels_id = i.id
"""
# Offen und nach der Fälligkeit, wie ``payment_state``; ohne Entschlüsseln, denn jede Seite zählt das
_OVERDUE = """
    SELECT COUNT(*) AS count, COALESCE(SUM(gross_cents - paid_cents), 0) AS cents FROM (
        SELECT i.gross_cents,
            (SELECT COALESCE(SUM(cents), 0) FROM payments WHERE invoice_id = i.id) AS paid_cents
        FROM invoices i
        WHERE i.kind = 'invoice' AND i.due_on < ?
            AND NOT EXISTS (SELECT 1 FROM invoices WHERE cancels_id = i.id)
    ) WHERE gross_cents > paid_cents
"""
# Was auf stornierte Rechnungen eingegangen und noch nicht erstattet ist, wie ``Invoice.to_refund``
_REFUNDS = """
    SELECT COUNT(*) AS count, COALESCE(SUM(cents), 0) AS cents FROM (
        SELECT SUM(p.cents) AS cents FROM payments p JOIN invoices c ON c.cancels_id = p.invoice_id
        GROUP BY p.invoice_id
    ) WHERE cents > 0
"""
# Die Codes gelten, eine gültige Rechnung fehlt: auch nach Storno und Änderung, dann als Entwurf
_UNISSUED = "granted = 1 AND status <> 'invoiced'"
_ORDERS = """
    SELECT id, school_id, status, content, quote_number, quoted_on, quote_valid_until, quote_tax_mode,
        confirmed_on, granted, created_at, updated_at, revision
    FROM orders
"""


class OrderLocked(Exception):
    """Der Zustand des Auftrags lässt diesen Schritt nicht zu."""


class OrderChanged(OrderLocked):
    """Auftrag oder Lizenz sind nicht mehr auf dem Stand, den die Seite gezeigt hat."""


class UnknownOrder(OrderLocked, LookupError):
    """Den Auftrag gibt es nicht (mehr)."""


class AlreadyCancelled(Exception):
    """Die Rechnung ist schon storniert."""


class PaymentTooLow(Exception):
    """Mit dieser Gegenbuchung wäre weniger als nichts eingegangen."""


class InvoiceChanged(Exception):
    """Die Rechnung ist nicht mehr auf dem Stand, den die Seite gezeigt hat."""


class AlreadySent(Exception):
    """Der Beleg ging schon hinaus oder ist gerade unterwegs, und niemand hat ein weiteres Mal bestätigt."""


class TaxModeLocked(Exception):
    """Die Steuerart kann erst nach dem Tag der letzten Rechnung wechseln."""


class DamagedOrder(Exception):
    """Der Inhalt des Auftrags oder sein Angebot lässt sich nicht lesen.

    ``order_id`` ist der beschädigte Auftrag, nicht immer der, um den es gerade ging.
    """

    def __init__(self, message: str, order_id: UUID) -> None:
        super().__init__(message)
        self.order_id = order_id


class DamagedInvoice(Exception):
    """Der Beleg lässt sich nicht lesen oder passt nicht zu seiner Prüfsumme."""


# --- Umwandeln ---


def _to_cents(value: Decimal) -> int:
    return int(cent(value) * 100)


def _from_cents(value: int) -> Decimal:
    return cent(Decimal(value) / 100)


def _day(value: str | None) -> date | None:
    return date.fromisoformat(value) if value else None


def _to_json(data: object) -> str:
    # default=str: Decimal und date als Text, nie über float
    return json.dumps(data, ensure_ascii=False, default=str)


def _build[T](kind: type[T], data: dict, /, **convert: Callable) -> T:
    """Datensatz aus JSON; unbekannte Schlüssel werden übergangen, Fehlendes wirft ``TypeError``."""
    values = {field.name: data[field.name] for field in fields(kind) if field.name in data}
    return kind(**values | {name: read(data[name]) for name, read in convert.items()})


def _line(data: dict) -> LineItem:
    return _build(LineItem, data, quantity=Decimal, unit_price=Decimal)


def _order_content(data: dict) -> OrderContent:
    return _build(
        OrderContent,
        data,
        lines=lambda lines: tuple(_line(line) for line in lines),
        discount_percent=Decimal,
        starts_on=date.fromisoformat,
        ends_on=date.fromisoformat,
    )


def _document(data: dict) -> InvoiceDocument:
    return _build(
        InvoiceDocument,
        data,
        kind=InvoiceKind,
        issued_on=date.fromisoformat,
        due_on=_day,
        seller=lambda seller: _build(Seller, seller),
        recipient=lambda recipient: _build(BillingContent, recipient),
        content=_order_content,
        tax_mode=TaxMode,
        cancels=lambda value: (value[0], date.fromisoformat(value[1])) if value else None,
    )


def _pricing(data: dict) -> tuple[tuple[PriceTier, ...], Decimal]:
    tiers = tuple(_build(PriceTier, tier, price=Decimal) for tier in data["tiers"])
    return tiers, Decimal(data["minimum"])


def _license(data: dict | None) -> SchoolLicense | None:
    if data is None:
        return None
    return _build(SchoolLicense, data, starts_on=date.fromisoformat, ends_on=date.fromisoformat)


def _grant(data: dict | None) -> LicenseGrant | None:
    if data is None:
        return None
    return _build(
        LicenseGrant,
        data,
        confirmed_on=date.fromisoformat,
        starts_on=date.fromisoformat,
        ends_on=date.fromisoformat,
        before=_license,
        after=_license,
    )


class InvoiceRepository:
    """Gehört genau einer Verbindung. Nie zwischen Anfragen teilen.

    Unbekannte Kennungen werfen ``LookupError``, außer bei ``get_…``. Was die Datenbank selbst verbietet,
    kommt als ``sqlite3.IntegrityError`` an.
    """

    def __init__(
        self, connection: sqlite3.Connection, clock: Callable[[], datetime], cipher: ContentCipher
    ) -> None:
        self._db = connection
        self._clock = clock
        self._cipher = cipher
        self._schools = SchoolRepository(connection, clock, cipher)

    def _now(self) -> str:
        return _to_iso(self._clock())

    def _today(self) -> date:
        return berlin_today(self._clock())

    def _open[T](self, read: Callable[[dict], T], value: str, context: str) -> T | None:
        """``None``, wenn der Datensatz beschädigt ist; die Meldung nennt nur die Stelle."""
        try:
            return read(json.loads(self._cipher.decrypt_text(value, context)))
        # ArithmeticError: Decimal meldet so einen Text, der keine Zahl ist
        except (DecryptionError, ValueError, TypeError, LookupError, AttributeError, ArithmeticError):
            logger.error("Datensatz beschädigt (%s).", context)
            return None

    def _next_number(self, series: str, year: int) -> str:
        """Nur in einer Transaktion: Scheitert sie, ist auch die Nummer wieder frei."""
        # fetchall: Eine nicht zu Ende gelesene RETURNING-Anweisung würde das COMMIT verhindern
        ((last,),) = self._db.execute(
            "INSERT INTO number_sequences (series, year, last) VALUES (?, ?, 1)"
            " ON CONFLICT (series, year) DO UPDATE SET last = last + 1 RETURNING last",
            (series, year),
        ).fetchall()
        return f"{series}-{year}-{last:04d}"

    # --- Protokoll ---

    def log(self, action: str, subject: str) -> None:
        """``subject`` ist eine Nummer oder Kennung, nie ein Name, Betrag oder eine Adresse."""
        self._db.execute(
            "INSERT INTO audit_log (at, action, subject) VALUES (?, ?, ?)", (self._now(), action, subject)
        )

    def list_log(
        self, limit: int, *, subject: str | None = None, actions: Collection[str] | None = None
    ) -> list[AuditEntry]:
        """Neueste zuerst; ``actions`` beschränkt auf diese Vorgänge."""
        rows = self._db.execute(
            "SELECT at, action, subject FROM audit_log WHERE (?1 IS NULL OR subject = ?1)"
            " AND (?2 IS NULL OR action IN (SELECT value FROM json_each(?2)))"
            " ORDER BY id DESC LIMIT ?3",
            (subject, None if actions is None else json.dumps(list(actions)), limit),
        )
        return [AuditEntry(_from_iso(row["at"]), row["action"], row["subject"]) for row in rows]

    # --- Einstellungen ---

    def _setting(self, column: str) -> str | int | None:
        row = self._db.execute("SELECT * FROM billing_settings").fetchone()
        return row[column] if row else None

    def _set_setting(self, column: str, value: str | int) -> None:
        # column kommt nur aus dem eigenen Code, nie von außen
        with write_transaction(self._db):
            self._db.execute(
                f"INSERT INTO billing_settings (id, {column}) VALUES (1, ?)"  # noqa: S608
                f" ON CONFLICT (id) DO UPDATE SET {column} = excluded.{column}",
                (value,),
            )
            self.log(f"{column}_changed", _SETTINGS)

    def get_seller(self) -> Seller | None:
        """``None`` auch, wenn die Angaben beschädigt sind: Dann müssen sie neu eingetragen werden."""
        value = self._setting("seller")
        if value is None:
            return None
        return self._open(lambda data: _build(Seller, data), value, billing_settings_context("seller"))

    def set_seller(self, seller: Seller) -> None:
        context = billing_settings_context("seller")
        self._set_setting("seller", self._cipher.encrypt_text(_to_json(asdict(seller)), context))

    def get_pricing(self) -> tuple[tuple[PriceTier, ...], Decimal]:
        """Staffel und Mindestbetrag; ohne (lesbaren) Eintrag die Vorgabe."""
        value = self._setting("pricing")
        stored = self._open(_pricing, value, billing_settings_context("pricing")) if value else None
        return stored or (DEFAULT_TIERS, DEFAULT_MINIMUM)

    def set_pricing(self, tiers: Sequence[PriceTier], minimum: Decimal) -> None:
        plain = _to_json({"tiers": [asdict(tier) for tier in tiers], "minimum": minimum})
        context = billing_settings_context("pricing")
        self._set_setting("pricing", self._cipher.encrypt_text(plain, context))

    def get_due_days(self) -> int:
        value = self._setting("due_days")
        return DEFAULT_DUE_DAYS if value is None else value

    def set_due_days(self, days: int) -> None:
        self._set_setting("due_days", days)

    def tax_mode_on(self, day: date) -> TaxMode:
        row = self._db.execute(
            "SELECT mode FROM tax_modes WHERE valid_from <= ? ORDER BY valid_from DESC LIMIT 1",
            (day.isoformat(),),
        ).fetchone()
        return TaxMode(row["mode"]) if row else TaxMode.small_business

    def list_tax_modes(self) -> list[tuple[date, TaxMode]]:
        rows = self._db.execute("SELECT valid_from, mode FROM tax_modes ORDER BY valid_from")
        return [(date.fromisoformat(row["valid_from"]), TaxMode(row["mode"])) for row in rows]

    def add_tax_mode(self, valid_from: date, mode: TaxMode) -> None:
        """Ersetzt einen Eintrag desselben Tages; ``TaxModeLocked``, wenn es ab da schon einen Beleg gibt."""
        with write_transaction(self._db):
            latest = _day(self._db.execute("SELECT MAX(issued_on) FROM invoices").fetchone()[0])
            if latest and valid_from <= latest:
                day = german_day(latest)
                raise TaxModeLocked(f"Die letzte Rechnung ist vom {day}; wähl einen Tag danach.")
            self._db.execute(
                "INSERT INTO tax_modes (valid_from, mode) VALUES (?, ?)"
                " ON CONFLICT (valid_from) DO UPDATE SET mode = excluded.mode",
                (valid_from.isoformat(), mode),
            )
            self.log("tax_mode_changed", valid_from.isoformat())

    def external_revenue(self, year: int) -> Decimal:
        row = self._db.execute("SELECT cents FROM external_revenue WHERE year = ?", (year,)).fetchone()
        return _from_cents(row["cents"] if row else 0)

    def set_external_revenue(self, year: int, amount: Decimal) -> None:
        with write_transaction(self._db):
            self._db.execute(
                "INSERT INTO external_revenue (year, cents) VALUES (?, ?)"
                " ON CONFLICT (year) DO UPDATE SET cents = excluded.cents",
                (year, _to_cents(amount)),
            )
            self.log("external_revenue_changed", str(year))

    # --- Aufträge ---

    def _order_data(self, row: sqlite3.Row) -> tuple[OrderContent | None, LicenseGrant | None]:
        """Inhalt und was der Auftrag schon in die Lizenz eingetragen hat."""
        stored = self._open(
            lambda data: (_order_content(data["order"]), _grant(data.get("granted"))),
            row["content"],
            order_context(row["id"], "content"),
        )
        return stored or (None, None)

    def _seal_order(self, order_id: UUID, content: OrderContent, grant: LicenseGrant | None) -> str:
        plain = _to_json({"order": asdict(content), "granted": asdict(grant) if grant else None})
        return self._cipher.encrypt_text(plain, order_context(order_id, "content"))

    def _order(self, row: sqlite3.Row) -> Order:
        content, grant = self._order_data(row)
        return Order(
            id=UUID(row["id"]),
            school_id=UUID(row["school_id"]),
            status=OrderStatus(row["status"]),
            content=content,
            quote_number=row["quote_number"],
            quoted_on=_day(row["quoted_on"]),
            quote_valid_until=_day(row["quote_valid_until"]),
            quote_tax_mode=TaxMode(row["quote_tax_mode"]) if row["quote_tax_mode"] else None,
            confirmed_on=_day(row["confirmed_on"]),
            granted=bool(row["granted"]),
            grant_lost=bool(row["granted"]) and content is not None and grant is None,
            created_at=_from_iso(row["created_at"]),
            updated_at=_from_iso(row["updated_at"]),
            revision=row["revision"],
        )

    def _order_row(self, order_id: UUID, *allowed: OrderStatus, revision: int | None = None) -> sqlite3.Row:
        """Die Zeile des Auftrags; ``OrderLocked``, wenn sein Zustand nicht in ``allowed`` steht.

        ``revision`` ist der Stand, den jemand gesehen hat: ``OrderChanged``, wenn er überholt ist.
        """
        row = self._db.execute(f"{_ORDERS} WHERE id = ?", (str(order_id),)).fetchone()
        if row is None:
            raise UnknownOrder(f"Auftrag {order_id} gibt es nicht.")
        if allowed and row["status"] not in allowed:
            raise OrderLocked(f"Auftrag {order_id} ist im Zustand {row['status']}.")
        if revision is not None and row["revision"] != revision:
            raise OrderChanged(f"Auftrag {order_id} wurde inzwischen geändert.")
        return row

    def _readable_order(self, row: sqlite3.Row) -> tuple[OrderContent, LicenseGrant | None]:
        content, grant = self._order_data(row)
        if content is None:
            raise DamagedOrder(f"Auftrag {row['id']} ist beschädigt.", UUID(row["id"]))
        return content, grant

    def _update_order(self, order_id: UUID, status: OrderStatus, **values: object) -> None:
        # Die Spaltennamen kommen nur aus dem eigenen Code, nie von außen
        assignments = "".join(f", {column} = ?" for column in values)
        self._db.execute(
            "UPDATE orders SET status = ?, updated_at = ?, revision = revision + 1"  # noqa: S608
            f"{assignments} WHERE id = ?",
            (status, self._now(), *values.values(), str(order_id)),
        )

    def _stored_order(self, order_id: UUID) -> Order:
        return self._order(self._order_row(order_id))

    def get_order(self, order_id: UUID) -> Order | None:
        row = self._db.execute(f"{_ORDERS} WHERE id = ?", (str(order_id),)).fetchone()
        return self._order(row) if row else None

    def list_orders(self, school_id: UUID | None = None) -> list[Order]:
        """Neueste zuerst."""
        rows = self._db.execute(
            f"{_ORDERS} WHERE ?1 IS NULL OR school_id = ?1 ORDER BY created_at DESC, rowid DESC",
            (str(school_id) if school_id else None,),
        )
        return [self._order(row) for row in rows]

    def has_orders(self) -> bool:
        """Auch ``False`` heißt: keine Rechnung, denn die gibt es nie ohne Auftrag."""
        return self._db.execute("SELECT 1 FROM orders LIMIT 1").fetchone() is not None

    def unissued_orders(self) -> list[Order]:
        """Aufträge in jedem Zustand, deren Codes gelten und die keine gültige Rechnung haben."""
        rows = self._db.execute(
            f"{_ORDERS} WHERE {_UNISSUED} ORDER BY COALESCE(confirmed_on, updated_at) DESC, rowid DESC"
        )
        return [self._order(row) for row in rows]

    def count_unissued_orders(self) -> int:
        return self._db.execute(f"SELECT COUNT(*) FROM orders WHERE {_UNISSUED}").fetchone()[0]  # noqa: S608

    def create_order(self, school_id: UUID, content: OrderContent, order_id: UUID | None = None) -> Order:
        """``IntegrityError`` ohne diese Schule. Gibt es ``order_id`` schon, bleibt alles, wie es ist."""
        order_id = order_id or uuid4()
        now = self._now()
        self._db.execute(
            "INSERT INTO orders (id, school_id, status, content, created_at, updated_at)"
            " VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (id) DO NOTHING",
            (
                str(order_id),
                str(school_id),
                OrderStatus.draft,
                self._seal_order(order_id, content, None),
                now,
                now,
            ),
        )
        return self._stored_order(order_id)

    def update_order(self, order_id: UUID, content: OrderContent, *, revision: int | None = None) -> Order:
        """Setzt auf Entwurf zurück; ``OrderLocked``, solange eine gültige Rechnung da ist.

        ``revision`` hier und bei den folgenden Schritten: siehe ``_order_row``.
        """
        with write_transaction(self._db):
            row = self._order_row(order_id, *(set(OrderStatus) - {OrderStatus.invoiced}), revision=revision)
            sealed = self._seal_order(order_id, content, self._order_data(row)[1])
            self._update_order(order_id, OrderStatus.draft, content=sealed, confirmed_on=None)
        return self._stored_order(order_id)

    def quote(
        self,
        order_id: UUID,
        valid_until: date,
        render: Callable[[str], bytes],
        *,
        revision: int | None = None,
    ) -> Order:
        """Angebot zu einem Entwurf. ``render`` bekommt die Nummer und darf nur lesen."""
        with write_transaction(self._db):
            self._readable_order(self._order_row(order_id, OrderStatus.draft, revision=revision))
            today = self._today()
            number = self._next_number("AN", today.year)
            pdf = self._cipher.encrypt(render(number), order_context(order_id, "quote_pdf"))
            self._update_order(
                order_id,
                OrderStatus.quoted,
                quote_number=number,
                quoted_on=today.isoformat(),
                quote_valid_until=valid_until.isoformat(),
                quote_tax_mode=self.tax_mode_on(today),
                quote_pdf=pdf,
            )
            self.log("quote_issued", number)
        return self._stored_order(order_id)

    def quote_file(self, order_id: UUID) -> bytes | None:
        """Das letzte Angebot als PDF; ``None``, wenn es keins gibt."""
        row = self._db.execute("SELECT quote_pdf FROM orders WHERE id = ?", (str(order_id),)).fetchone()
        if row is None:
            raise LookupError(f"Auftrag {order_id} gibt es nicht.")
        if row["quote_pdf"] is None:
            return None
        try:
            return self._cipher.decrypt(row["quote_pdf"], order_context(order_id, "quote_pdf"))
        except DecryptionError as error:
            raise DamagedOrder(f"Das Angebot zu Auftrag {order_id} ist beschädigt.", order_id) from error

    def _grants(self, school_id: UUID) -> dict[UUID, tuple[OrderContent, LicenseGrant]]:
        """Die Einträge aller angenommenen Aufträge einer Schule in der Reihenfolge der Annahme.

        ``DamagedOrder``, sobald einer ihrer Aufträge unlesbar ist: Dann ist die Reihenfolge ungewiss.
        """
        rows = self._db.execute(f"{_ORDERS} WHERE school_id = ?", (str(school_id),)).fetchall()
        orders = {UUID(row["id"]): self._readable_order(row) for row in rows}
        granted = [(order_id, order) for order_id, order in orders.items() if order[1]]
        return dict(sorted(granted, key=lambda item: item[1][1].position))

    def _current_license(self, school_id: UUID) -> SchoolLicense | None:
        school = self._schools.get_school(school_id)
        assert school is not None  # noqa: S101 – Fremdschlüssel
        return school.license

    def _replay(
        self, order_id: UUID, school_id: UUID, changed: OrderContent | None
    ) -> tuple[dict[UUID, LicenseGrant], LicensePreview]:
        """Einträge aller Aufträge der Schule und ihre Lizenz, wenn dieser Auftrag so angenommen ist.

        ``changed=None`` nimmt ihn heraus. Ändert nichts.
        """
        current = self._current_license(school_id)
        stored = {key: grant for key, (_, grant) in self._grants(school_id).items()}
        own = stored.get(order_id)
        if own is None:
            if changed is None:
                return stored, LicensePreview(current)
            position = max((grant.position for grant in stored.values()), default=0) + 1
            grant = LicenseGrant(
                position, self._today(), changed.seats, changed.starts_on, changed.ends_on
            ).applied_to(current)
            return stored | {order_id: grant}, LicensePreview(grant.after)
        if changed and (changed.seats, changed.starts_on, changed.ends_on) == (
            own.seats,
            own.starts_on,
            own.ends_on,
        ):
            return stored, LicensePreview(current, already_entered=True)
        keys = {grant.position: key for key, grant in stored.items()}
        chain, preview = replayed_license(list(stored.values()), own.position, changed, current)
        grants = {keys[grant.position]: grant for grant in chain}
        if changed and not preview.edited_by_hand and preview.license == current:
            preview = replace(preview, set_by_later=grants[order_id].after != own.after)
        return grants, preview

    def _apply_replay(
        self, order_id: UUID, school_id: UUID, changed: OrderContent | None, license_seen: str | None
    ) -> LicensePreview:
        """Nur in einer Transaktion: schreibt das Ergebnis von ``_replay`` in Aufträge und Lizenz.

        ``license_seen`` ist der ``license_fingerprint`` der Bestätigungsseite; ``OrderChanged``, wenn die
        Lizenz inzwischen eine andere ist oder würde.
        """
        current = self._current_license(school_id)
        stored = self._grants(school_id)
        grants, preview = self._replay(order_id, school_id, changed)
        if license_seen is not None and license_seen != license_fingerprint(current, preview):
            raise OrderChanged(f"Die Lizenz zu Auftrag {order_id} wurde inzwischen geändert.")
        for key in stored.keys() | grants.keys():
            content, old = stored.get(key, (changed, None))
            if grants.get(key) != old:
                # Ohne updated_at: Am Auftrag selbst hat niemand etwas geändert
                self._db.execute(
                    "UPDATE orders SET content = ? WHERE id = ?",
                    (self._seal_order(key, content, grants.get(key)), str(key)),
                )
        if preview.license != current:
            self._schools.set_license(school_id, preview.license)
        return preview

    def license_after_confirm(self, order_id: UUID) -> LicensePreview:
        """Die Lizenz, die nach ``confirm`` gälte; ändert nichts."""
        row = self._order_row(order_id)
        content, _ = self._readable_order(row)
        return self._replay(order_id, UUID(row["school_id"]), content)[1]

    def license_after_decline(self, order_id: UUID) -> LicensePreview:
        """Die Lizenz, die nach ``decline`` gälte; ändert nichts."""
        row = self._order_row(order_id)
        self._readable_order(row)
        return self._replay(order_id, UUID(row["school_id"]), None)[1]

    def confirm(
        self, order_id: UUID, *, revision: int | None = None, license_seen: str | None = None
    ) -> Order:
        """Auftrag annehmen und die Lizenz eintragen; ``IntegrityError``, wenn die Lizenz unmöglich wäre."""
        with write_transaction(self._db):
            row = self._order_row(order_id, OrderStatus.draft, OrderStatus.quoted, revision=revision)
            content, _ = self._readable_order(row)
            self._apply_replay(order_id, UUID(row["school_id"]), content, license_seen)
            today = self._today().isoformat()
            self._update_order(order_id, OrderStatus.confirmed, confirmed_on=today, granted=1)
            self.log("order_confirmed", str(order_id))
        return self._stored_order(order_id)

    def decline(
        self, order_id: UUID, *, revision: int | None = None, license_seen: str | None = None
    ) -> Order:
        """Ablehnen oder zurücknehmen; war der Auftrag schon angenommen, gibt er seine Codes zurück."""
        with write_transaction(self._db):
            row = self._order_row(
                order_id, OrderStatus.draft, OrderStatus.quoted, OrderStatus.confirmed, revision=revision
            )
            _, grant = self._readable_order(row)
            self._update_order(order_id, OrderStatus.declined, granted=0)
            self.log("order_declined", str(order_id))
            preview = self._apply_replay(order_id, UUID(row["school_id"]), None, license_seen)
            if grant and not preview.edited_by_hand:
                self.log("license_withdrawn", str(order_id))
        return self._stored_order(order_id)

    def _was_only_a_draft(self, row: sqlite3.Row) -> bool:
        invoiced = self._db.execute("SELECT 1 FROM invoices WHERE order_id = ?", (row["id"],)).fetchone()
        return not (row["status"] != OrderStatus.draft or row["quote_number"] or invoiced or row["granted"])

    def can_delete_order(self, order_id: UUID) -> bool:
        return self._was_only_a_draft(self._order_row(order_id))

    def delete_order(self, order_id: UUID, *, revision: int | None = None) -> None:
        """Nur ein Entwurf ohne Angebot und Beleg, der nicht (mehr) als angenommen gilt."""
        with write_transaction(self._db):
            row = self._order_row(order_id, OrderStatus.draft, revision=revision)
            if not self._was_only_a_draft(row):
                raise OrderLocked(f"Auftrag {order_id} ist nicht mehr nur ein Entwurf.")
            self._db.execute("DELETE FROM orders WHERE id = ?", (str(order_id),))
        truncate_wal(self._db)

    # --- Belege ---

    def _invoice(self, row: sqlite3.Row) -> Invoice:
        return Invoice(
            id=UUID(row["id"]),
            number=row["number"],
            kind=InvoiceKind(row["kind"]),
            order_id=UUID(row["order_id"]),
            school_id=UUID(row["school_id"]),
            cancels_id=UUID(row["cancels_id"]) if row["cancels_id"] else None,
            cancelled_by_id=UUID(row["cancelled_by_id"]) if row["cancelled_by_id"] else None,
            issued_on=date.fromisoformat(row["issued_on"]),
            due_on=_day(row["due_on"]),
            tax_mode=TaxMode(row["tax_mode"]),
            net=_from_cents(row["net_cents"]),
            tax=_from_cents(row["tax_cents"]),
            gross=_from_cents(row["gross_cents"]),
            paid=_from_cents(row["paid_cents"]),
            retention_until=date.fromisoformat(row["retention_until"]),
            created_at=_from_iso(row["created_at"]),
            document=self._open(_document, row["content"], invoice_context(row["id"], "content")),
        )

    def _invoices(self, condition: str, *values: object) -> list[Invoice]:
        """Neueste zuerst."""
        # condition kommt nur aus dem eigenen Code, nie von außen
        rows = self._db.execute(
            f"{_INVOICES} WHERE {condition} ORDER BY i.issued_on DESC, i.rowid DESC", values
        )
        return [self._invoice(row) for row in rows]

    def _existing_invoice(self, invoice_id: UUID) -> Invoice:
        invoice = self.get_invoice(invoice_id)
        if invoice is None:
            raise LookupError(f"Beleg {invoice_id} gibt es nicht.")
        return invoice

    def get_invoice(self, invoice_id: UUID) -> Invoice | None:
        found = self._invoices("i.id = ?", str(invoice_id))
        return found[0] if found else None

    def find_invoice_for_order(self, order_id: UUID) -> Invoice | None:
        """Die gültige Rechnung; nach einem Storno ``None``, bis es eine neue gibt."""
        found = self._invoices("i.order_id = ? AND i.kind = 'invoice' AND c.id IS NULL", str(order_id))
        return found[0] if found else None

    def list_invoices(self, year: int | None = None) -> list[Invoice]:
        """Rechnungen und Stornorechnungen nach Rechnungsdatum, neueste zuerst."""
        if year is None:
            return self._invoices("1")
        return self._invoices("i.issued_on BETWEEN ? AND ?", f"{year}-01-01", f"{year}-12-31")

    def invoices_between(self, first: date, last: date) -> list[Invoice]:
        """Nach Rechnungsdatum, beide Tage eingeschlossen, älteste zuerst."""
        return self._invoices("i.issued_on BETWEEN ? AND ?", first.isoformat(), last.isoformat())[::-1]

    def has_invoices(self, school_id: UUID | None = None) -> bool:
        """An dieser Schule, ohne Angabe überhaupt."""
        found = self._db.execute(
            "SELECT 1 FROM invoices WHERE ?1 IS NULL OR school_id = ?1 LIMIT 1",
            (str(school_id) if school_id else None,),
        )
        return found.fetchone() is not None

    def overdue(self, today: date) -> tuple[int, Decimal]:
        """Zahl der überfälligen Rechnungen und was darauf offen ist."""
        row = self._db.execute(_OVERDUE, (today.isoformat(),)).fetchone()
        return row["count"], _from_cents(row["cents"])

    def refunds_due(self) -> tuple[int, Decimal]:
        """Zahl der stornierten Rechnungen, zu denen noch etwas zu erstatten ist, und die Summe."""
        row = self._db.execute(_REFUNDS).fetchone()
        return row["count"], _from_cents(row["cents"])

    def invoice_file(self, invoice_id: UUID, kind: Literal["pdf", "xml"]) -> bytes:
        """Eine der beiden Dateien; ``DamagedInvoice``, wenn sie nicht mehr die ausgestellte ist."""
        row = self._db.execute(
            f"SELECT {kind} AS file, {kind}_sha256 AS sha256 FROM invoices WHERE id = ?",  # noqa: S608
            (str(invoice_id),),
        ).fetchone()
        if row is None:
            raise LookupError(f"Beleg {invoice_id} gibt es nicht.")
        context = invoice_context(invoice_id, kind)
        try:
            plain = self._cipher.decrypt(row["file"], context)
        except DecryptionError as error:
            raise DamagedInvoice(f"Datei beschädigt ({context}).") from error
        if hashlib.sha256(plain).hexdigest() != row["sha256"]:
            raise DamagedInvoice(f"Die Prüfsumme stimmt nicht ({context}).")
        return plain

    def billed(self, school_id: UUID, ends_on: date) -> tuple[int, Decimal]:
        """Codes und bezahlte Zuschläge aller gültigen Rechnungen, deren Zeitraum an diesem Tag endet."""
        seats, surcharge = 0, Decimal(0)
        for invoice in self._invoices(
            "i.school_id = ? AND i.kind = 'invoice' AND c.id IS NULL", str(school_id)
        ):
            if invoice.document is None:
                # Übergehen hieße, die Codes ein zweites Mal zu berechnen
                raise DamagedInvoice(f"Der Inhalt von {invoice.number} ist beschädigt.")
            content = invoice.document.content
            if content.ends_on == ends_on:
                seats += content.seats
                surcharge += content.paid_surcharge
        return seats, cent(surcharge)

    def uncovered_credits(self, order_id: UUID) -> list[Invoice]:
        """Gültige Rechnungen, die einen Zuschlag anrechnen, der mit einem Storno dieses Auftrags entfiel.

        Ihre Codes wären unbezahlt. Leer, sobald die Zuschläge des Zeitraums die Anrechnungen wieder decken,
        etwa nach dem neuen Ausstellen. Nur ein Hinweis: Beschädigte Rechnungen zählen nicht mit.
        """
        cancelled = self._invoices(
            "i.order_id = ? AND i.kind = 'invoice' AND c.id IS NOT NULL", str(order_id)
        )
        periods = {
            invoice.document.content.ends_on
            for invoice in cancelled
            if invoice.document and invoice.document.content.surcharge > 0
        }
        if not periods:
            return []
        valid = self._invoices(
            "i.school_id = ? AND i.kind = 'invoice' AND c.id IS NULL", str(cancelled[0].school_id)
        )
        found = []
        for ends_on in sorted(periods):
            billed = [
                (invoice, invoice.document.content)
                for invoice in valid
                if invoice.document and invoice.document.content.ends_on == ends_on
            ]
            if sum(content.paid_surcharge for _, content in billed) < 0:
                found += [invoice for invoice, content in billed if content.surcharge < 0]
        return found

    def lacks_surcharge(self, order: Order) -> bool:
        """Rechnet der Auftrag mehr Zuschlag an, als die gültigen Rechnungen seines Zeitraums noch tragen?

        Gegenstück zu ``uncovered_credits`` vor dem Ausstellen: So ausgestellt, blieben Codes unbezahlt. Nur
        ein Hinweis; beschädigte Rechnungen zählen nicht mit.
        """
        content = order.content
        if content is None or content.surcharge >= 0:
            return False
        valid = self._invoices(
            "i.school_id = ? AND i.kind = 'invoice' AND c.id IS NULL", str(order.school_id)
        )
        billed = [
            invoice.document.content.paid_surcharge
            for invoice in valid
            if invoice.document and invoice.document.content.ends_on == content.ends_on
        ]
        return sum(billed, content.paid_surcharge) < 0

    def _insert_invoice(
        self, rendered: RenderedInvoice, order_id: UUID, school_id: UUID, cancels_id: UUID | None
    ) -> UUID:
        invoice_id = uuid4()
        document = rendered.document
        amounts = totals(document.content, document.tax_mode)
        values = {
            "id": str(invoice_id),
            "number": document.number,
            "kind": document.kind,
            "order_id": str(order_id),
            "school_id": str(school_id),
            "cancels_id": str(cancels_id) if cancels_id else None,
            "issued_on": document.issued_on.isoformat(),
            "due_on": document.due_on.isoformat() if document.due_on else None,
            "tax_mode": document.tax_mode,
            "net_cents": _to_cents(amounts.net),
            "tax_cents": _to_cents(amounts.tax),
            "gross_cents": _to_cents(amounts.gross),
            "content": self._cipher.encrypt_text(
                _to_json(asdict(document)), invoice_context(invoice_id, "content")
            ),
            "pdf": self._cipher.encrypt(rendered.pdf, invoice_context(invoice_id, "pdf")),
            "xml": self._cipher.encrypt(rendered.xml, invoice_context(invoice_id, "xml")),
            "pdf_sha256": hashlib.sha256(rendered.pdf).hexdigest(),
            "xml_sha256": hashlib.sha256(rendered.xml).hexdigest(),
            "retention_until": retention_until(document.issued_on).isoformat(),
            "created_at": self._now(),
        }
        marks = ", ".join("?" * len(values))
        self._db.execute(
            f"INSERT INTO invoices ({', '.join(values)}) VALUES ({marks})",  # noqa: S608
            tuple(values.values()),
        )
        return invoice_id

    def issue(
        self,
        order_id: UUID,
        render: Callable[[str, date], RenderedInvoice],
        *,
        revision: int | None = None,
    ) -> Invoice:
        """Rechnung zu einem angenommenen Auftrag ausstellen; danach ist sie unveränderbar.

        ``render`` bekommt Nummer und Rechnungsdatum und darf nur lesen. Passt das Ergebnis nicht zum Auftrag,
        wie er jetzt gespeichert ist, oder zur Steuerart des Tages, wirft ``issue`` ``ValueError``.
        """
        with write_transaction(self._db):
            row = self._order_row(order_id, OrderStatus.confirmed, revision=revision)
            content, _ = self._readable_order(row)
            today = self._today()
            number = self._next_number("RE", today.year)
            rendered = render(number, today)
            document = rendered.document
            actual = (document.kind, document.number, document.issued_on, document.content, document.tax_mode)
            if actual != (InvoiceKind.invoice, number, today, content, self.tax_mode_on(today)):
                raise ValueError("Der erzeugte Beleg passt nicht zum Auftrag.")
            invoice_id = self._insert_invoice(rendered, order_id, UUID(row["school_id"]), None)
            self._update_order(order_id, OrderStatus.invoiced)
            self.log("invoice_issued", number)
        return self._existing_invoice(invoice_id)

    def cancel(self, invoice_id: UUID, render: Callable[[str, date], RenderedInvoice]) -> Invoice:
        """Stornorechnung über die ganze Rechnung; der Auftrag ist danach wieder angenommen.

        ``render`` wie bei ``issue``; der Beleg muss aus ``InvoiceDocument.cancelled_by`` stammen.
        """
        with write_transaction(self._db):
            invoice = self._existing_invoice(invoice_id)
            if invoice.kind != InvoiceKind.invoice:
                raise ValueError("Eine Stornorechnung lässt sich nicht stornieren.")
            if invoice.cancelled_by_id:
                raise AlreadyCancelled(f"{invoice.number} ist schon storniert.")
            if invoice.document is None:
                raise DamagedInvoice(f"Der Inhalt von {invoice.number} ist beschädigt.")
            today = self._today()
            number = self._next_number("ST", today.year)
            rendered = render(number, today)
            if rendered.document != invoice.document.cancelled_by(number, today):
                raise ValueError("Der erzeugte Beleg passt nicht zur Rechnung.")
            cancellation_id = self._insert_invoice(rendered, invoice.order_id, invoice.school_id, invoice_id)
            self._update_order(invoice.order_id, OrderStatus.confirmed)
            self.log("cancellation_issued", number)
            self.log("invoice_cancelled", invoice.number)
        return self._existing_invoice(cancellation_id)

    # --- Zahlungen ---

    def add_payment(
        self, invoice_id: UUID, amount: Decimal, received_on: date, entry_id: UUID | None = None
    ) -> Payment:
        """``IntegrityError`` bei 0 €; negativ ist erlaubt (Gegenbuchung, Erstattung), bis nichts übrig ist.

        Gibt es ``entry_id`` zu dieser Rechnung schon, bleibt alles, wie es ist, und die damals eingetragene
        Zahlung kommt zurück.
        """
        entry = str(entry_id or uuid4())
        find = "SELECT id, invoice_id, cents, received_on FROM payments WHERE invoice_id = ? AND entry_id = ?"
        with write_transaction(self._db):
            invoice = self._existing_invoice(invoice_id)
            if invoice.kind != InvoiceKind.invoice:
                raise ValueError("Auf eine Stornorechnung gibt es keine Zahlung.")
            row = self._db.execute(find, (str(invoice_id), entry)).fetchone()
            if row is None:
                if invoice.paid + amount < 0:
                    raise PaymentTooLow(f"Auf {invoice.number} ist weniger eingegangen.")
                self._db.execute(
                    "INSERT INTO payments (invoice_id, entry_id, cents, received_on, created_at)"
                    " VALUES (?, ?, ?, ?, ?)",
                    (str(invoice_id), entry, _to_cents(amount), received_on.isoformat(), self._now()),
                )
                self.log("payment_added", invoice.number)
                row = self._db.execute(find, (str(invoice_id), entry)).fetchone()
        return self._payment(row)

    def _payment(self, row: sqlite3.Row) -> Payment:
        return Payment(
            row["id"],
            UUID(row["invoice_id"]),
            _from_cents(row["cents"]),
            date.fromisoformat(row["received_on"]),
        )

    def payments(self, invoice_id: UUID) -> list[Payment]:
        """In der Reihenfolge des Eintragens."""
        rows = self._db.execute(
            "SELECT id, invoice_id, cents, received_on FROM payments WHERE invoice_id = ? ORDER BY id",
            (str(invoice_id),),
        )
        return [self._payment(row) for row in rows]

    def payments_between(self, first: date, last: date) -> list[Payment]:
        """Alle Bewegungen nach dem Tag des Eingangs, wie ``received_in``; älteste zuerst."""
        rows = self._db.execute(
            "SELECT id, invoice_id, cents, received_on FROM payments WHERE received_on BETWEEN ? AND ?"
            " ORDER BY received_on, id",
            (first.isoformat(), last.isoformat()),
        )
        return [self._payment(row) for row in rows]

    def received_in(self, year: int) -> Decimal:
        """Summe der Zahlungen nach dem Tag des Eingangs, Erstattungen nach dem Tag der Rückzahlung.

        Auch auf stornierte Rechnungen: Das Geld ist da, bis es als Erstattung mit Minus eingetragen ist.
        """
        row = self._db.execute(
            "SELECT COALESCE(SUM(cents), 0) AS cents FROM payments WHERE received_on BETWEEN ? AND ?",
            (f"{year}-01-01", f"{year}-12-31"),
        ).fetchone()
        return _from_cents(row["cents"])

    def revenue_years(self) -> set[int]:
        """Jahre mit Zahlungen oder Umsatz außerhalb; sie weichen von den Jahren der Rechnungen ab."""
        rows = self._db.execute(
            "SELECT CAST(substr(received_on, 1, 4) AS INTEGER) AS year FROM payments"
            " UNION SELECT year FROM external_revenue"
        )
        return {row["year"] for row in rows}

    # --- Versand ---

    def _delivery(self, row: sqlite3.Row) -> Delivery:
        created_at, state = _from_iso(row["created_at"]), DeliveryState(row["state"])
        if state == DeliveryState.sending and self._clock() - created_at > SENDING_LIMIT:
            state = DeliveryState.unclear
        fingerprint = ""
        if row["fingerprint"] is not None:
            try:
                fingerprint = self._cipher.decrypt_text(row["fingerprint"], delivery_context(row["id"]))
            except DecryptionError:
                fingerprint = None
        return Delivery(
            id=UUID(row["id"]),
            invoice_id=UUID(row["invoice_id"]),
            kind=DeliveryKind(row["kind"]),
            by_mail=bool(row["by_mail"]),
            state=state,
            created_at=created_at,
            fingerprint=fingerprint,
        )

    def deliveries(self, invoice_id: UUID) -> list[Delivery]:
        """In der Reihenfolge des Versands."""
        rows = self._db.execute(
            "SELECT * FROM deliveries WHERE invoice_id = ? ORDER BY rowid", (str(invoice_id),)
        )
        return [self._delivery(row) for row in rows]

    def get_delivery(self, delivery_id: UUID) -> Delivery | None:
        row = self._db.execute("SELECT * FROM deliveries WHERE id = ?", (str(delivery_id),)).fetchone()
        return self._delivery(row) if row else None

    def start_delivery(
        self,
        delivery_id: UUID,
        invoice_id: UUID,
        kind: DeliveryKind,
        *,
        by_mail: bool,
        fingerprint: str = "",
        again: str = "",
        open_amount: Decimal | None = None,
    ) -> Delivery | None:
        """Den Versand eintragen, bevor etwas hinausgeht; nur bei ``None`` darf der Aufrufer senden.

        Gibt es ``delivery_id`` schon, kommt dieser Versand zurück. ``again`` ist die Kennung des früheren
        Versands, nach dem bewusst noch einmal verschickt wird. ``open_amount`` ist der offene Betrag, auf den
        sich der Text bezieht, ``fingerprint`` steht für den Inhalt der E-Mail. Von Hand Vermerktes
        (``by_mail=False``) gilt sofort als verschickt.
        """
        with write_transaction(self._db):
            if known := self.get_delivery(delivery_id):
                if (known.invoice_id, known.kind) != (invoice_id, kind):
                    raise InvoiceChanged("Diese Kennung gehört zu einem anderen Versand.")
                return known
            invoice = self._existing_invoice(invoice_id)
            if invoice.cancelled_by_id or open_amount not in (None, invoice.open_amount):
                raise InvoiceChanged(f"{invoice.number} hat sich inzwischen geändert.")
            earlier = latest_delivery(self.deliveries(invoice_id), kind)
            if earlier:
                settles = not by_mail and earlier.state == DeliveryState.unclear
                confirmed = again == str(earlier.id) or settles
                if earlier.state == DeliveryState.sending or not confirmed:
                    raise AlreadySent(f"{invoice.number} ging schon hinaus.")
            state = DeliveryState.sending if by_mail else DeliveryState.sent
            context = delivery_context(delivery_id)
            sealed = self._cipher.encrypt_text(fingerprint, context) if fingerprint else None
            self._db.execute(
                "INSERT INTO deliveries (id, invoice_id, kind, by_mail, state, fingerprint, created_at)"
                " VALUES (?, ?, ?, ?, ?, ?, ?)",
                (str(delivery_id), str(invoice_id), kind, by_mail, state, sealed, self._now()),
            )
            if not by_mail:
                self.log(f"{kind}_marked_sent", invoice.number)
        return None

    def finish_delivery(self, delivery_id: UUID, state: DeliveryState) -> None:
        """Den Ausgang festhalten; gescheitert steht nicht im Protokoll."""
        with write_transaction(self._db):
            row = self._db.execute(
                "SELECT d.kind, i.number FROM deliveries d JOIN invoices i ON i.id = d.invoice_id"
                " WHERE d.id = ? AND d.state = 'sending'",
                (str(delivery_id),),
            ).fetchone()
            if row is None:
                raise LookupError(f"Der Versand {delivery_id} läuft nicht.")
            self._db.execute("UPDATE deliveries SET state = ? WHERE id = ?", (state, str(delivery_id)))
            if state != DeliveryState.failed:
                action = "sent" if state == DeliveryState.sent else "delivery_unclear"
                self.log(f"{row['kind']}_{action}", row["number"])

    # --- Aufbewahrung ---

    def expired(self, today: date) -> list[Invoice]:
        """Rechnungen, deren Frist vorbei ist, auch die ihres Stornos; das Storno selbst steht nicht dabei."""
        day = today.isoformat()
        return self._invoices(
            "i.kind = 'invoice' AND i.retention_until < ? AND (c.id IS NULL OR c.retention_until < ?)",
            day,
            day,
        )

    def delete_expired(self, invoice_id: UUID) -> None:
        """Rechnung samt Zahlungen und Storno löschen; ``IntegrityError``, solange eine Frist noch läuft.

        Ob sie läuft, entscheidet die Uhr der Datenbank. Mit dem letzten Beleg geht auch der Auftrag: Er
        enthält dieselben Angaben.
        """
        with write_transaction(self._db):
            invoice = self._existing_invoice(invoice_id)
            if invoice.cancels_id:
                # Ohne sein Storno gälte die Rechnung wieder
                invoice = self._existing_invoice(invoice.cancels_id)
            documents = [invoice]
            if invoice.cancelled_by_id:
                documents.insert(0, self._existing_invoice(invoice.cancelled_by_id))
            for document in documents:
                self._db.execute("DELETE FROM payments WHERE invoice_id = ?", (str(document.id),))
                self._db.execute("DELETE FROM deliveries WHERE invoice_id = ?", (str(document.id),))
            for document in documents:
                self._db.execute("DELETE FROM invoices WHERE id = ?", (str(document.id),))
                self.log("invoice_deleted", document.number)
            removed = self._db.execute(
                "DELETE FROM orders WHERE id = ?1"
                " AND NOT EXISTS (SELECT 1 FROM invoices WHERE order_id = ?1)",
                (str(invoice.order_id),),
            )
            if removed.rowcount:
                self.log("order_deleted", str(invoice.order_id))
        truncate_wal(self._db)
