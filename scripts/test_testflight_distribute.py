"""Tests für scripts/testflight_distribute.py. Aufruf: `python -m unittest scripts/test_testflight_distribute.py -v`.

Ohne Netz: Der Transport ist ein Fake, Uhr und `sleep` sind simuliert."""

from __future__ import annotations

import base64
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import testflight_distribute as td  # noqa: E402

BUNDLE = "com.example.app"
APP_ID = "app-9f8e7d6c-0001"
GROUP_ID = "grp-1a2b3c4d-0002"
BUILD_IOS = "bld-ios-5e6f7a8b-0003"
BUILD_MAC = "bld-mac-9c0d1e2f-0004"
PRE_IOS = "pre-ios-0005"
PRE_MAC = "pre-mac-0006"
FAKE_TOKEN = "eyJhbGciOiJFUzI1NiJ9.eyJpc3MiOiJ4In0.c2ln-fake-token"
KEY_ID = "KEYID12345"
ISSUER = "11111111-2222-3333-4444-555555555555"


def b64url_decode(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def der(r: bytes, s: bytes) -> bytes:
    def integer(v: bytes) -> bytes:
        v = v.lstrip(b"\x00") or b"\x00"
        if v[0] & 0x80:
            v = b"\x00" + v
        return b"\x02" + bytes([len(v)]) + v

    body = integer(r) + integer(s)
    return b"\x30" + bytes([len(body)]) + body


class Clock:
    """Simulierte Zeit: `sleep` rückt die Uhr vor."""

    def __init__(self) -> None:
        self.now = 1000.0
        self.sleeps: list[float] = []

    def __call__(self) -> float:
        return self.now

    def sleep(self, seconds: float) -> None:
        self.sleeps.append(seconds)
        self.now += seconds


class FakeApple:
    """Fake-Transport. Antworten je (Methode, Pfad) als Liste; die letzte wiederholt sich."""

    def __init__(self) -> None:
        self.routes: dict = {}
        self.calls: list[tuple] = []

    def add(self, method: str, path: str, *responses) -> None:
        self.routes[(method, path)] = list(responses)

    def count(self, method: str, path: str) -> int:
        return sum(1 for c in self.calls if c[0] == method and c[1] == path)

    def __call__(self, method, url, headers, body):
        parsed = urllib.parse.urlparse(url)
        query = urllib.parse.parse_qs(parsed.query)
        payload = json.loads(body) if body else None
        self.calls.append((method, parsed.path, query, payload, headers))
        queue = self.routes.get((method, parsed.path))
        if not queue:
            return 404, json.dumps({"errors": [{"code": "NOT_FOUND", "title": "Nicht da"}]}).encode()
        item = queue.pop(0) if len(queue) > 1 else queue[0]
        if isinstance(item, Exception):
            raise item
        status, data = item
        return status, (json.dumps(data).encode() if data is not None else b"")


def ok(data=None, **extra):
    return 200, {"data": data if data is not None else [], **extra}


def error(status: int, code: str, title: str):
    return status, {"errors": [{"code": code, "title": title, "detail": "geheime Einzelheit " + APP_ID}]}


def builds_response(*entries):
    """entries: (build_id, state, platform, marketing_version, pre_id, build_number)"""
    data, included = [], []
    for build_id, state, platform, version, pre_id, number in entries:
        data.append({"type": "builds", "id": build_id,
                     "attributes": {"version": number, "processingState": state},
                     "relationships": {"preReleaseVersion": {"data": {"type": "preReleaseVersions", "id": pre_id}}}})
        included.append({"type": "preReleaseVersions", "id": pre_id,
                         "attributes": {"version": version, "platform": platform}})
    return 200, {"data": data, "included": included}


def beta_detail(state: str):
    return 200, {"data": {"type": "buildBetaDetails", "id": "x", "attributes": {"externalBuildState": state}}}


def group(name="Lehrkräfte", internal=False, public=True, gid=GROUP_ID):
    return {"type": "betaGroups", "id": gid,
            "attributes": {"name": name, "isInternalGroup": internal, "publicLinkEnabled": public if not internal else None}}


def standard(fake: FakeApple, platforms=("IOS",), state="READY_FOR_BETA_SUBMISSION") -> None:
    fake.add("GET", "/v1/apps", ok([{"type": "apps", "id": APP_ID, "attributes": {"bundleId": BUNDLE}}]))
    fake.add("GET", f"/v1/apps/{APP_ID}/betaGroups", ok([group(name="Team", internal=True), group()]))
    entries = []
    if "IOS" in platforms:
        entries.append((BUILD_IOS, "VALID", "IOS", "1.2.3", PRE_IOS, "71"))
    if "MAC_OS" in platforms:
        entries.append((BUILD_MAC, "VALID", "MAC_OS", "1.2.3", PRE_MAC, "71"))
    fake.add("GET", "/v1/builds", builds_response(*entries))
    for build_id in (BUILD_IOS, BUILD_MAC):
        fake.add("GET", f"/v1/builds/{build_id}/betaBuildLocalizations", ok([]))
        fake.add("GET", f"/v1/builds/{build_id}/buildBetaDetail", beta_detail(state))
        fake.add("POST", f"/v1/builds/{build_id}/relationships/betaGroups", (204, None))
    fake.add("POST", "/v1/betaBuildLocalizations", (201, {"data": {}}))
    fake.add("POST", "/v1/betaAppReviewSubmissions", (201, {"data": {}}))


def make_env(**over) -> dict:
    env = {"ASC_KEY_ID": KEY_ID, "ASC_ISSUER_ID": ISSUER, "ASC_KEY_PATH": "unused.p8", "ASC_BUNDLE_ID": BUNDLE,
           "MARKETING_VERSION": "1.2.3", "BUILD_NUMBER": "71", "PLATFORMS": "IOS", "WAIT_MINUTES": "10"}
    env.update(over)
    return env


def fake_signer(_data: bytes, _path: str) -> bytes:
    return der(b"\x01" * 32, b"\x02" * 32)


class Run:
    def __init__(self, fake: FakeApple, env: dict | None = None):
        self.fake, self.clock, self.lines = fake, Clock(), []
        self.code = td.main(
            env=env or make_env(), transport=fake, sleep=self.clock.sleep, clock=self.clock, wall=self.clock,
            out=self.lines.append, signer=fake_signer)

    @property
    def text(self) -> str:
        return "\n".join(self.lines)


class DerToRawTest(unittest.TestCase):
    def test_full_length(self):
        r, s = bytes(range(1, 33)), bytes(range(33, 65))
        self.assertEqual(td.der_to_raw(der(r, s)), r + s)

    def test_sign_byte_is_removed(self):
        r, s = b"\xff" * 32, b"\x80" + b"\x01" * 31  # beide mit gesetztem höchsten Bit: DER trägt je ein 0x00 davor
        encoded = der(r, s)
        self.assertEqual(encoded.count(b"\x02\x21\x00"), 2)
        self.assertEqual(td.der_to_raw(encoded), r + s)

    def test_short_values_are_padded(self):
        r, s = b"\x05", b"\x01\x02\x03"
        raw = td.der_to_raw(der(r, s))
        self.assertEqual(len(raw), 64)
        self.assertEqual(raw[:32], b"\x00" * 31 + b"\x05")
        self.assertEqual(raw[32:], b"\x00" * 29 + b"\x01\x02\x03")

    def test_long_form_sequence_length(self):
        r, s = b"\xff" * 32, b"\xff" * 32  # Körper 70 Byte: Länge als 0x81 0x46
        encoded = b"\x30\x81" + bytes([70]) + b"\x02\x21\x00" + r + b"\x02\x21\x00" + s
        self.assertEqual(td.der_to_raw(encoded), r + s)

    def test_invalid_input_raises(self):
        for bad in (b"", b"\x31\x00", b"\x30\x03\x02\x01", der(b"\x01", b"\x02") + b"\x00"):
            with self.assertRaises(ValueError):
                td.der_to_raw(bad)


class JwtTest(unittest.TestCase):
    def test_structure(self):
        token = td.make_jwt(KEY_ID, ISSUER, "unused.p8", 1_700_000_000.7, fake_signer)
        head, payload, sig = token.split(".")
        self.assertEqual(json.loads(b64url_decode(head)), {"alg": "ES256", "kid": KEY_ID, "typ": "JWT"})
        self.assertEqual(json.loads(b64url_decode(payload)),
                         {"iss": ISSUER, "iat": 1_700_000_000, "exp": 1_700_000_600, "aud": "appstoreconnect-v1"})
        self.assertEqual(b64url_decode(sig), b"\x01" * 32 + b"\x02" * 32)
        self.assertNotIn("=", token)

    def test_token_is_renewed_after_five_minutes(self):
        clock = Clock()
        made = []
        provider = td.TokenProvider(lambda now: made.append(now) or f"tok{len(made)}", clock, clock, td.Reporter(print))
        self.assertEqual(provider.get(), "tok1")
        clock.now += 299
        self.assertEqual(provider.get(), "tok1")
        clock.now += 2
        self.assertEqual(provider.get(), "tok2")

    @unittest.skipUnless(shutil.which("openssl") or os.environ.get("OPENSSL_BIN"), "openssl nicht vorhanden")
    def test_real_signature_verifies(self):
        openssl = td.find_openssl()
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            ec, p8, pub = tmp_path / "ec.pem", tmp_path / "key.p8", tmp_path / "pub.pem"
            run = lambda *args, **kw: subprocess.run([openssl, *args], check=True, capture_output=True, **kw)
            run("ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", str(ec))
            run("pkcs8", "-topk8", "-nocrypt", "-in", str(ec), "-out", str(p8))
            run("ec", "-in", str(ec), "-pubout", "-out", str(pub))
            token = td.make_jwt(KEY_ID, ISSUER, str(p8), 1_700_000_000)
            head, payload, sig = token.split(".")
            raw = b64url_decode(sig)
            self.assertEqual(len(raw), 64)
            der_sig = tmp_path / "sig.der"
            der_sig.write_bytes(der(raw[:32], raw[32:]))
            run("dgst", "-sha256", "-verify", str(pub), "-signature", str(der_sig), input=f"{head}.{payload}".encode())


class ConfigTest(unittest.TestCase):
    def test_missing_values(self):
        env = make_env()
        del env["ASC_BUNDLE_ID"]
        with self.assertRaises(td.ConfigError):
            td.parse_config(env)

    def test_unknown_platform(self):
        with self.assertRaises(td.ConfigError):
            td.parse_config(make_env(PLATFORMS="IOS,TV_OS"))

    def test_defaults(self):
        cfg = td.parse_config(make_env(PLATFORMS="IOS, MAC_OS", WAIT_MINUTES=""))
        self.assertEqual(cfg.platforms, ["IOS", "MAC_OS"])
        self.assertEqual(cfg.wait_minutes, 45.0)
        self.assertEqual(cfg.group_name, "")


class GroupSelectionTest(unittest.TestCase):
    def select(self, groups, name=""):
        fake = FakeApple()
        fake.add("GET", f"/v1/apps/{APP_ID}/betaGroups", ok(groups))
        cfg = td.parse_config(make_env(TESTFLIGHT_GROUP=name))
        clock = Clock()
        lines: list[str] = []
        dist = td.Distributor(td.Api(fake, td.TokenProvider(lambda n: FAKE_TOKEN, clock, clock, td.Reporter()),
                                     clock.sleep), cfg, td.Reporter(lines.append), clock.sleep, clock)
        return dist.select_group(APP_ID), lines

    def test_by_name(self):
        result, _ = self.select([group("A", gid="g-aaaa"), group("B", gid="g-bbbb")], name="B")
        self.assertEqual(result, "g-bbbb")

    def test_name_of_internal_group_does_not_count(self):
        result, lines = self.select([group("Team", internal=True)], name="Team")
        self.assertIsNone(result)
        self.assertTrue(any(l.startswith("::warning::") for l in lines))

    def test_single_public_link(self):
        result, _ = self.select([group("Team", internal=True), group("A", public=False, gid="g-aaaa"), group()])
        self.assertEqual(result, GROUP_ID)

    def test_none_with_public_link(self):
        result, lines = self.select([group("A", public=False), group("Team", internal=True)])
        self.assertIsNone(result)
        self.assertIn("0 externe Gruppen", lines[0])

    def test_several_with_public_link(self):
        result, lines = self.select([group("A", gid="g-aaaa"), group("B", gid="g-bbbb")])
        self.assertIsNone(result)
        self.assertIn("2 externe Gruppen", lines[0])


class WaitForBuildsTest(unittest.TestCase):
    def test_processing_then_valid(self):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", "/v1/builds",
                 builds_response((BUILD_IOS, "PROCESSING", "IOS", "1.2.3", PRE_IOS, "71")),
                 builds_response((BUILD_IOS, "VALID", "IOS", "1.2.3", PRE_IOS, "71")))
        run = Run(fake)
        self.assertEqual(run.code, 0, run.text)
        self.assertEqual(fake.count("GET", "/v1/builds"), 2)
        self.assertEqual(run.clock.sleeps.count(td.POLL_SECONDS), 1)

    def test_failed_build_is_error_other_continues(self):
        fake = FakeApple()
        standard(fake, ("IOS", "MAC_OS"))
        fake.add("GET", "/v1/builds", builds_response(
            (BUILD_IOS, "FAILED", "IOS", "1.2.3", PRE_IOS, "71"),
            (BUILD_MAC, "VALID", "MAC_OS", "1.2.3", PRE_MAC, "71")))
        run = Run(fake, make_env(PLATFORMS="IOS,MAC_OS"))
        self.assertEqual(run.code, 1, run.text)
        self.assertIn("iPad: Build FAILED", run.text)
        self.assertIn("Mac: zur Beta-Prüfung eingereicht", run.text)
        self.assertEqual(fake.count("POST", f"/v1/builds/{BUILD_MAC}/relationships/betaGroups"), 1)
        self.assertEqual(fake.count("POST", f"/v1/builds/{BUILD_IOS}/relationships/betaGroups"), 0)

    def test_timeout_warns_and_continues_with_what_exists(self):
        fake = FakeApple()
        standard(fake, ("IOS", "MAC_OS"))
        fake.add("GET", "/v1/builds", builds_response(
            (BUILD_IOS, "VALID", "IOS", "1.2.3", PRE_IOS, "71"),
            (BUILD_MAC, "PROCESSING", "MAC_OS", "1.2.3", PRE_MAC, "71")))
        run = Run(fake, make_env(PLATFORMS="IOS,MAC_OS", WAIT_MINUTES="3"))
        self.assertEqual(run.code, 0, run.text)
        self.assertIn("Mac: Zeitgrenze erreicht", run.text)
        self.assertIn("iPad: ", run.text)
        self.assertTrue(any(l.startswith("::warning::Mac: Build nicht rechtzeitig") for l in run.lines))
        self.assertGreaterEqual(fake.count("GET", "/v1/builds"), 3)
        self.assertEqual(fake.count("POST", f"/v1/builds/{BUILD_IOS}/relationships/betaGroups"), 1)

    def test_wrong_marketing_version_and_build_number_are_ignored(self):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", "/v1/builds", builds_response(
            (BUILD_IOS, "VALID", "IOS", "9.9.9", PRE_IOS, "71"),
            ("bld-other-0007", "VALID", "IOS", "1.2.3", "pre-other-0008", "70")))
        run = Run(fake, make_env(WAIT_MINUTES="2"))
        self.assertEqual(fake.count("POST", f"/v1/builds/{BUILD_IOS}/relationships/betaGroups"), 0)
        self.assertIn("Zeitgrenze", run.text)

    def test_filter_rejected_falls_back_to_app_builds(self):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", "/v1/builds", error(400, "PARAMETER_ERROR.INVALID", "Filter ungültig"))
        fake.add("GET", f"/v1/apps/{APP_ID}/builds",
                 builds_response((BUILD_IOS, "VALID", "IOS", "1.2.3", PRE_IOS, "71")))
        run = Run(fake)
        self.assertEqual(run.code, 0, run.text)
        self.assertEqual(fake.count("GET", f"/v1/apps/{APP_ID}/builds"), 1)


class WhatsNewTest(unittest.TestCase):
    def run_with_text(self, localizations, text="Hinweis"):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", f"/v1/builds/{BUILD_IOS}/betaBuildLocalizations", ok(localizations))
        fake.add("PATCH", "/v1/betaBuildLocalizations/loc-1", ok({}))
        fake.add("PATCH", "/v1/betaBuildLocalizations/loc-2", ok({}))
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "hinweise.txt"
            if text is not None:
                path.write_text(text, encoding="utf-8")
            run = Run(fake, make_env(WHATS_NEW_FILE=str(path)))
        return fake, run

    def test_existing_localization_is_patched(self):
        fake, run = self.run_with_text([{"id": "loc-1", "attributes": {"locale": "de-DE"}}])
        self.assertEqual(run.code, 0, run.text)
        patch = next(c for c in fake.calls if c[0] == "PATCH")
        self.assertEqual(patch[3]["data"]["attributes"], {"whatsNew": "Hinweis"})
        self.assertEqual(fake.count("POST", "/v1/betaBuildLocalizations"), 0)

    def test_every_existing_localization_is_patched(self):
        fake, run = self.run_with_text([{"id": "loc-1", "attributes": {"locale": "de-DE"}},
                                        {"id": "loc-2", "attributes": {"locale": "en-US"}}])
        self.assertEqual(run.code, 0, run.text)
        self.assertEqual(fake.count("PATCH", "/v1/betaBuildLocalizations/loc-1"), 1)
        self.assertEqual(fake.count("PATCH", "/v1/betaBuildLocalizations/loc-2"), 1)
        self.assertEqual(fake.count("POST", "/v1/betaBuildLocalizations"), 0)

    def test_missing_localization_is_created(self):
        fake, run = self.run_with_text([])
        post = next(c for c in fake.calls if c[0] == "POST" and c[1] == "/v1/betaBuildLocalizations")
        self.assertEqual(post[3]["data"]["attributes"], {"locale": "de-DE", "whatsNew": "Hinweis"})
        self.assertEqual(post[3]["data"]["relationships"]["build"]["data"], {"type": "builds", "id": BUILD_IOS})
        self.assertEqual(fake.count("PATCH", "/v1/betaBuildLocalizations/loc-1"), 0)

    def test_text_is_truncated(self):
        fake, _ = self.run_with_text([], text="x" * 5000)
        post = next(c for c in fake.calls if c[0] == "POST" and c[1] == "/v1/betaBuildLocalizations")
        self.assertEqual(len(post[3]["data"]["attributes"]["whatsNew"]), 4000)

    def test_empty_or_missing_file_skips_step(self):
        for text in ("  \n", None):
            fake, run = self.run_with_text([], text=text)
            self.assertEqual(run.code, 0, run.text)
            self.assertEqual(fake.count("GET", f"/v1/builds/{BUILD_IOS}/betaBuildLocalizations"), 0)
            self.assertEqual(fake.count("POST", "/v1/betaBuildLocalizations"), 0)


class SubmissionTest(unittest.TestCase):
    def run_state(self, state):
        fake = FakeApple()
        standard(fake, state=state)
        return fake, Run(fake)

    def test_ready_is_submitted_then_added(self):
        fake, run = self.run_state("READY_FOR_BETA_SUBMISSION")
        self.assertEqual(run.code, 0, run.text)
        order = [c[1] for c in fake.calls if c[0] == "POST"]
        self.assertEqual(order, ["/v1/betaAppReviewSubmissions", f"/v1/builds/{BUILD_IOS}/relationships/betaGroups"])
        submission = next(c for c in fake.calls if c[1] == "/v1/betaAppReviewSubmissions")
        self.assertEqual(submission[3], {"data": {"type": "betaAppReviewSubmissions", "relationships": {
            "build": {"data": {"type": "builds", "id": BUILD_IOS}}}}})
        group_call = next(c for c in fake.calls if c[1].endswith("/relationships/betaGroups"))
        self.assertEqual(group_call[3], {"data": [{"type": "betaGroups", "id": GROUP_ID}]})
        self.assertIn("iPad: zur Beta-Prüfung eingereicht; der Gruppe hinzugefügt", run.text)

    def test_already_submitted_states_are_not_resubmitted(self):
        for state in sorted(td.ALREADY_SUBMITTED):
            fake, run = self.run_state(state)
            self.assertEqual(run.code, 0, run.text)
            self.assertEqual(fake.count("POST", "/v1/betaAppReviewSubmissions"), 0, state)
            self.assertEqual(fake.count("POST", f"/v1/builds/{BUILD_IOS}/relationships/betaGroups"), 1, state)

    def test_missing_export_compliance_warns(self):
        fake, run = self.run_state("MISSING_EXPORT_COMPLIANCE")
        self.assertEqual(run.code, 0, run.text)
        self.assertTrue(any("Exportkonformität" in l and l.startswith("::warning::") for l in run.lines))
        self.assertEqual(fake.count("POST", "/v1/betaAppReviewSubmissions"), 0)

    def test_rejected_build_is_skipped_entirely(self):
        fake, run = self.run_state("BETA_REJECTED")
        self.assertEqual(run.code, 0, run.text)
        self.assertEqual([c for c in fake.calls if c[0] == "POST"], [])

    def test_unknown_state_is_named_in_warning(self):
        _, run = self.run_state("SOMETHING_NEW")
        self.assertTrue(any("SOMETHING_NEW" in l and l.startswith("::warning::") for l in run.lines))

    def test_processing_state_is_waited_for(self):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", f"/v1/builds/{BUILD_IOS}/buildBetaDetail",
                 beta_detail("PROCESSING"), beta_detail("READY_FOR_BETA_SUBMISSION"))
        run = Run(fake)
        self.assertEqual(run.code, 0, run.text)
        self.assertEqual(fake.count("GET", f"/v1/builds/{BUILD_IOS}/buildBetaDetail"), 2)
        self.assertEqual(fake.count("POST", "/v1/betaAppReviewSubmissions"), 1)

    def test_conflict_on_submission_retries_once_after_adding(self):
        fake = FakeApple()
        standard(fake)
        fake.add("POST", "/v1/betaAppReviewSubmissions", error(409, "ENTITY_ERROR", "Konflikt"), (201, {"data": {}}))
        run = Run(fake)
        self.assertEqual(run.code, 0, run.text)
        order = [c[1] for c in fake.calls if c[0] == "POST"]
        self.assertEqual(order, ["/v1/betaAppReviewSubmissions", f"/v1/builds/{BUILD_IOS}/relationships/betaGroups",
                                 "/v1/betaAppReviewSubmissions"])
        self.assertIn("danach zur Beta-Prüfung eingereicht", run.text)

    def test_conflict_twice_is_warning_not_failure(self):
        fake = FakeApple()
        standard(fake)
        fake.add("POST", "/v1/betaAppReviewSubmissions", error(422, "ENTITY_ERROR", "Schon in Prüfung"))
        run = Run(fake)
        self.assertEqual(run.code, 0, run.text)
        self.assertEqual(fake.count("POST", "/v1/betaAppReviewSubmissions"), 2)
        self.assertTrue(any(l.startswith("::warning::") and "ENTITY_ERROR" in l for l in run.lines))

    def test_group_add_failure_after_submission_is_hard_error(self):
        fake = FakeApple()
        standard(fake)
        fake.add("POST", f"/v1/builds/{BUILD_IOS}/relationships/betaGroups", error(403, "FORBIDDEN", "Nicht erlaubt"))
        run = Run(fake)
        self.assertEqual(run.code, 1, run.text)


class NetworkTest(unittest.TestCase):
    def api(self, fake):
        clock = Clock()
        return td.Api(fake, td.TokenProvider(lambda n: FAKE_TOKEN, clock, clock, td.Reporter()), clock.sleep), clock

    def test_get_is_retried_on_503_and_network_error(self):
        fake = FakeApple()
        fake.add("GET", "/v1/apps", error(503, "UNAVAILABLE", "Später"), OSError("Verbindung getrennt"), ok([1]))
        api, clock = self.api(fake)
        self.assertEqual(api.request("GET", "/v1/apps")["data"], [1])
        self.assertEqual(fake.count("GET", "/v1/apps"), 3)
        self.assertEqual(len(clock.sleeps), 2)

    def test_get_gives_up_after_limit(self):
        fake = FakeApple()
        fake.add("GET", "/v1/apps", error(500, "INTERNAL", "Kaputt"))
        api, _ = self.api(fake)
        with self.assertRaises(td.ApiError) as ctx:
            api.request("GET", "/v1/apps")
        self.assertEqual(ctx.exception.status, 500)
        self.assertEqual(fake.count("GET", "/v1/apps"), td.GET_ATTEMPTS)

    def test_post_is_never_retried(self):
        fake = FakeApple()
        fake.add("POST", "/v1/betaAppReviewSubmissions", error(503, "UNAVAILABLE", "Später"), (201, {"data": {}}))
        api, clock = self.api(fake)
        with self.assertRaises(td.ApiError):
            api.request("POST", "/v1/betaAppReviewSubmissions", body={"data": {}}, ok=(201,))
        self.assertEqual(fake.count("POST", "/v1/betaAppReviewSubmissions"), 1)
        self.assertEqual(clock.sleeps, [])

    def test_post_network_error_is_not_retried(self):
        fake = FakeApple()
        fake.add("POST", "/v1/x", OSError("weg"))
        api, _ = self.api(fake)
        with self.assertRaises(td.ApiError) as ctx:
            api.request("POST", "/v1/x", body={})
        self.assertEqual(ctx.exception.status, 0)
        self.assertEqual(fake.count("POST", "/v1/x"), 1)

    def test_pagination_follows_next(self):
        fake = FakeApple()
        fake.add("GET", "/v1/apps", ok([1], links={"next": td.API_BASE + "/v1/apps?cursor=abc"}))
        api, _ = self.api(fake)
        # Zweite Seite: gleicher Pfad, anderer Cursor; ohne `next` endet es.
        fake.routes[("GET", "/v1/apps")] = [ok([1], links={"next": td.API_BASE + "/v1/apps?cursor=abc"}), ok([2])]
        data, _ = api.get_all("/v1/apps")
        self.assertEqual(data, [1, 2])
        self.assertEqual(fake.calls[1][2], {"cursor": ["abc"]})

    def test_pagination_refuses_foreign_host(self):
        fake = FakeApple()
        fake.add("GET", "/v1/apps", ok([1], links={"next": "https://evil.example.com/steal"}))
        api, _ = self.api(fake)
        with self.assertRaises(td.ApiError):
            api.get_all("/v1/apps")

    def test_bundle_id_filter_and_exact_match(self):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", "/v1/apps", ok([{"id": "app-other-0009", "attributes": {"bundleId": BUNDLE + ".widgets"}},
                                        {"id": APP_ID, "attributes": {"bundleId": BUNDLE}}]))
        run = Run(fake)
        self.assertEqual(run.code, 0, run.text)
        self.assertEqual(fake.calls[0][2]["filter[bundleId]"], [BUNDLE])
        self.assertEqual(fake.calls[1][1], f"/v1/apps/{APP_ID}/betaGroups")

    def test_app_not_found_is_error(self):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", "/v1/apps", ok([]))
        self.assertEqual(Run(fake).code, 1)

    def test_login_failure_is_error(self):
        fake = FakeApple()
        fake.add("GET", "/v1/apps", error(401, "NOT_AUTHORIZED", "Authentication credentials are missing or invalid."))
        run = Run(fake)
        self.assertEqual(run.code, 1)
        self.assertIn("NOT_AUTHORIZED", run.text)

    def test_no_or_ambiguous_group_exits_zero_without_building(self):
        fake = FakeApple()
        standard(fake)
        fake.add("GET", f"/v1/apps/{APP_ID}/betaGroups", ok([group(name="Team", internal=True)]))
        run = Run(fake)
        self.assertEqual(run.code, 0)
        self.assertEqual(fake.count("GET", "/v1/builds"), 0)


class NoLeakTest(unittest.TestCase):
    def test_output_never_contains_token_bundle_or_apple_ids(self):
        fake = FakeApple()
        standard(fake, ("IOS", "MAC_OS"))
        # Fehlertitel von Apple, der eine ID enthält, und ein Konflikt, damit Warnpfade durchlaufen werden.
        fake.add("POST", "/v1/betaAppReviewSubmissions",
                 error(409, "ENTITY_ERROR", f"Build {BUILD_IOS} von {BUNDLE} schon in Prüfung"))
        with tempfile.TemporaryDirectory() as tmp:
            summary = Path(tmp) / "summary.md"
            hints = Path(tmp) / "hinweise.txt"
            hints.write_text("Bitte testen.", encoding="utf-8")
            env = make_env(PLATFORMS="IOS,MAC_OS", GITHUB_STEP_SUMMARY=str(summary), WHATS_NEW_FILE=str(hints))
            run = Run(fake, env)
            written = summary.read_text(encoding="utf-8")
        # Token: der Fake liefert keinen echten JWT; das Skript baut ihn mit fake_signer, also dessen Wert prüfen.
        token = td.make_jwt(KEY_ID, ISSUER, "unused.p8", run.clock.now, fake_signer)
        # Die Zusammenfassung bleibt mehrzeilig: Überschrift und je Plattform eine Zeile.
        self.assertIn("\n- iPad: ", written)
        self.assertIn("\n- Mac: ", written)
        everything = run.text + "\n" + written
        self.assertTrue(everything.strip())
        sent_tokens = {c[4]["Authorization"].split(" ", 1)[1] for c in fake.calls}
        self.assertTrue(sent_tokens)
        for secret in [BUNDLE, APP_ID, GROUP_ID, BUILD_IOS, BUILD_MAC, KEY_ID, ISSUER, token, *sent_tokens]:
            self.assertNotIn(secret, everything)
        self.assertNotIn("geheime Einzelheit", everything)  # Fehlertext `detail` nie ausgeben

    def test_reporter_strips_newlines(self):
        lines: list[str] = []
        td.Reporter(lines.append).warning("a\n::error::eingeschleust")
        self.assertEqual(len(lines), 1)
        self.assertNotIn("\n", lines[0])


if __name__ == "__main__":
    unittest.main()
