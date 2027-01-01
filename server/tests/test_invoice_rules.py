"""Reine Regeln der Rechnungen: Preise, Summen, Zustände und Prüfziffer."""

from dataclasses import replace
from datetime import date, timedelta
from decimal import Decimal

import pytest

from frontstage_service.invoices.models import (
    LineItem,
    OrderContent,
    PaymentState,
    TaxMode,
    amount_rows,
    cent,
    payment_state,
    retention_until,
    route_id_is_valid,
    totals,
)
from frontstage_service.invoices.pricing import DEFAULT_MINIMUM, DEFAULT_TIERS, suggest_lines

D = Decimal


def suggest(seats: int, **billed):
    return suggest_lines(DEFAULT_TIERS, DEFAULT_MINIMUM, seats, **billed)


def amount(lines) -> Decimal:
    return sum((line.net for line in lines), D(0))


def order(lines, discount="0") -> OrderContent:
    return OrderContent(
        lines=tuple(lines),
        discount_percent=D(discount),
        seats=30,
        starts_on=date(2027, 1, 1),
        ends_on=date(2027, 7, 31),
        note="",
    )


def surcharge(lines) -> Decimal:
    return order(lines).surcharge


@pytest.mark.parametrize(
    "seats,net",
    [
        (1, "99.00"),
        (5, "99.00"),
        (10, "99.00"),
        (11, "106.90"),
        (30, "257.00"),
        (31, "262.90"),
        (60, "434.00"),
        (61, "438.90"),
        (100, "630.00"),
    ],
)
def test_price_of_a_first_order(seats, net):
    lines = suggest(seats)
    assert amount(lines) == D(net)


def test_second_order_costs_the_difference():
    first = surcharge(suggest(5))
    assert first == D("49.50")
    for billed, paid, more, net, new_surcharge in (
        (5, first, 5, "0.00", "-49.50"),
        (5, first, 20, "118.50", "-49.50"),
        (30, D(0), 10, "59.00", "0"),
        (2, D("79.20"), 3, "0.00", "-29.70"),  # auch zusammen noch unter dem Mindestbetrag
    ):
        lines = suggest(more, billed_seats=billed, billed_surcharge=paid)
        assert amount(lines) == D(net)
        assert surcharge(lines) == D(new_surcharge)


def test_lines_name_their_tier():
    lines = suggest(31)
    assert surcharge(lines) == 0
    assert [(line.name, line.quantity, line.unit_price, line.unit) for line in lines] == [
        ("Jahreslizenz Frontstage Schule, Codes 1 bis 10", 10, D("9.90"), "C62"),
        ("Jahreslizenz Frontstage Schule, Codes 11 bis 30", 20, D("7.90"), "C62"),
        ("Jahreslizenz Frontstage Schule, Code 31", 1, D("5.90"), "C62"),
    ]
    first = suggest(5)
    assert first[-1] == LineItem("Zuschlag bis zum Mindestbetrag", D(1), D("49.50"), is_surcharge=True)
    again = suggest(20, billed_seats=5, billed_surcharge=D("49.50"))
    assert again[0].name == "Jahreslizenz Frontstage Schule, Codes 6 bis 10"
    assert again[-1] == LineItem("Anrechnung Mindestbetrag", D(-1), D("49.50"), is_surcharge=True)


@pytest.mark.parametrize(
    "mode,discount,discounted,net,rate,tax,gross",
    [
        (TaxMode.small_business, "0", "0.00", "257.00", "0", "0.00", "257.00"),
        (TaxMode.standard, "0", "0.00", "257.00", "19", "48.83", "305.83"),
        (TaxMode.small_business, "10", "25.70", "231.30", "0", "0.00", "231.30"),
    ],
)
def test_totals_small_business_and_standard(mode, discount, discounted, net, rate, tax, gross):
    result = totals(order(suggest(30), discount), mode)
    assert (result.lines, result.discount, result.net) == (D("257.00"), D(discounted), D(net))
    assert (result.tax_rate, result.tax, result.gross) == (D(rate), D(tax), D(gross))


@pytest.mark.parametrize(
    "discount,paid", [("0", "49.50"), ("10", "44.55"), ("100", "0.00"), ("33.33", "33.00"), ("0.01", "49.50")]
)
def test_paid_surcharge_is_after_discount(discount, paid):
    lines = suggest(5)
    assert order(lines, discount).paid_surcharge == D(paid)
    # Steht nur der Zuschlag auf dem Beleg, sind beide Rundungen dieselbe
    alone = order(lines[-1:], discount)
    assert alone.paid_surcharge == totals(alone, TaxMode.small_business).net


def test_amount_rows_follow_the_document():
    content = order(suggest(30), "10")
    assert amount_rows(content, TaxMode.standard, "Rechnungsbetrag") == [
        ("Summe der Positionen", D("257.00")),
        ("Rabatt 10 %", D("-25.70")),
        ("Nettobetrag", D("231.30")),
        ("Umsatzsteuer 19 %", D("43.95")),
        ("Rechnungsbetrag", D("275.25")),
    ]
    assert amount_rows(order(suggest(30)), TaxMode.small_business) == [("Gesamtbetrag", D("257.00"))]


def test_money_is_rounded_half_up():
    assert str(cent(D("0.005"))) == "0.01"
    assert str(cent(D("-0.005"))) == "-0.01"
    assert str(cent(D("-0.001"))) == "0.00"
    assert str(LineItem("Beratung", D("1.5"), D("0.35"), "HUR").net) == "0.53"


def test_negated_totals_add_up_to_zero_without_minus_zero():
    content = order(suggest(31), "10")
    negated = replace(content, lines=tuple(replace(line, quantity=-line.quantity) for line in content.lines))
    for mode in TaxMode:
        plus, minus = totals(content, mode), totals(negated, mode)
        for name in ("lines", "discount", "net", "tax", "gross"):
            assert getattr(plus, name) + getattr(minus, name) == 0
            assert str(getattr(minus, name)) != "-0.00"


def test_payment_state():
    due = date(2027, 1, 15)
    after = due + timedelta(days=1)
    gross = D("99.00")
    assert payment_state(gross, D(0), due, due, False) == PaymentState.open
    assert payment_state(gross, D("1.00"), due, due, False) == PaymentState.partly
    assert payment_state(gross, D(0), due, after, False) == PaymentState.overdue
    assert payment_state(gross, D("1.00"), due, after, False) == PaymentState.overdue
    assert payment_state(gross, gross, due, after, False) == PaymentState.paid
    assert payment_state(gross, D("100.00"), due, after, False) == PaymentState.paid
    assert payment_state(gross, gross, due, after, True) == PaymentState.cancelled


def test_retention_ends_eight_years_after_year_end():
    assert retention_until(date(2027, 1, 2)) == date(2035, 12, 31)
    assert retention_until(date(2027, 12, 31)) == date(2035, 12, 31)


def test_route_id_check_digit():
    # Gegenprobe: 040110001234503 % 97 == 1, mit -04 bleibt Rest 2
    assert route_id_is_valid("04011000-12345-03")
    assert not route_id_is_valid("04011000-12345-04")
    for broken in ("", "040110001234503", "04011000-1-2345-03", "04011000-ü-03", "04011000--03x!"):
        assert not route_id_is_valid(broken)
