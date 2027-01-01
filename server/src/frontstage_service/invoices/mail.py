"""E-Mails zu Rechnungen: Textvorschläge, Nachricht und Versand über ``smtplib``.

``send_message`` unterscheidet drei Ausgänge: angenommen, sicher nicht verschickt (``MailFailed``) und unklar
(``MailUnclear``). Antworten des Servers, Adressen und Zugangsdaten stehen weder in Ausnahmen noch im Log.
"""

import contextlib
import smtplib
import ssl
import time
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from email.headerregistry import Address
from email.message import EmailMessage
from email.policy import SMTP
from email.utils import make_msgid

from ..schools.models import german_day
from ..settings import SmtpSettings
from .models import Invoice, InvoiceKind, euro
from .pdf import REMINDER_DAYS

# Sekunden für das ganze Gespräch. smtplib kennt nur eine Grenze je Lesen oder Schreiben; darum bekommt jeder
# Schritt als Grenze, was übrig ist. Ein Server, der tröpfelt, kann sie innerhalb eines Schritts noch dehnen.
TIME_LIMIT = 15.0
# So viel muss vor der Übergabe übrig sein; sonst hieße der eigene Zeitablauf „vielleicht angekommen“
HANDOVER_RESERVE = 3.0
# cte_type 7bit: nur ASCII auf der Leitung, das nimmt jeder Mailserver unverändert an
_POLICY = SMTP.clone(cte_type="7bit")


@dataclass(frozen=True)
class Mail:
    """Was sich vor dem Verschicken ändern lässt."""

    recipient: str
    subject: str
    text: str


@dataclass(frozen=True)
class Attachment:
    filename: str
    content: bytes
    subtype: str


class MailFailed(Exception):
    """Sicher nicht verschickt. Der Text ist für den Betreiber; ``cause`` nennt nur die Art des Fehlers."""

    def __init__(self, text: str, cause: str) -> None:
        super().__init__(text)
        self.text = text
        self.cause = cause


class MailUnclear(Exception):
    """Die Nachricht war übergeben, die Bestätigung fehlt: Sie ist vielleicht angekommen."""


# --- Textvorschläge ---


def invoice_mail(invoice: Invoice, today: date, *, with_xml: bool) -> Mail:
    """Anschreiben zu einer Rechnung oder Stornorechnung; ``invoice.document`` muss lesbar sein."""
    document = invoice.document
    dated = f"{invoice.number} vom {german_day(invoice.issued_on)}"
    if invoice.kind == InvoiceKind.invoice:
        kind = "Rechnung"
        parts = [f"anbei erhalten Sie die Rechnung {dated} über {euro(invoice.gross)}."]
        due = german_day(invoice.due_on)
        by = f"am {due} fällig" if today > invoice.due_on else ""
        if not invoice.open_amount:
            parts.append("Es ist nichts mehr zu zahlen.")
        elif invoice.paid > 0:
            request = f"Der Betrag war {by}." if by else f"Bitte überweisen Sie diesen Betrag bis {due}."
            parts.append(f"Davon sind noch {euro(invoice.open_amount)} offen. {request}")
        else:
            parts.append(f"Der Betrag war {by}." if by else f"Bitte überweisen Sie den Betrag bis {due}.")
    else:
        kind = "Stornorechnung"
        number, day = document.cancels
        parts = [
            f"anbei erhalten Sie die Stornorechnung {dated}. "
            f"Sie hebt die Rechnung {number} vom {german_day(day)} vollständig auf."
        ]
    if with_xml:
        parts.append(f"Die {kind} liegt als PDF und als XRechnung (XML) bei.")
    if document.recipient.order_reference:
        parts.append(f"Ihre Bestellnummer: {document.recipient.order_reference}")
    return _mail(invoice, f"{kind} {invoice.number}", parts)


def reminder_mail(invoice: Invoice, today: date) -> Mail:
    """Wie ``reminder_pdf``: offener Betrag, neue Frist, keine Gebühr."""
    until = german_day(today + timedelta(days=REMINDER_DAYS))
    parts = [
        f"zur Rechnung {invoice.number} vom {german_day(invoice.issued_on)} sind noch "
        f"{euro(invoice.open_amount)} offen. Vielleicht ist die Zahlung nur untergegangen.",
        f"Bitte überweisen Sie den offenen Betrag bis {until}. Die Zahlungserinnerung liegt als PDF bei.",
        "Falls Sie inzwischen bezahlt haben, ist diese E-Mail hinfällig.",
    ]
    return _mail(invoice, f"Zahlungserinnerung zur Rechnung {invoice.number}", parts)


def _mail(invoice: Invoice, subject: str, parts: list[str]) -> Mail:
    seller = invoice.document.seller
    closing = f"Mit freundlichen Grüßen\n{seller.contact or seller.name}"
    return Mail(invoice.document.recipient.email, subject, "\n\n".join(["Guten Tag,", *parts, closing]))


# --- Nachricht ---


def build_message(
    smtp: SmtpSettings, sender_name: str, mail: Mail, attachments: Iterable[Attachment], now: datetime
) -> EmailMessage:
    """``ValueError`` bei einem Umbruch in einer Kopfzeile; die Formulare weisen ihn schon vorher ab."""
    message = EmailMessage(policy=_POLICY)
    message["From"] = Address(sender_name, addr_spec=smtp.sender)
    message["To"] = Address(addr_spec=mail.recipient)
    message["Subject"] = mail.subject
    message["Date"] = now
    # Mit eigener Domain: Die Vorgabe wäre der Name des Containers
    message["Message-ID"] = make_msgid(domain=_domain(smtp))
    message.set_content(mail.text)
    for attachment in attachments:
        message.add_attachment(
            attachment.content,
            maintype="application",
            subtype=attachment.subtype,
            filename=attachment.filename,
        )
    return message


def _domain(smtp: SmtpSettings) -> str:
    return smtp.sender.rsplit("@", 1)[1]


# --- Versand ---

# Wobei es gescheitert ist, wenn die Ausnahme selbst nichts Genaueres sagt
_STEPS = {
    "connect": "Der Mailserver ist nicht erreichbar. Prüf SMTP_HOST, SMTP_PORT und das Netz des Dienstes.",
    "starttls": "Die verschlüsselte Verbindung kam nicht zustande. Prüf SMTP_PORT und SMTP_SECURITY.",
    "login": "Die Anmeldung am Mailserver hat nicht geklappt. Prüf SMTP_USER und SMTP_PASSWORD.",
    "sender": "Der Mailserver nimmt den Absender nicht an. Prüf SMTP_FROM.",
    "recipient": "Der Mailserver nimmt die Adresse des Empfängers nicht an. Prüf sie.",
    "data": "Der Mailserver hat die Nachricht abgelehnt.",
}


def _failure(step: str, error: Exception) -> MailFailed:
    if isinstance(error, ssl.SSLCertVerificationError):
        text = (
            "Das Zertifikat des Mailservers ist ungültig oder gehört zu einem anderen Namen. Prüf SMTP_HOST."
        )
    elif isinstance(error, ssl.SSLError):
        text = _STEPS["starttls"]
    elif step == "starttls" and isinstance(error, smtplib.SMTPNotSupportedError):
        text = (
            "Der Mailserver bietet keine Verschlüsselung (STARTTLS) an. Unverschlüsselt wird nie verschickt."
        )
    elif step == "login" and isinstance(error, smtplib.SMTPNotSupportedError):
        text = "Der Mailserver bietet keine Anmeldung an. Prüf SMTP_PORT und SMTP_SECURITY."
    elif step != "connect" and isinstance(error, smtplib.SMTPServerDisconnected | TimeoutError):
        text = "Die Verbindung zum Mailserver ist abgebrochen oder war zu langsam."
    elif isinstance(error, OSError):  # auch alles aus smtplib
        text = _STEPS[step]
    else:
        text = "Das Verschicken hat nicht geklappt."
    return MailFailed(text, f"{step}, {type(error).__name__}")


def _refused(step: str) -> MailFailed:
    return MailFailed(_STEPS[step], f"{step}, abgelehnt")


def send_message(smtp: SmtpSettings, message: EmailMessage) -> None:
    """Blockiert bis zu ``TIME_LIMIT``; kehrt nur zurück, wenn der Server die Nachricht angenommen hat.

    Nie in einer Transaktion aufrufen.
    """
    content = message.as_bytes()
    recipient = message["To"].addresses[0].addr_spec
    deadline = time.monotonic() + TIME_LIMIT
    # Prüft Zertifikat und Name des Servers
    context = ssl.create_default_context()
    connection: smtplib.SMTP | None = None

    def limit(reserve: float = 0.0) -> None:
        rest = deadline - time.monotonic()
        if rest <= reserve:
            raise TimeoutError
        if connection.sock is not None:
            connection.sock.settimeout(rest)

    step = "connect"
    try:
        # local_hostname: Die Vorgabe fragte den Namensdienst und verriete den Namen des Containers
        options = {"timeout": TIME_LIMIT, "local_hostname": _domain(smtp)}
        if smtp.security == "tls":
            connection = smtplib.SMTP_SSL(smtp.host, smtp.port, context=context, **options)
        else:
            connection = smtplib.SMTP(smtp.host, smtp.port, **options)
            step = "starttls"
            limit()
            # Wirft, wenn der Server es nicht anbietet oder ablehnt
            connection.starttls(context=context)
        step = "login"
        limit()
        connection.ehlo_or_helo_if_needed()
        if smtp.user:
            limit()
            connection.login(smtp.user, smtp.password)
        step = "sender"
        limit()
        code, _ = connection.mail(smtp.sender)
        if code != 250:
            raise _refused(step)
        step = "recipient"
        limit()
        code, _ = connection.rcpt(recipient)
        if code not in (250, 251):
            raise _refused(step)
        step = "data"
        limit(HANDOVER_RESERVE)
        _hand_over(connection, content)
    except (MailFailed, MailUnclear):
        raise
    except Exception as error:  # noqa: BLE001 – alles vor der Übergabe heißt: nichts verschickt
        raise _failure(step, error) from None
    finally:
        if connection is not None:
            _close(connection)


def _hand_over(connection: smtplib.SMTP, content: bytes) -> None:
    try:
        code, _ = connection.data(content)
    except smtplib.SMTPDataError:
        # Schon das Kommando DATA ist abgelehnt, der Inhalt ging nicht hinaus
        raise _refused("data") from None
    except Exception:  # noqa: BLE001
        # Wie weit die Übertragung kam, verrät smtplib nicht
        raise MailUnclear from None
    if 400 <= code <= 599:
        raise _refused("data")
    if code != 250:
        raise MailUnclear


def _close(connection: smtplib.SMTP) -> None:
    """Höflich beenden; was dabei schiefgeht, ändert am Ausgang nichts."""
    with contextlib.suppress(Exception):
        if connection.sock is not None:
            connection.sock.settimeout(1)
            connection.quit()
    connection.close()
