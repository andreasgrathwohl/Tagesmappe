"""Summen der Nutzungsdaten (ADR-0029). Hier liegt nie eine einzelne Sendung, nur Zähler und Prüfsummen."""

import hashlib
import sqlite3
from collections.abc import Callable
from datetime import datetime, timedelta

from .models import UsageIn
from .repository import BERLIN
from .usage_metrics import METRICS, iso_week

TOTALS_RETENTION = timedelta(days=365)
# Länger, als eine Woche angenommen wird: So bleibt jede Wiederholung erkennbar.
BATCH_RETENTION = timedelta(days=21)


class UsageRepository:
    """Gehört genau einer Verbindung, wie ``FeedbackRepository``."""

    def __init__(self, connection: sqlite3.Connection, clock: Callable[[], datetime]) -> None:
        self._db = connection
        self._clock = clock

    def _today(self) -> str:
        return self._clock().astimezone(BERLIN).date().isoformat()

    def add(self, usage: UsageIn) -> bool:
        """Addiert eine Sendung in einer Transaktion; ``False``, wenn sie schon gezählt ist."""
        digest = hashlib.sha256(usage.batch.bytes).hexdigest()
        # IMMEDIATE sperrt sofort: Zwei gleichzeitige Wiederholungen laufen nacheinander.
        self._db.execute("BEGIN IMMEDIATE")
        try:
            is_new = (
                self._db.execute(
                    "INSERT INTO usage_batches (digest, received_on) VALUES (?, ?) ON CONFLICT DO NOTHING",
                    (digest, self._today()),
                ).rowcount
                == 1
            )
            if is_new:
                self._db.execute(
                    "INSERT INTO usage_versions (week, platform, version, devices) VALUES (?, ?, ?, 1) "
                    "ON CONFLICT DO UPDATE SET devices = devices + 1",
                    (usage.week, usage.platform, usage.appVersion),
                )
                # Unbekannte Namen (App neuer als Dienst) zählen nicht und werden nirgends vermerkt.
                self._db.executemany(
                    "INSERT INTO usage_totals (week, platform, metric, band, devices) VALUES (?, ?, ?, ?, 1) "
                    "ON CONFLICT DO UPDATE SET devices = devices + 1",
                    [
                        (usage.week, usage.platform, name, band)
                        for name, band in usage.counts.items()
                        if name in METRICS
                    ],
                )
        except BaseException:
            self._db.execute("ROLLBACK")
            raise
        self._db.execute("COMMIT")
        return is_new

    def purge(self, now: datetime) -> None:
        """Löscht Prüfsummen nach 21 Tagen und Summen, deren Woche länger als zwölf Monate zurückliegt."""
        today = now.astimezone(BERLIN).date()
        self._db.execute(
            "DELETE FROM usage_batches WHERE received_on < ?", ((today - BATCH_RETENTION).isoformat(),)
        )
        oldest = iso_week(today - TOTALS_RETENTION)
        self._db.execute("DELETE FROM usage_totals WHERE week < ?", (oldest,))
        self._db.execute("DELETE FROM usage_versions WHERE week < ?", (oldest,))

    def weeks(self) -> list[str]:
        rows = self._db.execute("SELECT DISTINCT week FROM usage_versions ORDER BY week DESC")
        return [row["week"] for row in rows]

    def devices(self, week: str) -> dict[str, int]:
        """Sendungen je Plattform; je Gerät und Woche gibt es eine."""
        rows = self._db.execute(
            "SELECT platform, SUM(devices) AS n FROM usage_versions WHERE week = ? GROUP BY platform", (week,)
        )
        return {row["platform"]: row["n"] for row in rows}

    def metric_counts(self, week: str) -> dict[tuple[str, str], int]:
        """Geräte je (Plattform, Zähler), über alle Stufen."""
        rows = self._db.execute(
            "SELECT platform, metric, SUM(devices) AS n FROM usage_totals WHERE week = ? "
            "GROUP BY platform, metric",
            (week,),
        )
        return {(row["platform"], row["metric"]): row["n"] for row in rows}

    def versions(self, week: str) -> dict[tuple[str, str], int]:
        rows = self._db.execute(
            "SELECT platform, version, devices FROM usage_versions WHERE week = ?", (week,)
        )
        return {(row["platform"], row["version"]): row["devices"] for row in rows}
