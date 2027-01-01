"""Ausfuhr der Rechnungen und Zahlungen: Listen als CSV, ZIP mit allen Belegen und ihren Prüfsummen."""

import csv
import hashlib
import io
import zipfile
from collections.abc import Iterable, Sequence
from datetime import datetime
from decimal import Decimal
from typing import IO
from uuid import UUID

from ..admin.export import UTF8_BOM, neutralise
from ..repository import BERLIN
from ..schools.models import german_day
from .models import Invoice, InvoiceKind, Payment
from .repository import DamagedInvoice, InvoiceRepository

COLUMNS = (
    "Nummer",
    "Datum",
    "Art",
    "Empfänger",
    "Netto",
    "Steuer",
    "Brutto",
    "Fällig",
    "Bezahlt",
    "Letzter Eingang",
    "Bezug",
)
PAYMENT_COLUMNS = ("Datum", "Betrag", "Rechnungsnummer", "Empfänger")


class DamagedExport(Exception):
    """Diese Belege sind beschädigt; eine Ausfuhr ohne sie sähe vollständig aus."""

    def __init__(self, numbers: Sequence[str]) -> None:
        super().__init__("Beschädigte Belege.")
        self.numbers = list(numbers)


def _csv(columns: Sequence[str], rows: Iterable[Sequence[str]]) -> bytes:
    """UTF-8 mit BOM, Semikolon; Text aus Eingaben muss schon entschärft sein (``neutralise``)."""
    buffer = io.StringIO(newline="")
    writer = csv.writer(buffer, delimiter=";", lineterminator="\r\n", quoting=csv.QUOTE_MINIMAL)
    writer.writerow(columns)
    writer.writerows(rows)
    return UTF8_BOM + buffer.getvalue().encode("utf-8")


def _amount(value: Decimal) -> str:
    """Bleibt auch mit Minus eine Zahl und wird darum nicht entschärft."""
    return f"{value:.2f}".replace(".", ",")


def _related_number(invoices: InvoiceRepository, invoice: Invoice) -> str:
    """Zur Stornorechnung ihre Rechnung und umgekehrt."""
    other = invoice.cancels_id or invoice.cancelled_by_id
    related = invoices.get_invoice(other) if other else None
    return related.number if related else ""


def invoices_csv(invoices: InvoiceRepository, entries: Iterable[Invoice]) -> bytes:
    """Dezimalkomma; Formelanfänge im Text sind entschärft."""
    rows, damaged = [], []
    for invoice in entries:
        if invoice.document is None:
            damaged.append(invoice.number)
            continue
        # Bleibt nach Rückzahlungen nichts übrig, gibt es auch keinen Eingang zu nennen
        payments = invoices.payments(invoice.id) if invoice.paid > 0 else []
        received = [payment.received_on for payment in payments if payment.amount > 0]
        rows.append(
            (
                invoice.number,
                german_day(invoice.issued_on),
                "Rechnung" if invoice.kind == InvoiceKind.invoice else "Stornorechnung",
                neutralise(invoice.document.recipient.name),
                _amount(invoice.net),
                _amount(invoice.tax),
                _amount(invoice.gross),
                german_day(invoice.due_on) if invoice.due_on else "",
                _amount(invoice.paid),
                german_day(max(received)) if received else "",
                _related_number(invoices, invoice),
            )
        )
    if damaged:
        raise DamagedExport(damaged)
    return _csv(COLUMNS, rows)


def payments_csv(invoices: InvoiceRepository, payments: Iterable[Payment]) -> bytes:
    """Eine Zeile je Bewegung, Erstattungen mit Minus; ihre Summe ist ``received_in``."""
    known: dict[UUID, Invoice | None] = {}
    rows, damaged = [], set()
    for payment in payments:
        if payment.invoice_id not in known:
            known[payment.invoice_id] = invoices.get_invoice(payment.invoice_id)
        invoice = known[payment.invoice_id]
        assert invoice is not None  # noqa: S101 – Fremdschlüssel
        if invoice.document is None:
            damaged.add(invoice.number)
            continue
        recipient = neutralise(invoice.document.recipient.name)
        rows.append((german_day(payment.received_on), _amount(payment.amount), invoice.number, recipient))
    if damaged:
        raise DamagedExport(sorted(damaged))
    return _csv(PAYMENT_COLUMNS, rows)


def write_archive(
    target: IO[bytes],
    invoices: InvoiceRepository,
    entries: Sequence[Invoice],
    payments: Sequence[Payment],
    now: datetime,
) -> None:
    """Alle PDF und XML, wie sie ausgestellt wurden, dazu beide Listen und ``SHA256SUMS``.

    Liest eine Datei nach der anderen. Bei ``DamagedExport`` ist ``target`` unfertig und zu verwerfen.
    """
    damaged = {invoice.number for invoice in entries if invoice.document is None}
    payment_list = b""
    try:
        payment_list = payments_csv(invoices, payments)
    except DamagedExport as error:
        damaged.update(error.numbers)
    sums = []
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:

        def add(name: str, content: bytes, created_at: datetime) -> None:
            moment = created_at.astimezone(BERLIN).timetuple()[:6]
            archive.writestr(zipfile.ZipInfo(name, moment), content, zipfile.ZIP_DEFLATED)
            sums.append(f"{hashlib.sha256(content).hexdigest()}  {name}\n")

        for invoice in entries:
            for kind in ("pdf", "xml"):
                try:
                    content = invoices.invoice_file(invoice.id, kind)
                except DamagedInvoice:
                    damaged.add(invoice.number)
                    continue
                if not damaged:
                    add(f"{invoice.number}.{kind}", content, invoice.created_at)
        if damaged:
            raise DamagedExport(sorted(damaged))
        add("rechnungen.csv", invoices_csv(invoices, entries), now)
        add("zahlungen.csv", payment_list, now)
        add("SHA256SUMS", "".join(sums).encode(), now)
