# Absichern vor TestFlight — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Ziel:** Die P1-Befunde aus dem Review vom 2026-12-03 schließen, bevor der erste TestFlight-Lauf startet:
- sichtbare Fehler statt Absturz oder leerer Ansicht,
- Weiterschieben über die Ferien,
- Server gehärtet,
- App-Tests im Release,
- Fensterfoto in Rückmeldungen nur auf Wunsch,
- Datenschutztexte passend zum Code.

**Architektur:** Kleine, voneinander unabhängige Korrekturen an bestehenden Stellen, ohne neue Abhängigkeit.

**Ausdrücklich nicht in diesem Plan** ist der Versionsplan für das Datenformat (RISK-16). Er ist eine One-way-Entscheidung und kommt deshalb nur als ADR-Entwurf mit `status: proposed` hinein (Task 9). Andreas entscheidet ihn (Regel seit 2026-12-04: One-way-Entscheidungen werden nicht delegiert). Umgesetzt wird er in einem eigenen Teilplan 19 nach der Annahme.

**Tech Stack:**
- Swift 6, SwiftUI, Swift Testing
- Python 3.12, FastAPI, pytest
- GitHub Actions
- XcodeGen

**Spec:** `docs/sessions/2026-12-03.md`, Abschnitt „Umsetzung, Teilplan 18“ (bindend). Dazu:
- PRD: FR-17.4, RISK-11, RISK-15, RISK-16, AK-59
- `DESIGN.md`: UI-14, UI-15

## Global Constraints

- **Code-Sprache (ADR-0009):** Bezeichner englisch, Kommentare deutsch, `Swift-Hinweis:` für nicht offensichtliche Idiome.
- **Oberflächentexte:** in `Frontstage/Resources/Localizable.xcstrings`. Mit Python bearbeiten und das Format erhalten (CRLF, Einrückung, Reihenfolge); nur hinzufügen oder ändern. Wortlaut nach UI-15.
- **Server-Code:** wie ADR-0009, Texte der Seiten deutsch.
- **Datenhygiene:** In Tests nur Klassen wie `8b` und erfundene Namen.
- **Prüfen:**
  - Kern lokal: `.\scripts\swift-test.ps1`
  - App: `.\scripts\swift-parse.ps1`
  - Server: in `server/` mit `uv run pytest -q`
  - **Genau ein** CI-Lauf (`ci.yml`) am Ende (Task 10). Kein Tag.
- **Git:** Branch `feature/absichern-vor-testflight`. Merge per PR selbst nach grünem CI.
- **Dokumente:** Jede geänderte Anforderung bekommt im selben PR eine Zeile unter `## Changes` im PRD (Projektregel „Rückfluss“).

## Entscheidungen und Begründung (delegiert, two-way; Review 2026-12-03)

- **Startfehler:**
  - Bisher: `FrontstageApp.init` öffnet den Container vorab und zeigt bei einem Fehler nur `ContentUnavailableView("app.dataUnavailable")`, ohne Ausweg. Das `fatalError` in `DataLocationController.init` ist dadurch beim Start praktisch nicht erreichbar.
  - Neu: Die Fehleransicht bekommt „Erneut versuchen“ und einen Verweis auf die Hilfe. Das `fatalError` wird zu `throws`.
  - Verworfen: „Sicherung exportieren“ (Sitzungsnotiz Punkt 2). Der lokale Speicher ist nur der Spiegel von iCloud bzw. OneDrive, die Daten liegen dort weiter. Ein Export aus einem Speicher, der sich nicht öffnen lässt, wäre ohnehin nicht möglich.
- **Weiterschieben:** `DataStore.nextLesson` sucht bis zu 370 Tage voraus, also ein Schuljahr plus Puffer. Die Vorgabe `maxDays: 28` des Kerns bleibt für andere Aufrufer.
- **Tafel:**
  - „Fertig“ (`BoardScreen.finish()`) ist schon richtig: Scheitert das Speichern, bleibt die Tafel offen.
  - Offen ist nur das Schließen ohne „Fertig“: Wischen am iPad wird gesperrt, solange `saveFailed` gilt. Bei Esc am Mac (`onDisappear`) wird ein `fault` protokolliert. Mehr ist dort nicht möglich, weil die Ansicht dann schon weg ist.
- **Server, Anmeldung:**
  - Vor der Passwortprüfung zählen, nicht erst danach. Dafür gibt es eine neue Methode `SlidingWindowLimiter.check`; diese Methode gibt es schon.
  - Höchstens zwei Prüfungen gleichzeitig (`threading.BoundedSemaphore(2)`, nicht blockierend). Ist keine frei, kommt sofort 429.
  - Kein neuer Argon2-Parameter: `verify` nimmt die Kosten aus dem gespeicherten Hash. Mit zwei gleichzeitigen Prüfungen bleiben es höchstens 128 MiB unter `mem_limit: 512m`. Andreas muss keinen neuen Hash erzeugen.
  - Anders als bisher zählt jetzt auch eine erfolgreiche Anmeldung. Bei 5 Versuchen in 10 Minuten ist das unkritisch.
- **Server, Speicher:**
  - Annahme mit 507 ablehnen, wenn unter `MIN_FREE_BYTES` = 1 GiB frei sind (`shutil.disk_usage(settings.data_dir)`).
  - Dazu ein globales Limit von 200 Rückmeldungen je Stunde über alle Absender (Schlüssel `"*"`).
- **Fensterfoto:** Die Aufnahme entsteht wie bisher vor dem Blatt. Sie liegt aber als `pendingWindowCapture` bereit und wird nur mit „Beilegen“ zum Anhang. Grund: Die Lehrkraft kann nicht für Daten Dritter einwilligen (RISK-11).
- **Tipps:** `DaySelectionTip` erscheint nicht, solange `model.runningLessonKey != nil` gilt (UI-14: keine Höhenänderung der Liste im Unterricht).
- **Release:** Vor dem Archivieren laufen die App-Tests wie in `ci.yml`. Versionen werden festgeschrieben:
  - XcodeGen 2.49.0: Zip aus dem GitHub-Release mit Prüfsumme statt `brew install`.
  - MSAL `exactVersion: 2.19.2`.
- **Datenschutzseite:** an den Code anpassen.
  - Der Dienst schreibt kein Zugriffsprotokoll (`--no-access-log`).
  - Der Begrenzer hält die IP bis zu einer Stunde im Arbeitsspeicher, nie auf der Platte.
  - Protokolle von Cloudflare stehen bei Cloudflare.

**Ebenfalls nicht in diesem Plan** (Sitzungsnotiz 2026-12-03): die drei Design-Runden (Klassenbildschirm und Timer, Mac-Einstellungen und Menüs, Smartboard-Leiste), der Pilot (Q-52) und alles, was nur Andreas erledigen kann: Q-44, Q-31 und Cloudflare Access vor `/admin`. Funktionsstopp: kein Task fügt eine neue Anforderung hinzu.

## Review Focus

1. **Zehn gleichzeitige Anmeldungen mit falschem Passwort:** Höchstens zwei Prüfungen laufen, der Rest bekommt 429, und nach 5 Versuchen ist die Adresse gesperrt (Task 1, `test_parallel_logins_are_capped`).
2. **Volle Platte:** Eine Rückmeldung wird mit 507 abgelehnt, nichts wird halb gespeichert, und die Verwaltung bleibt erreichbar (Task 2, `test_intake_rejects_when_disk_low`).
3. **Weiterschieben am letzten Schultag vor sechs Wochen Sommerferien:** Ziel ist die erste Stunde nach den Ferien (Task 3, `nextLessonCrossesSummerHolidays`).
4. **Rückmeldung öffnen, ohne „Beilegen“ zu tippen:** Gesendet wird kein Bild. Ein gespeicherter Entwurf enthält keine Aufnahme (Task 6, `windowCaptureIsNotAttachedUntilConfirmed`).
5. **Ein Lesefehler im Speicher:** Die Tagesansicht zeigt „Laden fehlgeschlagen“, nicht „Keine Stunden“ (Task 4, `loadFailureIsNotShownAsEmptyDay`).

---

### Task 1: Server — Anmeldung härten

**Files:**
- Modify: `server/src/frontstage_service/admin/routes_auth.py` (Funktion des POST `/admin/login`, Block `wait = limiter.blocked_for(host)` … `limiter.record(host)`)
- Modify: `server/src/frontstage_service/main.py:97` (bei `app.state.login_limiter`: zusätzlich `app.state.login_slots = threading.BoundedSemaphore(2)`)
- Test: `server/tests/test_admin_auth.py`

**Interfaces:** Es wird nur `SlidingWindowLimiter.check(key) -> int | None` genutzt (vorhanden in `ratelimit.py`).

- [ ] **Step 1: Failing tests** in `test_admin_auth.py`, mit den vorhandenen Helfern `login_token` und `do_login`:
  - `test_login_attempt_counts_before_verification`: Ruft `verify_password` auf (per `monkeypatch` auf ein Fake mit Zähler), dann 6 POSTs mit falschem Passwort. Erwartet: Der 6. bekommt 429, und der Fake wurde genau 5-mal aufgerufen.
  - `test_parallel_logins_are_capped`: Belegt `app.state.login_slots` vorab zweimal mit `acquire()`, dann ein POST. Erwartet: 429 mit dem Text „Zu viele Versuche“, und `verify_password` wurde nicht aufgerufen.
- [ ] **Step 2:** `uv run pytest tests/test_admin_auth.py -q` → beide FAIL.
- [ ] **Step 3: Umsetzen**
  - `wait = limiter.check(host)` ersetzt `blocked_for` und `record`.
  - Danach `if not request.app.state.login_slots.acquire(blocking=False)`: 429 mit derselben Seite wie bei Sperre (Minuten = 1).
  - Die Prüfung läuft in `try/finally` mit `release()`.
  - Den Kommentar „nur Fehlversuche zählen“ entfernen.
- [ ] **Step 4:** `uv run pytest -q` → alle PASS.
- [ ] **Step 5: Commit** `fix(server): Anmeldung zählt vor der Prüfung, höchstens zwei gleichzeitig`.

### Task 2: Server — Speicherquote und globales Limit

**Files:**
- Modify: `server/src/frontstage_service/api.py` (Annahme-Endpunkt, direkt nach `wait = limiter.check(client_host)`)
- Modify: `server/src/frontstage_service/main.py:95` (neu `app.state.global_limiter = SlidingWindowLimiter([(200, timedelta(hours=1))], clock)`; in der Aufräumschleife bei Zeile 57 kein `sweep` nötig, der Schlüssel ist nur `"*"`)
- Test: `server/tests/test_api_feedback.py`

**Interfaces:**
- Produces: Konstante `MIN_FREE_BYTES = 1024**3` in `api.py`.
- Produces: Funktion `_disk_low(data_dir: Path) -> bool` in `api.py`. Tests patchen `frontstage_service.api.shutil.disk_usage`.

- [ ] **Step 1: Failing tests**
  - `test_intake_rejects_when_disk_low`: Der Patch liefert `free=10`. Erwartet: POST einer gültigen Rückmeldung ergibt 507 mit `detail` „Speicher voll“. Danach ist `repository` leer, und `GET /admin/login` ergibt 200.
  - `test_global_hourly_limit`: `app.state.global_limiter` wird durch ein Exemplar mit der Regel `(2, timedelta(hours=1))` ersetzt. Dann 3 POSTs mit verschiedenen `clientDraftId`. Erwartet: Der 3. ergibt 429.
- [ ] **Step 2:** Die Tests laufen lassen → FAIL.
- [ ] **Step 3: Umsetzen.** Reihenfolge im Endpunkt:
  1. App-Schlüssel
  2. Limit je IP (vorhanden)
  3. `global_limiter.check("*")`, sonst 429 mit `Retry-After`
  4. `_disk_low`, sonst 507
  5. erst dann Body lesen
- [ ] **Step 4:** `uv run pytest -q` → PASS.
- [ ] **Step 5: Commit** `feat(server): Annahme mit Speicherquote und globalem Stundenlimit`.

### Task 3: Kern und DataStore — Weiterschieben über die Ferien

**Files:**
- Modify: `Frontstage/Data/DataStore.swift` (Funktion `nextLesson(after:)`: Aufruf `TimetableCalculator.nextLesson(..., maxDays: Self.nextLessonSearchDays)`)
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/NextLessonTests.swift`

**Interfaces:** Neu `static let nextLessonSearchDays = 370` in `DataStore`, mit einem Kommentar zum Grund.

- [ ] **Step 1: Test** `nextLessonCrossesSummerHolidays` im Kern-Test (Stil der vorhandenen Tests):
  - Wochenplan `8b` Englisch montags.
  - `NonTeachingPeriod` über 42 Tage ab dem Dienstag nach dem Ausgangs-Montag.
  - Aufruf mit `maxDays: 370` liefert den ersten Montag nach den Ferien.
  - Aufruf mit Vorgabe `28` liefert `nil`. Das dokumentiert den Grund für den Parameter.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter NextLessonTests` → PASS. Der Kern ist schon korrekt, der Test pinnt das Verhalten.
- [ ] **Step 3:** `DataStore.nextLesson` anpassen, dann `.\scripts\swift-parse.ps1`.
- [ ] **Step 4: Commit** `fix: in die nächste Stunde schieben findet auch nach langen Ferien ein Ziel`.

### Task 4: App — Ladefehler sichtbar

**Files:**
- Modify: `Frontstage/UI/Shared/LessonRow.swift:44` (`enum DayContent`: neuer Fall `case loadFailed`)
- Modify: `Frontstage/UI/DayView/DayViewModel.swift` (im `catch` der Funktion um Zeile 194 `return (.loadFailed, [])` statt `.noLessons`)
- Modify: alle `switch` über `DayContent`, nämlich `Frontstage/UI/DayView/DayEmptyState.swift:26`, `Frontstage/UI/DayView/DayView.swift:333` und `Frontstage/UI/Preparation/PreparationView.swift:201`
- Modify: `Localizable.xcstrings` mit den neuen Schlüsseln `day.loadFailed.title` („Der Tag konnte nicht geladen werden.“) und `day.loadFailed.message` („Versuch es gleich noch einmal. Bleibt es dabei, hilft die Rückmeldung.“)
- Test: `FrontstageTests/UI/DayEmptyStateTests.swift` und `FrontstageTests/UI/DayViewModelTests.swift`.

**Interfaces:**
- Produces: `DayContent.loadFailed`
- Produces: `DayEmptyState.loadFailed`, als neuer Fall des vorhandenen Enums in `DayEmptyState.swift`

- [ ] **Step 1: Tests**
  - `loadFailureIsNotShownAsEmptyDay`: ein Store-Fake, das bei `lessons(on:)` wirft. Erwartet: `model.content == .loadFailed`.
  - `DayEmptyState` für `.loadFailed` ergibt `.loadFailed`.
- [ ] **Step 2: Umsetzen.**
  - `DayView`: `ContentUnavailableView` mit `exclamationmark.triangle`, Titel und Text wie oben, ohne Knopf. Neu geladen wird beim nächsten Erscheinen bzw. Tageswechsel wie bisher.
  - `PreparationView`: wie `.noLessons`, aber mit dem Text `day.loadFailed.title`.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` ohne Fehler.
- [ ] **Step 4: Commit** `fix: Ladefehler im Tag nicht mehr als leerer Tag zeigen`.

### Task 5: App — Startfehler mit Ausweg, kein `fatalError`

**Files:**
- Modify: `Frontstage/Data/DataLocationController.swift`
  - `init(...)` wird `throws`.
  - `fatalError("Der Datenspeicher konnte nicht geöffnet werden…")` wird zu `throw error`.
- Modify: alle 11 Aufrufer von `DataLocationController(` (`grep -rn "DataLocationController(" Frontstage FrontstageTests`): in Tests `try`, in `Frontstage/App/FrontstageApp.swift` im vorhandenen `do`-Block.
- Modify: `Frontstage/App/FrontstageApp.swift`
  - Den Aufbau aus `init` in `@MainActor static func openDataLocation(settings:account:network:) -> DataLocationController?` auslagern (Logger-`fault` bleibt).
  - `init` ruft die neue Funktion auf.
  - Statt `ContentUnavailableView("app.dataUnavailable", …)` wird `DataUnavailableView(onRetry:)` gezeigt. `onRetry` setzt `dataLocation = Self.openDataLocation(...)` und startet bei Erfolg `network.start()` und `controller.start()` wie in `init`.
- Create: `Frontstage/App/DataUnavailableView.swift`
  - `ContentUnavailableView` mit Titel `app.dataUnavailable` (vorhanden).
  - Neuer Text `app.dataUnavailable.message`: „Deine Daten in iCloud bzw. OneDrive sind nicht betroffen. Versuch es noch einmal oder starte das Gerät neu.“
  - Knopf `app.dataUnavailable.retry` („Erneut versuchen“).
  - Dazu `HelpButton(topic: .dataLocation)`.
- Test: `FrontstageTests/Data/DataLocationControllerTests.swift` → `initThrowsWhenContainerCannotOpen`: `makeContainer` wirft, erwartet wird `#expect(throws:)`.

- [ ] **Step 1:** Test schreiben.
- [ ] **Step 2:** Umsetzen.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` ohne Fehler. Per Grep prüfen, dass kein `fatalError` mehr in `Frontstage/Data` steht.
- [ ] **Step 4: Commit** `fix: Datenspeicher nicht zu öffnen führt zu Fehleransicht mit Wiederholen statt Absturz`.

### Task 6: App — Fensterfoto nur auf Wunsch (FR-17.4 changed)

**Files:**
- Modify: `Frontstage/Feedback/FeedbackModel.swift`
  - Neu `private(set) var pendingWindowCapture: CGImage?`
  - Neu `func attachPendingCapture()`: ruft das vorhandene `addCapturedWindow(_:)` auf und setzt danach `nil`.
  - Neu `func discardPendingCapture()`.
  - Die Bereitschaft wird **nicht** in `draft` persistiert.
- Modify: `Frontstage/Feedback/FeedbackSession.swift:74`: `if let image { model.offerWindowCapture(image) }` statt `addCapturedWindow`. `offerWindowCapture(_:)` setzt `pendingWindowCapture`, aber nur bei `remainingSlots > 0`.
- Modify: die Ansicht, die `draft.attachments` zeigt (`Frontstage/Feedback/FeedbackView.swift`).
  - Über den Anhängen eine Karte, solange `pendingWindowCapture != nil`.
  - Inhalt: Vorschau, max. 120 pt hoch, `Image(decorative:scale:)`.
  - Text `feedback.capture.offer` („Bildschirmfoto dieses Fensters beilegen? Es kann Klassen-, Datei- und Personennamen zeigen.“).
  - Knöpfe `feedback.capture.attach` („Beilegen“) und `feedback.capture.discard` („Nicht beilegen“).
- Modify: `docs/PRD.md`
  - FR-17.4: Satz „und legt es als erstes Bildschirmfoto bei; die Lehrkraft kann es entfernen“ wird zu „und bietet es als erstes Bildschirmfoto an; beigelegt wird es erst auf ihren Tipp“.
  - RISK-11 „Umgang“ entsprechend anpassen.
  - AK-59: Vor „das erste Bild öffnen“ kommt „„Beilegen“ tippen;“.
  - Changes: `- 2026-12-04: FR-17.4, RISK-11, AK-59 changed — Fensterfoto nur auf Tipp beigelegt (Review 2026-12-03, delegiert: Lehrkraft kann nicht für Daten Dritter einwilligen)`.
- Test: `FrontstageTests/Feedback/FeedbackStarterTests.swift` und `FeedbackModelTests.swift`.

- [ ] **Step 1: Tests**
  - `windowCaptureIsNotAttachedUntilConfirmed`: Nach `FeedbackStarter.start` mit Aufnahme gilt `draft.attachments.isEmpty`, `pendingWindowCapture != nil`, und der Draft-Store enthält keinen Anhang.
  - `attachPendingCaptureAddsFirstAttachment`: Nach `attachPendingCapture()` hat `attachments.first?.origin == .windowCapture`, und `pendingWindowCapture == nil`.
  - `discardPendingCaptureLeavesNoAttachment`
  - Vorhandene Tests, die das automatische Beilegen erwarten, auf das neue Verhalten umstellen. Sie finden sich per Grep nach `windowCapture` in `FrontstageTests/Feedback`.
- [ ] **Step 2:** Umsetzen.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1`.
- [ ] **Step 4: Commit** `feat: Fensterfoto in Rückmeldungen nur auf Tipp beilegen (FR-17.4)`.

### Task 7: App — kleine UI-Befunde (UI-14, UI-15, Trefferflächen)

**Files:**
- Modify: `Frontstage/ClassScreen/ClassScreenContentView.swift` (`untilLine`)
  - Statt `String(format: "%02d:%02d", …)` wird die Uhrzeit aus `end` und dem heutigen Datum als `Date` gebildet (`Calendar.current.date(bySettingHour:minute:second:of: now)`).
  - Formatiert wird mit `.formatted(date: .omitted, time: .shortened)` wie bei `clock`.
- Modify: `Frontstage/Board/BoardScreen.swift` (`pageList`): `.frame(minWidth: 44, minHeight: 44)`.
- Modify: `Frontstage/UI/DayView/DayView.swift` (`list`): Der `TipView(DaySelectionTip())` steht nur bei `.rows` **und** `model.runningLessonKey == nil`.

- [ ] **Step 1:** Umsetzen.
- [ ] **Step 2:** `.\scripts\swift-parse.ps1`.
- [ ] **Step 3: Commit** `fix: Uhrzeit im Systemformat, Tafelseiten 44 pt, kein Tipp im laufenden Unterricht`.

### Task 8: Tafel beim Schließen ohne „Fertig“ und Datenschutztexte

**Files:**
- Modify: `Frontstage/Board/BoardScreen.swift`
  - Am Sheet-Inhalt: `.interactiveDismissDisabled(session?.saveFailed == true)`.
  - In `.onDisappear`: `do { try session?.close() } catch { logger.fault(...) }` statt `try?`. Ist in der Datei kein Logger vorhanden, einen `Logger(subsystem:category: "Board")` nach dem Muster in `DataLocationController.swift` anlegen.
- Modify: `server/landing/datenschutz/index.html`
  - Zeile 44: „Diese Angaben stehen kurz in den Protokollen des Servers…“ wird zu: „Unser Dienst schreibt dabei kein Zugriffsprotokoll. Gegen Überlastung hält er deine IP-Adresse bis zu einer Stunde im Arbeitsspeicher und speichert sie nie auf der Platte. Was Cloudflare protokolliert, steht unten bei Cloudflare.“
  - Zeile 74: „Die Protokolle dort können deine IP-Adresse kurz enthalten.“ wird zu „Unser Server speichert deine IP-Adresse nicht (siehe oben).“
  - Zeile 69 bleibt.
- Modify: `Localizable.xcstrings`, Schlüssel `help.privacy.body` (Zeile ~6524): einen Abschnitt im Body-Format des vorhandenen Textes anhängen. Überschrift „An der Schule“, Inhalt:
  - Dienstliche Daten auf einem privaten Gerät brauchen je nach Land eine Genehmigung der Schulleitung oder eine Dienstvereinbarung.
  - OneDrive des Schulträgers ist als Datenort möglich.
  - Keine Rechtsberatung.

  Der Abschnitt löst RISK-15 („Hilfeartikel“). Die Syntax steht in `HelpBodyParser` (Kern).
- Test: `uv run pytest tests/test_landing_content.py tests/test_legal.py -q` → PASS. Der Hilfekatalog-Test im Kern bzw. in der App läuft im CI mit.

- [ ] **Step 1:** Umsetzen.
- [ ] **Step 2:** `.\scripts\swift-parse.ps1` und `uv run pytest -q`.
- [ ] **Step 3: Commit** `fix: Tafel nicht wegwischbar bei Speicherfehler; Datenschutz an Code und Schule angeglichen`.

### Task 9: Release und ADR-Entwurf

**Files:**
- Modify: `.github/workflows/release.yml`
  - Schritt `brew install xcodegen` ersetzen durch: Download von `https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip` mit Prüfung gegen eine `sha256`-Konstante im Workflow, entpacken, `xcodegen/bin/xcodegen` in den `PATH`.
  - Die Prüfsumme beim Umsetzen einmal mit `curl -sL … | shasum -a 256` ermitteln.
  - Nach `Core tests` die Schritte „Pick iPad simulator“ und „App tests (iPad simulator)“ wörtlich aus `.github/workflows/ci.yml` übernehmen, mit `timeout-minutes: 14`.
- Modify: `.github/workflows/ci.yml`: derselbe XcodeGen-Schritt.
- Modify: `project.yml:38`: `MSAL: { url: …, exactVersion: 2.19.2 }`.
- Modify: `docs/sessions/2026-12-02.md` bleibt unverändert. Die geänderte Entscheidung „App-Tests im Release“ steht in `docs/ARCHITECTURE.md`, Abschnitt „Bauen und Verteilen“; den Satz über die App-Tests dort anpassen.
- Create: `docs/adr/0020-datenformat-versioniert-erweitern.md` mit `status: proposed`, `reversibility: one-way`, `area: daten`, MADR wie ADR-0019.
  - Kontext: RISK-16. CloudKit-Schema nach dem Production-Deploy nur erweiterbar, `RecordEnvelope.currentFormatVersion = 1`, kein `VersionedSchema`.
  - Optionen:
    1. `VersionedSchema` + `SchemaMigrationPlan` + nur additive optionale Felder + unbekannte Felder im Datenordner erhalten + Zeitstempel aus der Zukunft kappen
    2. Status quo mit Regel „nur additive Felder“ ohne Code
    3. eigene Versionsnummer je Datensatz
  - Empfehlung: Option 1.
  - Ausdrücklich „von Andreas zu entscheiden“.
- Modify: `docs/adr/README.md`: Zeile für ADR-0020.

- [ ] **Step 1:** Umsetzen.
- [ ] **Step 2:** Workflows auf YAML-Syntax prüfen (`python -c "import yaml,sys;[yaml.safe_load(open(f)) for f in sys.argv[1:]]" .github/workflows/ci.yml .github/workflows/release.yml`).
- [ ] **Step 3: Commit** `ci: App-Tests im Release, Versionen festgeschrieben; ADR-0020 vorgeschlagen`.

### Task 10: Abschluss

- [ ] **Step 1:** Lokal prüfen:
  - `.\scripts\swift-test.ps1` (Kern): alle PASS
  - `.\scripts\swift-parse.ps1`: ohne Fehler
  - `uv run pytest -q` in `server/`: alle PASS
- [ ] **Step 2:** Diff gegen `main` auf Compilerfehler durchsehen (Exhaustivität `DayContent`, `try` an allen `DataLocationController(`-Aufrufen).
- [ ] **Step 3:** Push, PR, **ein** Lauf `gh workflow run ci.yml --ref feature/absichern-vor-testflight`. Bei Fehler zuerst `TestResults.xcresult` und das Log lesen, dann ein neuer Lauf.
- [ ] **Step 4:** Dokumente nachziehen:
  - Sitzungsnotiz `docs/sessions/2026-12-04.md`: Umgesetztes, abweichende Entscheidungen (Startfehler ohne Export, Anmeldung ohne neuen Hash) und ADR-0020 zur Entscheidung.
  - `wiki/Fahrplan.md`, Abschnitt „Als Nächstes“, aktualisieren.
- [ ] **Step 5:** Nach grünem CI selbst mergen.
