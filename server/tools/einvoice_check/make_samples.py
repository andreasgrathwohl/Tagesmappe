"""Erzeugt die Musterbelege für ``check.py``. Alle Daten sind erfunden.

``falsch.pdf`` und ``falsch.xml`` sind mit Absicht ungültig: Lässt ein Prüfer sie durch, prüft er nicht.
Aufruf im Ordner ``server/``: ``uv run python tools/einvoice_check/make_samples.py``
"""

from dataclasses import replace
from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path

from frontstage_service.invoices.einvoice import invoice_xml
from frontstage_service.invoices.models import (
    InvoiceDocument,
    InvoiceKind,
    LineItem,
    OrderContent,
    Seller,
    TaxMode,
)
from frontstage_service.invoices.pdf import invoice_pdf
from frontstage_service.invoices.pricing import DEFAULT_MINIMUM, DEFAULT_TIERS, suggest_lines
from frontstage_service.schools.models import BillingContent

TARGET = Path(__file__).resolve().parents[2] / ".einvoice-check" / "samples"
CREATED_AT = datetime(2027, 1, 4, 9, 0, tzinfo=UTC)

SELLER = Seller(
    name="Max Mustermann Softwareentwicklung",
    street="Übungsweg 3",
    postcode="12345",
    city="Musterstadt",
    contact="Max Mustermann",
    phone="+49 30 0000000",
    email="rechnung@example.com",
    tax_number="12/345/67890",
    vat_id="",
    iban="DE02120300000000202051",
    bank="Musterbank",
)
SCHOOL = BillingContent(
    name="Musterschule",
    street="Schulstraße 1",
    postcode="12345",
    city="Musterstadt",
    email="schule@example.com",
)
AUTHORITY = BillingContent(
    name="Schulträger Musterstadt",
    street="Rathausplatz 5",
    postcode="12345",
    city="Musterstadt",
    address_extra="Amt für Schulen, Zimmer 12",
    email="rechnungseingang@example.com",
    order_reference="B-1234",
    route_id="04011000-12345-03",
)
LONG_LINES = tuple(
    LineItem(
        name=f"Leistung {number}: Einführung und Schulung für das gesamte Kollegium",
        quantity=Decimal("1.5") * number,
        unit_price=Decimal("47.35"),
        unit="HUR",
        description="Größere Übungsgruppe, Durchführung vor Ort. Unterlagen für alle Teilnehmenden sind "
        "enthalten, ebenso Vorbereitung, Nachbereitung und eine Fragestunde nach vier Wochen. " * 3,
    )
    for number in range(1, 9)
)


def _document(number: str, recipient: BillingContent, tax_mode: TaxMode, **content) -> InvoiceDocument:
    order = OrderContent(
        lines=suggest_lines(DEFAULT_TIERS, DEFAULT_MINIMUM, 30),
        discount_percent=Decimal(0),
        seats=30,
        starts_on=date(2027, 1, 4),
        ends_on=date(2027, 7, 31),
        note="",
    )
    return InvoiceDocument(
        kind=InvoiceKind.invoice,
        number=number,
        issued_on=date(2027, 1, 4),
        due_on=date(2027, 2, 3),
        seller=SELLER if tax_mode == TaxMode.small_business else replace(SELLER, vat_id="DE123456789"),
        recipient=recipient,
        customer_number="K-1001",
        content=replace(order, **content),
        tax_mode=tax_mode,
    )


def samples() -> dict[str, InvoiceDocument]:
    small = _document("RE-2027-0001", SCHOOL, TaxMode.small_business)
    discount = _document("RE-2027-0003", AUTHORITY, TaxMode.standard, discount_percent=Decimal("12.5"))
    nothing = _document(
        "RE-2027-0005",
        SCHOOL,
        TaxMode.small_business,
        seats=2,
        lines=(
            LineItem("Zugangscodes", Decimal(2), Decimal("9.90")),
            LineItem("Anrechnung Mindestbetrag", Decimal(-1), Decimal("19.80"), is_surcharge=True),
        ),
    )
    return {
        "kleinunternehmer": small,
        "regelsteuer": _document("RE-2027-0002", SCHOOL, TaxMode.standard, note="Danke für die Bestellung."),
        "rabatt-leitweg": discount,
        "storno": discount.cancelled_by("ST-2027-0001", date(2027, 1, 11)),
        # Steuersatz 0 mit negativen Mengen: Hier fiele ein „-0.00“ auf
        "storno-kleinunternehmer": small.cancelled_by("ST-2027-0002", date(2027, 1, 11)),
        # Nichts zu zahlen: eine Nachbestellung, die der Mindestbetrag schon deckt, und voller Rabatt
        "null-euro": nothing,
        "null-euro-rabatt": _document(
            "RE-2027-0006", AUTHORITY, TaxMode.standard, discount_percent=Decimal(100)
        ),
        "null-euro-storno": nothing.cancelled_by("ST-2027-0003", date(2027, 1, 11)),
        # Ohne E-Mail gibt es keine XRechnung; lange Texte, mehrere Seiten, Leistung an einem Tag
        "lang-ohne-mail": _document(
            "RE-2027-0004",
            replace(SCHOOL, name="Staatliche Musterschule am Übungsplatz " * 5, email=""),
            TaxMode.standard,
            lines=LONG_LINES,
            ends_on=date(2027, 1, 4),
        ),
    }


def file_names() -> set[str]:
    """Alle Dateien, die ``main`` erzeugt; ohne E-Mail des Empfängers gibt es keine XRechnung."""
    names = {"falsch.pdf", "falsch.xml"}
    for name, document in samples().items():
        names.add(f"{name}.pdf")
        if document.recipient.email:
            names.add(f"{name}.xml")
    return names


def main() -> None:
    TARGET.mkdir(parents=True, exist_ok=True)
    for old in TARGET.iterdir():
        old.unlink()
    for name, document in samples().items():
        pdf = invoice_pdf(document, invoice_xml(document, xrechnung=False), CREATED_AT)
        (TARGET / f"{name}.pdf").write_bytes(pdf)
        if document.recipient.email:
            (TARGET / f"{name}.xml").write_bytes(invoice_xml(document, xrechnung=True))

    good = TARGET / "kleinunternehmer"
    for suffix, right, wrong in (
        # Ohne Farbprofil kein PDF/A; die Länge bleibt gleich, damit die Querverweise stimmen
        (".pdf", b"/OutputIntents", b"/OutputIntentX"),
        (".xml", b"<ram:GrandTotalAmount>257.00<", b"<ram:GrandTotalAmount>257.01<"),
    ):
        content = good.with_suffix(suffix).read_bytes()
        if content.count(right) != 1:
            raise SystemExit(f"Falsches Muster {suffix} lässt sich nicht bauen: {right!r} fehlt")
        (TARGET / f"falsch{suffix}").write_bytes(content.replace(right, wrong))
    print(f"{len(list(TARGET.iterdir()))} Dateien in {TARGET}")


if __name__ == "__main__":
    main()
