"""Obergrenze für den Rumpf der Formulare (Verwaltung, Schulanfrage), bevor ihn irgendetwas liest.

Eine Abhängigkeit käme zu spät: FastAPI liest bei Routen mit ``Form()`` das Formular schon vor allen
Abhängigkeiten, also auch vor CSRF-Prüfung und Anmeldung. Daher eine reine ASGI-Middleware.
"""

from starlette.datastructures import Headers
from starlette.responses import PlainTextResponse
from starlette.types import ASGIApp, Receive, Scope, Send

# Größtes Formular ist die Notiz: 5000 Zeichen, URL-kodiert höchstens rund 60 KB.
MAX_ADMIN_BODY_BYTES = 128 * 1024
SCHOOL_REQUEST_PATH = "/schule/anfrage/"
MAX_SCHOOL_REQUEST_BODY_BYTES = 32 * 1024


def _limit(path: str) -> int | None:
    if path == "/admin" or path.startswith("/admin/"):
        return MAX_ADMIN_BODY_BYTES
    return MAX_SCHOOL_REQUEST_BODY_BYTES if path == SCHOOL_REQUEST_PATH else None


def _refusal(headers: Headers, limit: int) -> tuple[int, str] | None:
    # Ohne Längenangabe (chunked) wäre die Grenze umgehbar; Browser und htmx senden sie immer.
    length = headers.get("content-length", "")
    if "transfer-encoding" in headers or not length.isdecimal() or int(length) > limit:
        return 413, "Die Anfrage ist zu groß."
    # Die Formulare sind URL-kodiert; Dateien nehmen sie nie an.
    if headers.get("content-type", "").strip().lower().startswith("multipart/"):
        return 415, "Dateien werden hier nicht angenommen."
    return None


class AdminBodyLimitMiddleware:
    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] == "http" and scope["method"] not in ("GET", "HEAD", "OPTIONS"):
            limit = _limit(scope["path"])
            if limit is not None:
                refusal = _refusal(Headers(scope=scope), limit)
                if refusal is not None:
                    status_code, detail = refusal
                    await PlainTextResponse(detail, status_code=status_code)(scope, receive, send)
                    return
        await self.app(scope, receive, send)
