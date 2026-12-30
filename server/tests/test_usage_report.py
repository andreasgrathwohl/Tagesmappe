"""Auswertung der Nutzungsdaten: Ausblenden kleiner Gruppen, Anteile, Verlauf (FR-18.4)."""

from datetime import date
from pathlib import Path
from uuid import uuid4

import pytest

from frontstage_service.db import connect
from frontstage_service.models import UsageIn
from frontstage_service.usage_report import FEW_MISSING, build_history, build_report, suppress
from frontstage_service.usage_repository import UsageRepository

TODAY = date(2026, 11, 16)


@pytest.fixture
def repository(tmp_path: Path, clock):
    connection = connect(tmp_path / "data")
    yield UsageRepository(connection, clock)
    connection.close()


def add(repository, devices: int, platform="ipad", week="2026-W46", version="0.2.0", **counts: str) -> None:
    named = {name.replace("_", "."): band for name, band in counts.items()} or {"section.today": "1-2"}
    for _ in range(devices):
        repository.add(
            UsageIn.model_validate(
                {
                    "schema": 1,
                    "batch": str(uuid4()),
                    "week": week,
                    "platform": platform,
                    "appVersion": version,
                    "counts": named,
                }
            )
        )


def report(repository, segment="ipad-mac", week="2026-W46"):
    return build_report(repository, week=week, segment=segment, today=TODAY)


def rows_of(result) -> dict:
    return {row.metric.name: row for _, rows in result.groups for row in rows}


@pytest.mark.parametrize(
    ("parts", "hidden"),
    [
        ({"ipad": 9, "mac": 3}, {"ipad", "mac"}),
        ({"ipad": 9, "mac": 3, "x": 6}, {"mac", "x"}),
        ({"a": 3, "b": 2, "c": 20}, {"a", "b"}),
        ({"ipad": 9, "mac": 0}, set()),
        ({"ipad": 9, "mac": 5}, set()),
        ({"a": 1}, {"a"}),
        ({}, set()),
    ],
)
def test_suppress(parts, hidden):
    assert suppress(parts) == hidden


def test_shares_and_change(repository):
    add(repository, 10, week="2026-W45", section_today="10+")
    add(repository, 10, week="2026-W45", board_open="1-2")
    add(repository, 5, section_today="10+", quickAccess_open="1-2")
    add(repository, 10, section_today="1-2")
    add(repository, 5, board_open="1-2")
    result = report(repository)
    assert result.devices == 20
    rows = rows_of(result)
    assert (rows["section.today"].count, rows["section.today"].share, rows["section.today"].change) == (
        15,
        75,
        25,
    )
    assert (rows["quickAccess.open"].count, rows["quickAccess.open"].share) == (5, 25)
    assert rows["quickAccess.open"].change is None  # Vorwoche nicht sichtbar


def test_few_missing_devices_are_not_counted_out(repository):
    # 19 von 20 verriete, dass genau eines fehlt; 20 von 20 verriete es für alle.
    add(repository, 19, section_today="1-2", section_workTime="1-2")
    add(repository, 1, section_workTime="1-2")
    rows = rows_of(report(repository))
    for name in ("section.today", "section.workTime"):
        assert rows[name].few_missing
        assert (rows[name].count, rows[name].share, rows[name].change) == (None, None, None)


def test_missing_devices_of_the_other_platform_are_not_derivable(repository):
    add(repository, 10, platform="ipad", section_today="1-2")
    add(repository, 10, platform="ipad", board_open="1-2")
    add(repository, 8, platform="mac", section_today="1-2")
    add(repository, 2, platform="mac", board_open="1-2")
    assert rows_of(report(repository))["section.today"].count == 18
    assert rows_of(report(repository, "mac"))["section.today"].few_missing
    # Mit der Zahl vom iPad ergäbe 18 minus 10 die acht Macs.
    ipad = rows_of(report(repository, "ipad"))["section.today"]
    assert (ipad.count, ipad.few_missing) == (None, False)


def test_few_or_no_devices_are_both_none(repository):
    add(repository, 6, section_today="1-2")
    add(repository, 4, section_today="1-2", board_open="1-2")
    rows = rows_of(report(repository))
    assert rows["board.open"].count is None  # vier Geräte
    assert rows["seating.generate"].count is None  # keines: nicht als „0 %“ verraten


def test_selection_below_five_devices_is_empty(repository):
    add(repository, 4)
    result = report(repository)
    assert result.devices is None
    assert all(row.count is None for row in rows_of(result).values())
    assert result.versions == []


def test_single_platform_is_hidden_when_the_other_could_be_derived(repository):
    add(repository, 9, platform="ipad")
    add(repository, 3, platform="mac")
    assert report(repository).devices == 12
    assert report(repository, "ipad").devices is None
    assert report(repository, "mac").devices is None


def test_metric_of_one_platform_is_hidden_when_derivable(repository):
    add(repository, 10, platform="ipad", section_today="1-2")
    add(repository, 3, platform="mac", section_today="1-2")
    add(repository, 7, platform="mac", section_workTime="1-2")
    add(repository, 5, platform="ipad", section_workTime="1-2")
    assert report(repository, "ipad").devices == 15
    assert rows_of(report(repository))["section.today"].count == 13
    assert rows_of(report(repository, "ipad"))["section.today"].count is None


def test_iphone_is_separate(repository):
    add(repository, 6, platform="iphone", section_workTime="3-9")
    add(repository, 8, platform="ipad")
    assert report(repository).devices == 8
    phone = report(repository, "iphone")
    assert phone.devices == 6
    assert "section.today" not in rows_of(phone)
    assert rows_of(phone)["section.workTime"].few_missing


def test_versions_newest_first_and_suppressed(repository):
    add(repository, 7, version="0.2.0")
    add(repository, 6, version="0.10.0")
    add(repository, 2, version="0.1.9")
    result = report(repository)
    assert result.versions == [("0.10.0", None), ("0.2.0", 7), ("0.1.9", None)]
    assert report(repository, "ipad").versions == []


def test_preliminary(repository):
    assert report(repository, week="2026-W45").is_preliminary
    assert not report(repository, week="2026-W44").is_preliminary


def test_history(repository):
    add(repository, 5, week="2026-W45")
    add(repository, 4, week="2026-W46")
    history = build_history(repository, last_week="2026-W46", segment="ipad-mac")
    assert len(history.weeks) == 12
    assert (history.weeks[0], history.weeks[-1]) == ("2026-W35", "2026-W46")
    assert history.devices[-2:] == [5, None]
    values = {metric.name: shares for _, rows in history.groups for metric, shares in rows}
    assert values["section.today"][-3:] == [None, FEW_MISSING, None]
