"""Vertrag der Nutzungsdaten mit der App: Zählernamen, Stufen, Kalenderwochen (ADR-0029).

Die Namen stehen wortgleich in ``UsageMetric.swift`` (Kern-Paket). Ein neuer Name braucht dort eine neue
Fassung der Zustimmung; hier wird er nur ergänzt.
"""

import re
from dataclasses import dataclass
from datetime import date, timedelta

BANDS = ("1-2", "3-9", "10+")
PLATFORMS = ("ipad", "mac", "iphone")

_DESK = frozenset({"ipad", "mac"})
_ALL = frozenset(PLATFORMS)
_PHONE = frozenset({"iphone"})


@dataclass(frozen=True)
class Metric:
    name: str
    label: str
    group: str
    platforms: frozenset[str]


# Gruppen in der Reihenfolge der Seite; Zeilen in der Reihenfolge der Oberfläche der App
GROUPS = {
    "sections": "Bereiche",
    "setup": "Einrichtung",
    "features": "Funktionen",
    "workTimeStart": "Arbeitszeit gestartet über",
    "errors": "Fehlermeldungen",
}

METRICS: dict[str, Metric] = {
    metric.name: metric
    for metric in (
        Metric("section.today", "Heute", "sections", _DESK),
        Metric("section.preparation", "Vorbereiten", "sections", _DESK),
        Metric("section.coursePlan", "Jahresplan", "sections", _DESK),
        Metric("section.workTime", "Arbeitszeit", "sections", _ALL),
        Metric("section.seatingPlans", "Sitzpläne", "sections", _DESK),
        Metric("section.workTimeReport", "Auswertung", "sections", _PHONE),
        Metric("setup.timetable", "Stundenplan eingetragen", "setup", _DESK),
        Metric("setup.material", "Material verknüpft", "setup", _DESK),
        Metric("material.open", "Material geöffnet", "setup", _DESK),
        Metric("quickAccess.open", "Schnellzugriff", "features", _DESK),
        Metric("board.open", "Tafel", "features", _DESK),
        Metric("secondScreen.connect", "Zweitbildschirm", "features", _DESK),
        Metric("seating.generate", "Sitzplan erzeugt", "features", _DESK),
        Metric("workTime.pause", "Arbeitszeit pausiert", "features", _ALL),
        Metric("gradingStack.add", "Korrekturstapel", "features", _PHONE),
        Metric("workTime.start.app", "App", "workTimeStart", _ALL),
        Metric("workTime.start.command", "Menü, Menüleiste, Schnellzugriff", "workTimeStart", _DESK),
        Metric("workTime.start.system", "Widget, Siri, Kurzbefehle", "workTimeStart", _ALL),
        Metric("error.materialUnavailable", "Material nicht verfügbar", "errors", _DESK),
        Metric("error.syncFailed", "Abgleich fehlgeschlagen", "errors", _ALL),
        Metric("error.signInRequired", "Anmeldung abgelaufen", "errors", _ALL),
    )
}

_WEEK = re.compile(r"([0-9]{4})-W([0-9]{2})")


def iso_week(day: date) -> str:
    """ISO-Kalenderwoche; die Schreibweise sortiert als Text richtig, auch über den Jahreswechsel."""
    year, week, _ = day.isocalendar()
    return f"{year}-W{week:02d}"


def week_monday(week: str) -> date:
    """Montag der Woche; ``ValueError`` bei falscher Form oder einer Woche, die es nicht gibt (2027-W53)."""
    match = _WEEK.fullmatch(week)
    if match is None:
        raise ValueError("Keine Kalenderwoche.")
    return date.fromisocalendar(int(match[1]), int(match[2]), 1)


def shifted(week: str, weeks: int) -> str:
    return iso_week(week_monday(week) + timedelta(weeks=weeks))
