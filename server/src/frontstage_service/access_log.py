"""Zugriffslog von Uvicorn ohne Tokens aus Einladungslinks.

Das Image startet Uvicorn ohne Zugriffslog. Schaltet es jemand ein, soll darin trotzdem kein Link stehen, mit
dem sich ein Konto anlegen oder übernehmen lässt.
"""

import logging
import re

_TOKEN = re.compile(r"(?<=/admin/invite/)(?!code(?:[?/]|$))[^?\s]+")


class HideInviteTokens(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        if isinstance(record.args, tuple):
            record.args = tuple(_TOKEN.sub("…", arg) if isinstance(arg, str) else arg for arg in record.args)
        return True


def hide_invite_tokens() -> None:
    logging.getLogger("uvicorn.access").addFilter(HideInviteTokens())
