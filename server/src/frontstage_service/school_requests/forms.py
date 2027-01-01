"""Anfrageformular prüfen: reine Funktion, Fehler als ``{Feldname: Meldung}``.

Die Felder heißen wie in ``RequestContent``, die des Rechnungsempfängers wie in ``BillingContent`` mit
``billing_`` davor.
"""

from collections.abc import Mapping

from ..schools.forms import MAX_SEATS, FormReader, parse_billing, printable_text
from ..schools.models import BillingContent
from .models import MAX_MESSAGE, RequestContent

BILLING_PREFIX = "billing_"
_BILLING_TEXTS = ("name", "address_extra", "street", "postcode", "city", "route_id")


def _parse_billing(form: Mapping[str, str]) -> tuple[BillingContent | None, dict[str, str]]:
    """Ohne einen einzigen Text (das Häkchen zählt nicht) bleibt der Empfänger offen: ``(None, {})``."""
    values = {field: form.get(BILLING_PREFIX + field, "") for field in _BILLING_TEXTS}
    if not any(printable_text(value).strip() for value in values.values()):
        return None, {}
    values["accepts_electronic"] = form.get(f"{BILLING_PREFIX}accepts_electronic", "")
    billing, errors = parse_billing(values)
    return billing, {BILLING_PREFIX + field: message for field, message in errors.items()}


def parse_request(form: Mapping[str, str]) -> tuple[RequestContent | None, dict[str, str]]:
    # printable: Name und Ort der Schule stehen später auf Angebot und Rechnung
    read = FormReader(form, printable=True)
    billing, billing_errors = _parse_billing(form)
    content = RequestContent(
        school_name=read.name("school_name"),
        city=read.line("city", required=True),
        contact_name=read.line("contact_name", required=True),
        contact_email=read.email("contact_email", required=True),
        seats=read.number("seats", 1, MAX_SEATS) or 0,  # 0 nur mit Meldung, dann zählt der Inhalt nicht
        billing=billing,
        message=read.text("message", limit=MAX_MESSAGE, printed=False),
    )
    errors = read.errors | billing_errors
    return (None if errors else content), errors
