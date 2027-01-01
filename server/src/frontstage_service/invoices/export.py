"""Ausfuhr der Rechnungen: CSV für die Buchhaltung, ZIP mit allen Belegen und ihren Prüfsummen."""

import csv
import hashlib
import io
import zipfile
from collections.abc import Iterable, Sequence
from decimal import Decimal
from typing import IO

from ..admin.export import UTF8_BOM, neutralise
from ..repository import BERLIN
from ..schools.models import german_day
from .models import Invoice, InvoiceKind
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


class DamagedExport(Exception):
    """Diese Belege sind beschädigt; eine Ausfuhr ohne sie sähe vollständig aus."""

    def __init__(self, numbers: Sequence[str]) -> None:
        super().__init__("Beschädigte Belege.")
        self.numbers = list(numbers)


def _amount(value: Decimal) -> str:
    """Bleibt auch mit Minus eine Zahl und wird darum nicht entschärft."""
    return f"{value:.2f}".replace(".", ",")


def _related_number(invoices: InvoiceRepository, invoice: Invoice) -> str:
    """Zur Stornorechnung ihre Rechnung und umgekehrt."""
    other = invoice.cancels_id or invoice.cancelled_by_id
    related = invoices.get_invoice(other) if other else None
    return related.number if related else ""


def invoices_csv(invoices: InvoiceRepository, entries: Iterable[Invoice]) -> bytes:
    """UTF-8 mit BOM, Semikolon, Dezimalkomma; Formelanfänge im Text sind entschärft."""
    buffer = io.StringIO(newline="")
    writer = csv.writer(buffer, delimiter=";", lineterminator="\r\n", quoting=csv.QUOTE_MINIMAL)
    writer.writerow(COLUMNS)
    damaged = []
    for invoice in entries:
        if invoice.document is None:
            damaged.append(invoice.number)
            continue
        # Bleibt nach Rückzahlungen nichts übrig, gibt es auch keinen Eingang zu nennen
        payments = invoices.payments(invoice.id) if invoice.paid > 0 else []
        received = [payment.received_on for payment in payments if payment.amount > 0]
        writer.writerow(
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
    return UTF8_BOM + buffer.getvalue().encode("utf-8")


def write_archive(target: IO[bytes], invoices: InvoiceRepository, entries: Sequence[Invoice]) -> None:
    """Alle PDF und XML, wie sie ausgestellt wurden, dazu CSV und ``SHA256SUMS``.

    ``entries`` ist nicht leer. Liest eine Datei nach der anderen. Bei ``DamagedExport`` ist ``target``
    unfertig und zu verwerfen.
    """
    damaged = {invoice.number for invoice in entries if invoice.document is None}
    sums = []
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:

        def add(name: str, content: bytes, invoice: Invoice) -> None:
            moment = invoice.created_at.astimezone(BERLIN).timetuple()[:6]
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
                    add(f"{invoice.number}.{kind}", content, invoice)
        if damaged:
            raise DamagedExport(sorted(damaged))
        add("rechnungen.csv", invoices_csv(invoices, entries), entries[-1])
        add("SHA256SUMS", "".join(sums).encode(), entries[-1])
