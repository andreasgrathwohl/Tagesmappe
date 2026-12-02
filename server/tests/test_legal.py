"""Anbieterangaben in Impressum und Datenschutz kommen aus der Umgebung, nicht aus dem Repository."""

from dataclasses import replace

from fastapi.testclient import TestClient

from frontstage_service.legal import legal_details_complete, render_legal_page
from frontstage_service.main import create_app
from frontstage_service.settings import Settings

DRAFT = "Entwurf – vor Veröffentlichung"


def _client(settings: Settings) -> TestClient:
    return TestClient(create_app(settings), base_url="https://testserver", follow_redirects=False)


def _with_details(settings: Settings, **extra: str) -> Settings:
    return replace(
        settings,
        legal_name="Max Mustermann",
        legal_address="Musterweg 1 | 12345 Musterstadt",
        legal_email="kontakt@example.com",
        **extra,
    )


def test_without_details_pages_stay_drafts(client):
    for path in ("/impressum/", "/datenschutz/"):
        text = client.get(path).text
        assert DRAFT in text
        assert "[Platzhalter: Name]" in text
    # Der freiwillige Telefon-Absatz zeigt nie einen Platzhalter
    assert "Telefon" not in client.get("/impressum/").text


def test_details_replace_placeholders_and_remove_draft_note(settings):
    with _client(_with_details(settings)) as client:
        imprint = client.get("/impressum/").text
        privacy = client.get("/datenschutz/").text
    for text in (imprint, privacy):
        assert DRAFT not in text
        assert "[Platzhalter" not in text
        assert "Max Mustermann" in text
        assert "Musterweg 1<br>12345 Musterstadt" in text
        assert '<a href="mailto:kontakt@example.com">kontakt@example.com</a>' in text
    assert "Telefon" not in imprint


def test_phone_is_shown_only_when_set(settings):
    with _client(_with_details(settings, legal_phone="+49 30 0000000")) as client:
        assert "Telefon: +49 30 0000000" in client.get("/impressum/").text


def test_partial_details_keep_draft_note(settings):
    partial = replace(settings, legal_name="Max Mustermann")
    assert not legal_details_complete(partial)
    with _client(partial) as client:
        text = client.get("/impressum/").text
    assert DRAFT in text
    assert "Max Mustermann" in text
    assert "[Platzhalter: Anschrift]" in text


def test_values_are_escaped(settings):
    hostile = _with_details(settings)
    hostile = replace(hostile, legal_name='<script>alert("x")</script>', legal_email='a"b@example.com')
    page = render_legal_page('<span data-legal="name">x</span> <span data-legal="email">y</span>', hostile)
    assert "<script>" not in page
    assert "&lt;script&gt;" in page
    assert 'href="mailto:a&quot;b@example.com"' in page


def test_settings_read_legal_details_from_env():
    env = {
        "APP_KEY": "k" * 40,
        "SESSION_SECRET": "s" * 40,
        "ADMIN_PASSWORD_HASH": "hash",
        "LEGAL_NAME": "Max Mustermann",
        "LEGAL_ADDRESS": "Musterweg 1|12345 Musterstadt",
        "LEGAL_EMAIL": "kontakt@example.com",
    }
    settings = Settings.from_env(env)
    assert legal_details_complete(settings)
    assert settings.legal_phone == ""
