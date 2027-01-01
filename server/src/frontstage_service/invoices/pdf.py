"""Belege als PDF: Rechnung, Entwurf, Angebot und Zahlungserinnerung.

Die Rechnung ist ein PDF/A-3b mit dem XML als Anhang (ZUGFeRD). Gleiche Eingaben ergeben dieselben Bytes.
Fehlt der Schrift ein Zeichen, zeigt der Entwurf dort „�“; alles andere geht hinaus und wirft ``ValueError``.
"""

from collections.abc import Iterable
from dataclasses import replace
from datetime import date, datetime, timedelta
from decimal import Decimal
from functools import lru_cache
from pathlib import Path
from xml.sax.saxutils import escape

from fontTools.ttLib import TTFont
from fpdf import FPDF
from fpdf.enums import AssociatedFileRelationship, DocumentCompliance
from fpdf.fonts import FontFace

from ..schools.models import BillingContent, berlin_today
from .models import (
    SMALL_BUSINESS_NOTICE,
    UNITS,
    InvoiceDocument,
    InvoiceKind,
    OrderContent,
    Seller,
    TaxMode,
    totals,
)

# Neue Frist in der Zahlungserinnerung
REMINDER_DAYS = 7

_FONTS = Path(__file__).resolve().parent / "fonts"
_FONT_FILES = {"": _FONTS / "NotoSans-Regular.ttf", "B": _FONTS / "NotoSans-Bold.ttf"}
_TITLES = {InvoiceKind.invoice: "Rechnung", InvoiceKind.cancellation: "Stornorechnung"}
_NEXT_LINE = {"new_x": "LMARGIN", "new_y": "NEXT"}
# Oberkante des Anschriftfelds für Fensterumschläge (DIN 5008, Form B)
_ADDRESS_TOP = 45
# Breit genug für −1.234,567 und −10.000.000,00: Zahlen brechen nicht um
_COLUMNS = (8, 77, 20, 16, 22, 27)
_ADDRESS_WIDTH = 85
# Eine Tabellenzeile bricht nicht um; längere Beschreibungen verteilen sich auf mehrere Zeilen
_MAX_ROW_LINES = 25


@lru_cache
def _printable() -> frozenset[int]:
    """Zeichen, die beide Schnitte enthalten, und die Umbrüche, die der Satz selbst verarbeitet."""
    fonts = [TTFont(path, lazy=True) for path in _FONT_FILES.values()]
    shared = frozenset.intersection(*(frozenset(font.getBestCmap()) for font in fonts))
    return (shared - {0}) | {ord(char) for char in "\t\n\r"}


def unprintable_characters(text: str) -> list[str]:
    """Die Zeichen aus ``text``, die auf einem Beleg fehlen würden, jedes einmal."""
    return sorted({char for char in text if ord(char) not in _printable()})


def _number(value: Decimal, places: int = 0) -> str:
    """Deutsche Schreibweise mit mindestens ``places`` Nachkommastellen und echtem Minuszeichen."""
    places = max(places, -value.normalize().as_tuple().exponent)
    return f"{value:,.{places}f}".translate(str.maketrans(",.-", ".,−"))


def _euro(value: Decimal) -> str:
    return f"{_number(value, 2)} €"


def _day(value: date) -> str:
    return f"{value:%d.%m.%Y}"


def _xmp(title: str, author: str, created_at: datetime) -> str:
    """Metadaten für PDF/A und ZUGFeRD. Die von fpdf2 kennen die Felder der E-Rechnung nicht."""
    properties = "".join(
        f'<rdf:li rdf:parseType="Resource"><pdfaProperty:name>{name}</pdfaProperty:name>'
        "<pdfaProperty:valueType>Text</pdfaProperty:valueType>"
        "<pdfaProperty:category>external</pdfaProperty:category>"
        f"<pdfaProperty:description>{description}</pdfaProperty:description></rdf:li>"
        for name, description in (
            ("DocumentFileName", "The name of the embedded XML document"),
            ("DocumentType", "The type of the hybrid document"),
            ("Version", "The version of the standard applying to the embedded XML"),
            ("ConformanceLevel", "The conformance level of the embedded XML"),
        )
    )
    time = created_at.isoformat(timespec="seconds")
    return f"""<x:xmpmeta xmlns:x="adobe:ns:meta/">
<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
<rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/">
<pdfaid:part>3</pdfaid:part><pdfaid:conformance>B</pdfaid:conformance>
</rdf:Description>
<rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/">
<dc:format>application/pdf</dc:format>
<dc:title><rdf:Alt><rdf:li xml:lang="x-default">{escape(title)}</rdf:li></rdf:Alt></dc:title>
<dc:creator><rdf:Seq><rdf:li>{escape(author)}</rdf:li></rdf:Seq></dc:creator>
</rdf:Description>
<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/">
<xmp:CreateDate>{time}</xmp:CreateDate><xmp:ModifyDate>{time}</xmp:ModifyDate>
</rdf:Description>
<rdf:Description rdf:about="" xmlns:pdfaExtension="http://www.aiim.org/pdfa/ns/extension/"
 xmlns:pdfaSchema="http://www.aiim.org/pdfa/ns/schema#"
 xmlns:pdfaProperty="http://www.aiim.org/pdfa/ns/property#">
<pdfaExtension:schemas><rdf:Bag><rdf:li rdf:parseType="Resource">
<pdfaSchema:schema>Factur-X PDFA Extension Schema</pdfaSchema:schema>
<pdfaSchema:namespaceURI>urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#</pdfaSchema:namespaceURI>
<pdfaSchema:prefix>fx</pdfaSchema:prefix>
<pdfaSchema:property><rdf:Seq>{properties}</rdf:Seq></pdfaSchema:property>
</rdf:li></rdf:Bag></pdfaExtension:schemas>
</rdf:Description>
<rdf:Description rdf:about="" xmlns:fx="urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#">
<fx:DocumentType>INVOICE</fx:DocumentType><fx:DocumentFileName>factur-x.xml</fx:DocumentFileName>
<fx:Version>1.0</fx:Version><fx:ConformanceLevel>EN 16931</fx:ConformanceLevel>
</rdf:Description>
</rdf:RDF></x:xmpmeta>"""


class _Sheet(FPDF):
    """Briefbogen mit Absender, Anschrift und Fußzeile; fpdf2 ruft ``header`` und ``footer`` je Seite auf."""

    def __init__(
        self,
        title: str,
        document: InvoiceDocument,
        created_at: datetime,
        *,
        draft: bool = False,
        archive: bool = False,
    ) -> None:
        super().__init__(enforce_compliance=DocumentCompliance.PDFA_3B if archive else None)
        self._draft = draft
        self._unprintable: set[str] = set()
        self._footer_text = _footer_text(document.seller)
        for style, path in _FONT_FILES.items():
            self.add_font("Noto", style, path)
        self.set_lang("de-DE")
        self.set_title(title)
        self.set_author(document.seller.name)
        self.set_creation_date(created_at)
        self.set_margins(20, 18, 20)
        self.add_page()
        self._footer_font()
        height = self.multi_cell(0, 3.6, self._footer_text, dry_run=True, output="HEIGHT")
        self._footer_top = height + 14
        self.set_auto_page_break(True, self._footer_top + 4)
        self._letterhead(document.seller, document.recipient)
        self.set_font("Noto", "B", 15)
        self.multi_cell(0, 8, title, align="L", **_NEXT_LINE)
        self.ln(1)

    def normalize_text(self, text: str) -> str:
        """Ruft fpdf2 für jeden Text vor dem Satz auf; ersetzt, was der Schrift fehlt.

        ``missing_glyphs`` von fpdf2 genügt nicht: Text nur aus fehlenden Zeichen wird nie gezeichnet und
        dort nicht gemeldet. Außerdem schriebe fpdf2 die Zeichen ins Log.
        """
        for char in unprintable_characters(text):
            self._unprintable.add(char)
            text = text.replace(char, "\N{REPLACEMENT CHARACTER}")
        # Der Schrift fehlt das Tabulatorzeichen
        return super().normalize_text(text.replace("\t", "    "))

    def finish(self) -> bytes:
        """Das fertige PDF; nur ein Entwurf darf Ersatzzeichen enthalten."""
        if self._unprintable and not self._draft:
            raise ValueError(
                f"Diese Zeichen lassen sich nicht drucken: {' '.join(sorted(self._unprintable))}"
            )
        return bytes(self.output())

    def header(self) -> None:
        if not self._draft:
            return
        self.set_font("Noto", "B", 96)
        self.set_text_color(226)
        x, y = self.w / 2, self.h / 2
        with self.rotation(50, x, y):
            self.text(x - self.get_string_width("ENTWURF") / 2, y + 12, "ENTWURF")

    def _footer_font(self) -> None:
        self.set_font("Noto", size=7.5)

    def footer(self) -> None:
        self._footer_font()
        self.set_y(-self._footer_top)
        self.multi_cell(0, 3.6, self._footer_text, align="C", **_NEXT_LINE)
        # fpdf2 ersetzt {nb} am Ende durch die Zahl der Seiten
        self.cell(0, 4, f"Seite {self.page_no()} von {{nb}}", align="C")

    def _letterhead(self, seller: Seller, recipient: BillingContent) -> None:
        self.set_font("Noto", "B", 11)
        self.multi_cell(0, 5.5, seller.name, align="R", **_NEXT_LINE)
        self.set_y(max(_ADDRESS_TOP, self.get_y() + 4))
        self._sender_line(_seller_address(seller))
        self.ln(1)
        self.set_font("Noto", size=10)
        address = "\n".join([recipient.name, *recipient.address_lines])
        self.multi_cell(_ADDRESS_WIDTH, 5, address, align="L", **_NEXT_LINE)
        self.set_y(max(_ADDRESS_TOP + 45, self.get_y() + 8))

    def _sender_line(self, parts: list[str]) -> None:
        """Absender klein über der Anschrift: möglichst eine Zeile, sonst Umbruch ohne Trennpunkt am Ende."""
        width = _ADDRESS_WIDTH - 2 * self.c_margin
        for size in (7, 6.5, 6):
            self.set_font("Noto", size=size)
            if self.get_string_width(_joined(parts)) <= width:
                break
        lines = [""]
        for part in parts:
            longer = _joined([lines[-1], part])
            if self.get_string_width(longer) <= width:
                lines[-1] = longer
            else:
                lines.append(part)
        text = "\n".join(filter(None, lines))
        self.multi_cell(_ADDRESS_WIDTH, 3.5, text, align="L", **_NEXT_LINE)

    def paragraph(self, text: str) -> None:
        """Absatz über die ganze Breite; Leeres entfällt."""
        if not text:
            return
        self.set_font("Noto", size=9.5)
        self.multi_cell(0, 5, text, align="L", **_NEXT_LINE)
        self.ln(2)

    def facts(self, rows: Iterable[tuple[str, str]]) -> None:
        """Bezeichnung und Wert je Zeile; Leeres entfällt."""
        self.set_font("Noto", size=9.5)
        for name, value in rows:
            if value:
                if self.will_page_break(5):
                    self.add_page()
                self.cell(38, 5, name)
                self.multi_cell(0, 5, value, align="L", **_NEXT_LINE)
        self.ln(3)

    def line_items(self, content: OrderContent) -> None:
        self.set_font("Noto", size=9)
        with self.table(
            col_widths=_COLUMNS,
            line_height=5,
            padding=(1, 1),
            text_align=("RIGHT", "LEFT", "RIGHT", "LEFT", "RIGHT", "RIGHT"),
            v_align="TOP",
            borders_layout="HORIZONTAL_LINES",
            headings_style=FontFace(emphasis="BOLD"),
        ) as table:
            table.row(("#", "Leistung", "Menge", "Einheit", "Preis €", "Summe €"))
            for number, line in enumerate(content.lines, 1):
                first, *more = self._chunks("\n".join(filter(None, (line.name, line.description))))
                quantity, price = _number(line.quantity), _number(line.unit_price, 2)
                table.row((str(number), first, quantity, UNITS[line.unit], price, _number(line.net, 2)))
                for text in more:
                    table.row(("", text, "", "", "", ""))
        self.ln(3)

    def _chunks(self, text: str) -> list[str]:
        """Teilt Text, der höher als eine Seite werden könnte, an den Zeilenumbrüchen der Spalte."""
        # 4 mm schmaler als die Spalte: Innenabstand, damit der Umbruch beim Zeichnen derselbe bleibt
        lines = self.multi_cell(_COLUMNS[1] - 4, 5, text, align="L", dry_run=True, output="LINES")
        if len(lines) <= _MAX_ROW_LINES:
            return [text]
        return [
            "\n".join(lines[start : start + _MAX_ROW_LINES]) for start in range(0, len(lines), _MAX_ROW_LINES)
        ]

    def amounts(self, rows: list[tuple[str, Decimal]]) -> None:
        """Beträge untereinander, der letzte fett. Sie bleiben auf einer Seite zusammen."""
        if self.will_page_break(5.5 * len(rows)):
            self.add_page()
        for index, (name, value) in enumerate(rows, 1):
            self.set_font("Noto", "B" if index == len(rows) else "", 9.5)
            self.cell(130, 5.5, name, align="R")
            self.cell(40, 5.5, _euro(value), align="R", **_NEXT_LINE)
        self.ln(4)

    def bank_details(self, seller: Seller, number: str) -> None:
        iban = " ".join(seller.iban[start : start + 4] for start in range(0, len(seller.iban), 4))
        if iban:
            self.facts(
                [
                    ("Kontoinhaber", seller.name),
                    ("IBAN", iban),
                    ("Bank", seller.bank),
                    ("Verwendungszweck", number),
                ]
            )


def _joined(parts: Iterable[str]) -> str:
    return " · ".join(filter(None, parts))


def _seller_address(seller: Seller) -> list[str]:
    # Geschütztes Leerzeichen: Postleitzahl und Ort bleiben in einer Zeile
    return [seller.name, seller.street, f"{seller.postcode}\N{NO-BREAK SPACE}{seller.city}".strip()]


def _footer_text(seller: Seller) -> str:
    tax_ids = (
        seller.tax_number and f"Steuernummer {seller.tax_number}",
        seller.vat_id and f"USt-IdNr. {seller.vat_id}",
    )
    return f"{_joined([*_seller_address(seller), seller.email, seller.phone])}\n{_joined(tax_ids)}".strip()


def _term(content: OrderContent) -> str:
    if content.starts_on == content.ends_on:
        return _day(content.starts_on)
    return f"{_day(content.starts_on)} – {_day(content.ends_on)}"


def _references(document: InvoiceDocument) -> list[tuple[str, str]]:
    return [
        ("Kundennummer", document.customer_number),
        ("Bestellnummer", document.recipient.order_reference),
        ("Leitweg-ID", document.recipient.route_id),
    ]


def _add_lines_and_totals(sheet: _Sheet, document: InvoiceDocument, total_name: str) -> None:
    content = document.content
    sums = totals(content, document.tax_mode)
    sheet.line_items(content)
    rows = []
    if sums.discount:
        rows.append(("Summe der Positionen", sums.lines))
        rows.append((f"Rabatt {_number(content.discount_percent)} %", -sums.discount))
    if document.tax_mode == TaxMode.standard:
        rows.append(("Nettobetrag", sums.net))
        rows.append((f"Umsatzsteuer {_number(sums.tax_rate)} %", sums.tax))
    sheet.amounts([*rows, (total_name, sums.gross)])
    if document.tax_mode == TaxMode.small_business:
        sheet.paragraph(f"{SMALL_BUSINESS_NOTICE}. Es wird keine Umsatzsteuer berechnet.")


def _invoice_sheet(document: InvoiceDocument, created_at: datetime, **options: bool) -> _Sheet:
    separator = " – " if options.get("draft") else " "
    title = f"{_TITLES[document.kind]}{separator}{document.number}"
    sheet = _Sheet(title, document, created_at, **options)
    sheet.facts(
        [
            ("Rechnungsdatum", _day(document.issued_on)),
            ("Leistungszeitraum", _term(document.content)),
            *_references(document),
        ]
    )
    sheet.paragraph(document.cancellation_note)
    _add_lines_and_totals(sheet, document, "Rechnungsbetrag")
    sheet.paragraph(document.payment_terms)
    if document.kind == InvoiceKind.invoice:
        sheet.bank_details(document.seller, document.number)
    sheet.paragraph(document.content.note)
    return sheet


def invoice_pdf(document: InvoiceDocument, xml: bytes, created_at: datetime) -> bytes:
    """Rechnung oder Stornorechnung als PDF/A-3b mit ``xml`` als Anhang."""
    sheet = _invoice_sheet(document, created_at, archive=True)
    sheet.set_xmp_metadata(_xmp(sheet.title, document.seller.name, created_at))
    sheet.embed_file(
        bytes=xml,
        basename="factur-x.xml",
        desc="Rechnungsdaten (ZUGFeRD, EN 16931)",
        mime_type="text/xml",
        modification_date=created_at,
        compress=True,
        associated_file_relationship=AssociatedFileRelationship.ALTERNATIVE,
    )
    return sheet.finish()


def draft_pdf(document: InvoiceDocument, created_at: datetime) -> bytes:
    """Vorschau der Rechnung, auf jeder Seite als Entwurf gekennzeichnet; ohne Nummer und ohne XML."""
    return _invoice_sheet(replace(document, number="Entwurf"), created_at, draft=True).finish()


def quote_pdf(document: InvoiceDocument, valid_until: date, created_at: datetime) -> bytes:
    """Angebot; ``document.number`` ist die Nummer des Angebots."""
    sheet = _Sheet(f"Angebot {document.number}", document, created_at)
    sheet.facts(
        [
            ("Datum", _day(document.issued_on)),
            ("Leistungszeitraum", _term(document.content)),
            *_references(document),
        ]
    )
    _add_lines_and_totals(sheet, document, "Gesamtbetrag")
    sheet.paragraph(f"Dieses Angebot ist gültig bis {_day(valid_until)}.")
    sheet.paragraph(document.content.note)
    return sheet.finish()


def reminder_pdf(document: InvoiceDocument, open_amount: Decimal, created_at: datetime) -> bytes:
    """Zahlungserinnerung zu einer Rechnung, ohne Gebühren."""
    today = berlin_today(created_at)
    gross = totals(document.content, document.tax_mode).gross
    sheet = _Sheet("Zahlungserinnerung", document, created_at)
    sheet.facts(
        [
            ("Datum", _day(today)),
            ("Rechnung", f"{document.number} vom {_day(document.issued_on)}"),
            ("Fällig am", _day(document.due_on) if document.due_on else ""),
            *_references(document),
        ]
    )
    sheet.paragraph(
        "Guten Tag,\n\nzu dieser Rechnung ist noch ein Betrag offen. "
        "Vielleicht ist die Zahlung nur untergegangen. "
        f"Bitte überweisen Sie den offenen Betrag bis {_day(today + timedelta(days=REMINDER_DAYS))}."
    )
    sheet.amounts(
        [
            ("Rechnungsbetrag", gross),
            ("Bereits bezahlt", gross - open_amount),
            ("Offener Betrag", open_amount),
        ]
    )
    sheet.bank_details(document.seller, document.number)
    sheet.paragraph("Falls Sie inzwischen bezahlt haben, ist dieses Schreiben hinfällig.")
    return sheet.finish()
