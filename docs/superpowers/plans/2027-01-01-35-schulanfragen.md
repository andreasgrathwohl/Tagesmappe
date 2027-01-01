# Schulanfragen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eine Schule meldet sich auf der Website mit einer unverbindlichen Anfrage; der Betreiber macht daraus in der Verwaltung mit einem Schritt Schule und Rechnungsempfänger.

**Architecture:** Neues Teilpaket `school_requests/` (Regeln, Ablage, öffentliche Seite) neben `schools/`. Die öffentliche Seite ist eine eigene Route vor dem statischen Mount der Startseite. Ablage verschlüsselt wie bei Schulen (`ContentCipher`), Annehmen nutzt `SchoolRepository` in einer Transaktion.

**Tech Stack:** Python 3.12, FastAPI, Jinja2, SQLite, pytest, ruff.

**Spec:** Absatz „Registrierung“ in `docs/superpowers/specs/2027-01-01-schulmodus-design.md` (Task 4 trägt ihn nach; bis dahin gilt „Entscheidungen“ hier). Auftrag von Andreas, 2027-01-01: „Und Schul Registrierung, meine admin Seite überarbeiten…“

## Global Constraints

- Bezeichner englisch nach Glossar, Kommentare und Oberfläche deutsch; neu im Glossar: „Schulanfrage“ = `SchoolRequest`.
- Nur erfundene Daten (Musterschule, Schulträger Musterstadt, `example.com`). Nichts aus einer Anfrage in Logs, Location-Kopfzeilen, Dateinamen.
- CSP ohne Inline-Skripte und -Stile; alles geht ohne JavaScript; Zeilen bis 110 Zeichen; `ruff check` und `ruff format --check` sauber.
- Migration 6 in `_MIGRATIONS` (`server/src/frontstage_service/db.py`; 5 ist seit PR #121 ausgeliefert und wird nie mehr geändert), nur additiv. Pfade ohne Präfix liegen unter `server/src/frontstage_service/`. Gleiche Muster für Fehler am Feld, Bestätigungsseiten, CSRF, zweiten Faktor wie in `admin/routes_orders.py`.
- `server/landing/`: nur die unten genannten Stellen; Wortlaut ist mit der Abo-Sitzung abgestimmt. Nicht `Frontstage/`, nicht `ci.yml`.

## Entscheidungen

- **Anfrage statt Konto.** Die Schule bekommt keinen Zugang; sie schickt ein Formular. Zugang gibt es erst mit dem Schulportal (Abschnitt C). Ersetzt das Nicht-Ziel „keine Selbstregistrierung“; Online-Bezahlung bleibt ausgeschlossen.
- **Standard aus.** Schalter in der Verwaltung („Anfragen annehmen“), nur mit `DATA_KEY` und zweitem Faktor einschaltbar. Aus: `/schule/anfrage/` antwortet 404, `/schule/` zeigt den bisherigen Satz, der Datenschutz-Abschnitt fehlt. Grund: Andreas liest den Rechtstext zuerst (Q-44). Verworfen: Umgebungsvariable, weil sie einen neuen Stack-Lauf braucht.
- **Keine automatische Mail an die angegebene Adresse**, sonst ließe sich das Formular als Mailschleuder benutzen. Die Bestätigung steht auf der Seite.
- **Löschen:** sechs Monate nach dem letzten Kontakt (`last_contact_on`, anfangs der Eingang) automatisch im täglichen Aufräumlauf. Ablehnen löscht sofort. Nach dem Annehmen wird die Anfrage gelöscht; die Schule merkt sich den Kontakttag, und die Übersicht meldet sie 30 Tage vor Ablauf, solange weder Auftrag noch Lizenz da ist.
- **Angenommene Schule ohne Bestellung:** Die Übersicht meldet sie ab 30 Tage vor Ablauf und danach als überfällig; gelöscht wird von Hand. Verworfen: automatisch löschen, weil inzwischen von Hand Ergänztes verloren ginge. Kosten: Die Frist hängt an Andreas.
- **Datenschutz-Seite folgt dem, was wirklich läuft.** Bedingte Abschnitte wie `data-legal-optional` in `legal.py`, drei Bedingungen: `requests` (Anfragen eingeschaltet), `schools` (`DATA_KEY` gesetzt), `backup` (`BACKUP_DIR` und `DATA_KEY` gesetzt). Die Vorschau in den Einstellungen zeigt alle drei, damit Andreas den ganzen Text vorher liest. Grund: `docs/release/pruefliste.md` Abschnitt 22 sperrt `BACKUP_DIR`, bis die Seite Sicherungen nennt.
- **Die öffentliche Seite setzt kein Cookie** (die Datenschutz-Seite verspricht das). Deshalb kein CSRF-Token aus der Sitzung, sondern Prüfung von `Sec-Fetch-Site`/`Origin`.
- **Datensparsam:** kein Telefon, kein Bundesland-Zwang, keine IP-Adresse in der Datenbank.

## Review Focus

1. Zwei gleichzeitige Klicks auf „Annehmen“ → genau eine Schule, ein Empfänger.
2. Bot füllt das versteckte Feld oder schickt 100 Anfragen → nichts gespeichert, Seite bleibt höflich, Grenze greift.
3. Lange oder unsichtbare Zeichen, Emoji, Umbrüche in einzeiligen Feldern → Meldung am Feld, Eingaben bleiben stehen.
4. Ausschalten, während jemand das Formular offen hat → verständliche Seite, nichts gespeichert, kein 500.
5. Wiederholtes Absenden (Neuladen, Doppelklick) → eine Anfrage.

---

### Task 1: Regeln und Ablage

**Files:** Create `school_requests/{__init__,models,forms,repository}.py`; Modify `db.py` (Migration 6), `crypto.py`, `sealing.py`, `deps.py`, `main.py` (`run_purge`), `schools/models.py`, `schools/repository.py`; Test `tests/test_school_requests.py`

```sql
CREATE TABLE school_request_settings (id INTEGER PRIMARY KEY CHECK (id = 1), is_open INTEGER NOT NULL DEFAULT 0 CHECK (is_open IN (0, 1)));
CREATE TABLE school_requests (id TEXT PRIMARY KEY, content TEXT NOT NULL, created_at TEXT NOT NULL, last_contact_on TEXT NOT NULL);
ALTER TABLE schools ADD COLUMN request_contact_on TEXT;
```

**Interfaces – Produces:**

```python
@dataclass(frozen=True) class RequestContent: school_name; city; contact_name; contact_email; seats: int; billing: BillingContent | None; message: str = ""
@dataclass(frozen=True) class SchoolRequest: id: UUID; content: RequestContent | None; created_at: datetime; last_contact_on: date   # None = beschädigt
RETENTION_MONTHS = 6; MAX_OPEN_REQUESTS = 200; MAX_MESSAGE = 1000
def parse_request(form: Mapping[str, str]) -> tuple[RequestContent | None, dict[str, str]]
class SchoolRequestRepository:   # (connection, clock, cipher); SchoolRequestRepositoryDep: None ohne DATA_KEY
    is_open() -> bool; set_open(bool); add(request_id: UUID, RequestContent) -> bool   # False: voll; gleiche Id mit gleichem Inhalt: True ohne zweiten Eintrag
    list() -> list[SchoolRequest]; get(id); count() -> int   # count ohne Entschlüsseln
    touch(id, day: date); delete(id) -> bool; accept(id) -> UUID | None   # Schule + Empfänger + Zuordnung in EINER Transaktion, None: schon weg
    delete_expired(today: date) -> int
```

`accept`: `SchoolContent(name, city, contact_name, contact_email, note=message)`, Empfänger aus `billing` oder nicht angelegt, wenn die Anschrift fehlt; `request_contact_on = last_contact_on`. Zahl der Codes landet in der Notiz („Angefragt: 40 Codes“). Leitweg-ID, PLZ und druckbare Zeichen prüfen dieselben Funktionen wie `schools/forms.py`.

- [ ] **Step 1: Tests:** Rundlauf verschlüsselt (kein Klartextname in der Datei), falscher Schlüssel verhindert den Start; Review Focus 1, 3, 5; Grenze 200; `delete_expired` löscht am Tag nach sechs Monaten, nicht am Tag selbst, auch zum Monatsende (31.08. → 28.02.); `touch` verschiebt; Migration mit Bestand gleich frischem Schema.
- [ ] **Step 2–4:** rot, umsetzen, grün. **Step 5:** voller Lauf, Commit `feat(server): Schulanfragen speichern und annehmen`.

### Task 2: Öffentliche Seite

**Files:** Create `school_requests/routes.py`, `templates/public/school_request.html`, `templates/public/school_request_done.html`; Modify `main.py` (Router vor dem Mount, Limiter), `admin/body_limit.py` (auch `/schule/anfrage/`, 32 KB), `legal.py` (bedingte Abschnitte), `landing/schule/index.html`, `landing/datenschutz/index.html`, `landing/assets/site.css` (Formularfelder), danach `tools/build_guide.py` einmal laufen lassen; Test `tests/test_school_request_page.py`

`/schule/` bekommt wie `/datenschutz/` in `main.py` eine eigene Route, die die Fassung wählt (bisher liefert sie `app.frontend`; Nachbarn wie `/schule/frontstage-datenblatt.pdf` müssen weiter gehen).
`GET /schule/anfrage/` Formular, `POST` → 303 auf `/schule/anfrage/gesendet/`. `/schule/anfrage` → 308. Felder: Name der Schule*, Ort*, Ansprechperson*, E-Mail*, Zahl der Lehrkräfte* (1–1000), Rechnungsempfänger (leer = später klären): Name, Zusatz, Straße, PLZ, Ort, Leitweg-ID, Häkchen „Rechnung per E-Mail ist in Ordnung“; Nachricht (höchstens 1000 Zeichen, „Bitte keine Namen von Schülerinnen und Schülern.“).
Oben: „Die Anfrage ist unverbindlich. Die Fassung für Schulen ist in Vorbereitung; wir melden uns per E-Mail.“ Preise als Tabelle aus der eingestellten Staffel (`get_pricing`), „je Lehrkraft und Schuljahr, netto, zuzüglich Umsatzsteuer, falls sie anfällt“. Link auf `/datenschutz/#schulanfrage`.
Schutz: `school_request_limiter` je Absender 3 je Stunde und 10 je Tag, zusammen 50 je Stunde; verstecktes Feld `website` (beschriftet „Bitte leer lassen“) → Danke-Seite ohne Speichern; `Sec-Fetch-Site`/`Origin` fremd → 403; Einmal-Kennung im Formular; `Cache-Control: no-store`. Nur gespeicherte Anfragen zählen auf die Gesamtgrenze.
Wortlaut `/schule/` (eingeschaltet): „Eine Fassung für Schulen ist in Vorbereitung. Hat deine Schule Interesse, stell eine unverbindliche Anfrage: Anfrage für Schulen.“ Er ersetzt in `landing/schule/index.html:57` nur „Eine Fassung für Schulen gibt es noch nicht. Hast du Interesse daran, schreib uns; die Adresse steht im Impressum.“ Der Satz zu Abo und Einmalkauf bleibt, ausgeschaltet bleibt alles wie heute.
Wortlaut Datenschutz, `id="schulanfrage"`: „Stellst du eine Anfrage für deine Schule, speichern wir Name und Ort der Schule, Ansprechperson, E-Mail-Adresse, Zahl der Lehrkräfte, Rechnungsanschrift und deine Nachricht. Wir brauchen die Angaben, um die Anfrage zu beantworten und ein Angebot vorzubereiten (Art. 6 Abs. 1 lit. b und f DSGVO). Wir speichern sie verschlüsselt. Kommt keine Bestellung zustande, löschen wir sie spätestens sechs Monate nach dem letzten Kontakt. Kommt eine Bestellung zustande, gelten die gesetzlichen Aufbewahrungsfristen.“ Dazu „Bei uns kommt nur an, was du selbst als Rückmeldung oder als Anfrage abschickst.“ (`landing/datenschutz/index.html:33`, nur eingeschaltet; die Löschfrist von zwölf Monaten im selben Listenpunkt gilt dann ausdrücklich für Rückmeldungen). Der Satz „Es gibt kein Formular und keine Anmeldung.“ (Abschnitt „Diese Seite“) heißt eingeschaltet „Ein Formular gibt es nur für die Anfrage von Schulen, eine Anmeldung nicht.“
Abschnitt `schools`: „Bestellt deine Schule bei uns, speichern wir die Angaben zur Schule, zur Ansprechperson und zum Rechnungsempfänger, dazu Aufträge, Rechnungen und Zahlungen. Wir brauchen sie für den Vertrag und für unsere Pflichten bei Steuer und Buchführung (Art. 6 Abs. 1 lit. b und c DSGVO). Wir speichern sie verschlüsselt. Rechnungen bewahren wir so lange auf, wie das Gesetz es verlangt, danach löschen wir sie.“ Vorher gegen die Frist im Code prüfen (`invoices/`).
Abschnitt `backup`: „Wir sichern unsere Datenbank verschlüsselt. Was wir löschen, verschwindet aus den Sicherungen nach 30 Tagen, an denen gesichert wurde.“ Die Seite darf danach an keiner anderen Stelle sofortiges, vollständiges Löschen versprechen.

- [ ] **Step 1: Tests:** ausgeschaltet (404, alter Satz, kein Abschnitt) und eingeschaltet; Absenden speichert genau eine; Fehler am Feld mit erhaltenen Eingaben und 422; Review Focus 2, 4, 5; keine Antwort setzt ein Cookie; jede der drei Bedingungen einzeln an und aus; zu großer Rumpf 413, Datei 415; ohne `DATA_KEY` 404; CSP-Kopf, keine Inline-Skripte; kein Inhalt im Log; die übrigen Seiten der Startseite unverändert.
- [ ] **Step 2–4:** rot, umsetzen, grün; im Browser ansehen (1440 und 390, hell und dunkel). **Step 5:** voller Lauf, Commit `feat(server): Anfrageformular für Schulen`.

### Task 3: Verwaltung

**Files:** Create `admin/routes_school_requests.py`, Vorlagen `school_requests.html`, `school_request.html`, `school_request_accept.html`, `school_request_reject.html`; Modify `main.py`, `routes_overview.py`, `routes_settings.py`, `settings.html`, `schools.html`, `base.html`, `templating.py`; Test `tests/test_admin_school_requests.py`

`/admin/requests` (Liste, älteste zuerst; erreichbar aus „Schulen“ und der Übersicht, kein eigener Navigationspunkt), `/admin/requests/{id}` mit Hauptaktion „Schule anlegen“, daneben „Ablehnen …“, dazu „Heute Kontakt gehabt“ und die E-Mail-Adresse als `mailto:`-Link. Bestätigungsseite nennt, was angelegt wird, und warnt bei gleichnamiger Schule oder gleichnamigem Empfänger mit Link. Danach Weiterleitung auf die neue Schule mit „Angelegt. Nächster Schritt: Rechnung erstellen“, Codes vorbelegt (`orders/new?seats=40`).
Übersicht: „N Anfragen von Schulen“ ganz oben; Schulen aus Anfragen ohne Auftrag und Lizenz ab 30 Tage vor Ablauf: „Daten löschen oder Kontakt eintragen“. Zähler am Punkt „Schulen“. Einstellungen: Abschnitt „Anfragen von Schulen“ mit Stand, Vorschau des Datenschutz-Textes und Schalter; Einschalten verlangt das Häkchen „Ich habe den Datenschutz-Text gelesen“.

- [ ] **Step 1: Tests:** ganzer Weg Formular → Übersicht → Schule anlegen → Auftrag mit 40 Codes; Doppelklick; beschädigte Anfrage lässt sich nur ablehnen; Ablehnen löscht; GET ändert nie; CSRF und zweiter Faktor; Schalter ohne Häkchen 422, ohne `DATA_KEY` erklärt; Hinweis an den Grenztagen.
- [ ] **Step 2–4:** rot, umsetzen, grün; im Browser ansehen. **Step 5:** voller Lauf, Commit `feat(server): Schulanfragen in der Verwaltung`.

### Task 4: Dokumente

**Files:** Modify `docs/PRD.md` (FR-18.9 `[MVP]`, Glossar, Nicht-Ziel, Q-44 ergänzt, Nicht-Ziel in Zeile „Buchhaltung: …“, Abnahmekriterien ab AK-214, Rückverfolgungstabelle, Changes), `docs/ARCHITECTURE.md`, `docs/superpowers/specs/2027-01-01-schulmodus-design.md`, `DESIGN.md` nur bei neuem Muster, `wiki/Fahrplan.md`, `server/README.md`, `docs/release/pruefliste.md` (Text lesen, dann einschalten; Abschnitt 22: Sperre von `BACKUP_DIR` wird zu „Text in der Vorschau lesen“), `docs/sessions/2027-01-01-schulmodus.md` (dazu Nachtrag zu Plan 34: Hinweistexte N1–N3 und Beenden des Dienstes, Commits 15e624d und a3abaf9)

- [ ] Nachziehen, Nummern gegen `origin/main` prüfen, Commit `docs: Schulanfragen (FR-18.9)`.
