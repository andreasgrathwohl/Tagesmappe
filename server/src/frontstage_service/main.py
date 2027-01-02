"""App-Fabrik."""

import asyncio
import contextlib
import logging
import mimetypes
import secrets
import sqlite3
import threading
from collections.abc import AsyncIterator, Callable
from contextlib import asynccontextmanager
from datetime import UTC, datetime, timedelta

from fastapi import FastAPI
from fastapi.exceptions import RequestValidationError
from fastapi.responses import HTMLResponse, JSONResponse, PlainTextResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from starlette.exceptions import HTTPException
from starlette.middleware.sessions import SessionMiddleware

from .admin.auth import SESSION_LIFETIME
from .admin.body_limit import AdminBodyLimitMiddleware
from .admin.errors import admin_http_exception, admin_validation_error
from .admin.routes_account import router as admin_account_router
from .admin.routes_accounts import router as admin_accounts_router
from .admin.routes_auth import router as admin_auth_router
from .admin.routes_billing_settings import router as admin_billing_settings_router
from .admin.routes_deliveries import router as admin_deliveries_router
from .admin.routes_feedback import router as admin_feedback_router
from .admin.routes_invite import router as admin_invite_router
from .admin.routes_invoices import router as admin_invoices_router
from .admin.routes_orders import damaged_order_page
from .admin.routes_orders import router as admin_orders_router
from .admin.routes_overview import router as admin_overview_router
from .admin.routes_school_requests import router as admin_school_requests_router
from .admin.routes_schools import router as admin_schools_router
from .admin.routes_settings import router as admin_settings_router
from .admin.routes_usage import router as admin_usage_router
from .admin.templating import STATIC_DIR
from .admins.repository import AdminRepository
from .api import router as feedback_router
from .attachments import AttachmentStore
from .backup import BackupError, last_backup, write_backup
from .backup_runner import BackupRunner
from .crypto import ContentCipher
from .db import connect, open_connection, truncate_wal
from .deps import SchoolRepositoryDep, SchoolRequestRepositoryDep
from .invoices.repository import DamagedOrder, InvoiceRepository
from .landing_page import fill_school_price, render_landing_index, school_price, valid_testflight_url
from .legal import active_sections, legal_page, select_sections
from .ratelimit import SlidingWindowLimiter
from .repository import FeedbackRepository
from .retention import purge_expired, run_all
from .school_requests.repository import SchoolRequestRepository
from .school_requests.routes import (
    BUSY_MESSAGE,
    MAX_STORING,
    TRAP_MESSAGE,
    ThrottledLog,
    requests_open,
)
from .school_requests.routes import router as school_request_router
from .schools.models import berlin_today
from .schools.repository import SchoolRepository
from .sealing import prepare_storage
from .security_headers import SecurityHeadersMiddleware
from .settings import Settings
from .usage_api import router as usage_router
from .usage_repository import UsageRepository

logger = logging.getLogger(__name__)

PURGE_INTERVAL_SECONDS = 24 * 60 * 60
# Die Datenschutz-Seite verspricht Adressen höchstens einen Tag im Arbeitsspeicher. Das längste Fenster ist
# selbst ein Tag, der tägliche Lauf allein käme also bis zu einen Tag zu spät.
SWEEP_INTERVAL_SECONDS = 60
# So lange wartet das Beenden höchstens, auf Aufräumen und Sicherung zugleich (Docker bricht nach zehn
# Sekunden hart ab)
SHUTDOWN_SECONDS = 5

# Python 3.12 kennt .woff2 ohne /etc/mime.types nicht (schlankes Container-Image) und liefert die Schriften
# der Startseite sonst als application/octet-stream aus (Befund Teilplan 13, Task 5).
mimetypes.add_type("font/woff2", ".woff2")
# Dasselbe gilt für die Bilder der Startseite und die Word-Vorlagen unter /schule/. Mit nosniff zeigt der
# Browser ein Bild mit falschem Typ gar nicht an.
mimetypes.add_type("image/webp", ".webp")
mimetypes.add_type("application/vnd.openxmlformats-officedocument.wordprocessingml.document", ".docx")


def utc_now() -> datetime:
    return datetime.now(UTC)


async def run_in_daemon(job: Callable[[], None], name: str) -> None:
    """Wie ``asyncio.to_thread``, aber ein hängender ``job`` hält das Ende des Prozesses nicht auf.

    Ein Abbruch beendet nur das Warten; der Thread läuft weiter. ``job`` meldet seine Fehler selbst.
    """
    loop = asyncio.get_running_loop()
    done = asyncio.Event()

    def work() -> None:
        try:
            job()
        finally:
            # Nach dem Beenden kann die Ereignisschleife schon zu sein
            with contextlib.suppress(RuntimeError):
                loop.call_soon_threadsafe(done.set)

    threading.Thread(target=work, name=name, daemon=True).start()
    await done.wait()


def create_app(settings: Settings, *, clock: Callable[[], datetime] = utc_now) -> FastAPI:
    # Eigene Verbindung nur für Migration und Aufräumen; Anfragen öffnen je ihre eigene (deps.get_repository).
    connection = connect(settings.data_dir)
    cipher = ContentCipher(settings.data_key) if settings.data_key is not None else None
    attachment_store = AttachmentStore(settings.data_dir / "attachments", cipher)
    try:
        # Schlüssel prüfen und Klartextbestand umstellen, bevor die erste Anfrage kommt
        prepare_storage(connection, attachment_store, cipher)
    except BaseException:
        connection.close()
        raise

    # Gehalten, solange ein Aufräumlauf die geteilte Verbindung benutzt
    purge_lock = threading.Lock()
    closing = threading.Event()

    def sweep_limiters() -> None:
        state = app.state
        for limiter in (
            state.limiter,
            state.login_limiter,
            state.login_code_limiter,
            state.invite_limiter,
            state.usage_limiter,
            state.school_request_limiter,
            state.school_request_attempt_limiter,
        ):
            limiter.sweep()

    def run_purge() -> None:
        """Blockierend: läuft im Thread, nie in der Ereignisschleife. Beim Beenden ohne Wirkung."""
        with purge_lock:
            if not closing.is_set():
                purge()

    def purge_feedback() -> None:
        count = purge_expired(
            app.state.repository,
            app.state.attachment_store,
            now=clock(),
            retention_days=settings.retention_days,
        )
        if count:
            logger.info("%d abgelaufene Rückmeldungen gelöscht", count)

    def purge_requests() -> None:
        if cipher is None:  # ohne Schlüssel gibt es keine Anfragen
            return
        requests = SchoolRequestRepository(connection, clock, cipher)
        if expired := requests.delete_expired(berlin_today(clock())):
            logger.info("%d abgelaufene Schulanfragen gelöscht", expired)

    def purge_links() -> None:
        if cipher is not None:  # ohne Schlüssel gibt es keine Konten
            AdminRepository(connection, clock, cipher, settings.session_secret).delete_expired_links()

    def purge() -> None:
        # Ein Fehlschlag (etwa gesperrte Datenbank, weil das Aufräumkommando gleichzeitig läuft) hält weder
        # die übrigen Schritte noch den Start oder die tägliche Schleife auf.
        run_all(
            [
                ("Rückmeldungen", purge_feedback),
                ("Nutzungsdaten", lambda: UsageRepository(connection, clock).purge(clock())),
                ("Schulanfragen", purge_requests),
                ("Einladungen", purge_links),
                ("WAL", lambda: truncate_wal(connection)),  # Gelöschtes auch aus dem WAL entfernen
                ("Adressen der Absender", sweep_limiters),
            ]
        )

    def run_backup() -> None:
        """Blockierend (``BackupRunner``); ohne ``BACKUP_DIR`` oder ``DATA_KEY`` passiert nichts."""
        if settings.backup_dir is None or cipher is None:
            return
        now = clock()
        # Nach einem Neustart zählt die vorige Sicherung, auch wenn diese hier scheitert
        if backups.last_success is None and (earlier := last_backup(settings.backup_dir, now)):
            backups.succeeded(earlier)
        # Eigene Verbindung: Die des Aufräumens geht beim Beenden zu, auch wenn hier noch kopiert wird
        source = open_connection(settings.data_dir)
        try:
            path = write_backup(source, cipher, settings.backup_dir, now)
        finally:
            source.close()
        backups.succeeded(now)
        logger.info("Sicherung geschrieben: %s", path.name)

    def run_backup_safely() -> None:
        # Kein Traceback und keine fremde Meldung: Darin könnten Pfade oder Inhalte stehen
        try:
            run_backup()
        except BackupError as error:
            logger.error("Sicherung fehlgeschlagen: %s", error)
        except OSError as error:
            logger.error(
                "Sicherung fehlgeschlagen, BACKUP_DIR und freien Speicher prüfen: %s", error.strerror
            )
        except Exception as error:  # noqa: BLE001
            logger.error("Sicherung fehlgeschlagen (%s)", type(error).__name__)

    backups = BackupRunner(run_backup_safely)

    async def purge_daily() -> None:
        while True:
            await asyncio.sleep(PURGE_INTERVAL_SECONDS)
            await run_in_daemon(run_purge, "purge")
            backups.run()  # nach dem Aufräumen: Gelöschtes kommt nicht mehr mit

    async def sweep_often() -> None:
        while True:
            await asyncio.sleep(SWEEP_INTERVAL_SECONDS)
            sweep_limiters()

    def close_connection() -> None:
        """Blockierend. Schlösse sie unter einem laufenden Aufräumen, könnte der Prozess abstürzen.

        Dauert es zu lange, bleibt sie offen; SQLite verwirft Angefangenes beim nächsten Öffnen.
        """
        if not purge_lock.acquire(timeout=SHUTDOWN_SECONDS):
            logger.warning("Aufräumen läuft noch und wird abgebrochen.")
            return
        try:
            connection.close()
        finally:
            purge_lock.release()

    @asynccontextmanager
    async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
        tasks: list[asyncio.Task[None]] = []
        try:
            # Einmal beim Start, bevor Anfragen kommen
            await run_in_daemon(run_purge, "purge")
            if settings.backup_dir is not None and cipher is None:
                logger.warning("BACKUP_DIR ist gesetzt, aber DATA_KEY fehlt: Es wird nicht gesichert.")
            backups.run()  # im eigenen Thread: Ein hängendes Laufwerk hält den Start nicht auf
            tasks = [asyncio.create_task(purge_daily()), asyncio.create_task(sweep_often())]
            yield
        finally:
            closing.set()
            for task in tasks:
                task.cancel()
                with contextlib.suppress(asyncio.CancelledError):
                    await task
            # Zugleich, damit beide zusammen in die Frist passen
            await asyncio.gather(
                asyncio.to_thread(backups.close, SHUTDOWN_SECONDS),
                asyncio.to_thread(close_connection),
            )

    # Kein öffentlicher Schnittstellenkatalog: Docs und OpenAPI aus.
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None, lifespan=lifespan)
    app.add_exception_handler(HTTPException, admin_http_exception)
    app.add_exception_handler(RequestValidationError, admin_validation_error)
    app.add_exception_handler(DamagedOrder, damaged_order_page)
    app.state.settings = settings
    app.state.clock = clock
    # Nur Aufräumlauf (und Tests); Routen nutzen RepositoryDep mit eigener Verbindung je Anfrage
    app.state.connection = connection
    app.state.cipher = cipher
    app.state.repository = FeedbackRepository(connection, clock, cipher)
    app.state.run_purge = run_purge
    app.state.backup_runner = backups
    app.state.attachment_store = attachment_store
    # 10 je Minute, 30 je Stunde (AK-61); nur im Speicher, je App
    app.state.limiter = SlidingWindowLimiter([(10, timedelta(minutes=1)), (30, timedelta(hours=1))], clock)
    # Über alle Absender zusammen (Schlüssel "*"); darum ohne Aufräumen in der Schleife.
    app.state.global_limiter = SlidingWindowLimiter([(200, timedelta(hours=1))], clock)
    # Nutzungsdaten: eigene Begrenzer, damit sie nie eine Rückmeldung verdrängen (ADR-0029)
    app.state.usage_limiter = SlidingWindowLimiter(
        [(20, timedelta(minutes=1)), (60, timedelta(hours=1))], clock
    )
    app.state.usage_global_limiter = SlidingWindowLimiter([(2000, timedelta(hours=1))], clock)
    # Schulanfragen: jeder Sendeversuch, großzügig und nur je Absender
    app.state.school_request_attempt_limiter = SlidingWindowLimiter([(20, timedelta(minutes=1))], clock)
    # Dazu, enger, was gespeichert wird (school_requests/routes.py)
    app.state.school_request_limiter = SlidingWindowLimiter(
        [(3, timedelta(hours=1)), (10, timedelta(days=1))], clock
    )
    app.state.school_request_global_limiter = SlidingWindowLimiter([(50, timedelta(hours=1))], clock)
    # Prüfen, zählen und speichern gehört zusammen, sonst zählt ein Doppelklick zweimal
    app.state.school_request_lock = threading.Lock()
    app.state.school_request_slots = threading.BoundedSemaphore(MAX_STORING)
    app.state.school_request_trap = ThrottledLog(TRAP_MESSAGE, clock)
    app.state.school_request_busy = ThrottledLog(BUSY_MESSAGE, clock)
    # Höchstens zwei Anfragen kodieren gleichzeitig Bilder (Speicher, siehe images.py).
    app.state.image_slots = asyncio.Semaphore(2)
    # Sitzungen der Verwaltung gelten nur zu dieser Kennung; Abmelden und Neustart erneuern sie (auth.py).
    app.state.session_generation = secrets.token_hex(16)
    # Anmeldung: 5 Fehlversuche je Adresse sperren 10 Minuten (AK-62)
    app.state.login_limiter = SlidingWindowLimiter([(5, timedelta(minutes=10))], clock)
    # Seiten zu einer Einladung: jeder Aufruf, großzügig und nur je Absender
    app.state.invite_limiter = SlidingWindowLimiter([(60, timedelta(minutes=10))], clock)
    # Codes des zweiten Faktors in einer laufenden Sitzung (je Konto) und mit dem gemeinsamen Passwort ("*",
    # über alle Absender): 5 Fehlversuche sperren 10 Minuten.
    app.state.second_factor_limiter = SlidingWindowLimiter([(5, timedelta(minutes=10))], clock)
    # Codes beim Anmelden mit Konto. Hierher kommt nur, wer das Passwort kennt. Je Konto und Absender, damit
    # er die Person nicht von ihrem eigenen Anschluss aussperrt; 10 je Stunde, damit einer allein die
    # Obergrenze nicht füllt. Die Obergrenze je Konto hält das Raten von vielen Absendern klein.
    app.state.login_code_limiter = SlidingWindowLimiter(
        [(5, timedelta(minutes=10)), (10, timedelta(hours=1))], clock
    )
    app.state.login_code_total_limiter = SlidingWindowLimiter([(30, timedelta(hours=1))], clock)
    # Höchstens zwei Passwortprüfungen gleichzeitig (Speicher, siehe admin/routes_auth.py).
    app.state.login_slots = threading.BoundedSemaphore(2)
    # So viele warten kurz darauf; der Threadpool hat 40 Fäden, die übrigen Seiten sollen weiterlaufen
    app.state.login_waiting = threading.BoundedSemaphore(8)
    # Zuerst angemeldet, also innen: Die Ablehnung trägt trotzdem die Sicherheitsheader.
    app.add_middleware(AdminBodyLimitMiddleware)
    app.add_middleware(SecurityHeadersMiddleware, noindex=settings.noindex, hsts=settings.cookie_secure)
    # Sitzung der Verwaltung (Entscheidung 8); HttpOnly setzt Starlette immer
    app.add_middleware(
        SessionMiddleware,
        secret_key=settings.session_secret,
        session_cookie="frontstage_admin",
        max_age=int(SESSION_LIFETIME.total_seconds()),
        # Lax statt Strict: Strict ließ das Cookie bei Links aus Mails weg und meldete den Betreiber ab.
        # Zustandsändernde Anfragen schützt weiterhin das CSRF-Token.
        same_site="lax",
        https_only=settings.cookie_secure,
    )
    app.include_router(feedback_router)
    app.include_router(usage_router)
    app.include_router(school_request_router)
    app.include_router(admin_auth_router)
    app.include_router(admin_overview_router)
    app.include_router(admin_schools_router)
    app.include_router(admin_school_requests_router)
    app.include_router(admin_orders_router)
    app.include_router(admin_invoices_router)
    app.include_router(admin_deliveries_router)
    app.include_router(admin_feedback_router)
    app.include_router(admin_usage_router)
    app.include_router(admin_settings_router)
    app.include_router(admin_accounts_router)
    app.include_router(admin_account_router)
    app.include_router(admin_invite_router)
    app.include_router(admin_billing_settings_router)
    app.mount("/admin/static", StaticFiles(directory=STATIC_DIR), name="admin-static")

    @app.get("/healthz")
    def healthz() -> JSONResponse:
        # Lesbarkeit der Datenbank prüfen, nicht nur dass der Prozess lebt (eigene Verbindung)
        try:
            probe = open_connection(settings.data_dir)
            try:
                probe.execute("SELECT COUNT(*) FROM feedback").fetchone()
            finally:
                probe.close()
        except sqlite3.Error:
            return JSONResponse({"status": "unavailable"}, status_code=503)
        return JSONResponse({"status": "ok"})

    if settings.noindex:

        @app.get("/robots.txt", include_in_schema=False)
        def robots() -> PlainTextResponse:
            return PlainTextResponse("User-agent: *\nDisallow: /\n")

    # 308 statt der 307 des Frontends, über eigene Routen. Die Seite mit Schrägstrich wird ebenfalls explizit
    # ausgeliefert: sonst leitet der Router `/impressum/` zurück (redirect_slashes).
    for page in ("impressum", "datenschutz", "schule"):

        def redirect(page: str = page) -> RedirectResponse:
            return RedirectResponse(f"/{page}/", status_code=308)

        # index.html: Die Datei selbst trägt Platzhalter und alle Fassungen zugleich
        for path in (f"/{page}", f"/{page}/index.html"):
            app.add_api_route(path, redirect, methods=["GET", "HEAD"], include_in_schema=False)

    # Anbieterangaben und geltende Abschnitte einsetzen (legal.py); die Dateien selbst tragen nur Platzhalter.
    def serve_imprint() -> HTMLResponse:
        return HTMLResponse(legal_page(settings, "impressum"))

    def sections_now(
        requests: SchoolRequestRepository | None, schools: SchoolRepository | None
    ) -> frozenset[str]:
        return active_sections(
            settings,
            requests_open=requests_open(requests),
            has_request_data=requests is not None and requests.has_data(),
            has_order_data=schools is not None and schools.has_data(),
        )

    # Diese Seiten ändern sich mit dem Bestand: Kein Zwischenspeicher zeigt ungefragt eine ältere Fassung
    no_cache = {"Cache-Control": "no-cache"}

    def serve_privacy(requests: SchoolRequestRepositoryDep, schools: SchoolRepositoryDep) -> HTMLResponse:
        sections = sections_now(requests, schools)
        return HTMLResponse(legal_page(settings, "datenschutz", sections), headers=no_cache)

    def serve_school(requests: SchoolRequestRepositoryDep, schools: SchoolRepositoryDep) -> HTMLResponse:
        source = (settings.landing_dir / "schule" / "index.html").read_text(encoding="utf-8")
        return HTMLResponse(select_sections(source, sections_now(requests, schools)), headers=no_cache)

    for path, serve in (
        ("/impressum/", serve_imprint),
        ("/datenschutz/", serve_privacy),
        ("/schule/", serve_school),
    ):
        app.add_api_route(path, serve, methods=["GET", "HEAD"], include_in_schema=False)

    if settings.testflight_url.strip() and not valid_testflight_url(settings.testflight_url):
        # Kein Abbruch: Die Seite bleibt bei „Bald im App Store“, bis der Link stimmt.
        logger.warning(
            "TESTFLIGHT_URL hat nicht die Form https://testflight.apple.com/join/… und wird ignoriert"
        )

    def index_state() -> tuple[frozenset[str], str]:
        """Geltende Abschnitte und Preis für Schulen.

        Nicht über ``Depends``: Ohne Datenbank fehlt der Startseite nur, was von Schulanfragen spricht, und
        ohne lesbare Staffel nur der Preis.
        """
        if cipher is None:
            return frozenset(), ""
        try:
            probe = open_connection(settings.data_dir)
            try:
                if not SchoolRequestRepository(probe, clock, cipher).is_open():
                    return frozenset(), ""
                try:
                    price = school_price(*InvoiceRepository(probe, clock, cipher).get_pricing())
                except sqlite3.Error:
                    price = ""
            finally:
                probe.close()
        except sqlite3.Error:
            return frozenset(), ""
        return frozenset({"requests"}), price

    def serve_index() -> HTMLResponse:
        # Fassung mit oder ohne TestFlight-Link wählen (landing_page.py); die Datei selbst trägt beide.
        source = (settings.landing_dir / "index.html").read_text(encoding="utf-8")
        # Zuerst TestFlight: select_sections entfernte dessen Kommentarpaare, beide Fassungen blieben stehen
        page = render_landing_index(source, settings.testflight_url)
        sections, price = index_state()
        page = fill_school_price(select_sections(page, sections), price)
        return HTMLResponse(page, headers=no_cache)

    app.add_api_route("/", serve_index, methods=["GET", "HEAD"], include_in_schema=False)

    # Entscheidung 13: Startseite als Frontend mit niedriger Priorität – /api, /admin und /healthz gehen vor.
    # Darüber kommen auch die Seiten der Anleitung (landing/anleitung/, gebaut mit tools/build_guide.py).
    app.frontend("/", directory=settings.landing_dir)

    return app
