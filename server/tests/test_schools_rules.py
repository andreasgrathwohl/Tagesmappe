from dataclasses import replace
from datetime import UTC, date, datetime
from uuid import uuid4

import pytest

from frontstage_service.schools.models import (
    BillingContent,
    School,
    SchoolContent,
    SchoolLicense,
    berlin_today,
    default_license_end,
    license_state,
)

NOW = datetime(2027, 1, 1, 12, 0, tzinfo=UTC)


def school(**changes) -> School:
    """Musterschule mit Lizenz 2026-08-01 bis 2027-07-31."""
    base = School(
        id=uuid4(),
        content=SchoolContent(name="Musterschule"),
        billing_party_id=None,
        license=SchoolLicense(seats=10, starts_on=date(2026, 8, 1), ends_on=date(2027, 7, 31)),
        agreement_on=None,
        blocked_at=None,
        archived_at=None,
    )
    return replace(base, **changes)


@pytest.mark.parametrize(
    ("today", "state"),
    [
        (date(2026, 7, 31), "upcoming"),
        (date(2026, 8, 1), "active"),
        (date(2027, 7, 31), "active"),
        (date(2027, 8, 1), "grace"),
        (date(2027, 8, 30), "grace"),
        (date(2027, 8, 31), "ended"),
    ],
)
def test_license_state_by_day(today, state):
    assert license_state(school(), today) == state


def test_block_wins_over_everything():
    assert license_state(school(blocked_at=NOW), date(2027, 1, 1)) == "blocked"
    assert license_state(school(license=None), date(2027, 1, 1)) == "none"


def test_default_end_is_next_31_july():
    assert default_license_end(date(2027, 1, 1)) == date(2027, 7, 31)
    assert default_license_end(date(2027, 7, 31)) == date(2027, 7, 31)
    assert default_license_end(date(2027, 8, 1)) == date(2028, 7, 31)


def test_day_changes_at_midnight_in_berlin():
    assert berlin_today(datetime(2027, 7, 31, 21, 59, tzinfo=UTC)) == date(2027, 7, 31)
    assert berlin_today(datetime(2027, 7, 31, 22, 0, tzinfo=UTC)) == date(2027, 8, 1)


def test_address_lines_skip_what_is_empty():
    full = BillingContent("Schulträger", "Musterweg 1", "12345", "Musterstadt", "Amt für Schulen")
    assert full.address_lines == ["Amt für Schulen", "Musterweg 1", "12345 Musterstadt"]
    assert BillingContent("Schulträger", city="Musterstadt").address_lines == ["Musterstadt"]
    assert BillingContent("Schulträger").address_lines == []
