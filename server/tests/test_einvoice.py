"""E-Rechnung: Werte im XML, Anhang und Umbruch im PDF. Die Prüfwerkzeuge laufen in tools/einvoice_check."""

import importlib.util
import io
import logging
import re
import xml.etree.ElementTree as ET
from dataclasses import replace
from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path

import pytest
from pypdf import PdfReader

from frontstage_service.invoices.einvoice import invoice_xml
from frontstage_service.invoices.models import InvoiceKind, LineItem, Seller
from frontstage_service.invoices.pdf import (
    draft_pdf,
    invoice_pdf,
    quote_pdf,
    reminder_pdf,
    unprintable_characters,
)
from frontstage_service.schools.models import BillingContent

_path = Path(__file__).resolve().parents[1] / "tools" / "einvoice_check" / "make_samples.py"
_spec = importlib.util.spec_from_file_location("make_samples", _path)
make_samples = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(make_samples)

SAMPLES = make_samples.samples()
SMALL = SAMPLES["kleinunternehmer"]
DISCOUNT = SAMPLES["rabatt-leitweg"]
CREATED_AT = make_samples.CREATED_AT

NS = {
    "rsm": "urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100",
    "ram": "urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100",
    "udt": "urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100",
    "qdt": "urn:un:unece:uncefact:data:standard:QualifiedDataType:100",
}
_AGREEMENT = "rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/"
_SETTLEMENT = "rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/"
_SUMS = _SETTLEMENT + "ram:SpecifiedTradeSettlementHeaderMonetarySummation/"
_SELLER = _AGREEMENT + "ram:SellerTradeParty/"
_BUYER = _AGREEMENT + "ram:BuyerTradeParty/"
_DATE = "/udt:DateTimeString[@format='102']"
# Geschäftsfelder nach EN 16931
FIELDS = {
    "BT-1": "rsm:ExchangedDocument/ram:ID",
    "BT-2": "rsm:ExchangedDocument/ram:IssueDateTime" + _DATE,
    "BT-3": "rsm:ExchangedDocument/ram:TypeCode",
    "BT-9": _SETTLEMENT + "ram:SpecifiedTradePaymentTerms/ram:DueDateDateTime" + _DATE,
    "BT-10": _AGREEMENT + "ram:BuyerReference",
    "BT-13": _AGREEMENT + "ram:BuyerOrderReferencedDocument/ram:IssuerAssignedID",
    "BT-22": "rsm:ExchangedDocument/ram:IncludedNote/ram:Content",
    "BT-24": "rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID",
    "BT-25": _SETTLEMENT + "ram:InvoiceReferencedDocument/ram:IssuerAssignedID",
    "BT-26": _SETTLEMENT + "ram:InvoiceReferencedDocument/ram:FormattedIssueDateTime/qdt:DateTimeString",
    "BT-29": _SELLER + "ram:ID",
    "BT-31": _SELLER + "ram:SpecifiedTaxRegistration/ram:ID[@schemeID='VA']",
    "BT-32": _SELLER + "ram:SpecifiedTaxRegistration/ram:ID[@schemeID='FC']",
    "BT-49": _BUYER + "ram:URIUniversalCommunication/ram:URIID[@schemeID='EM']",
    "BT-51": _BUYER + "ram:PostalTradeAddress/ram:LineTwo",
    "BT-72": "rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeDelivery/"
    "ram:ActualDeliverySupplyChainEvent/ram:OccurrenceDateTime" + _DATE,
    "BT-73": _SETTLEMENT + "ram:BillingSpecifiedPeriod/ram:StartDateTime" + _DATE,
    "BT-74": _SETTLEMENT + "ram:BillingSpecifiedPeriod/ram:EndDateTime" + _DATE,
    "BT-92": _SETTLEMENT + "ram:SpecifiedTradeAllowanceCharge/ram:ActualAmount",
    "BT-106": _SUMS + "ram:LineTotalAmount",
    "BT-107": _SUMS + "ram:AllowanceTotalAmount",
    "BT-109": _SUMS + "ram:TaxBasisTotalAmount",
    "BT-110": _SUMS + "ram:TaxTotalAmount[@currencyID='EUR']",
    "BT-112": _SUMS + "ram:GrandTotalAmount",
    "BT-115": _SUMS + "ram:DuePayableAmount",
    "BT-119": _SETTLEMENT + "ram:ApplicableTradeTax/ram:RateApplicablePercent",
    "BT-120": _SETTLEMENT + "ram:ApplicableTradeTax/ram:ExemptionReason",
}
EXEMPTION = "Steuerbefreiung für Kleinunternehmer (§ 19 UStG)"
ZUGFERD = "urn:cen.eu:en16931:2017"
XRECHNUNG = "urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0"


def read_fields(xml: bytes) -> dict[str, str | None]:
    root = ET.fromstring(xml)  # noqa: S314 – selbst erzeugt
    return {name: root.findtext(path, namespaces=NS) for name, path in FIELDS.items()}


def read_pdf(pdf: bytes) -> PdfReader:
    return PdfReader(io.BytesIO(pdf))


def text_of(pdf: bytes) -> str:
    """Text aller Seiten; Umbrüche zählen als Leerzeichen."""
    return " ".join(" ".join(page.extract_text() for page in read_pdf(pdf).pages).split())


def zugferd_pdf(document) -> bytes:
    return invoice_pdf(document, invoice_xml(document, xrechnung=False), CREATED_AT)


@pytest.mark.parametrize(
    "sample,expected",
    [
        (
            "kleinunternehmer",
            {
                "BT-1": "RE-2027-0001",
                "BT-2": "20270104",
                "BT-3": "380",
                "BT-9": "20270203",
                "BT-10": "K-1001",
                "BT-13": None,
                "BT-22": None,
                "BT-25": None,
                "BT-29": "12/345/67890",
                "BT-31": None,
                "BT-32": "12/345/67890",
                "BT-49": "schule@example.com",
                "BT-51": None,
                "BT-72": None,
                "BT-73": "20270104",
                "BT-74": "20270731",
                "BT-92": None,
                "BT-106": "257.00",
                "BT-107": "0.00",
                "BT-109": "257.00",
                "BT-110": "0.00",
                "BT-112": "257.00",
                "BT-115": "257.00",
                "BT-119": "0",
                "BT-120": EXEMPTION,
            },
        ),
        (
            "regelsteuer",
            {
                "BT-1": "RE-2027-0002",
                "BT-2": "20270104",
                "BT-3": "380",
                "BT-9": "20270203",
                "BT-10": "K-1001",
                "BT-22": "Danke für die Bestellung.",
                "BT-31": "DE123456789",
                "BT-32": "12/345/67890",
                "BT-73": "20270104",
                "BT-74": "20270731",
                "BT-106": "257.00",
                "BT-109": "257.00",
                "BT-110": "48.83",
                "BT-112": "305.83",
                "BT-115": "305.83",
                "BT-119": "19",
                "BT-120": None,
            },
        ),
        (
            # 12,5 % von 257,00 = 32,125, kaufmännisch 32,13
            "rabatt-leitweg",
            {
                "BT-1": "RE-2027-0003",
                "BT-2": "20270104",
                "BT-3": "380",
                "BT-9": "20270203",
                "BT-10": "04011000-12345-03",
                "BT-13": "B-1234",
                "BT-32": "12/345/67890",
                "BT-51": "Amt für Schulen, Zimmer 12",
                "BT-73": "20270104",
                "BT-74": "20270731",
                "BT-92": "32.13",
                "BT-106": "257.00",
                "BT-107": "32.13",
                "BT-109": "224.87",
                "BT-110": "42.73",
                "BT-112": "267.60",
                "BT-115": "267.60",
                "BT-120": None,
            },
        ),
        (
            "storno",
            {
                "BT-1": "ST-2027-0001",
                "BT-2": "20270111",
                "BT-3": "384",
                "BT-9": None,
                "BT-10": "04011000-12345-03",
                "BT-22": "Stornorechnung zur Rechnung RE-2027-0003 vom 04.01.2027. "
                "Die Rechnung wird vollständig aufgehoben.",
                "BT-25": "RE-2027-0003",
                "BT-26": "20270104",
                "BT-73": "20270104",
                "BT-74": "20270731",
                "BT-92": "-32.13",
                "BT-106": "-257.00",
                "BT-107": "-32.13",
                "BT-109": "-224.87",
                "BT-110": "-42.73",
                "BT-112": "-267.60",
                "BT-115": "-267.60",
            },
        ),
    ],
)
def test_business_fields(sample, expected):
    for xrechnung, profile in ((False, ZUGFERD), (True, XRECHNUNG)):
        fields = read_fields(invoice_xml(SAMPLES[sample], xrechnung=xrechnung))
        assert {name: fields[name] for name in expected} == expected
        assert fields["BT-24"] == profile


def test_a_single_service_day_replaces_the_period():
    fields = read_fields(invoice_xml(SAMPLES["lang-ohne-mail"], xrechnung=False))
    assert (fields["BT-72"], fields["BT-73"], fields["BT-74"]) == ("20270104", None, None)


def test_buyer_reference_falls_back():
    for recipient, reference in (
        (DISCOUNT.recipient, "04011000-12345-03"),
        (replace(DISCOUNT.recipient, route_id=""), "B-1234"),
        (replace(DISCOUNT.recipient, route_id="", order_reference=""), "K-1001"),
    ):
        xml = invoice_xml(replace(DISCOUNT, recipient=recipient), xrechnung=True)
        assert read_fields(xml)["BT-10"] == reference


def test_cancellation_negates_quantities_only():
    cancelled = SAMPLES["storno"]
    assert cancelled.kind == InvoiceKind.cancellation
    for before, after in zip(DISCOUNT.content.lines, cancelled.content.lines, strict=True):
        assert after == replace(before, quantity=-before.quantity)
    root = ET.fromstring(invoice_xml(cancelled, xrechnung=True))  # noqa: S314 – selbst erzeugt
    assert [node.text for node in root.iterfind(".//ram:BilledQuantity", NS)] == ["-10", "-20"]
    assert [node.text for node in root.iterfind(".//ram:ChargeAmount", NS)] == ["9.90", "7.90"]


def test_cancellation_needs_a_reference():
    broken = replace(SAMPLES["storno"], cancels=None)
    with pytest.raises(ValueError, match="Bezug"):
        invoice_xml(broken, xrechnung=False)


def test_xrechnung_needs_the_recipients_email():
    document = replace(SMALL, recipient=replace(SMALL.recipient, email=""))
    with pytest.raises(ValueError, match="E-Mail"):
        invoice_xml(document, xrechnung=True)
    xml = invoice_xml(document, xrechnung=False)
    assert read_fields(xml)["BT-49"] is None
    root = ET.fromstring(xml)  # noqa: S314 – selbst erzeugt
    assert root.find(_BUYER + "ram:URIUniversalCommunication", NS) is None


def test_numbers_are_plain_decimals():
    """Kein „-0.00“ beim Storno mit 0 % und keine Schreibweise wie 1E+1."""
    lines = (LineItem("Einführung", Decimal("1E+1"), Decimal("5E+1")),)
    round_numbers = replace(SMALL, content=replace(SMALL.content, lines=lines))
    for document in (*SAMPLES.values(), round_numbers, round_numbers.cancelled_by("ST-1", date(2027, 1, 5))):
        root = ET.fromstring(invoice_xml(document, xrechnung=False))  # noqa: S314 – selbst erzeugt
        numbers = [
            node.text
            for node in root.iter()
            if node.tag.endswith(("Amount", "Quantity", "Percent")) and node.text.strip()
        ]
        assert numbers
        assert not [number for number in numbers if not re.fullmatch(r"-?\d+(\.\d+)?", number)]
        assert "-0.00" not in numbers


def test_characters_forbidden_in_xml_are_rejected():
    document = replace(SMALL, recipient=replace(SMALL.recipient, name="Muster\x00schule"))
    with pytest.raises(ValueError, match="Zeichen"):
        invoice_xml(document, xrechnung=False)


@pytest.mark.parametrize("sample", SAMPLES)
def test_pdf_carries_the_xml_unchanged(sample):
    document = SAMPLES[sample]
    xml = invoice_xml(document, xrechnung=False)
    pdf = invoice_pdf(document, xml, CREATED_AT)
    assert pdf.startswith(b"%PDF-1.7")
    assert read_pdf(pdf).attachments == {"factur-x.xml": [xml]}
    text = text_of(pdf)
    assert document.number in text
    assert "Gutschrift" not in text
    assert "gutschrift" not in xml.decode().lower()


def test_pdf_shows_the_mandatory_details():
    text = text_of(zugferd_pdf(SMALL))
    for part in (
        "Rechnung RE-2027-0001",
        "Musterschule Schulstraße 1 12345 Musterstadt",
        "04.01.2027 – 31.07.2027",
        "Steuernummer 12/345/67890",
        "Rechnungsbetrag 257,00 €",
        EXEMPTION,
        "Zahlbar ohne Abzug bis 03.02.2027.",
        "DE02 1203 0000 0000 2020 51",
    ):
        assert part in text
    assert "Umsatzsteuer 19" not in text

    text = text_of(zugferd_pdf(DISCOUNT))
    for part in ("Amt für Schulen", "Rabatt 12,5 %", "−32,13 €", "Nettobetrag 224,87 €"):
        assert part in text
    for part in ("Umsatzsteuer 19 % 42,73 €", "Rechnungsbetrag 267,60 €", "USt-IdNr. DE123456789"):
        assert part in text
    assert EXEMPTION not in text


NO_PAYMENT = "Es ist nichts zu zahlen."


@pytest.mark.parametrize("sample", ["null-euro", "null-euro-rabatt"])
def test_nothing_to_pay_asks_for_no_money(sample):
    document = SAMPLES[sample]
    for shown in (document, document.cancelled_by("ST-2027-0009", date(2027, 1, 11))):
        text = text_of(zugferd_pdf(shown))
        assert NO_PAYMENT in text and "0,00 €" in text
        for part in ("Zahlbar", "IBAN", "Verwendungszweck", "Musterbank", "erstattet"):
            assert part not in text, part
        for xrechnung in (False, True):
            xml = invoice_xml(shown, xrechnung=xrechnung)
            assert read_fields(xml)["BT-115"] == "0.00" and read_fields(xml)["BT-9"] is None
            root = ET.fromstring(xml)  # noqa: S314 – selbst erzeugt
            settlement = root.find(_SETTLEMENT.rstrip("/"), NS)
            assert (
                settlement.findtext("ram:SpecifiedTradePaymentTerms/ram:Description", None, NS) == NO_PAYMENT
            )
            # Zahlungsart ist in der XRechnung Pflicht (BR-DE-1); „1“ heißt: nicht festgelegt
            means = settlement.find("ram:SpecifiedTradeSettlementPaymentMeans", NS)
            assert [child.text for child in means] == ["1"]
            assert settlement.find("ram:PaymentReference", NS) is None and b"DE0212" not in xml
    draft = text_of(draft_pdf(document, CREATED_AT))
    assert NO_PAYMENT in draft and "IBAN" not in draft


def test_cancellation_pdf_names_the_invoice_and_asks_for_no_money():
    text = text_of(zugferd_pdf(SAMPLES["storno"]))
    assert "Stornorechnung ST-2027-0001" in text
    assert "Rechnung RE-2027-0003 vom 04.01.2027" in text
    assert "−267,60 €" in text
    assert "Zahlbar" not in text
    assert "IBAN" not in text


def test_pdf_is_reproducible():
    assert zugferd_pdf(DISCOUNT) == zugferd_pdf(DISCOUNT)
    assert draft_pdf(DISCOUNT, CREATED_AT) == draft_pdf(DISCOUNT, CREATED_AT)


def test_long_content_runs_over_several_pages():
    document = SAMPLES["lang-ohne-mail"]
    pdf = zugferd_pdf(document)
    pages = [" ".join(page.extract_text().split()) for page in read_pdf(pdf).pages]
    assert len(pages) >= 2
    text = " ".join(pages)
    for line in document.content.lines:
        assert line.name in text
    assert text.count("Fragestunde nach vier Wochen.") == 3 * len(document.content.lines)
    assert document.recipient.name.strip() in text
    # Kopfzeile der Tabelle und Fußzeile stehen auf jeder Seite mit Positionen
    for number, page in enumerate(pages, 1):
        assert f"Seite {number} von {len(pages)}" in page
        if "Leistung " in page:
            assert "Menge Einheit" in page


def test_a_description_taller_than_a_page_is_split():
    words = [f"Wort{number}" for number in range(2000)]
    lines = (LineItem("Beratung", Decimal(1), Decimal(10), "LS", " ".join(words)),)
    pdf = zugferd_pdf(replace(SMALL, content=replace(SMALL.content, lines=lines)))
    found = re.findall(r"Wort\d+", text_of(pdf))
    assert found == words
    assert text_of(pdf).count("pauschal") == 1


def test_long_seller_and_references_wrap():
    seller = replace(SMALL.seller, name="Langer Name " * 16, street="Lange Straße " * 15)
    recipient = replace(SMALL.recipient, order_reference="Bestellung " * 18, address_extra="Zusatz " * 28)
    content = replace(SMALL.content, note="\n".join(f"Zeile{number}" for number in range(80)))
    pdf = zugferd_pdf(replace(SMALL, seller=seller, recipient=recipient, content=content))
    text = text_of(pdf)
    assert recipient.order_reference.strip() in text
    assert recipient.address_extra.strip() in text
    assert re.findall(r"Zeile\d+", text) == [f"Zeile{number}" for number in range(80)]
    assert f"Seite 1 von {len(read_pdf(pdf).pages)}" in text


def with_line(**changes):
    line = replace(SMALL.content.lines[0], **changes)
    return replace(SMALL, content=replace(SMALL.content, lines=(line,)))


# Ein Text nur aus fehlenden Zeichen wird nie gezeichnet, fpdf2 meldet ihn also nicht
UNPRINTABLE = {
    "Name": with_line(name="课程"),
    "Beschreibung": with_line(description="课程"),
    "Zeile im Hinweis": replace(SMALL, content=replace(SMALL.content, note="Danke\n课")),
    "Bestellnummer": replace(SMALL, recipient=replace(SMALL.recipient, order_reference="课程")),
    "Kundennummer": replace(SMALL, customer_number="课"),
    "Empfänger": replace(SMALL, recipient=replace(SMALL.recipient, name="Musterschule 课")),
    "Absender": replace(SMALL, seller=replace(SMALL.seller, name="课程")),
}
SENT_OUT = {
    "Rechnung": zugferd_pdf,
    "Angebot": lambda document: quote_pdf(document, date(2027, 2, 15), CREATED_AT),
    "Erinnerung": lambda document: reminder_pdf(document, Decimal(1), CREATED_AT),
}


def test_unprintable_characters():
    assert unprintable_characters("Übung „A“\r\n\t– 5 €\u00a0") == []
    assert unprintable_characters("✓ 课程 课 \x00") == ["\x00", "✓", "程", "课"]


@pytest.mark.parametrize("field", UNPRINTABLE)
def test_unprintable_text_never_reaches_an_invoice(field, caplog):
    with caplog.at_level(logging.DEBUG), pytest.raises(ValueError, match="课"):
        zugferd_pdf(UNPRINTABLE[field])
    assert "课" not in caplog.text


@pytest.mark.parametrize("kind", SENT_OUT)
def test_unprintable_text_is_rejected_in_everything_sent_out(kind, caplog):
    with caplog.at_level(logging.DEBUG), pytest.raises(ValueError, match="课"):
        SENT_OUT[kind](UNPRINTABLE["Absender"])
    assert "课" not in caplog.text


@pytest.mark.parametrize("field", UNPRINTABLE)
def test_draft_shows_where_characters_are_missing(field, caplog):
    with caplog.at_level(logging.DEBUG):
        text = text_of(draft_pdf(UNPRINTABLE[field], CREATED_AT))
    assert "\N{REPLACEMENT CHARACTER}" in text
    assert "课" not in caplog.text
    assert "U+8BFE" not in caplog.text.upper()


def test_large_numbers_stay_on_one_line():
    lines = (LineItem("Beratung", Decimal("-1234.567"), Decimal("123456.78"), "LS"),)
    page = read_pdf(zugferd_pdf(replace(SMALL, content=replace(SMALL.content, lines=lines)))).pages[0]
    text = page.extract_text()
    for number in ("−1.234,567", "pauschal", "123.456,78", "−152.415.666,51"):
        assert number in text


def test_sender_line_above_the_address():
    def sender_lines(**changes) -> list[str]:
        document = replace(SMALL, seller=replace(SMALL.seller, **changes))
        lines = read_pdf(zugferd_pdf(document)).pages[0].extract_text().replace("\xa0", " ").splitlines()
        # Zwischen dem Namen im Briefkopf und der Anschrift
        return lines[1 : lines.index("Musterschule")]

    assert sender_lines() == ["Max Mustermann Softwareentwicklung · Übungsweg 3 · 12345 Musterstadt"]
    assert sender_lines(street="Straße der langen Übungswege 123") == [
        "Max Mustermann Softwareentwicklung · Straße der langen Übungswege 123",
        "12345 Musterstadt",
    ]


def test_draft_is_marked_on_every_page_and_has_no_xml():
    for document in (SMALL, SAMPLES["lang-ohne-mail"]):
        reader = read_pdf(draft_pdf(document, CREATED_AT))
        assert all("ENTWURF" in page.extract_text() for page in reader.pages)
        assert not reader.attachments
    text = text_of(draft_pdf(SMALL, CREATED_AT))
    assert "Rechnung – Entwurf" in text
    assert SMALL.number not in text


def test_draft_works_without_seller_and_recipient():
    blank = replace(SMALL, number="", seller=Seller(*[""] * 11), recipient=BillingContent(name=""))
    text = text_of(draft_pdf(blank, CREATED_AT))
    assert "Rechnungsbetrag 257,00 €" in text
    assert "·" not in text
    assert "IBAN" not in text


def test_quote_shows_its_validity_and_no_payment():
    quote = replace(SMALL, number="AN-2027-0001", due_on=None)
    pdf = quote_pdf(quote, date(2027, 2, 15), CREATED_AT)
    text = text_of(pdf)
    for part in ("Angebot AN-2027-0001", "gültig bis 15.02.2027", "Gesamtbetrag 257,00 €", EXEMPTION):
        assert part in text
    for part in ("Rechnung", "Zahlbar", "IBAN", "ENTWURF"):
        assert part not in text
    assert not read_pdf(pdf).attachments


def test_reminder_shows_the_open_amount():
    # 23:30 Uhr UTC ist in Berlin schon der nächste Tag
    created_at = datetime(2027, 2, 9, 23, 30, tzinfo=UTC)
    text = text_of(reminder_pdf(SMALL, Decimal("157.00"), created_at))
    for part in (
        "Zahlungserinnerung",
        "10.02.2027",
        "RE-2027-0001 vom 04.01.2027",
        "03.02.2027",
        "Rechnungsbetrag 257,00 €",
        "Bereits bezahlt 100,00 €",
        "Offener Betrag 157,00 €",
        "DE02 1203 0000 0000 2020 51",
    ):
        assert part in text
    assert "Gebühr" not in text
