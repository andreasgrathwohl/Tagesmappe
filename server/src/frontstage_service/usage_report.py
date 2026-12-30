"""Auswertung der Nutzungsdaten für die Verwaltung (FR-18.4, ADR-0029).

Reine Rechnung ohne HTML. Alles, was Seite und Ausfuhr zeigen, kommt von hier und ist schon verborgen, wo zu
wenige Geräte dahinterstehen: ``None`` heißt immer „zu wenige Geräte“, nie „null“.
"""

from dataclasses import dataclass, field
from datetime import date

from .usage_metrics import GROUPS, METRICS, Metric, iso_week, shifted
from .usage_repository import UsageRepository

MIN_DEVICES = 5
HISTORY_WEEKS = 12
# So lange nach ihrem Ende nimmt der Dienst eine Woche noch an (usage_api.MAX_WEEKS_BACK)
PRELIMINARY_WEEKS = 2

# iPhone nie zusammen mit iPad und Mac: Dort gibt es nur die Arbeitszeit, eine gemeinsame Quote wäre falsch.
SEGMENTS: dict[str, tuple[str, ...]] = {
    "ipad-mac": ("ipad", "mac"),
    "ipad": ("ipad",),
    "mac": ("mac",),
    "iphone": ("iphone",),
}
SEGMENT_LABELS = {"ipad-mac": "iPad und Mac", "ipad": "iPad", "mac": "Mac", "iphone": "iPhone"}
DEFAULT_SEGMENT = "ipad-mac"
_DESK = SEGMENTS["ipad-mac"]


def suppress(parts: dict[str, int]) -> set[str]:
    """Welche Teile einer Summe verborgen bleiben, damit sich keiner aus Summe minus Rest errechnen lässt.

    Verborgen sind alle Teile mit 1 bis 4 Geräten. Ergeben sie zusammen weiterhin weniger als fünf, kommt der
    nächstkleinere dazu, bis es reicht oder nichts mehr übrig ist.
    """
    hidden = {name for name, count in parts.items() if 0 < count < MIN_DEVICES}
    remaining = sorted((name for name in parts if parts[name] >= MIN_DEVICES), key=lambda n: (parts[n], n))
    while 0 < sum(parts[name] for name in hidden) < MIN_DEVICES and remaining:
        hidden.add(remaining.pop(0))
    return hidden


def _visible(counts: dict[str, int], segment: str) -> int | None:
    """Geräte der Auswahl aus Zahlen je Plattform; ``None`` unter der Schwelle oder wenn errechenbar."""
    platforms = SEGMENTS[segment]
    total = sum(counts.get(platform, 0) for platform in platforms)
    if total < MIN_DEVICES:
        return None
    if len(platforms) == 1 and platforms[0] in _DESK:
        hidden = suppress({platform: counts.get(platform, 0) for platform in _DESK})
        if platforms[0] in hidden:
            return None
    return total


@dataclass(frozen=True)
class Row:
    metric: Metric
    count: int | None
    share: int | None  # Prozent der Geräte der Auswahl
    change: int | None  # Prozentpunkte zur Vorwoche


@dataclass(frozen=True)
class UsageReport:
    week: str
    segment: str
    devices: int | None
    is_preliminary: bool
    groups: list[tuple[str, list[Row]]] = field(default_factory=list)
    versions: list[tuple[str, int | None]] = field(default_factory=list)


@dataclass(frozen=True)
class History:
    weeks: list[str]
    devices: list[int | None]
    groups: list[tuple[str, list[tuple[Metric, list[int | None]]]]]


def _metrics(segment: str) -> list[Metric]:
    platforms = set(SEGMENTS[segment])
    return [metric for metric in METRICS.values() if metric.platforms & platforms]


def _shares(
    repository: UsageRepository, week: str, segment: str
) -> tuple[int | None, dict[str, tuple[int, int] | None]]:
    """Geräte der Auswahl und je Zähler (Anzahl, Prozent) oder ``None``."""
    devices = _visible(repository.devices(week), segment)
    if devices is None:
        return None, {}
    counts = repository.metric_counts(week)
    shares: dict[str, tuple[int, int] | None] = {}
    for metric in _metrics(segment):
        per_platform = {p: counts.get((p, metric.name), 0) for p in ("ipad", "mac", "iphone")}
        count = _visible(per_platform, segment)
        shares[metric.name] = None if count is None else (count, round(100 * count / devices))
    return devices, shares


def _version_key(version: str) -> tuple[int, ...]:
    return tuple(int(part) for part in version.split("."))


def _versions(
    repository: UsageRepository, week: str, segment: str, devices: int | None
) -> list[tuple[str, int | None]]:
    """Versionen, neueste zuerst. Nur für „iPad und Mac“ und „iPhone“, sonst wäre Verborgenes errechenbar."""
    if devices is None or segment not in (DEFAULT_SEGMENT, "iphone"):
        return []
    parts: dict[str, int] = {}
    for (platform, version), count in repository.versions(week).items():
        if platform in SEGMENTS[segment]:
            parts[version] = parts.get(version, 0) + count
    hidden = suppress(parts)
    ordered = sorted(parts, key=_version_key, reverse=True)
    return [(version, None if version in hidden else parts[version]) for version in ordered]


def build_report(repository: UsageRepository, *, week: str, segment: str, today: date) -> UsageReport:
    devices, shares = _shares(repository, week, segment)
    _, previous = _shares(repository, shifted(week, -1), segment)

    def row(metric: Metric) -> Row:
        now, before = shares.get(metric.name), previous.get(metric.name)
        if now is None:
            return Row(metric, None, None, None)
        return Row(metric, now[0], now[1], None if before is None else now[1] - before[1])

    groups = [
        (label, [row(metric) for metric in _metrics(segment) if metric.group == key])
        for key, label in GROUPS.items()
    ]
    return UsageReport(
        week=week,
        segment=segment,
        devices=devices,
        is_preliminary=week >= shifted(iso_week(today), -PRELIMINARY_WEEKS),
        groups=[(label, rows) for label, rows in groups if rows],
        versions=_versions(repository, week, segment, devices),
    )


def build_history(repository: UsageRepository, *, last_week: str, segment: str) -> History:
    """Anteile der zwölf Wochen bis ``last_week``, älteste zuerst; Wochen ohne Sendung bleiben leer."""
    weeks = [shifted(last_week, offset) for offset in range(1 - HISTORY_WEEKS, 1)]
    results = [_shares(repository, week, segment) for week in weeks]
    groups = []
    for key, label in GROUPS.items():
        rows = [
            (metric, [None if (s := shares.get(metric.name)) is None else s[1] for _, shares in results])
            for metric in _metrics(segment)
            if metric.group == key
        ]
        if rows:
            groups.append((label, rows))
    return History(weeks=weeks, devices=[devices for devices, _ in results], groups=groups)
