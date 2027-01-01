# Schulverwaltung (Schulmodus, Abschnitt A) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Der Betreiber verwaltet in `/admin` Schulen, Rechnungsempfänger und Lizenzen, sieht auf einer Übersicht, was zu tun ist, und meldet sich mit
einem zweiten Faktor an.

**Architecture:** Der bestehende Dienst bekommt ein Paket `schools/` (Datentypen, Regeln, Repository) und neue Routen unter `admin/`. Inhalte liegen als
verschlüsseltes JSON in einer Spalte; nur Kennungen, Daten und Zahlen bleiben für SQL lesbar. Die Startseite `/admin/` wird die Übersicht, die Liste der
Rückmeldungen zieht nach `/admin/feedback`.

**Tech Stack:** Python 3.12, FastAPI, Jinja2, htmx, SQLite, `cryptography` (AES-GCM und TOTP, schon vorhanden), neu `segno` (QR-Code), pytest.

**Spec:** `docs/superpowers/specs/2027-01-01-schulmodus-design.md`, Teil 1. Dieser Plan ist Abschnitt A. Rechnungen (B), Codes, Schulportal,
Funktionsfreigaben und Schul-App (C) und Website (D) bekommen eigene Pläne.

## Global Constraints

- **Start erst nach dem Merge von `feature/website-und-freigabe`.** Dann `origin/main` in `feature/schulmodus` holen. Arbeitskopie: `C:\Dev\tm-schule`.
- Bezeichner englisch, Kommentare und Docstrings deutsch, Texte der Seiten deutsch (ADR-0009). Zeilenlänge 110, `ruff` ohne Befund.
- Migrationen nie ändern, nur anhängen (`db.py`). Vorhandene Daten bleiben unberührt.
- `DATA_KEY` ist Pflicht, sobald es um Schulen geht. Ohne ihn läuft der übrige Dienst weiter wie bisher.
- Der zweite Faktor muss eingerichtet sein, bevor die erste Schule angelegt wird.
- CSP der Verwaltung bleibt: keine Inline-Skripte und -Stile; Bilder nur `'self'` und `data:`. Jede POST-Route trägt `require_csrf` und `AdminSessionDep`
  (Ausnahme: die zwei Anmeldeschritte). Alles funktioniert ohne JavaScript.
- Nur erfundene Daten: `Musterschule`, `Schulträger Musterstadt`, `example.com`. Keine Inhalte in Logs.
- `Design-Takt: Hauptstufe`. Es gelten `admin.css` und die vorhandenen Muster; Q-47 (Aussehen der Verwaltung) ist weiter offen und wird in der
  Abschlussmeldung genannt.
- Keine macOS-Minuten: nur `server/` und Dokumente. Kein Lauf von `ci.yml`.
- **Testläufe:** je Schritt nur die genannte Datei. Den vollen Lauf (rund 30 s) am Ende jedes Tasks, zeitgleich mit `ruff`:
  `uv run pytest -q & uv run ruff check . & wait` in `server/`.

## Entscheidungen und Gründe

- **Abschnitt A ohne Codes.** Ohne Schul-App öffnen Codes nichts, und Apple kann sie ablehnen. Verworfen: das Portal vorab bauen.
- **Inhalt als ein verschlüsseltes JSON** statt je Spalte: Bei wenigen Schulen sortiert und sucht Python. Verworfen: Namen lesbar lassen, um SQL zu nutzen.
- **Eine Lizenz je Schule.** Verlängern ändert das Ende. Die Geschichte steht später in den Rechnungen.
- **Liste der Rückmeldungen zieht um,** weil die Übersicht die Startseite ist. Alte Lesezeichen mit Filter werden umgeleitet.
- **TOTP aus `cryptography`,** keine weitere Abhängigkeit für das Verfahren. Verworfen: Passkeys – sicherer, aber mehr JavaScript und ein eigener Rückweg.
- **Aussperren lässt sich beheben:** zehn Wiederherstellungscodes und ein Kommando im Container.

## Review Focus

1. Der Dienst startet mit Schulen, aber ohne oder mit falschem `DATA_KEY`: Er bricht mit deutscher Meldung ab und ändert nichts (Task 2).
2. Derselbe Code aus der Authenticator-App wird ein zweites Mal benutzt: abgelehnt (Task 3).
3. Die Lizenz endet heute: Sie gilt bis Mitternacht in Berlin, nicht bis Mitternacht UTC (Task 1).
4. Ein beschädigter Datensatz einer Schule: Die Liste bleibt benutzbar und zeigt „[Inhalt beschädigt, nicht lesbar]“ (Task 2).
5. Das Formular hat einen Fehler: Alle Eingaben bleiben stehen, die Meldung steht am Feld (Task 5).

---

## Dateien

| Datei | Aufgabe |
|---|---|
| `server/src/frontstage_service/schools/__init__.py` (neu) | Paket |
| `…/schools/models.py` (neu) | Datentypen, Zustand und Fristen der Lizenz |
| `…/schools/repository.py` (neu) | Lesen und Schreiben, Verschlüsselung |
| `…/schools/forms.py` (neu) | Prüfung der Formulare |
| `…/second_factor.py` (neu) | TOTP, Wiederherstellungscodes, Ablage |
| `…/reset_second_factor.py` (neu) | Kommando zum Zurücksetzen |
| `…/admin/routes_overview.py`, `routes_schools.py`, `routes_settings.py` (neu) | Seiten |
| `…/templates/admin/overview.html`, `schools.html`, `school.html`, `school_form.html`, `billing_form.html`, `settings.html`, `login_code.html` (neu) | Ansichten |
| `db.py`, `deps.py`, `main.py`, `sealing.py`, `admin/auth.py`, `admin/routes_auth.py`, `admin/routes_feedback.py`, `templates/admin/base.html`, `list.html`, `detail.html`, `_table.html`, `static/admin/admin.css` (ändern) | Anbindung |
| `server/tests/test_schools_rules.py`, `test_schools_repository.py`, `test_second_factor.py`, `test_admin_overview.py`, `test_admin_schools.py` (neu) | Tests |

---

### Task 0: Entscheidungen in die Dokumente

**Files:**
- Modify: `docs/PRD.md`, `docs/ARCHITECTURE.md` (`## Area: dienst`), `docs/adr/README.md`, `wiki/Ueberblick.md`, `wiki/Fahrplan.md`, `README.md`
- Create: `docs/adr/0033-schulversion-als-eigene-app-mit-schullizenz.md`, `docs/adr/0034-rechnungen-im-eigenen-dienst.md`

- [ ] **Step 1:** Höchste Nummern auf `origin/main` prüfen: `FR-`, `AK-`, `Q-`, `RISK-`, `docs/adr/`. Abgesprochen mit der Website-Sitzung: ab AK-195, Q-114, ADR-0033.
- [ ] **Step 2:** PRD nach dem Abschnitt „Rückfluss nach der Abnahme“ der Spec. FR-13.2 behält die Nummer, der alte Wortlaut bleibt stehen. Neue Anforderungen
  als Unter-Nummern: unter FR-18 (Schulen und Lizenzen; Übersicht; zweiter Faktor; Rechnungen) und unter FR-13 (Schulportal; Funktionen freigeben; Schul-App).
  Lieferstufe `[MVP]` nur für das, was dieser Plan baut, sonst `[Later]`. Glossar: die sechs Begriffe der Spec und „Funktionsfreigabe“ (`FeatureRelease`).
- [ ] **Step 3:** Neue Fragen: Antwort von Apple zu 3.1.3(c)/4.3(a); Vertrieb am Mac (2.4.5(vi)); Steuerart und Gewerbe; Vertrag zur Auftragsverarbeitung.
- [ ] **Step 4:** ADR-0033 (`one-way`, `area: dienst`) mit den drei App-Wegen, signierter Bestätigung und Funktionsfreigabe; `status: proposed`, bis Apple antwortet.
  ADR-0034 (`one-way`) mit den zwei Rechnungswegen; `status: accepted` (Andreas, 2027-01-01). Beide mit `- Amends: ADR-0015`.
- [ ] **Step 5:** Zeile je Änderung unter `## Changes`; Zahl der Lieferstufen und Tabelle der Abdeckung nachziehen. Abgeleitete Darstellungen im selben Commit.
- [ ] **Step 6:** Commit `docs: Schulmodus in PRD, ADR-0033 und ADR-0034`.

### Task 1: Datentypen und Lizenzregeln

**Files:** Create `schools/__init__.py`, `schools/models.py`; Test `tests/test_schools_rules.py`

**Interfaces – Produces:**

```python
GRACE_DAYS = 30

@dataclass(frozen=True)
class SchoolContent:
    name: str; city: str = ""; state: str = ""          # state: Kürzel nach ISO 3166-2, z. B. "BW", oder leer
    contact_name: str = ""; contact_email: str = ""; note: str = ""

@dataclass(frozen=True)
class BillingContent:
    name: str; address: str; email: str = ""            # address: mehrzeilig
    order_reference: str = ""; route_id: str = ""       # Leitweg-ID
    accepts_electronic: bool = False

@dataclass(frozen=True)
class SchoolLicense:
    seats: int; starts_on: date; ends_on: date          # beide Tage eingeschlossen

@dataclass(frozen=True)
class BillingParty:
    id: UUID; content: BillingContent

@dataclass(frozen=True)
class School:
    id: UUID; content: SchoolContent; billing_party_id: UUID | None; license: SchoolLicense | None
    agreement_on: date | None                           # Vertrag zur Auftragsverarbeitung
    blocked_at: datetime | None; archived_at: datetime | None; damaged: bool = False

class LicenseState(StrEnum):
    none = "none"; upcoming = "upcoming"; active = "active"; grace = "grace"; ended = "ended"; blocked = "blocked"

def license_state(school: School, today: date) -> LicenseState
def default_license_end(start: date) -> date            # der nächste 31. Juli, der Tag selbst zählt
def berlin_today(now: datetime) -> date
```

- [ ] **Step 1: Tests schreiben** (`school(**changes)` baut eine Musterschule mit Lizenz 2026-08-01 bis 2027-07-31)

```python
@pytest.mark.parametrize(("today", "state"), [
    (date(2026, 7, 31), "upcoming"), (date(2026, 8, 1), "active"), (date(2027, 7, 31), "active"),
    (date(2027, 8, 1), "grace"), (date(2027, 8, 30), "grace"), (date(2027, 8, 31), "ended"),
])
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
```

- [ ] **Step 2:** `uv run pytest tests/test_schools_rules.py -q` → FAIL (Modul fehlt).
- [ ] **Step 3:** Umsetzen. `BERLIN` aus `repository.py` verwenden. Sperre geht vor; ohne Lizenz und ohne Sperre `none`.
- [ ] **Step 4:** Derselbe Befehl → PASS. Voller Lauf. Commit `feat(server): Datentypen und Regeln der Schullizenz`.

### Task 2: Speichern, verschlüsselt

**Files:** Create `schools/repository.py`; Modify `db.py` (Migration 4), `sealing.py`, `deps.py`, `crypto.py`; Test `tests/test_schools_repository.py`

**Migration 4** (an `_MIGRATIONS` anhängen):

```sql
CREATE TABLE billing_parties (
    id TEXT PRIMARY KEY, content TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
);
CREATE TABLE schools (
    id TEXT PRIMARY KEY, content TEXT NOT NULL,
    billing_party_id TEXT REFERENCES billing_parties (id),
    seats INTEGER, starts_on TEXT, ends_on TEXT,
    agreement_on TEXT, blocked_at TEXT, archived_at TEXT,
    created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
    CHECK ((seats IS NULL) = (starts_on IS NULL) AND (seats IS NULL) = (ends_on IS NULL)),
    CHECK (seats IS NULL OR seats BETWEEN 1 AND 1000),
    CHECK (ends_on IS NULL OR ends_on >= starts_on)
);
CREATE INDEX idx_schools_billing_party ON schools (billing_party_id);
CREATE TABLE second_factor (
    id INTEGER PRIMARY KEY CHECK (id = 1), secret TEXT NOT NULL, last_step INTEGER NOT NULL, confirmed_at TEXT NOT NULL
);
CREATE TABLE recovery_codes (digest TEXT PRIMARY KEY, used_at TEXT) WITHOUT ROWID;
```

**Interfaces – Produces:**

```python
# crypto.py
def school_context(school_id: UUID | str) -> str          # "school:<id>:content"
def billing_context(party_id: UUID | str) -> str          # "billing:<id>:content"

class SchoolRepository:
    def __init__(self, connection, clock, cipher: ContentCipher) -> None
    def list_schools(self, *, archived: bool = False) -> list[School]   # nach Name, Groß/Klein egal; Beschädigte am Ende
    def get_school(self, school_id: UUID) -> School | None
    def create_school(self, content: SchoolContent) -> School
    def update_school(self, school_id: UUID, content: SchoolContent) -> None
    def set_license(self, school_id: UUID, license: SchoolLicense) -> None
    def set_agreement(self, school_id: UUID, day: date | None) -> None
    def set_blocked(self, school_id: UUID, blocked: bool) -> None
    def set_archived(self, school_id: UUID, archived: bool) -> None
    def delete_school(self, school_id: UUID) -> None
    def set_billing_party(self, school_id: UUID, party_id: UUID | None) -> None
    def list_billing_parties(self) -> list[BillingParty]
    def get_billing_party(self, party_id: UUID) -> BillingParty | None
    def create_billing_party(self, content: BillingContent) -> BillingParty
    def update_billing_party(self, party_id: UUID, content: BillingContent) -> None
    def delete_billing_party(self, party_id: UUID) -> None                # sqlite3.IntegrityError, solange eine Schule darauf zeigt

# deps.py
def get_school_repository(request) -> Iterator[SchoolRepository | None]   # None ohne DATA_KEY
SchoolRepositoryDep
```

- [ ] **Step 1: Tests schreiben**

```python
def test_round_trip_and_nothing_readable_on_disk(repo, data_dir):
    school = repo.create_school(SchoolContent(name="Musterschule Zitronenfalter", contact_email="kontakt@example.com"))
    assert repo.get_school(school.id) == school
    raw = b"".join(p.read_bytes() for p in data_dir.glob("frontstage.sqlite3*"))
    assert b"Zitronenfalter" not in raw and b"kontakt@example.com" not in raw

def test_sorted_by_name_ignoring_case(repo):         # "beta", "Alpha" → ["Alpha", "beta"]
def test_shared_billing_party_cannot_be_deleted(repo):
    with pytest.raises(sqlite3.IntegrityError): repo.delete_billing_party(party.id)
def test_damaged_school_is_listed(repo):             # content durch "fsv1:AAAA" ersetzen → damaged is True, name == UNREADABLE
def test_moved_content_does_not_open(repo):          # content zweier Schulen tauschen → beide damaged
def test_archived_are_listed_separately(repo):
def test_block_and_unblock(repo, clock):             # blocked_at == clock.now, danach None

@pytest.mark.parametrize("data_key", [None, OTHER_KEY])
def test_start_refused_when_only_schools_are_sealed(settings_with_school, data_key):
    with pytest.raises(SettingsError, match="DATA_KEY"):
        create_app(replace(settings_with_school, data_key=data_key))

def test_existing_database_is_migrated(tmp_path):    # Datenbank auf Version 3 mit einer Rückmeldung → nach connect() Version 4, Rückmeldung da
```

- [ ] **Step 2:** `uv run pytest tests/test_schools_repository.py -q` → FAIL.
- [ ] **Step 3:** Umsetzen. JSON aus `dataclasses.asdict`, unbekannte Schlüssel beim Lesen übergehen. `sealing._sealed_values` liefert zusätzlich je einen Versuch für
  `schools.content`, `billing_parties.content` und `second_factor.secret` (Kontext `"second_factor:secret"`); die Meldungen bleiben.
- [ ] **Step 4:** PASS. Voller Lauf; `test_crypto.py` bleibt unverändert grün. Commit `feat(server): Schulen und Rechnungsempfänger verschlüsselt speichern`.

### Task 3: Zweiter Faktor

**Files:** Create `second_factor.py`, `reset_second_factor.py`, `admin/routes_settings.py`, `templates/admin/settings.html`, `templates/admin/login_code.html`;
Modify `admin/auth.py`, `admin/routes_auth.py`, `deps.py`, `main.py`, `pyproject.toml` (`segno`), `templates/admin/base.html`; Test `tests/test_second_factor.py`

**Interfaces – Produces:**

```python
class SecondFactor:
    def __init__(self, connection, clock, cipher: ContentCipher, session_secret: str) -> None
    def is_enabled(self) -> bool
    def enable(self, secret: bytes, code: str) -> list[str] | None   # zehn Codes "XXXX-XXXX"; None bei falschem Code
    def verify(self, code: str) -> bool                              # TOTP oder Wiederherstellungscode
    def renew_recovery_codes(self) -> list[str]
    def disable(self) -> None

def new_secret() -> bytes                                            # 20 Byte
def provisioning_uri(secret: bytes) -> str                           # Aussteller "Frontstage", Konto "Verwaltung"
```

**Regeln:** TOTP mit SHA-1, 6 Stellen, 30 s (`cryptography.hazmat.primitives.twofactor.totp.TOTP`), ein Schritt Abweichung vor und zurück. Angenommen wird nur ein
Schritt größer als `last_step`, gespeichert mit `UPDATE … WHERE last_step < ?` und geprüfter Zeilenzahl, damit zwei gleichzeitige Anfragen nicht beide
durchkommen. Wiederherstellungscodes: Alphabet `REFERENCE_ALPHABET`, gespeichert als HMAC-SHA256 mit `session_secret`, einmal gültig.

**Ablauf der Anmeldung:** Passwort richtig und Faktor aktiv → nur `session["pending_at"]` setzen, 303 auf `/admin/login/code?next=…`. `is_logged_in` bleibt dabei falsch.
Nach fünf Minuten verfällt der Zwischenstand. Richtiger Code → `start_session`. Fehlversuche zählt `app.state.second_factor_limiter`: fünf in zehn Minuten über alle
Absender (Schlüssel `"*"`; hierher kommt nur, wer das Passwort kennt). Einschalten und Ausschalten erneuern `session_generation`; die eigene Sitzung startet neu.

**Einrichten:** `/admin/settings` zeigt QR-Code (`segno`, SVG als `data:`-Bild) und den Schlüssel zum Abtippen. Der Schlüssel liegt bis zur Bestätigung nur
verschlüsselt in der Sitzung (das Cookie ist signiert, aber lesbar). Die zehn Codes erscheinen genau einmal. Ausschalten verlangt Passwort und Code.

- [ ] **Step 1: Tests schreiben**

```python
def test_login_needs_code_once_enabled(client):      # nach dem Passwort: 303 auf /admin/login/code, /admin/ weiter 303; nach dem Code 200
def test_same_code_twice_is_rejected(factor):
    assert factor.verify(code) is True
    assert factor.verify(code) is False
def test_one_step_drift_is_accepted(factor, clock):  # Code von vor 30 s ja, von vor 90 s nein
def test_recovery_code_works_once(factor):           # auch klein geschrieben und ohne Bindestrich
def test_pending_login_expires(client, clock):       # nach 6 Minuten führt der Code auf /admin/login
def test_five_wrong_codes_lock(client):              # sechster Versuch 429, auch mit richtigem Code
def test_enabling_ends_other_sessions(app):          # zweiter Client ist abgemeldet, der eigene nicht
def test_secret_is_neither_in_cookie_nor_database(client, data_dir):
def test_settings_without_data_key_explains(client): # 200, "DATA_KEY" im Text, kein Formular
def test_login_without_factor_is_unchanged(client):
def test_reset_command_disables(data_dir, monkeypatch, capsys):
```

- [ ] **Step 2:** `uv run pytest tests/test_second_factor.py -q` → FAIL.
- [ ] **Step 3:** `uv add segno`, umsetzen. `python -m frontstage_service.reset_second_factor` löscht beide Tabelleninhalte und druckt „Zweiter Faktor ausgeschaltet.“
  Die Navigation bekommt „Einstellungen“ (`nav == "settings"`).
- [ ] **Step 4:** PASS, dazu `tests/test_admin_auth.py` und `tests/test_hardening.py` unverändert grün. Voller Lauf. Commit `feat(server): zweiter Faktor für die Verwaltung`.

### Task 4: Übersicht und Umzug der Rückmeldungen

**Files:** Create `admin/routes_overview.py`, `templates/admin/overview.html`; Modify `admin/routes_feedback.py`, `base.html`, `list.html`, `detail.html`, `_table.html`, `main.py`;
Test `tests/test_admin_overview.py`, angepasst `test_admin_feedback.py`, `test_admin_usage.py`, `test_export.py`, `test_crypto.py`, `test_hardening.py`, `test_concurrency.py`

**Interfaces – Produces:** `GET /admin/` Übersicht; `GET /admin/feedback` Liste mit denselben Parametern. Navigation: **Übersicht · Schulen · Rückmeldungen ·
Nutzung · Einstellungen** (`nav`: `overview`, `schools`, `feedback`, `usage`, `settings`). „Rechnungen“ kommt mit Abschnitt B; kein toter Menüpunkt.

- [ ] **Step 1: Tests schreiben**

```python
def test_overview_lists_open_work(admin, repo):
    # Lizenz endet in 30 Tagen → "endet am 30.01.2027"; in 31 Tagen → nicht genannt; im Nachlauf → "abgelaufen am …"
    # zwei neue Rückmeldungen → Link /admin/feedback?status=new mit "2 neue Rückmeldungen"
def test_archived_and_blocked_schools_are_not_listed(admin, repo):
def test_empty_overview_says_so(admin):              # "Nichts zu erledigen."
def test_overview_asks_for_second_factor(admin):     # ohne Faktor: Hinweis mit Link auf /admin/settings
def test_old_filter_links_redirect(admin):
    r = admin.get("/admin/?status=new&page=2")
    assert r.status_code == 303 and r.headers["location"] == "/admin/feedback?status=new&page=2"
def test_overview_works_without_data_key(admin_without_key):   # 200, Schulen fehlen, Rückmeldungen da
```

- [ ] **Step 2:** `uv run pytest tests/test_admin_overview.py -q` → FAIL.
- [ ] **Step 3:** Umsetzen. Umgeleitet wird nur, wenn einer der Parameter `kind, status, since, until, page, deleted` vorkommt. `page_url`, Formularziele, „Filter zurücksetzen“,
  die Brotkrume in `detail.html` und die Umleitung nach dem Löschen zeigen auf `/admin/feedback`. Die Ausfuhrpfade `/admin/export.*` bleiben.
- [ ] **Step 4:** Bestehende Tests nur im Pfad anpassen, keine Zusicherung abschwächen. Voller Lauf → PASS. Commit `feat(server): Übersicht als Startseite der Verwaltung`.

### Task 5: Schulen, Rechnungsempfänger und Lizenz bearbeiten

**Files:** Create `schools/forms.py`, `admin/routes_schools.py`, `templates/admin/schools.html`, `school.html`, `school_form.html`, `billing_form.html`;
Modify `main.py`, `admin.css`; Test `tests/test_admin_schools.py`

**Interfaces – Produces:**

```python
def parse_school(form: Mapping[str, str]) -> tuple[SchoolContent | None, dict[str, str]]     # Fehler: Feldname → Meldung
def parse_billing(form) -> tuple[BillingContent | None, dict[str, str]]
def parse_license(form) -> tuple[SchoolLicense | None, dict[str, str]]
```

| Route | Wirkung |
|---|---|
| `GET /admin/schools` (`?archived=1`) | Tabelle: Name, Ort, Codes, Lizenzende, Zustand |
| `GET, POST /admin/schools/new` | anlegen |
| `GET /admin/schools/{id}` | Detail wie in der Spec skizziert, ohne Vorgänge und Codes |
| `GET, POST /admin/schools/{id}/edit` · `/license` · `/billing` | bearbeiten; `/billing` wählt einen vorhandenen Empfänger oder legt einen an |
| `POST /admin/schools/{id}/agreement` · `/block` · `/unblock` · `/archive` · `/restore` | Vertragsdatum, Sperre, Archiv |
| `GET, POST /admin/schools/{id}/delete` | Bestätigungsseite nach dem Muster `delete.html`; in B kommt „nur ohne Rechnung“ dazu |
| `GET, POST /admin/billing/{id}/edit` | Empfänger ändern; die Seite nennt alle Schulen, die ihn benutzen |

**Prüfregeln:** Name und (beim Empfänger) Anschrift sind Pflicht, sonst „Bitte ausfüllen.“ Längen: Namen und Orte 200, Anschrift 1000, Notiz 5000 Zeichen. E-Mail: genau ein `@`,
kein Leerraum, Punkt im hinteren Teil. Bundesland: eines der 16 Kürzel oder leer. Leitweg-ID: `^[0-9]{2,12}(-[A-Za-z0-9]{1,30})?-[0-9]{2}$`. Codes: 1 bis 1000. Ende nicht vor Beginn.
Zeilenumbrüche werden zu `\n`, Leerraum am Rand entfällt.

**Zustände in der Anzeige:** keine Lizenz · beginnt am … · gültig bis … · Nachlauf bis … · abgelaufen am … · gesperrt. Immer als Text, nie nur als Farbe.

- [ ] **Step 1: Tests schreiben**

```python
def test_create_requires_second_factor(admin_without_factor):    # GET und POST /new → 303 auf /admin/settings
def test_without_data_key_page_explains(admin_without_key):      # 200, "DATA_KEY", kein Anlegen
def test_create_edit_and_show(admin):
def test_errors_keep_input(admin):
    r = post(admin, "/admin/schools/new", name="", city="Musterstadt", contact_email="falsch")
    assert r.status_code == 422 and 'value="Musterstadt"' in r.text and r.text.count('aria-invalid="true"') == 2
def test_license_defaults(admin):                                # Uhr 2027-01-01: Beginn 2027-01-01, Ende 2027-07-31 vorbelegt
def test_license_end_before_start_is_rejected(admin):
def test_billing_party_shared_by_two_schools(admin):             # Änderung erscheint bei beiden
@pytest.mark.parametrize("route_id", ["04011000-12345-03", "99-12", ""])
def test_route_id_accepted(route_id): ...
@pytest.mark.parametrize("route_id", ["1-12", "04011000", "04011000-ü-03"])
def test_route_id_rejected(route_id): ...
def test_block_shows_state_and_can_be_undone(admin):
def test_delete_needs_confirmation(admin):                       # GET löscht nie
def test_input_is_escaped(admin):                                # Name "<script>x</script>"
@pytest.mark.parametrize("path", SCHOOL_POST_PATHS)
def test_posts_need_session_and_csrf(client, path): ...          # ohne Sitzung 303 oder 403, ohne Token 403, nichts geändert
def test_unknown_school_is_404(admin):
def test_school_names_never_reach_the_log(admin, caplog):
```

- [ ] **Step 2:** `uv run pytest tests/test_admin_schools.py -q` → FAIL.
- [ ] **Step 3:** Umsetzen. Fehlerhafte Formulare antworten mit 422 und derselben Seite. Erfolg immer 303 auf die Detailseite. Leere Liste: „Noch keine Schule.“ mit „Schule anlegen“.
  Sperren fragt auf der Detailseite mit einem Satz nach der Folge: „Alle Lehrkräfte dieser Schule verlieren die bezahlten Funktionen, sobald die Schul-App ausgeliefert ist.“
- [ ] **Step 4:** PASS, voller Lauf. Commit `feat(server): Schulen, Rechnungsempfänger und Lizenzen verwalten`.

### Task 6: Betrieb, Sicht- und Sicherheitsprüfung

**Files:** Modify `server/README.md`, `docs/ARCHITECTURE.md`, `docs/release/pruefliste.md`; Create `docs/sessions/<Datum>.md`

- [ ] **Step 1:** README: `DATA_KEY` ist Pflicht für Schulen; zweiten Faktor einrichten und zurücksetzen (`docker exec frontstage-service python -m
  frontstage_service.reset_second_factor`); `DATA_KEY` muss im Dockhand-Stack gesetzt sein (offen seit 2026-12-31).
- [ ] **Step 2:** Dienst lokal mit erfundenen Daten starten, mit `webapp-testing` bei 390 und 1440 px durchgehen: Faktor einrichten, Schule anlegen, Fehler im Formular, Lizenz, Sperre,
  Übersicht; einmal nur mit Tastatur und einmal ohne JavaScript. Bilder ansehen, keine Scrollleiste quer.
- [ ] **Step 3:** `/security-review` über den Zweig, dazu `/code-review`. Befunde beheben, jede gemeldete Stelle selbst ansehen.
- [ ] **Step 4:** Voller Lauf und `ruff` gleichzeitig. Pull Request; `server.yml` muss grün sein. Nach dem Ausrollen `/healthz` und die Anmeldung prüfen.

**Abnahme:** Andreas richtet den zweiten Faktor ein, legt eine erfundene Schule samt Empfänger und Lizenz an, sperrt und entsperrt sie und sieht sie in der Übersicht.

## Was danach kommt

- **B Rechnungen:** eigener Plan. Vorher nötig: Steuerart, Absenderangaben, Ziel der Sicherung. Der Dienst hat im Stack keinen Weg nach außen
  (`edge` ist `internal`); E-Mail-Versand und Sicherung brauchen dafür eine bewusste Änderung am Netz.
- **C Codes, Portal, Funktionsfreigaben, Schul-App:** nach der Antwort von Apple.
