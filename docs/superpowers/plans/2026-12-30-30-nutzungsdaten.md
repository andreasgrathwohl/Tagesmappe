# Nutzungsdaten mit Zustimmung Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Dienst und App können nach Zustimmung wöchentliche Nutzungszähler annehmen, summieren und in der Verwaltung zeigen; in der App bleibt alles bis zur Freischaltung aus.

**Architecture:** Die App zählt auf dem Gerät je Kalenderwoche (Kern-Paket, reine Logik) und schickt abgeschlossene Wochen als JSON an `POST /api/v1/usage`. Der Dienst addiert in einer Transaktion auf Summentabellen und verwirft die Sendung. Eine reine Auswertung (`usage_report.py`) blendet kleine Gruppen aus, bevor Seite oder CSV etwas sehen.

**Tech Stack:** Python 3.12, FastAPI, sqlite3, Jinja2; Swift 6, SwiftUI, Foundation.

**Spec:** `docs/superpowers/specs/2026-12-30-nutzungsdaten-design.md`

## Global Constraints

- Release-Bau: `UsageAvailability.isEnabled == false`; dann keine Frage, kein Schalter, kein Zählen, kein Speichern, kein Senden.
- Vor der Zustimmung wird nichts gezählt und nichts gespeichert, auch keine Nutzungstage.
- Kein Freitext, keine Kennung von Gerät oder Installation; Zählernamen nie aus Nutzerdaten bilden.
- Stufen `1-2`, `3-9`, `10+`; Anfrage höchstens 8 192 Bytes; Schwelle 5 Geräte; Summen 365 Tage; `batch`-Prüfsummen 21 Tage.
- Woche nach ISO 8601, Form `2027-W03`. Die App sendet nur abgeschlossene Wochen, höchstens zwei zurück.
- Verwaltung: CSP `style-src 'self'`, also keine Inline-Styles und keine Inline-Skripte.
- Bezeichner englisch, Kommentare und Texte deutsch, xcstrings-Schlüssel englisch (ADR-0009). Namen nie in Logs.
- Öffentliche Texte und `PrivacyInfo.xcprivacy` bleiben bis zur Freischaltung unverändert.
- `Design-Takt: Hauptstufe` für Dashboard und App-Ansichten.

## Review Focus

1. Dieselbe Sendung kommt zweimal gleichzeitig: Summen steigen nur einmal (Task 1).
2. Ein ausgeblendeter Wert ließe sich aus iPad + Mac = Summe errechnen: Auch der nächstkleinere wird ausgeblendet (Task 2).
3. Zustimmung wird entzogen, während eine Sendung läuft: Danach liegt nichts mehr auf dem Gerät (Task 4).
4. Jahreswechsel: Die Woche des 2027-01-01 ist `2026-W53`, die Folgewoche `2027-W01` (Tasks 1 und 3).
5. Die Uhr des Geräts geht vor oder wurde zurückgestellt: Wochen in der Zukunft werden weder gesendet noch angenommen (Tasks 1 und 3).

---

### Task 1: Annahme, Summen und Löschfrist im Dienst

**Files:** Create `server/src/frontstage_service/usage_metrics.py`, `usage_repository.py`, `usage_api.py`; Modify `db.py` (Migration 2), `deps.py`, `main.py`, `purge.py`, `retention.py`; Test `server/tests/test_api_usage.py`

**Interfaces — Produces:**
- `METRICS: dict[str, Metric]`, `Metric(name, label, group, platforms: frozenset[str])`, `BANDS = ("1-2","3-9","10+")`, `PLATFORMS = ("ipad","mac","iphone")`
- `iso_week(day: date) -> str`, `week_monday(week: str) -> date` (`ValueError` bei Ungültigem)
- `UsageIn` (pydantic, `extra="forbid"`): `schema: Literal[1]`, `batch: UUID`, `week`, `platform`, `appVersion` (`^\d{1,3}(\.\d{1,3}){1,2}$`), `counts` (1–100 Einträge)
- `UsageRepository(connection, clock)`: `add(usage) -> bool` (`False` = schon gezählt), `purge(now) -> None`, `weeks() -> list[str]` (neueste zuerst), `devices(week) -> dict[str, int]`, `metric_counts(week) -> dict[tuple[str, str], int]` (Plattform, Name), `versions(week) -> dict[tuple[str, str], int]`
- `UsageRepositoryDep`; `app.state.usage_limiter` (20/min, 60/h), `app.state.usage_global_limiter` (2000/h)

- [ ] Tests schreiben: 204 und Summen; Wiederholung zählt einmal, auch aus zwei Threads; falscher Schlüssel 401; fehlende Länge 411; > 8 192 Bytes 413; unbekanntes Feld, falsche Stufe, falsche Plattform, Woche in der Zukunft oder älter als zwei Wochen 422; unbekannter Zählername wird verworfen, der Rest zählt, der Name steht weder in Datenbank noch Log; 61. Sendung einer Adresse 429, Rückmeldung derselben Adresse geht weiter; Jahreswechsel; `purge` löscht Prüfsummen nach 21 und Summen nach 365 Tagen; keine Tabelle enthält `batch` im Klartext.
- [ ] `uv run pytest tests/test_api_usage.py` → rot, umsetzen, → grün; `uv run ruff check .`; Commit

### Task 2: Auswertung, Dashboard und CSV

**Files:** Create `server/src/frontstage_service/usage_report.py`, `admin/routes_usage.py`, `templates/admin/usage.html`, `templates/admin/_usage.html`; Modify `templates/admin/base.html` (Navigation), `static/admin/admin.css`, `main.py`, `admin/export.py`; Test `server/tests/test_usage_report.py`, `server/tests/test_admin_usage.py`

**Interfaces — Consumes:** Task 1. **Produces:**
- `suppress(parts: dict[str, int]) -> set[str]`: Schlüssel, die ausgeblendet werden. Regel: alle Werte 1–4; solange die Summe der ausgeblendeten 1–4 ist, kommt der nächstkleinere Wert > 0 dazu.
- `SEGMENTS = {"ipad-mac": ("ipad","mac"), "ipad": …, "mac": …, "iphone": …}`
- `build_report(repository, week, segment, today) -> UsageReport` mit `devices: int | None`, `groups`, `versions`, `is_preliminary`; `Row(label, count, share, change)`; `None` heißt „zu wenige Geräte“
- `build_history(repository, segment, weeks=12) -> History`

- [ ] Tests für `suppress` (`{"ipad":9,"mac":3}` → beide; `{"ipad":9,"mac":3,"x":6}` → `mac`, `x`; `{"ipad":9,"mac":0}` → keine), für Auswahl unter fünf Geräten (alles `None`), Veränderung nur wenn beide Wochen sichtbar, null Treffer nicht als „0 %“
- [ ] Tests für Seite: ohne Anmeldung 303 zur Anmeldung; Leerzustand; Auswahl ungültig → Vorgabe; kein `style=` im HTML; CSV mit denselben Ausblendungen; Navigation zeigt den aktuellen Bereich mit `aria-current`
- [ ] Rot → umsetzen → grün, ruff, Seite mit erfundenen Zahlen hell und dunkel ansehen, Commit

### Task 3: Zähllogik im Kern-Paket

**Files:** Create `Packages/FrontstageCore/Sources/FrontstageCore/Usage/{UsageMetric,UsageWeek,UsageLog,UsagePayload,UsageConsent}.swift`; Modify `…/Feedback/FeedbackServiceEndpoint.swift` (`usageURL`); Test `…/Tests/FrontstageCoreTests/Usage/UsageTests.swift`

**Interfaces — Produces:**
- `enum UsageMetric: String, CaseIterable, Codable, Sendable`; `UsageMetric.oncePerWeek: Set<UsageMetric>`
- `struct UsageWeek: Hashable, Comparable, Codable, Sendable, CustomStringConvertible` mit `init(containing: Date, timeZone: TimeZone)`, `func weeks(until: UsageWeek) -> Int`
- `struct UsageLog: Codable, Equatable, Sendable` mit `mutating record(_:in:)`, `mutating due(at:makeID:) -> [UsageBatch]`, `mutating remove(batch: UUID)`, `counts(in:) -> [UsageMetric: UsageBand]`
- `struct UsagePayload: Encodable`, `jsonData() throws -> Data` (sortierte Schlüssel)
- `struct UsageConsent: Codable, Equatable, Sendable` (`static let currentVersion = 1`, `isGranted`, `version`, `answeredAt`), `isValid`
- `enum UsagePromptRules { static func shouldAsk(consent:activeDays:isTeaching:) -> Bool }`

- [ ] Tests: Stufengrenzen 0/1/2/3/9/10; Jahreswechsel; Woche in der Zukunft wird verworfen; laufende Woche nicht fällig; drei Wochen alt verworfen; `batch` bleibt bei Wiederholung gleich; einmal je Woche; Namen decken sich mit `server/…/usage_metrics.py` (Datei gelesen, falls vorhanden); Zustimmung älterer Fassung ungültig; Frage erst ab fünf Tagen, nie im Unterricht, nie nach einer Antwort
- [ ] `.\scripts\swift-test.ps1 -PackagePath <Worktree>\Packages\FrontstageCore` rot → grün, Commit

### Task 4: Zählen und Senden in der App

**Files:** Create `Frontstage/Usage/{UsageAvailability,UsageRecorder,UsageUploader}.swift`; Modify die Zählstellen; Test `FrontstageTests/Usage/UsageRecorderTests.swift`

**Interfaces — Produces:** `@MainActor @Observable final class UsageRecorder` mit `static let shared`, `record(_:)`, `answer(isGranted:)`, `consent`, `preview`, `sendDue() async`; `UsageUploader.send(_:to:appKey:) async -> Result` (`accepted`, `rejected`, `later`)

| Zähler | Stelle |
|---|---|
| `section.*` | `RootView` und `PhoneRootView`: Aktivwerden und Wechsel der Auswahl |
| `quickAccess.open` | iPad: Auswahl `.quickAccess`; Mac: `QuickAccessPresenter.toggle()` beim Öffnen |
| `material.open`, `error.materialUnavailable` | `DayView.noteOpened(_:)`, `DayView.offer(for:row:)` |
| `board.open`, `secondScreen.connect`, `seating.generate`, `gradingStack.add` | `BoardSession.open`, `SecondScreenState.displayConnected`, `SeatingEditorModel.generate` (nur bei Erfolg), `GradingStackStore.add` |
| `workTime.start.app` / `.command` / `.system` | `WorkTimeModel.start` / `WorkTimeCommandCenter.start` / `WorkTimeIntentBridge.start` |
| `workTime.pause` | `WorkTimeModel.pause`, `WorkTimeCommandCenter.pause`, `WorkTimeIntentBridge.pause` |
| `error.syncFailed`, `error.signInRequired` | `DataFolderSync.fail(with:pending:)`, nur beim Wechsel der Phase |
| `setup.timetable`, `setup.material` | `RootView.activate`, einmal je Woche |

- [ ] Tests: ausgeschaltet oder ohne Zustimmung bleibt `UserDefaults` leer; Zustimmung, Zählen, Vorschau; Entzug löscht alles, auch während einer laufenden Sendung; 204 und 422 entfernen die Woche, 429, 503 und Netzfehler behalten sie; zwei gleichzeitige `sendDue()` senden einmal
- [ ] Umsetzen, `.\scripts\swift-parse.ps1`, Commit

### Task 5: Frage, Schalter und Vorschau in der App

**Files:** Create `Frontstage/UI/Setup/UsageSettings.swift` (`UsageSettingsSection`, `UsagePreviewView`), `Frontstage/UI/UsageConsentSheet.swift`; Modify `SetupView.swift`, `PhoneSetupView.swift`, `RootView.swift`, `PhoneRootView.swift`, `DebugLaunch.swift`, `Localizable.xcstrings` (über `scripts/add_strings.py`), `.github/workflows/ci.yml` (zwei Bilder); Test `FrontstageTests/Usage/UsageRecorderTests.swift`

- `-FrontstageUsage ask|on`: Debug-Bau schaltet die Funktion ein; `ask` zeigt die Frage sofort.
- Beide Knöpfe gleiche Größe und gleicher Stil, ohne Scrollen sichtbar; Wischen zum Schließen gilt nicht als Antwort und fragt erst beim nächsten Start wieder.

- [ ] Umsetzen, swift-parse, Diff auf Compilerfehler durchsehen, ein CI-Lauf, Bilder ansehen

### Task 6: Texte und Rückfluss

**Files:** Create `docs/release/nutzungsdaten-texte.md`, `docs/adr/0029-nutzungsdaten-nur-mit-zustimmung.md`; Modify PRD (Glossar vor Task 1, FR-24 ff., NFR-2, RISK-12, Q-12, Q-106, AK), `docs/adr/README.md`, `docs/ARCHITECTURE.md`, `DESIGN.md`, `server/README.md`, `wiki/`, `docs/sessions/2026-12-30.md`, `docs/release/README.md`

- [ ] ADR und Glossar vor dem ersten Code, den Rest nach Task 5
- [ ] Texte gegen Art. 13 DSGVO Punkt für Punkt prüfen; Checkliste der Freischaltung mit jeder Stelle, die sich ändert
