"""Prüfung einer E-Mail-Adresse, an die oder von der wirklich verschickt wird."""

import re

_ATOM = r"[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+"
_ADDRESS = re.compile(rf"{_ATOM}(\.{_ATOM})*@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+")

MAIL_ADDRESS_HINT = (
    "Bitte genau eine Adresse ohne Umlaute eintragen. Eine Domain mit Umlaut beginnt mit xn--."
)


def is_mail_address(value: str) -> bool:
    """Genau eine Adresse ohne Namen, nur ASCII: Umlaute verstünde nicht jeder Mailserver."""
    return len(value) <= 254 and _ADDRESS.fullmatch(value) is not None
