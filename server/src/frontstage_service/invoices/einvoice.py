"""Rechnung als XML nach EN 16931 (Format CII).

ZUGFeRD und XRechnung haben denselben Aufbau; sie unterscheiden sich in der Kennung des Profils (BT-24).
Die Kürzel BT-… nennen das Geschäftsfeld der Norm. Die Reihenfolge der Elemente gibt das Schema vor.
"""

import re
import xml.etree.ElementTree as ET
from datetime import date
from decimal import Decimal

from .models import SMALL_BUSINESS_NOTICE, InvoiceDocument, InvoiceKind, TaxMode, totals

_NS = {
    "rsm": "urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100",
    "ram": "urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100",
    "udt": "urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100",
    "qdt": "urn:un:unece:uncefact:data:standard:QualifiedDataType:100",
}
for _prefix, _uri in _NS.items():
    ET.register_namespace(_prefix, _uri)

_PROFILE_ZUGFERD = "urn:cen.eu:en16931:2017"
_PROFILE_XRECHNUNG = "urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0"
_PROCESS = "urn:fdc:peppol.eu:2017:poacc:billing:01:1.0"
_TYPE_CODES = {InvoiceKind.invoice: "380", InvoiceKind.cancellation: "384"}
# Zeichen, die XML 1.0 auch maskiert nicht erlaubt; ElementTree schriebe sie trotzdem
_FORBIDDEN = re.compile("[^\t\n\r\x20-\ud7ff\ue000-\ufffd\U00010000-\U0010ffff]")


def _add(parent: ET.Element, name: str, value: str | Decimal | None = None, **attributes: str) -> ET.Element:
    prefix, local = name.split(":")
    element = ET.SubElement(parent, f"{{{_NS[prefix]}}}{local}", attributes)
    if value is not None:
        # „f“ verhindert Schreibweisen wie 1E+1
        element.text = f"{value:f}" if isinstance(value, Decimal) else value
    return element


def _add_date(parent: ET.Element, name: str, day: date, kind: str = "udt") -> None:
    _add(_add(parent, name), f"{kind}:DateTimeString", f"{day:%Y%m%d}", format="102")


def _add_address(
    party: ET.Element, street: str, postcode: str, city: str, *, extra: str = "", email: str = ""
) -> None:
    address = _add(party, "ram:PostalTradeAddress")
    _add(address, "ram:PostcodeCode", postcode)
    _add(address, "ram:LineOne", street)
    if extra:
        _add(address, "ram:LineTwo", extra)
    _add(address, "ram:CityName", city)
    _add(address, "ram:CountryID", "DE")
    if email:
        _add(_add(party, "ram:URIUniversalCommunication"), "ram:URIID", email, schemeID="EM")


def invoice_xml(document: InvoiceDocument, *, xrechnung: bool) -> bytes:
    """Das XML des Belegs. ``ValueError``, wenn beim Storno der Bezug oder der XRechnung die E-Mail fehlt."""
    if document.kind == InvoiceKind.cancellation and document.cancels is None:
        raise ValueError("Der Stornorechnung fehlt der Bezug zur Rechnung.")
    if xrechnung and not document.recipient.email:
        raise ValueError("Eine XRechnung braucht die E-Mail-Adresse des Empfängers.")

    root = ET.Element(f"{{{_NS['rsm']}}}CrossIndustryInvoice")
    context = _add(root, "rsm:ExchangedDocumentContext")
    _add(_add(context, "ram:BusinessProcessSpecifiedDocumentContextParameter"), "ram:ID", _PROCESS)
    profile = _PROFILE_XRECHNUNG if xrechnung else _PROFILE_ZUGFERD
    _add(_add(context, "ram:GuidelineSpecifiedDocumentContextParameter"), "ram:ID", profile)  # BT-24

    head = _add(root, "rsm:ExchangedDocument")
    _add(head, "ram:ID", document.number)
    _add(head, "ram:TypeCode", _TYPE_CODES[document.kind])
    _add_date(head, "ram:IssueDateTime", document.issued_on)
    for note in filter(None, (document.cancellation_note, document.content.note)):
        _add(_add(head, "ram:IncludedNote"), "ram:Content", note)

    transaction = _add(root, "rsm:SupplyChainTradeTransaction")
    _add_lines(transaction, document)
    _add_parties(_add(transaction, "ram:ApplicableHeaderTradeAgreement"), document)
    # Pflicht im Schema, auch wenn es beim Zeitraum leer bleibt (Warnung PEPPOL-EN16931-R008)
    delivery = _add(transaction, "ram:ApplicableHeaderTradeDelivery")
    if document.content.starts_on == document.content.ends_on:
        event = _add(delivery, "ram:ActualDeliverySupplyChainEvent")
        _add_date(event, "ram:OccurrenceDateTime", document.content.ends_on)
    _add_settlement(_add(transaction, "ram:ApplicableHeaderTradeSettlement"), document)

    ET.indent(root)
    xml = ET.tostring(root, encoding="UTF-8", xml_declaration=True)
    if _FORBIDDEN.search(xml.decode()):
        raise ValueError("Ein Text enthält ein Zeichen, das in einer E-Rechnung nicht erlaubt ist.")
    return xml


def _add_tax(parent: ET.Element, name: str, document: InvoiceDocument) -> None:
    tax = _add(parent, name)
    _add(tax, "ram:TypeCode", "VAT")
    _add_rate(tax, document)


def _add_rate(tax: ET.Element, document: InvoiceDocument) -> None:
    # E = steuerbefreit, S = Regelsatz
    _add(tax, "ram:CategoryCode", "E" if document.tax_mode == TaxMode.small_business else "S")
    _add(tax, "ram:RateApplicablePercent", totals(document.content, document.tax_mode).tax_rate)


def _add_lines(transaction: ET.Element, document: InvoiceDocument) -> None:
    for number, line in enumerate(document.content.lines, 1):
        item = _add(transaction, "ram:IncludedSupplyChainTradeLineItem")
        _add(_add(item, "ram:AssociatedDocumentLineDocument"), "ram:LineID", str(number))
        product = _add(item, "ram:SpecifiedTradeProduct")
        _add(product, "ram:Name", line.name)
        if line.description:
            _add(product, "ram:Description", line.description)
        price = _add(_add(item, "ram:SpecifiedLineTradeAgreement"), "ram:NetPriceProductTradePrice")
        _add(price, "ram:ChargeAmount", line.unit_price)
        delivery = _add(item, "ram:SpecifiedLineTradeDelivery")
        _add(delivery, "ram:BilledQuantity", line.quantity, unitCode=line.unit)
        settlement = _add(item, "ram:SpecifiedLineTradeSettlement")
        _add_tax(settlement, "ram:ApplicableTradeTax", document)
        summation = _add(settlement, "ram:SpecifiedTradeSettlementLineMonetarySummation")
        _add(summation, "ram:LineTotalAmount", line.net)


def _add_parties(agreement: ET.Element, document: InvoiceDocument) -> None:
    seller, recipient = document.seller, document.recipient
    # BT-10: eine XRechnung ohne Referenz wird abgelehnt (BR-DE-15)
    reference = recipient.route_id or recipient.order_reference or document.customer_number
    _add(agreement, "ram:BuyerReference", reference)

    party = _add(agreement, "ram:SellerTradeParty")
    if seller.tax_number:
        # BT-29: Ohne USt-IdNr. genügt die Steuernummer in BT-32 nicht (BR-CO-26)
        _add(party, "ram:ID", seller.tax_number)
    _add(party, "ram:Name", seller.name)
    if document.tax_mode == TaxMode.small_business:
        _add(party, "ram:Description", SMALL_BUSINESS_NOTICE)
    contact = _add(party, "ram:DefinedTradeContact")
    _add(contact, "ram:PersonName", seller.contact)
    _add(_add(contact, "ram:TelephoneUniversalCommunication"), "ram:CompleteNumber", seller.phone)
    _add(_add(contact, "ram:EmailURIUniversalCommunication"), "ram:URIID", seller.email)
    _add_address(party, seller.street, seller.postcode, seller.city, email=seller.email)
    for scheme, tax_id in (("FC", seller.tax_number), ("VA", seller.vat_id)):
        if tax_id:
            _add(_add(party, "ram:SpecifiedTaxRegistration"), "ram:ID", tax_id, schemeID=scheme)

    party = _add(agreement, "ram:BuyerTradeParty")
    _add(party, "ram:Name", recipient.name)
    _add_address(
        party,
        recipient.street,
        recipient.postcode,
        recipient.city,
        extra=recipient.address_extra,
        email=recipient.email,
    )
    if recipient.order_reference:
        order = _add(agreement, "ram:BuyerOrderReferencedDocument")
        _add(order, "ram:IssuerAssignedID", recipient.order_reference)


def _add_settlement(settlement: ET.Element, document: InvoiceDocument) -> None:
    content = document.content
    sums = totals(content, document.tax_mode)
    if not document.nothing_to_pay:
        _add(settlement, "ram:PaymentReference", document.number)
    _add(settlement, "ram:InvoiceCurrencyCode", "EUR")
    means = _add(settlement, "ram:SpecifiedTradeSettlementPaymentMeans")
    if document.nothing_to_pay:
        # Nicht festgelegt, ohne Konto: Ganz weglassen darf die XRechnung die Zahlungsart nicht (BR-DE-1)
        _add(means, "ram:TypeCode", "1")
    else:
        _add(means, "ram:TypeCode", "58")  # SEPA-Überweisung
        account = _add(means, "ram:PayeePartyCreditorFinancialAccount")
        _add(account, "ram:IBANID", document.seller.iban)
        _add(account, "ram:AccountName", document.seller.name)

    tax = _add(settlement, "ram:ApplicableTradeTax")
    _add(tax, "ram:CalculatedAmount", sums.tax)
    _add(tax, "ram:TypeCode", "VAT")
    if document.tax_mode == TaxMode.small_business:
        _add(tax, "ram:ExemptionReason", SMALL_BUSINESS_NOTICE)
    _add(tax, "ram:BasisAmount", sums.net)
    _add_rate(tax, document)

    if content.starts_on != content.ends_on:
        period = _add(settlement, "ram:BillingSpecifiedPeriod")
        _add_date(period, "ram:StartDateTime", content.starts_on)
        _add_date(period, "ram:EndDateTime", content.ends_on)
    if sums.discount:
        allowance = _add(settlement, "ram:SpecifiedTradeAllowanceCharge")
        _add(_add(allowance, "ram:ChargeIndicator"), "udt:Indicator", "false")
        _add(allowance, "ram:CalculationPercent", content.discount_percent)
        _add(allowance, "ram:BasisAmount", sums.lines)
        _add(allowance, "ram:ActualAmount", sums.discount)
        _add(allowance, "ram:ReasonCode", "95")  # Rabatt nach UNTDID 5189
        _add(allowance, "ram:Reason", "Rabatt")
        _add_tax(allowance, "ram:CategoryTradeTax", document)
    if document.payment_terms:
        terms = _add(settlement, "ram:SpecifiedTradePaymentTerms")
        _add(terms, "ram:Description", document.payment_terms)
        if document.due_on and not document.nothing_to_pay:
            _add_date(terms, "ram:DueDateDateTime", document.due_on)

    summation = _add(settlement, "ram:SpecifiedTradeSettlementHeaderMonetarySummation")
    _add(summation, "ram:LineTotalAmount", sums.lines)
    _add(summation, "ram:AllowanceTotalAmount", sums.discount)
    _add(summation, "ram:TaxBasisTotalAmount", sums.net)
    _add(summation, "ram:TaxTotalAmount", sums.tax, currencyID="EUR")
    _add(summation, "ram:GrandTotalAmount", sums.gross)
    _add(summation, "ram:DuePayableAmount", sums.gross)
    if document.cancels:
        number, day = document.cancels
        reference = _add(settlement, "ram:InvoiceReferencedDocument")
        _add(reference, "ram:IssuerAssignedID", number)
        _add_date(reference, "ram:FormattedIssueDateTime", day, kind="qdt")
