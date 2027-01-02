"""SQLite-Verbindung und Schema-Migrationen (Version in PRAGMA user_version)."""

import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

# Nummerierte Migrationen; Index + 1 = Zielversion. Nie ändern, nur anhängen.
_MIGRATIONS: list[str] = [
    """
    CREATE TABLE feedback (
        id TEXT PRIMARY KEY,
        client_draft_id TEXT NOT NULL UNIQUE,
        reference TEXT NOT NULL UNIQUE,
        received_at TEXT NOT NULL,
        kind TEXT NOT NULL,
        text TEXT NOT NULL,
        topic TEXT,
        app_version TEXT NOT NULL,
        device_info TEXT,
        status TEXT NOT NULL DEFAULT 'new',
        note TEXT NOT NULL DEFAULT '',
        attachment_count INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
    );
    CREATE INDEX idx_feedback_received_at ON feedback (received_at);
    CREATE INDEX idx_feedback_status ON feedback (status);
    CREATE INDEX idx_feedback_kind ON feedback (kind);
    """,
    # Nutzungsdaten (ADR-0029): nur Summen, ohne Verbindung zwischen den Tabellen. WITHOUT ROWID legt die
    # Zeilen nach ihrem Schlüssel ab, sonst verriete die Zeilennummer die Reihenfolge des Eingangs.
    """
    CREATE TABLE usage_totals (
        week TEXT NOT NULL,
        platform TEXT NOT NULL,
        metric TEXT NOT NULL,
        band TEXT NOT NULL,
        devices INTEGER NOT NULL,
        PRIMARY KEY (week, platform, metric, band)
    ) WITHOUT ROWID;
    CREATE TABLE usage_versions (
        week TEXT NOT NULL,
        platform TEXT NOT NULL,
        version TEXT NOT NULL,
        devices INTEGER NOT NULL,
        PRIMARY KEY (week, platform, version)
    ) WITHOUT ROWID;
    CREATE TABLE usage_batches (
        digest TEXT PRIMARY KEY,
        received_on TEXT NOT NULL
    ) WITHOUT ROWID;
    """,
    # Verschlüsselung (ADR-0031): ``sealed`` sagt, ob text, topic, note und device_info verschlüsselt sind.
    # Eine Zeile in ``scrubbed`` heißt: keine Klartextreste mehr in der Datenbank (sealing.py).
    """
    ALTER TABLE feedback ADD COLUMN sealed INTEGER NOT NULL DEFAULT 0;
    CREATE TABLE scrubbed (done INTEGER PRIMARY KEY);
    """,
    # Schulmodus (ADR-0033/0034): ``content`` und ``secret`` sind immer verschlüsselt.
    """
    CREATE TABLE billing_parties (
        id TEXT PRIMARY KEY, content TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
    );
    CREATE TABLE schools (
        id TEXT PRIMARY KEY, content TEXT NOT NULL,
        billing_party_id TEXT REFERENCES billing_parties (id),
        seats INTEGER, starts_on TEXT, ends_on TEXT,
        agreement_on TEXT, blocked_at TEXT, archived_at TEXT,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
        CHECK ((seats IS NULL) = (starts_on IS NULL) AND (seats IS NULL) = (ends_on IS NULL)),
        CHECK (seats IS NULL OR seats BETWEEN 1 AND 1000),
        CHECK (ends_on IS NULL OR ends_on >= starts_on)
    );
    CREATE INDEX idx_schools_billing_party ON schools (billing_party_id);
    CREATE TABLE second_factor (
        id INTEGER PRIMARY KEY CHECK (id = 1), secret TEXT NOT NULL, last_step INTEGER NOT NULL,
        confirmed_at TEXT NOT NULL
    );
    CREATE TABLE recovery_codes (digest TEXT PRIMARY KEY, used_at TEXT) WITHOUT ROWID;
    """,
    # Rechnungen (ADR-0034): ``seller``, ``pricing``, ``content``, ``pdf``, ``xml`` und ``quote_pdf`` sind
    # immer verschlüsselt, Beträge ganze Cent. Die Trigger verhindern Ändern und Löschen auch am Dienst
    # vorbei; die ``_no_replace``-Trigger sind nötig, weil INSERT OR REPLACE beim Verdrängen keinen
    # DELETE-Trigger auslöst.
    """
    CREATE TABLE billing_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1), seller TEXT, pricing TEXT, due_days INTEGER NOT NULL DEFAULT 30
    );
    CREATE TABLE tax_modes (
        valid_from TEXT PRIMARY KEY, mode TEXT NOT NULL CHECK (mode IN ('small_business','standard'))
    );
    CREATE TABLE external_revenue (year INTEGER PRIMARY KEY, cents INTEGER NOT NULL CHECK (cents >= 0));
    CREATE TABLE number_sequences (
        series TEXT NOT NULL, year INTEGER NOT NULL, last INTEGER NOT NULL, PRIMARY KEY (series, year)
    ) WITHOUT ROWID;
    -- ``granted``: Der Auftrag steht mit seinen Codes in der Lizenz. Lesbar, denn jede Seite zählt danach;
    -- der Eintrag selbst steht verschlüsselt in ``content``.
    CREATE TABLE orders (
        id TEXT PRIMARY KEY, school_id TEXT NOT NULL REFERENCES schools (id),
        status TEXT NOT NULL, content TEXT NOT NULL,
        quote_number TEXT UNIQUE, quoted_on TEXT, quote_valid_until TEXT, quote_tax_mode TEXT, quote_pdf BLOB,
        confirmed_on TEXT, granted INTEGER NOT NULL DEFAULT 0 CHECK (granted IN (0, 1)),
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE invoices (
        id TEXT PRIMARY KEY, number TEXT NOT NULL UNIQUE, kind TEXT NOT NULL,
        order_id TEXT NOT NULL REFERENCES orders (id),
        school_id TEXT NOT NULL REFERENCES schools (id),
        cancels_id TEXT UNIQUE REFERENCES invoices (id),
        issued_on TEXT NOT NULL, due_on TEXT, tax_mode TEXT NOT NULL,
        net_cents INTEGER NOT NULL, tax_cents INTEGER NOT NULL, gross_cents INTEGER NOT NULL,
        content TEXT NOT NULL, pdf BLOB NOT NULL, xml BLOB NOT NULL,
        pdf_sha256 TEXT NOT NULL, xml_sha256 TEXT NOT NULL,
        retention_until TEXT NOT NULL, created_at TEXT NOT NULL,
        CHECK ((kind = 'cancellation') = (cancels_id IS NOT NULL))
    );
    CREATE TABLE payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT, invoice_id TEXT NOT NULL REFERENCES invoices (id),
        entry_id TEXT NOT NULL, cents INTEGER NOT NULL CHECK (cents <> 0), received_on TEXT NOT NULL,
        created_at TEXT NOT NULL, UNIQUE (invoice_id, entry_id)
    );
    -- Kein Beleg, nur der Stand des Versands. ``id`` ist die einmalige Kennung des Formulars: Sie wird vor
    -- dem Senden eingetragen, darum sendet jedes Formular höchstens einmal.
    CREATE TABLE deliveries (
        id TEXT PRIMARY KEY, invoice_id TEXT NOT NULL REFERENCES invoices (id),
        kind TEXT NOT NULL CHECK (kind IN ('invoice','reminder')), by_mail INTEGER NOT NULL,
        state TEXT NOT NULL CHECK (state IN ('sending','sent','failed','unclear')),
        -- Verschlüsselter Abdruck von Empfänger, Betreff und Text; leer, wenn von Hand vermerkt
        fingerprint TEXT, created_at TEXT NOT NULL
    );
    CREATE INDEX idx_deliveries_invoice ON deliveries (invoice_id);
    CREATE TABLE audit_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT, at TEXT NOT NULL, action TEXT NOT NULL, subject TEXT NOT NULL
    );
    CREATE INDEX idx_orders_school ON orders (school_id);
    CREATE INDEX idx_invoices_order ON invoices (order_id);
    CREATE INDEX idx_invoices_school ON invoices (school_id);

    CREATE TRIGGER invoices_no_update BEFORE UPDATE ON invoices
    BEGIN SELECT RAISE(ABORT, 'Rechnungen sind unveränderbar.'); END;
    CREATE TRIGGER invoices_no_delete BEFORE DELETE ON invoices WHEN OLD.retention_until >= date('now')
    BEGIN SELECT RAISE(ABORT, 'Die Aufbewahrungsfrist läuft noch.'); END;
    CREATE TRIGGER invoices_no_replace BEFORE INSERT ON invoices
    WHEN EXISTS (
        SELECT 1 FROM invoices
        WHERE rowid = NEW.rowid OR id = NEW.id OR number = NEW.number OR cancels_id = NEW.cancels_id
    )
    BEGIN SELECT RAISE(ABORT, 'Rechnungen sind unveränderbar.'); END;

    CREATE TRIGGER payments_no_update BEFORE UPDATE ON payments
    BEGIN SELECT RAISE(ABORT, 'Zahlungen sind unveränderbar.'); END;
    CREATE TRIGGER payments_no_delete BEFORE DELETE ON payments
    WHEN EXISTS (SELECT 1 FROM invoices WHERE id = OLD.invoice_id AND retention_until >= date('now'))
    BEGIN SELECT RAISE(ABORT, 'Die Aufbewahrungsfrist läuft noch.'); END;
    CREATE TRIGGER payments_no_replace BEFORE INSERT ON payments
    WHEN EXISTS (
        SELECT 1 FROM payments
        WHERE id = NEW.id OR (invoice_id = NEW.invoice_id AND entry_id = NEW.entry_id)
    )
    BEGIN SELECT RAISE(ABORT, 'Zahlungen sind unveränderbar.'); END;

    CREATE TRIGGER audit_log_no_update BEFORE UPDATE ON audit_log
    BEGIN SELECT RAISE(ABORT, 'Das Protokoll ist unveränderbar.'); END;
    CREATE TRIGGER audit_log_no_delete BEFORE DELETE ON audit_log
    BEGIN SELECT RAISE(ABORT, 'Das Protokoll ist unveränderbar.'); END;
    CREATE TRIGGER audit_log_no_replace BEFORE INSERT ON audit_log
    WHEN EXISTS (SELECT 1 FROM audit_log WHERE id = NEW.id)
    BEGIN SELECT RAISE(ABORT, 'Das Protokoll ist unveränderbar.'); END;

    CREATE TRIGGER tax_modes_no_update BEFORE UPDATE ON tax_modes
    WHEN NEW.rowid <> OLD.rowid
        OR EXISTS (SELECT 1 FROM invoices WHERE issued_on >= MIN(OLD.valid_from, NEW.valid_from))
    BEGIN SELECT RAISE(ABORT, 'Ab diesem Tag gibt es schon eine Rechnung.'); END;
    CREATE TRIGGER tax_modes_no_delete BEFORE DELETE ON tax_modes
    WHEN EXISTS (SELECT 1 FROM invoices WHERE issued_on >= OLD.valid_from)
    BEGIN SELECT RAISE(ABORT, 'Ab diesem Tag gibt es schon eine Rechnung.'); END;
    CREATE TRIGGER tax_modes_no_backdating BEFORE INSERT ON tax_modes
    WHEN EXISTS (SELECT 1 FROM invoices WHERE issued_on >= NEW.valid_from)
    BEGIN SELECT RAISE(ABORT, 'Ab diesem Tag gibt es schon eine Rechnung.'); END;
    CREATE TRIGGER tax_modes_no_replace BEFORE INSERT ON tax_modes
    WHEN EXISTS (
        SELECT 1 FROM tax_modes
        WHERE rowid = NEW.rowid AND EXISTS (SELECT 1 FROM invoices WHERE issued_on >= valid_from)
    )
    BEGIN SELECT RAISE(ABORT, 'Ab diesem Tag gibt es schon eine Rechnung.'); END;
    """,
    # Schulanfragen: ``content`` ist immer verschlüsselt; die Tage braucht das Löschen nach Frist.
    # ``request_contact_on``: letzter Kontakt vor dem Annehmen, für die Löschfrist ohne Bestellung.
    """
    CREATE TABLE school_request_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1), is_open INTEGER NOT NULL DEFAULT 0 CHECK (is_open IN (0, 1))
    );
    CREATE TABLE school_requests (
        id TEXT PRIMARY KEY, content TEXT NOT NULL, created_at TEXT NOT NULL, last_contact_on TEXT NOT NULL
    );
    ALTER TABLE schools ADD COLUMN request_contact_on TEXT;
    """,
    # Konten (ADR-0036): ``content`` (Name und E-Mail) und ``secret`` sind immer verschlüsselt.
    # ``session_key`` steht im Cookie jeder Sitzung; ein neuer Wert beendet sie. Ein Link ohne ``admin_id``
    # ist eine Einladung.
    # ``actor``: Kennung des Kontos, das gehandelt hat; leer bei Einträgen aus der Zeit vor den Konten.
    """
    CREATE TABLE admins (
        id TEXT PRIMARY KEY, content TEXT NOT NULL, role TEXT NOT NULL CHECK (role IN ('owner','staff')),
        password_hash TEXT NOT NULL, secret TEXT NOT NULL, last_step INTEGER NOT NULL,
        session_key TEXT NOT NULL, blocked_at TEXT, created_at TEXT NOT NULL, last_login_at TEXT,
        failed_codes INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE admin_recovery_codes (
        admin_id TEXT NOT NULL REFERENCES admins (id) ON DELETE CASCADE,
        digest TEXT NOT NULL, used_at TEXT, PRIMARY KEY (admin_id, digest)
    ) WITHOUT ROWID;
    CREATE TABLE admin_links (
        id TEXT PRIMARY KEY, kind TEXT NOT NULL CHECK (kind IN ('invite','reset')),
        admin_id TEXT REFERENCES admins (id) ON DELETE CASCADE,
        content TEXT, role TEXT CHECK (role IN ('owner','staff')),
        token_digest TEXT NOT NULL UNIQUE, expires_at TEXT NOT NULL,
        created_by TEXT, created_at TEXT NOT NULL,
        CHECK ((kind = 'reset') = (admin_id IS NOT NULL)),
        CHECK ((kind = 'invite') = (content IS NOT NULL) AND (kind = 'invite') = (role IS NOT NULL))
    );
    ALTER TABLE audit_log ADD COLUMN actor TEXT;
    """,
]


def _migrate(connection: sqlite3.Connection) -> None:
    version = connection.execute("PRAGMA user_version").fetchone()[0]
    for target, script in enumerate(_MIGRATIONS, start=1):
        if target <= version:
            continue
        # Skript samt Versionsnummer in einer Transaktion (Autocommit-Verbindung, daher explizit)
        connection.executescript(f"BEGIN;\n{script}\nPRAGMA user_version = {target};\nCOMMIT;")


# Name laut docs/ARCHITECTURE.md (Area dienst)
DATABASE_NAME = "frontstage.sqlite3"


def open_connection(data_dir: Path) -> sqlite3.Connection:
    """Öffnet eine Verbindung zur bereits migrierten Datenbank (je Anfrage eine, siehe ``deps``).

    ``check_same_thread=False``, weil FastAPI eine sync-Abhängigkeit und den Endpunkt in verschiedenen
    Threads des Threadpools ausführen kann; die Verbindung gehört trotzdem nur einer Anfrage.
    ``isolation_level=None`` (Autocommit): Transaktionen steuert das Repository selbst.
    ``timeout``: so lange wartet ein Schreiber, bis eine fremde Transaktion ihre Sperre freigibt.
    """
    connection = sqlite3.connect(
        data_dir / DATABASE_NAME, check_same_thread=False, isolation_level=None, timeout=10
    )
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")
    # Gelöschtes und Überschriebenes mit Nullen füllen, statt es in freien Seiten stehen zu lassen
    connection.execute("PRAGMA secure_delete = ON")
    return connection


def connect(data_dir: Path) -> sqlite3.Connection:
    """Legt die Datenbank unter ``data_dir`` an, schaltet WAL ein und migriert (einmal beim Start)."""
    data_dir.mkdir(parents=True, exist_ok=True)
    connection = open_connection(data_dir)
    # WAL bleibt in der Datei gespeichert; gilt damit auch für alle späteren Verbindungen
    connection.execute("PRAGMA journal_mode = WAL")
    _migrate(connection)
    return connection


@contextmanager
def write_transaction(connection: sqlite3.Connection) -> Iterator[None]:
    """COMMIT am Ende, ROLLBACK bei Ausnahme; nicht verschachtelbar.

    ``BEGIN IMMEDIATE`` sperrt das Schreiben sofort: Zwischen Prüfen und Ändern kommt niemand dazwischen.
    """
    connection.execute("BEGIN IMMEDIATE")
    try:
        yield
        connection.execute("COMMIT")
    except BaseException:
        # Nach manchen Fehlern (etwa volle Platte) hat SQLite schon selbst zurückgerollt
        if connection.in_transaction:
            connection.execute("ROLLBACK")
        raise


def truncate_wal(connection: sqlite3.Connection) -> bool:
    """Überträgt das WAL in die Datenbank und leert es; ``False``, wenn gerade jemand liest oder schreibt.

    ``secure_delete`` überschreibt Gelöschtes nur in der Datenbankdatei. Im WAL bliebe es sonst liegen, bis
    SQLite nach rund 1000 Seiten von selbst überträgt.
    """
    return connection.execute("PRAGMA wal_checkpoint(TRUNCATE)").fetchone()[0] == 0
