# Arbeitszeit – Ausbau (Widget, Live-Aktivität, Kurzbefehle, Mac-Menüs, Rückgängig) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Arbeitszeit ohne Öffnen der App starten/stoppen (Widget iPad+Mac, Live-Aktivität iPad, Kurzbefehle/Siri), Mac-Menü mit Tastenkürzeln und Menüleisten-Uhr, Löschen mit Rückgängig und Entf-Taste (FR-20.7 bis FR-20.9, UI-19).

**Architecture:** Gemäß ADR-0018: Alle Schreibvorgänge laufen über App Intents, die `LiveActivityIntent` übernehmen und deshalb im App-Prozess ausgeführt werden; dort nutzen sie über `WorkTimeIntentBridge` den `DataStore` des aktuellen Datenorts. Widget und Live-Aktivität (neue Erweiterungsziele) lesen nur `WorkTimeSnapshot` aus den `UserDefaults` der App-Gruppe; die App schreibt ihn nach jeder Änderung (`WorkTimeSurfaces`). Mac-Menü und Menüleiste laufen im App-Prozess über einen gemeinsamen `WorkTimeCommandCenter`.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, WidgetKit, ActivityKit (nur iOS), App Intents, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-11-30-arbeitszeit-ausbau-design.md` (bindend). Dazu PRD FR-20.2, FR-20.7 bis FR-20.9, AK-77 bis AK-79; ADR-0018; ARCHITECTURE.md Area daten „Arbeitszeit“ (Absätze „Außerhalb der App“, „Mac“, „Löschen“); DESIGN.md UI-19 (und UI-18, UI-15). Vorgänger: Teilplan 15 (`docs/superpowers/plans/2026-11-30-15-arbeitszeit.md`), dessen Code auf `main` liegt.

## Global Constraints

- Alle Regeln aus Teilplan 15 gelten weiter: iCloud-Regeln (ADR-0002), Code-Sprache (ADR-0009: Bezeichner englisch, Kommentare deutsch, `Swift-Hinweis:` für nicht offensichtliche Idiome), Texte in `Frontstage/Resources/Localizable.xcstrings` (Python-Bearbeitung mit erhaltenem Format: CRLF, Einrückung, Schlüsselreihenfolge; nur hinzufügen/ändern), Wortlaut UI-15 (du, Verb zuerst), Datenhygiene (nur `8b`, `9c`).
- App-Gruppe: Build-Einstellung `APP_GROUP_ID: group.com.example.frontstage` (Platzhalter, wie `CLOUDKIT_CONTAINER_ID`), Info.plist-Schlüssel `FrontstageAppGroup: $(APP_GROUP_ID)` in beiden Apps und beiden Erweiterungen, Entitlement `com.apple.security.application-groups: [$(APP_GROUP_ID)]`.
- Schnappschuss-Schlüssel in den Gruppen-`UserDefaults`: `workTime.snapshot` (JSON von `WorkTimeSnapshot`). Widget-Art (`kind`): `WorkTimeWidget`. URL-Schema `frontstage`, Adresse `frontstage://worktime`.
- Je-Gerät-Schalter (`UserDefaults.standard`, nicht abgeglichen): `workTime.liveActivityEnabled` (Vorgabe `true`, nur iOS), `workTime.menuBarEnabled` (Vorgabe `true`, nur macOS).
- Tastenkürzel: Stoppen ⌥⌘. · Nachtragen ⌥⌘N · Einträge ⌥⌘E · Arbeitszeit zeigen ⌥⌘A. Rückgängig-Hinweis 6 s.
- Kompilierbedingung `FRONTSTAGE_APP` nur in den App-Zielen (`SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) FRONTSTAGE_APP"`); im Ordner `Shared/` (App + Erweiterung) ist `perform()` außerhalb davon ein Platzhalter.
- Kern lokal `.\scripts\swift-test.ps1`; App/Erweiterung nur `.\scripts\swift-parse.ps1` – das Skript nimmt `-Paths`; Task 4 und 5 prüfen zusätzlich `Shared` und `FrontstageWidgets`. **Genau ein** CI-Lauf am Ende (Task 6); bei Fehler erst `TestResults.xcresult`/Log lesen, beheben, ein neuer Lauf.
- Branch `feature/arbeitszeit-ausbau`; Merge per PR selbst, nach grünem CI.

## Entscheidungen & Begründung (Wunsch von Andreas am 2026-11-30: „bauen“; Einzelheiten delegiert)

- Schreiben nur im App-Prozess über `LiveActivityIntent` (Apple: Ausführung im App-Prozess auch aus Widget/Live-Aktivität). Verworfen: Speicherdatei in die App-Gruppe (zwei Schreiber an gespiegelter Datei, Datenverlegung), Befehls-Eingang (anderes Gerät erführe Stopp verspätet). → ADR-0018.
- **Mac-Widget:** Ob `LiveActivityIntent` unter macOS verfügbar ist und dort ebenfalls im App-Prozess läuft, prüft Task 4 vor der ersten Zeile in Apples Doku (Context7 bzw. developer.apple.com). Verfügbar → gleiche Knöpfe wie am iPad. Nicht verfügbar → am Mac sind die Widget-Knöpfe `Link`s auf `frontstage://worktime/start/<raw>` bzw. `frontstage://worktime/stop`, die die App ausführt (Task 3 behandelt diese Adressen ohnehin). Ergebnis und Quelle in den Bericht.
- Kein Steuerelement im Kontrollzentrum (berichtete Ausführungsprobleme), keine Apple Watch.
- Rückfrage vor dem Löschen entfällt zugunsten von Rückgängig (HIG; UI-19). Rückgängig stellt mit derselben Kennung wieder her; laufende Erfassungen danach mit derselben Regel wie nach dem Abgleich (`WorkTimeReconciler`).
- Menüleisten-Uhr als `MenuBarExtra` in der App, kein eigenes Hilfsprogramm.

## Review Focus

1. **Intent im Hintergrund ohne Fenster** (App per Widget-Knopf/Siri kalt gestartet, keine Szene): Brücke hat den Controller aus `FrontstageApp.init`, Schnappschuss und Live-Aktivität werden trotzdem aktualisiert (Task 3, Test `bridgeStartWritesSnapshot`).
2. **Stopp am anderen Gerät, dieses im Hintergrund**: Fernänderung → `revision` steigt → `WorkTimeSurfaces` schreibt Schnappschuss ohne laufende Erfassung und beendet die Live-Aktivität (Task 3, Test `surfacesEndRunningAfterRemoteStop` über den Fake der Live-Aktivität).
3. **Rückgängig nach Löschen einer laufenden Erfassung, während inzwischen eine andere läuft** → keine zwei Läufer (Task 2, `restoreRunningWhileAnotherRunsEndsOlder`).
4. **Keine App-Gruppe / kein Schnappschuss** (Platzhalter-Gruppe ohne Profil, frische Installation) → Widget zeigt „Öffne Frontstage einmal“, Lesen wirft nicht (Task 1 Dekodierfall, Task 4 Platzhalteransicht).
5. **Stoppen per Menü/Siri ohne laufende Erfassung** → nichts passiert, Menüpunkt ausgegraut, Siri sagt „Es läuft gerade keine Arbeitszeit“ (Task 2, Task 3).

---

### Task 1: Kern – Schnappschuss und Schnellstart-Tätigkeiten

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/WorkTime/WorkTimeSnapshot.swift`
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/WorkTime/WorkTimeSnapshotTests.swift`

**Interfaces:**
- Consumes: `WorkTimeEntry`, `WorkTimeSlicer`, `TeachingSession`, `WorkTimeSettings`, `WorkTimeBalance.targetMinutes(from:through:year:settings:)`, `WorkTimeYearTarget` (alle in `WorkTime/`).
- Produces:
```swift
public struct WorkTimeSnapshot: Codable, Hashable, Sendable {
  public struct Running: Codable, Hashable, Sendable {
    public var id: UUID; public var activityRaw: String; public var start: Date; public var schoolClassText: String? }
  public var running: Running?
  public var todayMinutes: Int          // ohne die laufende Erfassung, mit Unterricht von heute
  public var weekMinutes: Int           // Mo–So der Woche von `now`, ohne die laufende
  public var weekTargetMinutes: Int
  public var quickActivities: [String]  // Rohwerte, höchstens 4
  public var updatedAt: Date
  public static let defaultsKey: String // "workTime.snapshot"
  public static func make(entries: [WorkTimeEntry], teaching: [TeachingSession], settings: WorkTimeSettings,
    year: WorkTimeYearTarget?, now: Date, calendar: Calendar) -> WorkTimeSnapshot
  public func encoded() throws -> Data
  public static func decoded(from data: Data?) -> WorkTimeSnapshot?   // nil bei nil/kaputt, wirft nie
}
public enum WorkTimeQuickActivities {
  /// Meistgenutzt der letzten 30 Tage nach Minuten (beendete Einträge), ohne `.teaching` wenn countsTeaching;
  /// Gleichstand in `WorkActivity.allCases`-Reihenfolge; aufgefüllt in Listenreihenfolge bis `limit`.
  public static func top(entries: [WorkTimeEntry], countsTeaching: Bool, now: Date, calendar: Calendar, limit: Int) -> [WorkActivity]
}
```
- [ ] **Step 1: Tests** (Kalender Europe/Berlin): `snapshotCountsTodayAndWeekWithoutRunning` (Mo 30.11.2026: Korrektur 8–9 beendet, Unterricht 45 min heute, läuft Vorbereitung seit 10:00, now 10:30 → `todayMinutes == 105`, `running?.activityRaw == "preparation"`, `weekMinutes` enthält Mo; Eintrag vom So 29.11. zählt nicht in die Woche); `weekTargetUsesBalance` (ohne Schuljahr 2460); `quickActivitiesRankByMinutesAndFill` (Korrektur 120, Konferenzen 60, Eintrag vor 31 Tagen zählt nicht → `[.grading, .meetings, .preparation, .conversations]` bei countsTeaching true; bei false steht `.teaching` vorne, wenn keine Minuten: in Listenreihenfolge); `decodesNilAndGarbageAsNil`; `roundTripEncoded`.
- [ ] **Step 2:** `-Filter WorkTimeSnapshot` → FAIL. **Step 3:** implementieren. **Step 4:** gefiltert + voll grün. **Step 5:** Commit `feat(kern): Schnappschuss der Arbeitszeit für Widget und Live-Aktivität (FR-20.7)`.

### Task 2: App – Rückgängig, Entf-Taste, Menü „Arbeitszeit“, Menüleisten-Uhr

**Files:**
- Modify: `Frontstage/UI/WorkTime/WorkTimeStore.swift` (+ `restoreWorkTimeEntry`), `Frontstage/Data/DataStore+WorkTime.swift`, `Frontstage/Data/DataStore+Merge.swift` (Reconciler-Anwendung als eigene Hilfe herausziehen, von Merge und Restore genutzt), `Frontstage/UI/WorkTime/WorkTimeModel.swift`, `Frontstage/UI/WorkTime/WorkTimeEntriesView.swift` (Bestätigungsdialog entfernen, `List(selection:)`, `.onDeleteCommand` nur macOS, Rückgängig-Hinweis), `Frontstage/UI/WorkTime/WorkTimeView.swift`, `Frontstage/UI/WorkTime/WorkTimeSettingsSheet.swift` (Je-Gerät-Schalter), `Frontstage/App/FrontstageApp.swift` (`.commands { WorkTimeCommands() }`, `MenuBarExtra` nur macOS), `Frontstage/App/RootView.swift` (auf `WorkTimeCommandCenter.pendingAction` reagieren: Bereich wechseln), Fake-Store in `FrontstageTests/UI/WorkTimeModelTests.swift`
- Create: `Frontstage/UI/WorkTime/WorkTimeCommandCenter.swift`, `Frontstage/UI/WorkTime/WorkTimeCommands.swift`, `Frontstage/UI/WorkTime/WorkTimeMenuBarExtra.swift` (`#if os(macOS)`), `Frontstage/UI/WorkTime/WorkTimeUndoBanner.swift`
- Test: `FrontstageTests/Data/WorkTimeStoreTests.swift`, `FrontstageTests/UI/WorkTimeModelTests.swift`, `FrontstageTests/UI/WorkTimeCommandCenterTests.swift`

**Interfaces:**
```swift
// WorkTimeStore (+ DataStore)
func restoreWorkTimeEntry(_ entry: WorkTimeEntry) throws   // gleiche id; existiert sie schon: nichts; danach Läufer-Regel
// WorkTimeModel
private(set) var lastDeleted: WorkTimeEntry?
func remove(id: UUID)                // setzt lastDeleted
func undoDelete()                    // restore + lastDeleted = nil
func dismissUndo()
// WorkTimeCommandCenter
@MainActor @Observable final class WorkTimeCommandCenter {
  static let shared: WorkTimeCommandCenter
  enum PendingAction: Equatable { case showSection, addEntry, showEntries }
  var pendingAction: PendingAction?
  private(set) var running: WorkTimeEntry?           // gesetzt von WorkTimeSurfaces (Task 3) bzw. Modell
  private(set) var startableActivities: [WorkActivity]
  var store: WorkTimeStore?                            // gebunden an den aktuellen DataStore
  func update(running: WorkTimeEntry?, startable: [WorkActivity])
  func start(_ activity: WorkActivity)   // store.startWork(at: .now); Fehler protokollieren
  func stop()                            // store.stopWork(at: .now)
  func request(_ action: PendingAction)
}
```
- [ ] **Step 1: Tests:** Store `restoreAfterRemoveKeepsIDAndFields`, `restoreExistingIsNoOp`, `restoreRunningWhileAnotherRunsEndsOlder`; Modell `removeThenUndoRestores`, `undoAfterDismissDoesNothing`; CommandCenter `stopWithoutRunningDoesNothing`, `startSwitches`, `requestSetsPendingAction`.
- [ ] **Step 2:** Implementieren. Rückgängig: View registriert beim Löschen `undoManager?.registerUndo(withTarget:)` (aus `@Environment(\.undoManager)`) mit `model.undoDelete()`; Hinweis unten (`safeAreaInset(edge: .bottom)`), verschwindet nach 6 s (`.task(id:)` mit `Task.sleep`). Menü: `CommandMenu("workTime.menu.title")` mit `Menu("workTime.menu.start")` je startbarer Tätigkeit, „Stoppen“ `.keyboardShortcut(".", modifiers: [.command, .option])`, `.disabled(center.running == nil)`, Nachtragen ⌥⌘N, Einträge ⌥⌘E, Zeigen ⌥⌘A. `WorkTimeView` reagiert auf `.addEntry`/`.showEntries` (Blatt öffnen, `pendingAction = nil`); `RootView` wechselt bei jeder Aktion `selection = .workTime`. MenuBarExtra: `MenuBarExtra(isInserted: $menuBarEnabled)` (`@AppStorage("workTime.menuBarEnabled")`), Label `Label { Text(timerInterval: start...Date.distantFuture, countsDown: false) } icon: { Image(systemName: "clock") }` bei laufender Erfassung, sonst nur Symbol; Inhalt als Menü (Stoppen, Wechseln zu …, Starten …, „Arbeitszeit öffnen“ → `NSApp.activate()` + `request(.showSection)`). Einstellungen-Blatt: Schalter „In der Menüleiste zeigen“ (macOS) bzw. „Auf dem Sperrbildschirm zeigen“ (iOS).
- [ ] **Step 3:** `swift-parse.ps1` sauber, xcstrings gültig, Kern-Suite grün.
- [ ] **Step 4:** Commit `feat(arbeitszeit): Rückgängig, Entf-Taste, Menü und Menüleisten-Uhr (FR-20.8, FR-20.9)`.

### Task 3: App – Intents, Kurzbefehle, Brücke, Schnappschuss, Live-Aktivität, Projekt

**Files:**
- Create: `Shared/WorkTime/WorkTimeAppGroup.swift` (Gruppenkennung aus `Bundle.main` `FrontstageAppGroup`; `func readSnapshot() -> WorkTimeSnapshot?`, `func write(_:)`; ohne Kennung/Gruppe: lesen `nil`, schreiben nichts), `Shared/WorkTime/WorkActivityAppEnum.swift` (`AppEnum` mit den zehn Fällen, Titel aus `workTime.activity.<raw>`), `Shared/WorkTime/WorkTimeIntents.swift` (`StartWorkTimeIntent` mit `@Parameter activity: WorkActivityAppEnum`, optional `schoolClass: String?`; `StopWorkTimeIntent`; beide `LiveActivityIntent`, `perform()` unter `#if FRONTSTAGE_APP` über die Brücke, sonst `.result()`), `Shared/WorkTime/WorkTimeActivityAttributes.swift` (`#if os(iOS)`: `ActivityAttributes` mit `entryID`, `ContentState { activityRaw, start, schoolClassText }`), `Frontstage/WorkTime/WorkTimeIntentBridge.swift`, `Frontstage/WorkTime/WorkTimeSurfaces.swift`, `Frontstage/WorkTime/WorkTimeLiveActivityController.swift` (`#if os(iOS)`, hinter Protokoll `LiveActivityPresenting` für Tests), `Frontstage/WorkTime/WorkTimeTodayIntent.swift` (Antwort als Dialog), `Frontstage/WorkTime/FrontstageShortcuts.swift` (`AppShortcutsProvider`)
- Modify: `project.yml` (Ordner `Shared` in beiden App-Zielen, `APP_GROUP_ID`, Entitlement App-Gruppe, Info `FrontstageAppGroup`, iOS `NSSupportsLiveActivities: true`, URL-Schema `frontstage` zusätzlich zum MSAL-Schema, `FRONTSTAGE_APP`), `Frontstage/App/FrontstageApp.swift` (Brücke und `WorkTimeSurfaces` mit dem Controller verbinden, `onOpenURL` für `frontstage://worktime[/start/<raw>|/stop]` → CommandCenter), `Frontstage/UI/WorkTime/WorkTimeModel.swift` nur falls nötig
- Test: `FrontstageTests/WorkTime/WorkTimeIntentBridgeTests.swift`, `FrontstageTests/WorkTime/WorkTimeSurfacesTests.swift`, `FrontstageTests/WorkTime/WorkTimeURLTests.swift`

**Interfaces:**
```swift
@MainActor final class WorkTimeIntentBridge {
  static let shared: WorkTimeIntentBridge
  var storeProvider: (() -> DataStore?)?          // gesetzt in FrontstageApp.init: { controller.store }
  enum BridgeError: Error { case unavailable }
  func start(_ activity: WorkActivity, schoolClassText: String?) throws
  func stop() throws -> Bool                       // false: es lief nichts
  func todaySnapshot() throws -> WorkTimeSnapshot
}
@MainActor final class WorkTimeSurfaces {
  static let shared: WorkTimeSurfaces
  init(appGroup: WorkTimeAppGroup, liveActivities: LiveActivityPresenting?, reloadWidgets: @escaping () -> Void, now: @escaping () -> Date, calendar: Calendar)
  func bind(store: DataStore)    // beobachtet `store.revision` (withObservationTracking, neu anmelden) und ruft refresh()
  func refresh()                 // Schnappschuss bauen (Einträge, Unterricht, Einstellungen, Schuljahr), schreiben, Widgets nur bei Änderung neu laden, Live-Aktivität abgleichen, WorkTimeCommandCenter.shared.update(...)
}
protocol LiveActivityPresenting: AnyObject { @MainActor func sync(running: WorkTimeSnapshot.Running?) }
enum WorkTimeURL { static func action(for url: URL) -> Action?; enum Action: Equatable { case show, start(WorkActivity), stop } }
```
Brücke: nach jedem Start/Stopp `WorkTimeSurfaces.shared.refresh()` (auch ohne Szene). Live-Aktivität: nur wenn `ActivityAuthorizationInfo().areActivitiesEnabled` und `workTime.liveActivityEnabled`; laufende Erfassung ohne passende Aktivität → `Activity.request`; andere Kennung → alte beenden, neue starten; keine laufende → alle beenden (`.immediate`). Siri-Sätze (deutsch, mit `\(.applicationName)`): „Starte \(\.$activity) in \(.applicationName)“, „Arbeitszeit starten in \(.applicationName)“, „Arbeitszeit stoppen in \(.applicationName)“, „Arbeitszeit heute in \(.applicationName)“.
- [ ] **Step 1:** Tests: `bridgeStartWritesSnapshot` (In-Memory-Store, Gruppe als `UserDefaults(suiteName:)` im Test), `bridgeStopWithoutRunningReturnsFalse`, `surfacesEndRunningAfterRemoteStop` (Fake `LiveActivityPresenting` zeichnet `sync` auf), `surfacesReloadWidgetsOnlyOnChange`, `urlActions` (`frontstage://worktime`, `/start/grading`, `/stop`, unbekannt → nil).
- [ ] **Step 2:** Context7/Apple-Doku zu `LiveActivityIntent`, `AppShortcutsProvider`, `ActivityKit` vor der ersten Zeile prüfen (Signaturen für iOS/macOS 26); Quelle in den Bericht.
- [ ] **Step 3:** Implementieren; `swift-parse.ps1 -Paths Frontstage,FrontstageTests,Shared` sauber; xcstrings gültig; Kern grün.
- [ ] **Step 4:** Commit `feat(arbeitszeit): Kurzbefehle, Siri, Schnappschuss und Live-Aktivität (FR-20.7, ADR-0018)`.

### Task 4: Widget-Erweiterung (iPad und Mac) und Live-Aktivitäts-Ansicht

**Files:**
- Create: `FrontstageWidgets/FrontstageWidgetsBundle.swift` (`@main WidgetBundle`: `WorkTimeWidget()`, unter `#if os(iOS)` `WorkTimeLiveActivity()`), `FrontstageWidgets/WorkTimeWidget.swift` (`StaticConfiguration(kind: "WorkTimeWidget")`, Provider liest `WorkTimeAppGroup().readSnapshot()`, Zeitleiste ein Eintrag, Neuladen um Mitternacht; Größen `.systemSmall`, `.systemMedium`, iOS zusätzlich `.accessoryRectangular`), `FrontstageWidgets/WorkTimeWidgetViews.swift`, `FrontstageWidgets/WorkTimeLiveActivity.swift` (`#if os(iOS)`, `ActivityConfiguration(for: WorkTimeActivityAttributes.self)`, Sperrbildschirm + minimale Dynamic Island)
- Modify: `project.yml` – zwei Ziele `FrontstageWidgets-iOS` / `FrontstageWidgets-macOS` (`type: app-extension`, Quellen `FrontstageWidgets` und `Shared`, Ressource `Frontstage/Resources/Localizable.xcstrings`, Abhängigkeit `FrontstageCore`, `PRODUCT_NAME`/`PRODUCT_MODULE_NAME: FrontstageWidgets`, `PRODUCT_BUNDLE_IDENTIFIER: com.example.frontstage.widgets`, iOS `TARGETED_DEVICE_FAMILY: "2"`, Info mit `NSExtension: { NSExtensionPointIdentifier: com.apple.widgetkit-extension }`, Versionsschlüssel wie bei den Apps, `FrontstageAppGroup`; Entitlements App-Gruppe, macOS zusätzlich `com.apple.security.app-sandbox: true`); App-Ziele bekommen `- target: FrontstageWidgets-iOS` bzw. `-macOS` als Abhängigkeit (eingebettet). `Frontstage/Resources/Localizable.xcstrings` (Widget-Texte `workTime.widget.*`).
- [ ] **Step 1:** Vor der ersten Zeile: Entscheidung Mac-Widget-Knöpfe nach „Entscheidungen“ oben (Doku prüfen, Quelle in den Bericht). Ansichten nach UI-19: `containerBackground(for: .widget)`, `Text(timerInterval:countsDown:)` mit `.monospacedDigit()`, `Button(intent: StopWorkTimeIntent())`, Schnellstart `Button(intent: StartWorkTimeIntent(activity:))`, Platzhalter „Öffne Frontstage einmal“ ohne Schnappschuss, `widgetURL(URL(string: "frontstage://worktime"))`.
- [ ] **Step 2:** `swift-parse.ps1 -Paths FrontstageWidgets,Shared` sauber; `project.yml` gültiges YAML (`python -c "import yaml"` falls vorhanden, sonst sorgfältig gegen die bestehenden Ziele lesen); xcstrings gültig.
- [ ] **Step 3:** Commit `feat(widgets): Widget Arbeitszeit und Live-Aktivität (FR-20.7, UI-19)`.

### Task 5: Hilfe und Rückfluss

**Files:** `Frontstage/Resources/Localizable.xcstrings` (`help.workTime.body` und `.keywords` um Widget, Sperrbildschirm, Siri/Kurzbefehle, Menü und Tastenkürzel am Mac, Menüleiste, Rückgängig ergänzen), `README.md`, `wiki/Fahrplan.md` (FR-20.7 aus „Später“ in die Zeile Arbeitszeit, FR-20.8/20.9), `wiki/Ueberblick.md`.
- [ ] **Step 1:** Texte ändern (UI-15); Kern-Suite (HelpContentTests) grün.
- [ ] **Step 2:** Commit `docs: Hilfe und Rückfluss Arbeitszeit-Ausbau`.

### Task 6: Prüfen, CI, Sitzungsnotiz, PR

- [ ] **Step 1:** Kern-Suite grün, `swift-parse.ps1 -Paths Frontstage,FrontstageTests,Shared,FrontstageWidgets` sauber.
- [ ] **Step 2:** Gesamtreview (fremder Reviewer) und HIG-Gutachten `apple-design` für Widget, Live-Aktivität, Menü, Menüleiste, Rückgängig; eine Fix-Runde.
- [ ] **Step 3:** Ein CI-Lauf (`gh workflow run ci.yml --ref feature/arbeitszeit-ausbau`).
- [ ] **Step 4:** Sitzungsnotiz-Abschnitt in `docs/sessions/2026-11-30.md` ergänzen (Entscheidungen, Verworfenes, Kosten, weiter: App-Gruppe im Entwicklerkonto anlegen und `APP_GROUP_ID` setzen, AK-77 bis AK-79 am Gerät).
- [ ] **Step 5:** PR, nach grünem CI selbst mergen.
