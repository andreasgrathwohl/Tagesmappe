#!/usr/bin/env python3
"""Neue TestFlight-Builds der externen Testgruppe hinzufügen (App Store Connect API).

Warum: Apple verteilt neue Builds nur an *interne* Gruppen von selbst. Für die externe Gruppe mit dem öffentlichen
Link (FR-19.3) muss jeder Build von Hand der Gruppe hinzugefügt und zur Beta-Prüfung eingereicht werden. Dieses
Skript erledigt das in den Jobs `distribute-…` von `release.yml`, nachdem `release-…` den Build hochgeladen hat
(docs/release/README.md, Abschnitt 6).

Ablauf: Anmelden (JWT, ES256, Signatur über die `openssl`-Kommandozeile) → App und externe Gruppe finden → auf die
Verarbeitung der Builds warten → „Was testen“ setzen → zur Beta-Prüfung einreichen → der Gruppe hinzufügen →
Zusammenfassung (auch nach `$GITHUB_STEP_SUMMARY`).

Eingaben nur über Umgebungsvariablen (nie über die Kommandozeile):
  ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (Pfad zur .p8-Datei), ASC_BUNDLE_ID, MARKETING_VERSION, BUILD_NUMBER,
  PLATFORMS (kommagetrennt aus IOS, MAC_OS), optional TESTFLIGHT_GROUP (Name der Gruppe), WHATS_NEW_FILE,
  WAIT_MINUTES (Vorgabe 45).

Das Repository ist öffentlich, die Ausgabe landet in öffentlichen Logs. Deshalb gibt das Skript weder Token noch
Bundle-ID noch Kennungen von Apple (App, Gruppe, Build) aus: Jede Ausgabe läuft durch `Reporter`, der bekannte
Werte durch `***` ersetzt, und Fehler von Apple erscheinen nur als Status plus `code` und `title`.

Exit 0: alles erledigt oder bewusst übersprungen (z. B. keine eindeutige externe Gruppe). Exit 1: echter Fehler
(Anmeldung, App nicht gefunden, Build `FAILED`, Gruppe nicht hinzufügbar).
Nur Standardbibliothek (plus `openssl`), ab Python 3.9.
"""

from __future__ import annotations

import base64
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Optional

API_BASE = "https://api.appstoreconnect.apple.com"
AUDIENCE = "appstoreconnect-v1"
TOKEN_LIFETIME_SECONDS = 600  # Apple erlaubt höchstens 20 Minuten.
TOKEN_RENEW_AFTER_SECONDS = 300
POLL_SECONDS = 60
STATE_POLL_SECONDS = 30
STATE_WAIT_SECONDS = 300
WHATS_NEW_LIMIT = 4000
WHATS_NEW_LOCALE = "de-DE"
MAX_PAGES = 20
GET_ATTEMPTS = 4

PLATFORM_LABELS = {"IOS": "iPad", "MAC_OS": "Mac"}

DONE_STATES = {"VALID", "FAILED", "INVALID"}
# externalBuildState: bereits eingereicht, in Prüfung oder freigegeben – nicht erneut einreichen.
ALREADY_SUBMITTED = {
    "WAITING_FOR_BETA_REVIEW", "IN_BETA_REVIEW", "BETA_APPROVED", "IN_BETA_TESTING", "READY_FOR_BETA_TESTING",
}
# Zustände, in denen weder Einreichen noch Hinzufügen Sinn ergibt.
BLOCKING_STATES = {
    "BETA_REJECTED": "Apple hat den Build in der Beta-Prüfung abgelehnt",
    "PROCESSING_EXCEPTION": "Apple meldet einen Fehler bei der Verarbeitung",
    "EXPIRED": "der Build ist abgelaufen",
}


class DistributeError(Exception):
    """Fehler, der den Lauf mit Exit 1 beendet."""


class ConfigError(DistributeError):
    """Eingabe fehlt oder ist ungültig."""


class ApiError(Exception):
    """Antwort mit Fehlerstatus. Trägt nur Status sowie `code` und `title`, nie den Antwortkörper."""

    def __init__(self, status: int, errors: list[tuple[str, str]]):
        self.status = status
        self.errors = errors
        super().__init__(self.describe())

    def codes(self) -> list[str]:
        return [code for code, _ in self.errors]

    def describe(self) -> str:
        if not self.errors:
            return f"HTTP {self.status}" if self.status else "Netzwerkfehler"
        parts = [f"{code}: {title}" if title else code for code, title in self.errors[:3]]
        return f"HTTP {self.status} ({'; '.join(parts)})"


# --- Ausgabe ---------------------------------------------------------------------------------------------------


class Reporter:
    """Einzige Stelle, die ausgibt. Ersetzt registrierte Werte und entfernt Zeilenumbrüche (keine Einschleusung von
    Workflow-Befehlen aus Fremdtext)."""

    def __init__(self, out: Callable[[str], None] = print):
        self._out = out
        self._secrets: list[str] = []
        self.summary: list[str] = []

    def add_secret(self, value: Optional[str]) -> None:
        if value and len(value) >= 4 and value not in self._secrets:
            self._secrets.append(value)
            # Längere zuerst ersetzen, falls ein Wert im anderen enthalten ist.
            self._secrets.sort(key=len, reverse=True)

    def clean(self, text: str) -> str:
        text = re.sub(r"[\r\n]+", " ", str(text))
        for secret in self._secrets:
            text = text.replace(secret, "***")
        return text

    def info(self, message: str) -> None:
        self._out(self.clean(message))

    def warning(self, message: str) -> None:
        self._out(f"::warning::{self.clean(message)}")

    def error(self, message: str) -> None:
        self._out(f"::error::{self.clean(message)}")


# --- JWT ---------------------------------------------------------------------------------------------------------


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def der_to_raw(der: bytes, size: int = 32) -> bytes:
    """ECDSA-Signatur von DER (SEQUENCE { INTEGER r, INTEGER s }) in das rohe `r || s` mit je `size` Byte.

    Führende Nullbytes (Vorzeichenbyte, wenn das höchste Bit gesetzt ist) fallen weg, kurze Werte werden links mit
    Nullen aufgefüllt."""

    def read_length(buf: bytes, pos: int) -> tuple[int, int]:
        first = buf[pos]
        if first < 0x80:
            return first, pos + 1
        count = first & 0x7F
        if count == 0 or count > 2:
            raise ValueError("Ungültige Längenangabe in der DER-Signatur")
        return int.from_bytes(buf[pos + 1:pos + 1 + count], "big"), pos + 1 + count

    try:
        if der[0] != 0x30:
            raise ValueError("Keine DER-SEQUENCE")
        total, pos = read_length(der, 1)
        if pos + total != len(der):
            raise ValueError("Länge der DER-Signatur stimmt nicht")
        parts = []
        for _ in range(2):
            if der[pos] != 0x02:
                raise ValueError("Kein DER-INTEGER")
            length, pos = read_length(der, pos + 1)
            value = der[pos:pos + length]
            if len(value) != length or length == 0:
                raise ValueError("DER-Signatur abgeschnitten")
            pos += length
            value = value.lstrip(b"\x00")
            if len(value) > size:
                raise ValueError("Signaturwert zu lang für P-256")
            parts.append(value.rjust(size, b"\x00"))
        if pos != len(der):
            raise ValueError("Überzählige Bytes in der DER-Signatur")
    except IndexError as exc:
        raise ValueError("DER-Signatur abgeschnitten") from exc
    return parts[0] + parts[1]


def find_openssl() -> str:
    path = os.environ.get("OPENSSL_BIN") or shutil.which("openssl")
    if not path:
        raise DistributeError("`openssl` nicht gefunden (auf ubuntu-latest vorhanden).")
    return path


def openssl_sign(signing_input: bytes, key_path: str) -> bytes:
    """Signiert mit SHA-256 und dem privaten Schlüssel; liefert DER. Der Schlüssel bleibt in der Datei."""
    result = subprocess.run(
        [find_openssl(), "dgst", "-sha256", "-sign", key_path],
        input=signing_input, capture_output=True, check=False,
    )
    if result.returncode != 0 or not result.stdout:
        # stderr von openssl nennt höchstens den Pfad, trotzdem nicht ausgeben.
        raise DistributeError("Signieren mit openssl fehlgeschlagen (Schlüsseldatei lesbar und ein P-256-Schlüssel?).")
    return result.stdout


def make_jwt(key_id: str, issuer_id: str, key_path: str, now: float,
             signer: Callable[[bytes, str], bytes] = openssl_sign) -> str:
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {"iss": issuer_id, "iat": int(now), "exp": int(now) + TOKEN_LIFETIME_SECONDS, "aud": AUDIENCE}
    signing_input = (
        b64url(json.dumps(header, separators=(",", ":")).encode())
        + "." + b64url(json.dumps(payload, separators=(",", ":")).encode())
    )
    try:
        raw = der_to_raw(signer(signing_input.encode("ascii"), key_path))
    except ValueError as exc:
        raise DistributeError(f"Signatur von openssl nicht lesbar: {exc}") from None
    return signing_input + "." + b64url(raw)


class TokenProvider:
    """Liefert ein Token und erneuert es nach `TOKEN_RENEW_AFTER_SECONDS`."""

    def __init__(self, make: Callable[[float], str], clock: Callable[[], float], wall: Callable[[], float],
                 report: Reporter):
        self._make, self._clock, self._wall, self._report = make, clock, wall, report
        self._token: Optional[str] = None
        self._born = 0.0

    def get(self) -> str:
        if self._token is None or self._clock() - self._born >= TOKEN_RENEW_AFTER_SECONDS:
            self._token = self._make(self._wall())
            self._born = self._clock()
            self._report.add_secret(self._token)
        return self._token


# --- HTTP --------------------------------------------------------------------------------------------------------

Transport = Callable[[str, str, dict, Optional[bytes]], "tuple[int, bytes]"]


def urllib_transport(method: str, url: str, headers: dict, body: Optional[bytes]) -> "tuple[int, bytes]":
    """Echter Transport. Netzwerkfehler kommen als OSError (URLError ist eine), HTTP-Fehler als Status."""
    request = urllib.request.Request(url, data=body, method=method, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read()


def _short(text: object, limit: int = 200) -> str:
    return re.sub(r"\s+", " ", str(text or "")).strip()[:limit]


class Api:
    def __init__(self, transport: Transport, tokens: TokenProvider, sleep: Callable[[float], None]):
        self._transport, self._tokens, self._sleep = transport, tokens, sleep

    def request(self, method: str, path: str, params: Optional[dict] = None, body: Optional[dict] = None,
                ok: tuple = (200,)) -> dict:
        """Ein Aufruf. Nur GET wird bei Netzfehlern, 429 und 5xx wiederholt; schreibende Aufrufe nie."""
        if path.startswith("http"):
            if not path.startswith(API_BASE + "/"):
                raise ApiError(0, [("UNSAFE_URL", "Fremde Adresse in einer Paginierung")])
            url = path
        else:
            url = API_BASE + path
        if params:
            url += ("&" if "?" in url else "?") + urllib.parse.urlencode(params)
        data = json.dumps(body).encode("utf-8") if body is not None else None
        attempts = GET_ATTEMPTS if method == "GET" else 1
        for attempt in range(1, attempts + 1):
            headers = {"Authorization": "Bearer " + self._tokens.get(), "Accept": "application/json"}
            if data is not None:
                headers["Content-Type"] = "application/json"
            try:
                status, raw = self._transport(method, url, headers, data)
            except OSError:
                status, raw = 0, b""
            retryable = status == 0 or status == 429 or status >= 500
            if retryable and attempt < attempts:
                self._sleep(5 * attempt)
                continue
            if status in ok:
                try:
                    return json.loads(raw) if raw else {}
                except ValueError:
                    raise ApiError(status, [("INVALID_RESPONSE", "Antwort ist kein JSON")]) from None
            raise ApiError(status, self._error_list(raw))
        raise AssertionError("unreachable")

    @staticmethod
    def _error_list(raw: bytes) -> list[tuple[str, str]]:
        try:
            errors = json.loads(raw).get("errors") or []
        except (ValueError, AttributeError):
            return []
        result = []
        for item in errors:
            if isinstance(item, dict):
                result.append((_short(item.get("code"), 80), _short(item.get("title"))))
        return result

    def get_all(self, path: str, params: Optional[dict] = None) -> "tuple[list, list]":
        """Alle Seiten einer Liste: (data, included)."""
        data: list = []
        included: list = []
        next_url: Optional[str] = path
        first = True
        pages = 0
        while next_url and pages < MAX_PAGES:
            page = self.request("GET", next_url, params if first else None)
            data.extend(page.get("data") or [])
            included.extend(page.get("included") or [])
            next_url = (page.get("links") or {}).get("next")
            first = False
            pages += 1
        return data, included


# --- Konfiguration -----------------------------------------------------------------------------------------------


@dataclass
class Config:
    key_id: str
    issuer_id: str
    key_path: str
    bundle_id: str
    marketing_version: str
    build_number: str
    platforms: list[str]
    group_name: str = ""
    whats_new_file: str = ""
    wait_minutes: float = 45.0


def parse_config(env: "dict[str, str]") -> Config:
    missing = [n for n in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH", "ASC_BUNDLE_ID", "MARKETING_VERSION",
                           "BUILD_NUMBER") if not env.get(n)]
    if missing:
        raise ConfigError("Eingabe fehlt: " + ", ".join(missing))
    platforms = [p.strip() for p in env.get("PLATFORMS", "").split(",") if p.strip()]
    unknown = [p for p in platforms if p not in PLATFORM_LABELS]
    if unknown:
        raise ConfigError("Unbekannte Plattform in PLATFORMS: " + ", ".join(unknown))
    try:
        wait = float(env.get("WAIT_MINUTES") or 45)
    except ValueError:
        wait = 45.0
    return Config(
        key_id=env["ASC_KEY_ID"], issuer_id=env["ASC_ISSUER_ID"], key_path=env["ASC_KEY_PATH"],
        bundle_id=env["ASC_BUNDLE_ID"], marketing_version=env["MARKETING_VERSION"], build_number=env["BUILD_NUMBER"],
        platforms=platforms, group_name=(env.get("TESTFLIGHT_GROUP") or "").strip(),
        whats_new_file=env.get("WHATS_NEW_FILE") or "", wait_minutes=max(wait, 0.0),
    )


def read_whats_new(path: str) -> str:
    """Testhinweise aus der Datei, auf 4000 Zeichen begrenzt; leer, wenn Datei fehlt oder leer ist."""
    if not path or not Path(path).is_file():
        return ""
    text = Path(path).read_text(encoding="utf-8").strip()
    return text[:WHATS_NEW_LIMIT]


# --- Verteilung --------------------------------------------------------------------------------------------------


@dataclass
class BuildInfo:
    id: str
    state: str


@dataclass
class Outcome:
    label: str
    text: str
    hard_error: bool = False
    notes: list[str] = field(default_factory=list)


class Distributor:
    def __init__(self, api: Api, cfg: Config, report: Reporter, sleep: Callable[[float], None],
                 clock: Callable[[], float]):
        self.api, self.cfg, self.report, self.sleep, self.clock = api, cfg, report, sleep, clock

    # App und Gruppe

    def find_app(self) -> str:
        bundle = self.cfg.bundle_id
        try:
            apps, _ = self.api.get_all("/v1/apps", {"filter[bundleId]": bundle, "limit": 200})
        except ApiError as exc:
            if exc.status != 400:
                raise
            # Filtername von Apple nicht angenommen: alle Apps lesen und selbst filtern.
            apps, _ = self.api.get_all("/v1/apps", {"limit": 200})
        for app in apps:
            if (app.get("attributes") or {}).get("bundleId") == bundle:
                self.report.add_secret(app.get("id"))
                return app["id"]
        raise DistributeError("App mit der angegebenen Bundle-ID nicht gefunden (Schlüssel gehört zum richtigen Team?).")

    def select_group(self, app_id: str) -> Optional[str]:
        groups, _ = self.api.get_all(f"/v1/apps/{app_id}/betaGroups", {"limit": 200})
        external = [g for g in groups if (g.get("attributes") or {}).get("isInternalGroup") is False]
        if self.cfg.group_name:
            chosen = [g for g in external if (g.get("attributes") or {}).get("name") == self.cfg.group_name]
            if len(chosen) != 1:
                self.report.warning(
                    "Keine eindeutige externe Gruppe mit dem Namen aus TESTFLIGHT_GROUP gefunden "
                    f"({len(chosen)} Treffer); nichts verteilt.")
                return None
        else:
            chosen = [g for g in external if (g.get("attributes") or {}).get("publicLinkEnabled") is True]
            if len(chosen) != 1:
                self.report.warning(
                    f"{len(chosen)} externe Gruppen mit öffentlichem Link gefunden, erwartet genau eine; nichts "
                    "verteilt. Mit der Variable TESTFLIGHT_GROUP (Gruppenname) eindeutig machen.")
                return None
        self.report.add_secret(chosen[0].get("id"))
        return chosen[0]["id"]

    # Builds

    def fetch_builds(self, app_id: str) -> "dict[str, BuildInfo]":
        cfg = self.cfg
        try:
            builds, included = self.api.get_all("/v1/builds", {
                "filter[app]": app_id, "filter[version]": cfg.build_number,
                "include": "preReleaseVersion", "limit": 50})
        except ApiError as exc:
            if exc.status != 400:
                raise
            # Filter abgelehnt: neueste Builds der App lesen und selbst filtern.
            builds, included = self.api.get_all(f"/v1/apps/{app_id}/builds", {
                "include": "preReleaseVersion", "sort": "-uploadedDate", "limit": 50})
        pre = {i.get("id"): i.get("attributes") or {} for i in included if i.get("type") == "preReleaseVersions"}
        found: dict[str, BuildInfo] = {}
        for build in builds:
            attrs = build.get("attributes") or {}
            if str(attrs.get("version")) != cfg.build_number:
                continue
            rel = ((build.get("relationships") or {}).get("preReleaseVersion") or {}).get("data") or {}
            prv = pre.get(rel.get("id"))
            if not prv or prv.get("version") != cfg.marketing_version or prv.get("platform") not in cfg.platforms:
                continue
            found.setdefault(prv["platform"], BuildInfo(build["id"], str(attrs.get("processingState"))))
            self.report.add_secret(build.get("id"))
        return found

    def wait_for_builds(self, app_id: str) -> "tuple[dict[str, BuildInfo], list[str]]":
        deadline = self.clock() + self.cfg.wait_minutes * 60
        final: dict[str, BuildInfo] = {}
        last_seen: dict[str, str] = {}
        poll_failed = False
        while True:
            try:
                found = self.fetch_builds(app_id)
            except ApiError as exc:
                if exc.status in (401, 403):
                    raise
                if not poll_failed:
                    self.report.warning(f"Abfrage der Builds fehlgeschlagen, wird wiederholt: {exc}")
                    poll_failed = True
                found = {}
            for platform in self.cfg.platforms:
                info = found.get(platform)
                state = info.state if info else "noch nicht gelistet"
                if last_seen.get(platform) != state:
                    last_seen[platform] = state
                    self.report.info(f"{PLATFORM_LABELS[platform]}: Build {state}")
                if info and info.state in DONE_STATES:
                    final[platform] = info
            pending = [p for p in self.cfg.platforms if p not in final]
            if not pending or self.clock() >= deadline:
                return final, pending
            self.sleep(POLL_SECONDS)

    # Einzelschritte je Build

    def set_whats_new(self, build_id: str, text: str) -> bool:
        # Apple legt je Build meist schon einen Eintrag in der Hauptsprache der App an. Alle vorhandenen bekommen
        # denselben Text; nur wenn es keinen gibt, entsteht ein deutscher.
        items, _ = self.api.get_all(f"/v1/builds/{build_id}/betaBuildLocalizations", {"limit": 50})
        existing = [i for i in items if i.get("id")]
        for item in existing:
            self.report.add_secret(item["id"])
            self.api.request("PATCH", f"/v1/betaBuildLocalizations/{item['id']}", ok=(200,), body={
                "data": {"type": "betaBuildLocalizations", "id": item["id"], "attributes": {"whatsNew": text}}})
        if not existing:
            self.api.request("POST", "/v1/betaBuildLocalizations", ok=(201,), body={"data": {
                "type": "betaBuildLocalizations",
                "attributes": {"locale": WHATS_NEW_LOCALE, "whatsNew": text},
                "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}})
        return True

    def external_state(self, build_id: str) -> Optional[str]:
        """`externalBuildState`; wartet kurz, solange Apple noch verarbeitet."""
        deadline = self.clock() + STATE_WAIT_SECONDS
        while True:
            detail = self.api.request("GET", f"/v1/builds/{build_id}/buildBetaDetail")
            state = ((detail.get("data") or {}).get("attributes") or {}).get("externalBuildState")
            if state != "PROCESSING" or self.clock() >= deadline:
                return state
            self.sleep(STATE_POLL_SECONDS)

    def submit_for_review(self, build_id: str) -> None:
        self.api.request("POST", "/v1/betaAppReviewSubmissions", ok=(201,), body={"data": {
            "type": "betaAppReviewSubmissions",
            "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}})

    def add_to_group(self, build_id: str, group_id: str) -> None:
        self.api.request("POST", f"/v1/builds/{build_id}/relationships/betaGroups", ok=(200, 204), body={
            "data": [{"type": "betaGroups", "id": group_id}]})

    def process_build(self, platform: str, build: BuildInfo, group_id: str, whats_new: str) -> Outcome:
        label = PLATFORM_LABELS[platform]
        out = Outcome(label, "")
        parts: list[str] = []

        if whats_new:
            try:
                self.set_whats_new(build.id, whats_new)
                parts.append("Testhinweise gesetzt")
            except ApiError as exc:
                self.report.warning(f"{label}: Testhinweise nicht gesetzt: {exc}")
                parts.append("Testhinweise nicht gesetzt")

        try:
            state = self.external_state(build.id)
        except ApiError as exc:
            self.report.warning(f"{label}: Prüfzustand nicht lesbar: {exc}")
            state = None

        submitted = False          # eingereicht oder schon eingereicht
        retry_submit = False       # Einreichen scheiterte mit 409/422, nach dem Hinzufügen noch einmal versuchen
        skip_group = False
        if state == "READY_FOR_BETA_SUBMISSION":
            try:
                self.submit_for_review(build.id)
                submitted = True
                parts.append("zur Beta-Prüfung eingereicht")
            except ApiError as exc:
                if exc.status in (409, 422):
                    retry_submit = True
                    self.report.info(f"{label}: Einreichen noch nicht möglich ({exc}); nach dem Hinzufügen erneut.")
                else:
                    self.report.warning(f"{label}: Einreichen zur Beta-Prüfung fehlgeschlagen: {exc}")
                    parts.append("nicht eingereicht")
        elif state in ALREADY_SUBMITTED:
            submitted = True
            parts.append(f"schon eingereicht oder freigegeben ({state})")
        elif state == "MISSING_EXPORT_COMPLIANCE":
            self.report.warning(
                f"{label}: Exportkonformität fehlt (MISSING_EXPORT_COMPLIANCE). In App Store Connect beim Build "
                "beantworten bzw. ITSAppUsesNonExemptEncryption im Build prüfen; danach den Job neu starten.")
            parts.append("nicht eingereicht: Exportkonformität fehlt")
        elif state in BLOCKING_STATES:
            self.report.warning(f"{label}: {BLOCKING_STATES[state]} ({state}); weder eingereicht noch hinzugefügt.")
            parts.append(f"übersprungen: {BLOCKING_STATES[state]}")
            skip_group = True
        else:
            self.report.warning(
                f"{label}: Unbekannter oder noch nicht einreichbarer Zustand „{state}“; nicht eingereicht.")
            parts.append(f"nicht eingereicht (Zustand {state})")

        if not skip_group:
            try:
                self.add_to_group(build.id, group_id)
                parts.append("der Gruppe hinzugefügt")
                if retry_submit:
                    try:
                        self.submit_for_review(build.id)
                        parts.append("danach zur Beta-Prüfung eingereicht")
                    except ApiError as exc:
                        self.report.warning(f"{label}: Einreichen zur Beta-Prüfung fehlgeschlagen: {exc}")
                        parts.append("nicht eingereicht")
            except ApiError as exc:
                # Ohne eingereichten Build ist ein Fehler hier erwartbar; mit eingereichtem ist es der Kern des Jobs.
                if submitted:
                    self.report.error(f"{label}: Hinzufügen zur Gruppe fehlgeschlagen: {exc}")
                    out.hard_error = True
                else:
                    self.report.warning(f"{label}: Hinzufügen zur Gruppe fehlgeschlagen: {exc}")
                parts.append("nicht der Gruppe hinzugefügt")
        out.text = "; ".join(parts)
        return out

    # Gesamtlauf

    def run(self) -> int:
        cfg = self.cfg
        if not cfg.platforms:
            self.report.warning("Keine Plattform angegeben (PLATFORMS leer); nichts zu verteilen.")
            return 0
        try:
            app_id = self.find_app()
            group_id = self.select_group(app_id)
        except ApiError as exc:
            self.report.error(f"App Store Connect lehnt den Zugriff ab oder antwortet nicht: {exc}")
            return 1
        except DistributeError as exc:
            self.report.error(str(exc))
            return 1
        if group_id is None:
            self.finish([Outcome("Verteilung", "übersprungen: keine eindeutige externe Gruppe")])
            return 0

        self.report.info(
            f"Warte auf Verarbeitung von Version {cfg.marketing_version}, Build {cfg.build_number} "
            f"({', '.join(PLATFORM_LABELS[p] for p in cfg.platforms)}), höchstens {cfg.wait_minutes:g} Minuten.")
        try:
            final, pending = self.wait_for_builds(app_id)
        except ApiError as exc:
            self.report.error(f"Builds nicht lesbar: {exc}")
            return 1

        whats_new = read_whats_new(cfg.whats_new_file)
        if not whats_new:
            self.report.info("Keine Testhinweise (WHATS_NEW_FILE leer oder fehlt); Schritt übersprungen.")

        outcomes: list[Outcome] = []
        for platform in cfg.platforms:
            label = PLATFORM_LABELS[platform]
            if platform in pending:
                self.report.warning(f"{label}: Build nicht rechtzeitig verarbeitet; nichts verteilt. "
                                    "Job später einzeln neu starten.")
                outcomes.append(Outcome(label, "Zeitgrenze erreicht, Build noch nicht verarbeitet"))
                continue
            build = final[platform]
            if build.state != "VALID":
                self.report.error(f"{label}: Apple meldet den Build als {build.state}.")
                outcomes.append(Outcome(label, f"Build {build.state}", hard_error=True))
                continue
            outcomes.append(self.process_build(platform, build, group_id, whats_new))
        self.finish(outcomes)
        return 1 if any(o.hard_error for o in outcomes) else 0

    def finish(self, outcomes: list[Outcome]) -> None:
        self.report.info("Zusammenfassung:")
        lines = [f"- {o.label}: {o.text}" for o in outcomes]
        for line in lines:
            self.report.info(line)
        self.report.summary = [
            f"### TestFlight-Verteilung, Version {self.cfg.marketing_version} ({self.cfg.build_number})", "", *lines]


def main(env: Optional["dict[str, str]"] = None, transport: Transport = urllib_transport,
         sleep: Callable[[float], None] = time.sleep, clock: Callable[[], float] = time.monotonic,
         wall: Callable[[], float] = time.time, out: Callable[[str], None] = print,
         signer: Callable[[bytes, str], bytes] = openssl_sign) -> int:
    env = dict(os.environ) if env is None else env
    report = Reporter(out)
    try:
        cfg = parse_config(env)
    except ConfigError as exc:
        report.error(str(exc))
        return 1
    for value in (cfg.bundle_id, cfg.key_id, cfg.issuer_id):
        report.add_secret(value)
    tokens = TokenProvider(lambda now: make_jwt(cfg.key_id, cfg.issuer_id, cfg.key_path, now, signer),
                           clock, wall, report)
    try:
        code = Distributor(Api(transport, tokens, sleep), cfg, report, sleep, clock).run()
    except DistributeError as exc:
        report.error(str(exc))
        code = 1
    summary_file = env.get("GITHUB_STEP_SUMMARY")
    if summary_file and report.summary:
        with open(summary_file, "a", encoding="utf-8") as handle:
            # Zeile für Zeile säubern: `clean` entfernt Zeilenumbrüche, die Zusammenfassung braucht sie.
            handle.write("\n".join(report.clean(line) for line in report.summary) + "\n")
    return code


if __name__ == "__main__":
    sys.exit(main())
