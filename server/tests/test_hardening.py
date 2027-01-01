"""Härtung nach der Review vom 2026-12-16 (Befunde D1 bis D14)."""

import io
import json
import re
import threading
import time
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from argon2 import PasswordHasher
from fastapi.testclient import TestClient
from PIL import Image
from test_admin_feedback import PASSWORD, seed, token_of
from test_api_feedback import KEY, count_rows, feedback_json, make_png, post_feedback
from uvicorn.middleware.proxy_headers import ProxyHeadersMiddleware

from frontstage_service import api, images
from frontstage_service import main as main_module
from frontstage_service.images import ImageRejected, clean_image
from frontstage_service.main import create_app
from frontstage_service.models import FeedbackFilter
from frontstage_service.ratelimit import SlidingWindowLimiter, client_key
from frontstage_service.settings import Settings

SERVER_DIR = Path(__file__).resolve().parents[1]


def login(client, password: str = PASSWORD, headers: dict | None = None):
    page = client.get("/admin/login")
    token = re.search(r'name="csrf_token" value="([^"]+)"', page.text).group(1)
    return client.post(
        "/admin/login", data={"password": password, "csrf_token": token}, headers=headers or {}
    )


def logged_in(client) -> bool:
    return client.get("/admin/").status_code == 200


def logout(client):
    return client.post("/admin/logout", data={"csrf_token": token_of(client.get("/admin/").text)})


# D1 – Pixelgrenze


def _png_of(width: int, height: int) -> bytes:
    buffer = io.BytesIO()
    Image.new("L", (width, height), 0).save(buffer, format="PNG", optimize=True)
    return buffer.getvalue()


def test_pixel_limit_is_low_enough_for_the_memory_limit():
    assert 2048 * 2048 * 3 < images.MAX_IMAGE_PIXELS <= 16_000_000


def test_image_over_pixel_limit_is_rejected_before_decoding(monkeypatch):
    data = _png_of(4100, 4000)  # 16,4 Mio. Bildpunkte
    decoded = []
    monkeypatch.setattr("PIL.ImageFile.ImageFile.load", lambda self: decoded.append(1))
    with pytest.raises(ImageRejected) as e:
        clean_image(data)
    assert e.value.status_code == 413
    assert decoded == []


def test_twelve_megapixel_photo_is_still_accepted():
    assert clean_image(_png_of(4032, 3024))[1] == "png"


def test_only_two_requests_decode_images_at_once(client, monkeypatch):
    running, peak = [0], [0]
    lock = threading.Lock()

    def slow_clean(data: bytes):
        with lock:
            running[0] += 1
            peak[0] = max(peak[0], running[0])
        time.sleep(0.1)
        with lock:
            running[0] -= 1
        return data, "png"

    monkeypatch.setattr(api, "clean_image", slow_clean)
    statuses: list[int] = []
    threads = [
        threading.Thread(target=lambda: statuses.append(post_feedback(client, images=[b"x"]).status_code))
        for _ in range(5)
    ]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert statuses == [201] * 5
    assert peak[0] <= 2


# D2 – Sitzungen


def test_session_expires_on_the_server(client, clock):
    assert login(client).status_code == 303
    clock.now += timedelta(hours=8)
    assert logged_in(client)
    clock.now += timedelta(seconds=1)
    assert not logged_in(client)


def test_session_without_login_time_is_invalid(client, settings):
    """Cookies aus der Zeit vor dieser Prüfung (ohne login_at/Fingerabdruck) gelten nicht mehr."""
    from base64 import b64encode

    import itsdangerous

    signer = itsdangerous.TimestampSigner(settings.session_secret)
    value = signer.sign(b64encode(json.dumps({"admin": True}).encode())).decode()
    client.cookies.set("frontstage_admin", value)
    assert not logged_in(client)


def test_new_password_hash_invalidates_sessions(client, settings):
    assert login(client).status_code == 303
    assert logged_in(client)
    object.__setattr__(settings, "admin_password_hash", PasswordHasher().hash("neues-passwort-123"))
    assert not logged_in(client)


def test_logout_invalidates_a_copied_cookie(client):
    assert login(client).status_code == 303
    copied = client.cookies["frontstage_admin"]
    assert logout(client).status_code == 303
    client.cookies.clear()
    client.cookies.set("frontstage_admin", copied)
    assert not logged_in(client)
    client.cookies.clear()
    assert login(client).status_code == 303  # neue Anmeldung geht weiterhin
    assert logged_in(client)


def test_anonymous_logout_does_not_end_the_admin_session(client):
    assert login(client).status_code == 303
    admin_cookie = client.cookies["frontstage_admin"]
    client.cookies.clear()
    page = client.get("/admin/login")
    token = re.search(r'name="csrf_token" value="([^"]+)"', page.text).group(1)
    assert client.post("/admin/logout", data={"csrf_token": token}).status_code == 303
    client.cookies.clear()
    client.cookies.set("frontstage_admin", admin_cookie)
    assert logged_in(client)


def test_restart_ends_sessions(settings, clock):
    with TestClient(create_app(settings, clock=clock), base_url="https://testserver") as first:
        login(first)
        cookie = first.cookies["frontstage_admin"]
    with TestClient(
        create_app(settings, clock=clock), base_url="https://testserver", follow_redirects=False
    ) as second:
        second.cookies.set("frontstage_admin", cookie)
        assert not logged_in(second)


# D3 – IPv6-Präfix


@pytest.mark.parametrize(
    ("host", "expected"),
    [
        ("192.0.2.7", "192.0.2.7"),
        ("2001:db8:1:2:aaaa:bbbb:cccc:dddd", "2001:db8:1:2::/64"),
        ("2001:db8:1:2::1", "2001:db8:1:2::/64"),
        ("fe80::1%eth0", "fe80::/64"),
        ("::ffff:192.0.2.7", "192.0.2.7"),
        ("testclient", "testclient"),
        ("unknown", "unknown"),
    ],
)
def test_client_key(host, expected):
    assert client_key(host) == expected


def _client_from(app, host: str) -> TestClient:
    return TestClient(app, base_url="https://testserver", follow_redirects=False, client=(host, 50000))


def test_intake_limit_counts_an_ipv6_prefix_as_one_sender(client):
    for index in range(10):
        assert post_feedback(_client_from(client.app, f"2001:db8:1:2::{index + 1}")).status_code == 201
    assert post_feedback(_client_from(client.app, "2001:db8:1:2::ffff")).status_code == 429
    assert post_feedback(_client_from(client.app, "2001:db8:1:3::1")).status_code == 201


def test_login_lock_counts_an_ipv6_prefix_as_one_sender(client):
    for index in range(5):
        login(_client_from(client.app, f"2001:db8:1:2::{index + 1}"), "falsch")
    assert login(_client_from(client.app, "2001:db8:1:2::99"), "falsch").status_code == 429


# D4 – globale Grenze zählt nur Angenommenes


def _limits(app, *, sender: int = 10_000, everyone: int = 200) -> None:
    app.state.limiter = SlidingWindowLimiter([(sender, timedelta(hours=1))], app.state.clock)
    app.state.global_limiter = SlidingWindowLimiter([(everyone, timedelta(hours=1))], app.state.clock)


def test_invalid_requests_do_not_use_up_the_global_limit(client):
    _limits(client.app)
    for _ in range(200):
        assert post_feedback(client, feedback_json(text="")).status_code == 422
    assert post_feedback(client).status_code == 201


def test_rejected_image_and_repeats_do_not_use_up_the_global_limit(client):
    _limits(client.app, everyone=2)
    body = feedback_json()
    assert post_feedback(client, body).status_code == 201
    assert post_feedback(client, body).status_code == 200
    assert post_feedback(client, images=[b"kein Bild"]).status_code == 415
    assert post_feedback(client).status_code == 201
    assert post_feedback(client).status_code == 429


def test_global_limit_does_not_use_up_the_sender_limit(client, clock):
    _limits(client.app, sender=2, everyone=1)
    assert post_feedback(client).status_code == 201
    for _ in range(5):
        r = post_feedback(client)
        assert r.status_code == 429
        assert int(r.headers["Retry-After"]) >= 1
    client.app.state.global_limiter = SlidingWindowLimiter([(5, timedelta(hours=1))], clock)
    assert post_feedback(client).status_code == 201


def test_global_limit_is_checked_again_right_before_storing(client, settings, monkeypatch):
    """Gleichzeitige Anfragen kommen an der Vorprüfung vorbei; gespeichert wird trotzdem nichts darüber."""
    _limits(client.app, sender=2, everyone=1)
    original = api.clean_image

    def fill_meanwhile(data: bytes):
        client.app.state.global_limiter.record("*")
        return original(data)

    monkeypatch.setattr(api, "clean_image", fill_meanwhile)
    assert post_feedback(client, images=[make_png()]).status_code == 429
    assert count_rows(settings) == 0
    assert client.app.state.limiter.tracked_keys() == 0


def test_failed_storage_does_not_use_up_the_global_limit(client, monkeypatch):
    _limits(client.app, everyone=1)
    with monkeypatch.context() as patch:
        patch.setattr(api, "_store", lambda *args: None)
        assert post_feedback(client).status_code == 503
    assert post_feedback(client).status_code == 201


# D5 – keine 500 bei unsinnigen Werten


@pytest.mark.parametrize("path", ["/admin/feedback", "/admin/export.csv", "/admin/export.json"])
@pytest.mark.parametrize(
    "params",
    [{"until": "9999-12-31"}, {"since": "0001-01-01"}, {"since": "9999-12-31", "until": "0001-01-01"}],
)
def test_extreme_dates_are_ignored(client, clock, path, params):
    login(client)
    seed(client.app, clock, "idea", "Idee zum Tagesplan")
    r = client.get(path, params=params)
    assert r.status_code == 200
    assert "Idee zum Tagesplan" in r.text


@pytest.mark.parametrize("page", [str(10**30), "9" * 5000])
def test_huge_page_number_is_capped(client, clock, page):
    login(client)
    seed(client.app, clock, "idea", "Idee zum Tagesplan")
    r = client.get("/admin/feedback", params={"page": page})
    assert r.status_code == 200
    assert "Idee zum Tagesplan" in r.text


# D6 – Berliner Kalendertage


@pytest.mark.parametrize(
    ("received", "day"),
    [
        (datetime(2026, 1, 14, 23, 30, tzinfo=UTC), 15),  # Winterzeit: 00:30 am 15.
        (datetime(2026, 1, 15, 22, 30, tzinfo=UTC), 15),  # Winterzeit: 23:30 am 15.
        (datetime(2026, 7, 14, 22, 30, tzinfo=UTC), 15),  # Sommerzeit: 00:30 am 15.
        (datetime(2026, 7, 15, 21, 30, tzinfo=UTC), 15),  # Sommerzeit: 23:30 am 15.
    ],
)
def test_date_filter_uses_berlin_days(client, clock, received, day):
    record = seed(client.app, clock, "idea", "Randfall")
    client.app.state.repository._db.execute(
        "UPDATE feedback SET received_at = ? WHERE id = ?",
        (received.strftime("%Y-%m-%dT%H:%M:%S.%fZ"), str(record.id)),
    )
    target = received.date().replace(day=day)

    def total(since, until) -> int:
        return client.app.state.repository.list(FeedbackFilter(since=since, until=until), limit=-1, offset=0)[
            1
        ]

    assert total(target, target) == 1
    assert total(None, target - timedelta(days=1)) == 0
    assert total(target + timedelta(days=1), None) == 0


# D7, D8, D10 – Konfiguration


def _read(name: str) -> str:
    return (SERVER_DIR / name).read_text(encoding="utf-8")


def test_retention_is_configurable_in_the_stack():
    assert "RETENTION_DAYS: ${RETENTION_DAYS:-365}" in _read("deploy/docker-compose.yml")
    assert "RETENTION_DAYS=365" in _read(".env.example")


def test_public_base_url_is_gone():
    for name in (".env.example", "README.md", "docker-compose.yml", "deploy/docker-compose.yml"):
        assert "PUBLIC_BASE_URL" not in _read(name), name
    assert not hasattr(Settings, "public_base_url")


@pytest.mark.parametrize("name", ["docker-compose.yml", "deploy/docker-compose.yml"])
def test_compose_files_are_hardened(name):
    text = _read(name)
    for needle in ("read_only: true", "cap_drop:", "no-new-privileges:true", "mem_limit: 512m"):
        assert needle in text, needle
    for needle in ("pids_limit: 256", 'max-size: "10m"', 'max-file: "5"'):
        assert needle in text, needle


# D9 – kleiner Rumpf auf den Admin-Formularen

LIMIT = 128 * 1024
URLENCODED = {"Content-Type": "application/x-www-form-urlencoded"}


@pytest.mark.parametrize("path", ["/admin/login", "/admin/logout", "/admin/feedback/x/edit"])
def test_large_admin_body_is_413_before_reading(client, path, monkeypatch):
    read = []
    monkeypatch.setattr("starlette.requests.Request.form", lambda *a, **k: read.append(1))
    r = client.post(path, content=b"a=" + b"x" * LIMIT, headers=URLENCODED)
    assert r.status_code == 413
    assert r.headers["x-content-type-options"] == "nosniff"
    assert read == []


def test_admin_body_without_length_is_413(client):
    def chunks():
        yield b"password=x"

    assert client.post("/admin/login", content=chunks(), headers=URLENCODED).status_code == 413


def test_admin_multipart_is_refused(client):
    r = client.post("/admin/login", files={"datei": ("a.txt", b"x")}, data={"password": "x"})
    assert r.status_code == 415


def test_longest_note_still_fits(client, clock):
    login(client)
    record = seed(client.app, clock, "idea", "Idee")
    token = token_of(client.get("/admin/").text)
    r = client.post(
        f"/admin/feedback/{record.id}/edit", data={"csrf_token": token, "status": "done", "note": "😀" * 5000}
    )
    assert r.status_code == 303


# D11 – Begrenzer werden immer geleert


def test_limiters_are_swept_even_if_purging_fails(client, clock, monkeypatch):
    client.app.state.limiter.check("192.0.2.1")
    client.app.state.login_limiter.check("192.0.2.1")
    clock.now += timedelta(hours=2)

    def boom(*args, **kwargs):
        raise OSError("gesperrt")

    monkeypatch.setattr(main_module, "purge_expired", boom)
    with pytest.raises(OSError):
        client.app.state.run_purge()
    assert client.app.state.limiter.tracked_keys() == 0
    assert client.app.state.login_limiter.tracked_keys() == 0


# D12 – fehlende Bilder sichtbar


def test_detail_shows_missing_images(client, clock):
    login(client)
    partial = seed(client.app, clock, "issue", "Zwei Bilder", images=2)
    client.app.state.attachment_store.paths(partial.id)[0].unlink()
    assert "1 von 2 Bildern fehlen" in client.get(f"/admin/feedback/{partial.id}").text
    client.app.state.attachment_store.delete_all(partial.id)
    assert "2 von 2 Bildern fehlen" in client.get(f"/admin/feedback/{partial.id}").text
    complete = seed(client.app, clock, "issue", "Ein Bild", images=1)
    assert "Bildern fehlen" not in client.get(f"/admin/feedback/{complete.id}").text


# D13 – HSTS


@pytest.mark.parametrize("secure", [True, False])
def test_hsts_follows_cookie_secure(settings, clock, secure):
    object.__setattr__(settings, "cookie_secure", secure)
    with TestClient(create_app(settings, clock=clock), base_url="https://testserver") as c:
        for path in ("/", "/healthz", "/admin/login"):
            header = c.get(path).headers.get("strict-transport-security")
            assert header == ("max-age=31536000" if secure else None), path


# D14 – Client-Adresse hinter dem Tunnel


def _tunnel_address() -> str:
    """Die in der Stack-Datei gesetzte Adresse, der uvicorn X-Forwarded-For glaubt."""
    text = _read("deploy/docker-compose.yml")
    trusted = re.search(r"TRUSTED_PROXIES: (\S+)", text).group(1)
    assert f"ipv4_address: {trusted}" in text
    command = _read("Dockerfile")
    assert "--proxy-headers" in command and r"--forwarded-allow-ips \"${TRUSTED_PROXIES}\"" in command
    return trusted


@pytest.mark.parametrize(("peer_is_tunnel", "other_visitor"), [(True, 201), (False, 429)])
def test_forwarded_address_counts_only_from_the_tunnel(client, peer_is_tunnel, other_visitor):
    trusted = _tunnel_address()
    proxied = TestClient(
        ProxyHeadersMiddleware(client.app, trusted_hosts=trusted),
        base_url="https://testserver",
        client=(trusted if peer_is_tunnel else "203.0.113.9", 50000),
    )

    def send(visitor: str) -> int:
        return proxied.post(
            "/api/v1/feedback",
            files=[("feedback", (None, json.dumps(feedback_json()), "application/json"))],
            headers={"X-Frontstage-App-Key": KEY, "X-Forwarded-For": visitor},
        ).status_code

    assert [send("192.0.2.1") for _ in range(10)] == [201] * 10
    assert send("192.0.2.1") == 429
    assert send("192.0.2.2") == other_visitor
