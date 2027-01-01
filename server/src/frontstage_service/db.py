"""SQLite-Verbindung und Schema-Migrationen (Version in PRAGMA user_version)."""

import sqlite3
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


def truncate_wal(connection: sqlite3.Connection) -> bool:
    """Überträgt das WAL in die Datenbank und leert es; ``False``, wenn gerade jemand liest oder schreibt.

    ``secure_delete`` überschreibt Gelöschtes nur in der Datenbankdatei. Im WAL bliebe es sonst liegen, bis
    SQLite nach rund 1000 Seiten von selbst überträgt.
    """
    return connection.execute("PRAGMA wal_checkpoint(TRUNCATE)").fetchone()[0] == 0
