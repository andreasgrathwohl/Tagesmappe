"""Rechte der Verwaltung: Jede Route ist eingestuft, und was Inhaber dürfen, ist sonst gesperrt (FR-18.10)."""

import os
from dataclasses import replace
from uuid import UUID, uuid4

import pytest
from accounts import add_owner, add_person, log_in, token_of
from fastapi.routing import APIRoute
from starlette.routing import Mount

from frontstage_service.admin.auth import require_admin, require_owner
from frontstage_service.main import create_app
from frontstage_service.models import FeedbackIn
from frontstage_service.schools.models import BillingContent, SchoolContent
from frontstage_service.schools.repository import SchoolRepository
from frontstage_service.settings import Settings

OWNER, STAFF, PUBLIC = "Inhaber", "Mitarbeit", "ohne Anmeldung"
# Jede Route der Verwaltung mit ihrer Einstufung. Eine neue Route gehört bewusst hierher: Löschen,
# Einstellungen und Konten nur für Inhaber, alles andere auch für die Mitarbeit.
ROUTES = {
    "GET /admin/login": PUBLIC,
    "POST /admin/login": PUBLIC,
    "GET /admin/login/code": PUBLIC,
    "POST /admin/login/code": PUBLIC,
    "POST /admin/logout": PUBLIC,
    "GET /admin/": STAFF,
    "GET /admin/schools": STAFF,
    "GET /admin/schools/new": STAFF,
    "POST /admin/schools/new": STAFF,
    "GET /admin/schools/{school_id}": STAFF,
    "GET /admin/schools/{school_id}/edit": STAFF,
    "POST /admin/schools/{school_id}/edit": STAFF,
    "GET /admin/schools/{school_id}/license": STAFF,
    "POST /admin/schools/{school_id}/license": STAFF,
    "GET /admin/schools/{school_id}/agreement": STAFF,
    "POST /admin/schools/{school_id}/agreement": STAFF,
    "GET /admin/schools/{school_id}/block": STAFF,
    "POST /admin/schools/{school_id}/block": STAFF,
    "POST /admin/schools/{school_id}/unblock": STAFF,
    "POST /admin/schools/{school_id}/archive": STAFF,
    "POST /admin/schools/{school_id}/restore": STAFF,
    "POST /admin/schools/{school_id}/contact": STAFF,
    "GET /admin/schools/{school_id}/delete": OWNER,
    "POST /admin/schools/{school_id}/delete": OWNER,
    "GET /admin/schools/{school_id}/billing": STAFF,
    "POST /admin/schools/{school_id}/billing": STAFF,
    "GET /admin/billing": STAFF,
    "GET /admin/billing/{party_id}/edit": STAFF,
    "POST /admin/billing/{party_id}/edit": STAFF,
    "GET /admin/billing/{party_id}/delete": OWNER,
    "POST /admin/billing/{party_id}/delete": OWNER,
    "GET /admin/requests": STAFF,
    "GET /admin/requests/{request_id}": STAFF,
    "POST /admin/requests/{request_id}/contact": STAFF,
    "GET /admin/requests/{request_id}/accept": STAFF,
    "POST /admin/requests/{request_id}/accept": STAFF,
    "GET /admin/requests/{request_id}/reject": STAFF,
    "POST /admin/requests/{request_id}/reject": STAFF,
    "GET /admin/schools/{school_id}/orders/new": STAFF,
    "POST /admin/schools/{school_id}/orders/new": STAFF,
    "GET /admin/orders/{order_id}": STAFF,
    "GET /admin/orders/{order_id}/draft.pdf": STAFF,
    "GET /admin/orders/{order_id}/edit": STAFF,
    "POST /admin/orders/{order_id}/edit": STAFF,
    "GET /admin/orders/{order_id}/quote": STAFF,
    "POST /admin/orders/{order_id}/quote": STAFF,
    "GET /admin/orders/{order_id}/quote.pdf": STAFF,
    "GET /admin/orders/{order_id}/confirm": STAFF,
    "POST /admin/orders/{order_id}/confirm": STAFF,
    "GET /admin/orders/{order_id}/decline": STAFF,
    "POST /admin/orders/{order_id}/decline": STAFF,
    "GET /admin/orders/{order_id}/delete": OWNER,
    "POST /admin/orders/{order_id}/delete": OWNER,
    "GET /admin/invoices": STAFF,
    "GET /admin/invoices/export": STAFF,
    "GET /admin/orders/{order_id}/issue": STAFF,
    "POST /admin/orders/{order_id}/issue": STAFF,
    "GET /admin/invoices/{invoice_id}": STAFF,
    "GET /admin/invoices/{invoice_id}/invoice.pdf": STAFF,
    "GET /admin/invoices/{invoice_id}/invoice.xml": STAFF,
    "GET /admin/invoices/{invoice_id}/payment": STAFF,
    "POST /admin/invoices/{invoice_id}/payment": STAFF,
    "GET /admin/invoices/{invoice_id}/cancel": STAFF,
    "POST /admin/invoices/{invoice_id}/cancel": STAFF,
    "GET /admin/invoices/{invoice_id}/delete": OWNER,
    "POST /admin/invoices/{invoice_id}/delete": OWNER,
    "GET /admin/invoices/{invoice_id}/send": STAFF,
    "POST /admin/invoices/{invoice_id}/send": STAFF,
    "GET /admin/invoices/{invoice_id}/reminder": STAFF,
    "POST /admin/invoices/{invoice_id}/reminder": STAFF,
    "GET /admin/invoices/{invoice_id}/reminder.pdf": STAFF,
    "GET /admin/feedback": STAFF,
    "GET /admin/export.csv": STAFF,
    "GET /admin/export.json": STAFF,
    "GET /admin/feedback/{feedback_id}": STAFF,
    "POST /admin/feedback/{feedback_id}/edit": STAFF,
    "GET /admin/feedback/{feedback_id}/delete": OWNER,
    "POST /admin/feedback/{feedback_id}/delete": OWNER,
    "GET /admin/attachments/{feedback_id}/{position}": STAFF,
    "GET /admin/usage": STAFF,
    "GET /admin/usage/export.csv": STAFF,
    "GET /admin/settings": OWNER,
    "GET /admin/settings/requests/privacy": OWNER,
    "POST /admin/settings/requests/open": OWNER,
    "POST /admin/settings/requests/close": OWNER,
    "POST /admin/settings/second-factor/enable": OWNER,
    "POST /admin/settings/second-factor/recovery-codes": OWNER,
    "POST /admin/settings/second-factor/disable": OWNER,
    "GET /admin/settings/accounts/first": OWNER,
    "POST /admin/settings/accounts/first": OWNER,
    "GET /admin/settings/accounts/first/code": OWNER,
    "POST /admin/settings/accounts/first/code": OWNER,
    "GET /admin/settings/accounts": OWNER,
    "GET /admin/settings/accounts/invite": OWNER,
    "POST /admin/settings/accounts/invite": OWNER,
    "POST /admin/settings/accounts/invitations/{link_id}/withdraw": OWNER,
    "GET /admin/settings/accounts/{admin_id}": OWNER,
    "GET /admin/settings/accounts/{admin_id}/{change}": OWNER,
    "POST /admin/settings/accounts/{admin_id}/{change}": OWNER,
    "POST /admin/settings/accounts/{admin_id}/reset/withdraw": OWNER,
    "GET /admin/account": STAFF,
    "POST /admin/account/wrong-codes-seen": STAFF,
    "GET /admin/account/password": STAFF,
    "POST /admin/account/password": STAFF,
    "GET /admin/account/recovery-codes": STAFF,
    "POST /admin/account/recovery-codes": STAFF,
    "GET /admin/account/phone": STAFF,
    "POST /admin/account/phone": STAFF,
    "GET /admin/account/phone/code": STAFF,
    "POST /admin/account/phone/code": STAFF,
    "GET /admin/invite": PUBLIC,
    "POST /admin/invite": PUBLIC,
    "GET /admin/invite/code": PUBLIC,
    "POST /admin/invite/code": PUBLIC,
    "GET /admin/invite/{token}": PUBLIC,
    "GET /admin/settings/billing": OWNER,
    "GET /admin/settings/billing/seller": OWNER,
    "POST /admin/settings/billing/seller": OWNER,
    "GET /admin/settings/billing/tax-mode": OWNER,
    "POST /admin/settings/billing/tax-mode": OWNER,
    "GET /admin/settings/billing/pricing": OWNER,
    "POST /admin/settings/billing/pricing": OWNER,
    "GET /admin/settings/billing/due-days": OWNER,
    "POST /admin/settings/billing/due-days": OWNER,
    "GET /admin/settings/billing/revenue/{year}": OWNER,
    "POST /admin/settings/billing/revenue/{year}": OWNER,
}


def admin_routes(app) -> dict[str, APIRoute]:
    """Alle Routen unter ``/admin``, auch die aus eingebundenen Routern."""
    found = {}

    def collect(routes) -> None:
        for route in routes:
            if inner := getattr(route, "original_router", None):
                collect(inner.routes)
            elif isinstance(route, APIRoute):
                if route.path.startswith("/admin"):
                    found.update({f"{method} {route.path}": route for method in route.methods})
            elif isinstance(route, Mount) and route.path.startswith("/admin"):
                assert route.path == "/admin/static"  # Stil und Symbole, nichts Geheimes

    collect(app.routes)
    return found


def calls_of(dependant) -> set:
    return {dependant.call}.union(*(calls_of(inner) for inner in dependant.dependencies))


def level_of(route: APIRoute) -> str:
    calls = calls_of(route.dependant)
    return OWNER if require_owner in calls else STAFF if require_admin in calls else PUBLIC


@pytest.fixture(scope="module")
def routes(tmp_path_factory):
    folder = tmp_path_factory.mktemp("routes")
    app = create_app(Settings("a" * 32, "x", "s" * 32, data_dir=folder, landing_dir=folder))
    yield admin_routes(app)
    app.state.connection.close()


def test_every_route_is_classified(routes):
    assert len(routes) > 80  # sonst findet das Sammeln nichts mehr
    assert {name: level_of(route) for name, route in routes.items()} == ROUTES


def test_deleting_and_settings_are_for_owners():
    for name, level in ROUTES.items():
        if name.endswith("/delete") or "/admin/settings" in name:
            assert level == OWNER, name


# --- An der laufenden App ---


@pytest.fixture
def settings(settings):
    return replace(settings, data_key=os.urandom(32))


@pytest.fixture
def owner(client, clock):
    return add_owner(client.app, clock)


@pytest.fixture
def staff(client, clock, owner):
    return log_in(client.app, clock, add_person(client.app, clock, owner))


@pytest.fixture
def boss(client, clock, owner):
    return log_in(client.app, clock, owner)


@pytest.fixture
def school_id(client, clock) -> UUID:
    schools = SchoolRepository(client.app.state.connection, clock, client.app.state.cipher)
    schools.create_billing_party(
        BillingContent(name="Schulträger Musterstadt", street="Weg 1", postcode="12345", city="Musterstadt")
    )
    return schools.create_school(SchoolContent(name="Musterschule")).id


def test_staff_is_refused_on_every_owner_route(staff, school_id):
    """Auch bei direkt aufgerufener Adresse und mit gültigem Formularschlüssel."""
    token = token_of(staff.get("/admin/"))
    for name in (name for name, level in ROUTES.items() if level == OWNER):
        method, path = name.split(" ")
        path = path.replace("{school_id}", str(school_id)).replace("{year}", "2026")
        path = "/".join(str(uuid4()) if part.startswith("{") else part for part in path.split("/"))
        r = staff.request(method, path, data={"csrf_token": token} if method == "POST" else None)
        assert r.status_code == 403, name
        assert "Das darf nur ein Inhaber" in r.text, name
        r = staff.request(
            method,
            path,
            headers={"HX-Request": "true", "X-CSRF-Token": token},
            data={} if method == "POST" else None,
        )
        assert (r.status_code, r.headers["x-denied"]) == (403, "owner"), name
    assert staff.get(f"/admin/schools/{school_id}").status_code == 200


def test_expired_form_is_still_told_apart(staff):
    page = staff.post("/admin/schools/new", data={"csrf_token": "falsch"})
    assert page.status_code == 403 and "Inhaber" not in page.text
    assert "x-denied" not in page.headers


def test_staff_sees_no_way_to_settings_or_deleting(client, clock, staff, boss, school_id):
    feedback = FeedbackIn.model_validate(
        {
            "clientDraftId": str(uuid4()),
            "kind": "idea",
            "text": "Beispieltext",
            "topic": None,
            "appVersion": "1.0",
            "deviceInfo": None,
        }
    )
    record = client.app.state.repository.insert(feedback, 0)
    pages = (
        "/admin/",
        "/admin/schools",
        f"/admin/schools/{school_id}",
        "/admin/billing",
        "/admin/requests",
        "/admin/invoices",
        f"/admin/feedback/{record.id}",
        "/admin/usage",
        "/admin/account",
    )
    for path in pages:
        page, full = staff.get(path), boss.get(path)
        assert page.status_code == full.status_code == 200, path
        assert "/admin/settings" not in page.text and "/delete" not in page.text, path
        assert "/admin/settings" in full.text, path
    assert "/delete" in boss.get(f"/admin/schools/{school_id}").text


def test_navigation_names_the_person(staff, boss):
    assert "Erika Muster" in staff.get("/admin/").text and "Max Mustermann" in boss.get("/admin/").text
