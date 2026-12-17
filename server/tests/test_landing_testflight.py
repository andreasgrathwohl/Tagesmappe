"""Startseite: mit TESTFLIGHT_URL lädt sie zum Testen ein, ohne bleibt es bei „Bald im App Store“."""

from dataclasses import replace
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from frontstage_service.landing_page import render_landing_index, valid_testflight_url
from frontstage_service.main import create_app
from frontstage_service.settings import Settings

LINK = "https://testflight.apple.com/join/AbCd1234"
INDEX = Path(__file__).resolve().parents[1] / "landing" / "index.html"


def _get_index(settings: Settings, url: str) -> str:
    app = create_app(replace(settings, testflight_url=url))
    with TestClient(app, base_url="https://testserver", follow_redirects=False) as client:
        response = client.get("/")
        assert response.status_code == 200
        assert response.headers["content-type"].startswith("text/html")
        assert client.head("/").status_code == 200
        return response.text


def test_without_link_the_page_announces_the_app_store(settings):
    page = _get_index(settings, "")
    assert "Bald im App Store" in page
    assert "testflight.apple.com" not in page
    assert "<template" not in page and "{{TESTFLIGHT_URL}}" not in page
    assert "Hier gibt es kein Formular und keine Anmeldung." in page
    assert page.count('id="h-test"') == 1


def test_with_link_the_page_invites_to_testflight(settings):
    page = _get_index(settings, LINK)
    assert f'href="{LINK}"' in page
    assert page.count("Jetzt testen") >= 3
    assert '<a class="button" href="#testen">Bald im App Store</a>' not in page
    assert "<template" not in page and "tf:off" not in page and "{{TESTFLIGHT_URL}}" not in page
    assert "Die Anmeldung läuft bei Apple, nicht bei uns" in page
    assert page.count('id="h-test"') == 1
    assert page.count('id="testen"') == 1


@pytest.mark.parametrize(
    "value",
    [
        "http://testflight.apple.com/join/AbCd1234",
        "https://testflight.apple.com.example.com/join/AbCd1234",
        "https://example.com/join/AbCd1234",
        "https://testflight.apple.com/join/AbCd1234?x=1",
        'https://testflight.apple.com/join/Ab"><script>',
        "javascript:alert(1)",
        "irgendwas",
    ],
)
def test_other_targets_count_as_not_set(settings, value):
    assert valid_testflight_url(value) == ""
    page = _get_index(settings, value)
    assert "Bald im App Store" in page
    assert "testflight.apple.com" not in page and "example.com" not in page and "<script>" not in page


def test_link_is_trimmed_and_read_from_the_environment():
    assert valid_testflight_url(f"  {LINK}\n") == LINK
    environ = {"APP_KEY": "k" * 40, "SESSION_SECRET": "s" * 40, "ADMIN_PASSWORD_HASH": "hash"}
    assert Settings.from_env(environ).testflight_url == ""
    assert Settings.from_env({**environ, "TESTFLIGHT_URL": LINK}).testflight_url == LINK


def test_rendering_keeps_everything_outside_the_marked_blocks():
    source = INDEX.read_text(encoding="utf-8")
    for url in ("", LINK):
        page = render_landing_index(source, url)
        for section in ("was", "so-gehts", "sitzplan", "arbeitszeit", "preise", "fragen", "testen"):
            assert f'id="{section}"' in page
        assert page.rstrip().endswith("</html>")
