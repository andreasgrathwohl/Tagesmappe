# iPhone: Arbeitszeit mit Tagesrückblick — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Frontstage läuft auch auf dem iPhone und zeigt dort nur die Arbeitszeit: Tagesrückblick, Uhr, Korrekturstapel, Auswertung, Einrichten.

**Architecture:** Dieselbe App (Ziel `Frontstage-iOS`) mit eigener Wurzel `PhoneRootView`. Die Rechnungen liegen im Kern-Paket, die Einträge laufen über den vorhandenen `DataStore`. Der OneDrive-Abgleich bekommt einen Umfang (`SyncScope`), das iPhone nutzt `.workTime`.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, WidgetKit, ActivityKit, App Intents, UserNotifications, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-29-iphone-arbeitszeit-design.md` (bindend; enthält Entscheidungen, Begründungen, Verworfenes).

## Global Constraints

- iOS 26.0; der CI-Bau nutzt Xcode 26: keine nur ab iOS 27 vorhandene API.
- **Kein Datenformatwechsel:** keine Änderung an `@Model`-Klassen, `FrontstageSchema`, `payload`.
- Bezeichner englisch, Kommentare deutsch, `Swift-Hinweis:` bei nicht offensichtlichen Idiomen (ADR-0009). Texte in `Frontstage/Resources/Localizable.xcstrings`, neue Schlüssel unter `phone.*`, `review.*`, `stack.*`; Anrede du, Verb zuerst (UI-15).
- Dateien nur für das iPhone stehen unter `#if os(iOS)`; das Mac-Ziel übersetzt denselben Ordner.
- Beispiele nur `8b`, `9c`. Keine Klasse, kein Name in Protokollen und Benachrichtigungen. Stapel kennen nur Klasse und Anzahl.
- Tippflächen mindestens 44 pt, Dynamic Type bis zu den Bedienungshilfe-Größen.
- Kern: `.\scripts\swift-test.ps1 -PackagePath C:\Dev\tm-p\Packages\FrontstageCore`. App: `scripts\swift-parse.ps1`. **Ein** CI-Lauf am Ende.

## Review Focus

1. **Eintrag überdeckt die Lücke nur teilweise oder über Mitternacht** → nur der Rest ab 30 Minuten bleibt (Task 1).
2. **Datenordner mit Material und Sitzplänen, iPhone gleicht ab** → keine dieser Dateien wird geladen, geschrieben oder entfernt, auch keine verwaisten Anhänge (Task 2).
3. **Wechsel iCloud → OneDrive am iPhone** mit vorhandenem Material → kein Material im Buch, keine Löschmarken (Task 2, Task 4).
4. **Zweimal schnell auf eine Tätigkeit getippt** → ein Eintrag (Task 5).
5. **Letztes Heft per Dynamic Island, Stapel inzwischen gelöscht oder am iPad gestoppt** → nichts wird negativ, kein Absturz (Task 3, Task 6).

---

### Task 1: Kern – Lücken, „Frei“, Vorschläge

**Files:** Create `Packages/FrontstageCore/Sources/FrontstageCore/WorkTime/DayReview.swift`, `…/DismissedGaps.swift`; Test `Packages/FrontstageCore/Tests/FrontstageCoreTests/WorkTime/DayReviewTests.swift`

**Produces:**
```swift
public struct DayGap: Hashable, Sendable, Identifiable {
  public enum Kind: Hashable, Sendable { case between, afterTeaching }
  public let day: CalendarDay; public let start: Date; public let end: Date; public let kind: Kind
  public var id: String; public var minutes: Int }
public enum DayReview {
  public static let minimumMinutes = 30
  public static let afterTeachingMinutes = 60
  /// Nicht ausgefallene Stunden mit Uhrzeit, nach Beginn sortiert, Überlappungen vereinigt.
  public static func teachingBlocks(on: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod], changes: [ScheduleChange]) -> [ClosedRange<TimeOfDay>]
  public static func gaps(on: CalendarDay, blocks: [ClosedRange<TimeOfDay>], entries: [WorkTimeEntry], dismissed: DismissedGaps, now: Date, calendar: Calendar) -> [DayGap]
  public static func suggestions(for: DayGap, entries: [WorkTimeEntry], countsTeaching: Bool, now: Date, calendar: Calendar, limit: Int) -> [WorkActivity] }
public struct DismissedGaps: Codable, Hashable, Sendable {
  public init(); public mutating func dismiss(_: DayGap); public mutating func restore(_: DayGap)
  public func ranges(on: CalendarDay) -> [ClosedRange<Date>]
  public mutating func prune(before: CalendarDay) }
```
- [ ] Tests (Mo 30.11.2026, Berlin, Blöcke 8:00–8:45, 8:50–9:35, 11:45–12:30): Lücke 9:35–11:45 und danach 12:30–13:30 bei `now` 15:00; Fünf-Minuten-Pause nie; vor 11:45 noch keine Lücke dazwischen; `now` 12:50 noch keine danach, 13:10 → 12:30–13:10; Eintrag 9:35–10:30 → Rest 10:30–11:45; Eintrag bis 11:20 → kein Rest (25 min); laufende Erfassung seit 12:30 → keine danach; Eintrag ab 13:00 → danach 12:30–13:00; „Frei“ entfernt genau diese Lücke, `restore` bringt sie zurück, `prune` räumt auf; Eintrag vom Vorabend über Mitternacht stört nicht; ohne Blöcke keine Lücken; Vorschläge: selber Wochentag und Uhrzeit vor meistgenutzt, `.teaching` nie bei `countsTeaching`.
- [ ] FAIL sehen, umsetzen, grün, Commit `feat(kern): Lücken des Tages für den Rückblick (FR-20.10)`.

### Task 2: Kern – Umfang des Abgleichs

**Files:** Create `…/DataFolder/SyncScope.swift`; Modify `DataFolderPlanner.filesToRead(ledger:)`, `IncomingResolver.resolve(read:ledger:now:)`; Test `…/DataFolder/SyncScopeTests.swift`

**Produces:**
```swift
public enum SyncScope: Hashable, Sendable { case full, workTime
  public var models: Set<SyncModel>; public func contains(_: SyncModel) -> Bool; public func contains(path: String) -> Bool }
```
Beide Funktionen bekommen `scope: SyncScope = .full`. `contains(path:)` ist für `library.json` wahr, für fremde Dateien falsch.
- [ ] Tests: Umfang genau wie im Entwurf; Eltern-Kind-Paare (`timetable/timetableEntry`, `coursePlan/planWeek`, `coursePlan/assessment`, `materialLink/penNote`) liegen je auf derselben Seite; `filesToRead` lässt `Student/…` und `MaterialLink/…` weg; `resolve` entfernt bei `.workTime` weder verwaiste Anhänge noch Kopien ausgeschlossener Modelle, bei `.full` schon.
- [ ] FAIL, umsetzen, grün, Commit `feat(kern): Abgleich auf einen Umfang begrenzen (FR-20.10)`.

### Task 3: Kern – Korrekturstapel und Erinnerungstage

**Files:** Create `…/WorkTime/GradingStack.swift`, `…/WorkTime/ReviewReminderPlan.swift`; Modify `WorkTimeSnapshot.Running` (+ `stackDone: Int?`, `stackTotal: Int?`, Vorgabe `nil`); Tests `GradingStackTests.swift`, `ReviewReminderPlanTests.swift`

**Produces:**
```swift
public struct GradingStack: Codable, Hashable, Sendable, Identifiable {
  public let id: UUID; public let schoolClassText: String?; public private(set) var total: Int; public private(set) var done: Int
  public private(set) var entryIDs: [UUID]; public let createdAt: Date
  public init(id: UUID = UUID(), schoolClassText: String?, total: Int, createdAt: Date)   // total auf 1...500 begrenzt
  public var remaining: Int; public var isFinished: Bool
  public mutating func markDone(); public mutating func undoDone(); public mutating func attach(entryID: UUID)
  public func elapsed(entries: [WorkTimeEntry], now: Date) -> TimeInterval
  public func remainingTime(entries: [WorkTimeEntry], now: Date) -> TimeInterval? }          // nil ohne fertiges Heft oder ohne Zeit
public enum ReviewReminderPlan {
  /// Tage mit Unterricht in `horizon` Tagen ab heute, deren Uhrzeit noch kommt; heute nur bei `todayNeedsReview`.
  public static func days(now: Date, time: TimeOfDay, teachingDays: Set<CalendarDay>, todayNeedsReview: Bool, horizon: Int, calendar: Calendar) -> [CalendarDay] }
```
- [ ] Tests: 7 von 28 in 35 min → 105 min; zwei Einträge summieren; gelöschter Eintrag zählt 0; `markDone` über `total` und `undoDone` unter 0 wirkungslos; alter Schnappschuss ohne Stapelfelder dekodiert; Erinnerung: heute nach 18:00 nicht, Wochenende nicht, heute ohne Lücke nicht.
- [ ] FAIL, umsetzen, grün, Commit `feat(kern): Korrekturstapel und Erinnerungstage (FR-20.11, FR-20.12)`.

### Task 4: App – Umfang im Abgleich und im Umzug

**Files:** Modify `Frontstage/Data/Folder/DataFolderSync.swift` (`scope: SyncScope = .full` im `init`; `readChangedFiles`, `resolve`, `captureLocalChanges`, `writeOutgoing`), `Frontstage/Data/DataLocationController.swift` (`scope` im `init`, Vorgabe `SyncScope.current`; Schritt 5 und beide `DataFolderSync(…)`), Create `Frontstage/Data/Folder/SyncScope+Device.swift` (`@MainActor static var current`: iPhone → `.workTime`); Tests in `FrontstageTests/Data/Folder/DataFolderSyncTests.swift`, `FrontstageTests/Data/DataLocationControllerTests.swift`
- [ ] Tests: `workTimeScopeIgnoresExcludedFiles`, `workTimeScopeDoesNotUploadExcludedRecords`, `moveWithWorkTimeScopeLeavesMaterialOut`.
- [ ] Umsetzen, `swift-parse`, Commit `feat(abgleich): iPhone lädt nur Stundenplan und Arbeitszeit (FR-20.10)`.

### Task 5: App – Modelle für Rückblick, Stapel, Erinnerung

**Files:** Create `Frontstage/WorkTime/GradingStackStore.swift`, `Frontstage/WorkTime/ReviewReminder.swift`, `Frontstage/UI/Phone/DayReviewModel.swift`; Tests `FrontstageTests/WorkTime/GradingStackStoreTests.swift`, `FrontstageTests/UI/DayReviewModelTests.swift`, `FrontstageTests/WorkTime/ReviewReminderTests.swift`

**Produces:**
```swift
@MainActor @Observable final class GradingStackStore { static let shared; init(defaults: UserDefaults)
  private(set) var stacks: [GradingStack]
  func add(schoolClassText: String?, total: Int, at: Date) -> GradingStack; func remove(id: UUID)
  func attach(entryID: UUID, to: UUID); func markDone(id: UUID); func undoDone(id: UUID); func stack(forEntry: UUID?) -> GradingStack? }
@MainActor @Observable final class DayReviewModel { init(store: any WorkTimeStore, defaults: UserDefaults, now:, calendar:)
  private(set) var day: CalendarDay; private(set) var gaps: [DayGap]; private(set) var teachingMinutes: Int; private(set) var hasTimetable: Bool
  private(set) var openDays: [CalendarDay]     // von den letzten sechs Tagen jene mit Lücken
  func select(_: CalendarDay); func suggestions(for: DayGap) -> [WorkActivity]; func end(for: DayGap) -> Date; func setMinutes(_: Int, for: DayGap)
  func fill(_: DayGap, with: WorkActivity); func dismiss(_: DayGap); func undoLast(); func reload() }
protocol ReviewNotificationCenter: AnyObject, Sendable { requestPermission() async -> Bool; replaceAll(with: [DateComponents]) async }
@MainActor final class ReviewReminder { func refresh(store: any WorkTimeStore) async }   // Schlüssel review.reminderEnabled, review.reminderMinutes (1080)
```
- [ ] Tests: `fillCreatesManualEntryAndRemovesGap`, `fillTwiceCreatesOneEntry`, `dismissHidesGapUntilUndo`, `undoRemovesFilledEntry`, `openDaysListsEarlierGaps`, `stackSurvivesReloadFromDefaults`, `stackForUnknownEntryIsNil`, `reminderSchedulesNothingWhenDisabled`.
- [ ] Umsetzen, `swift-parse`, Commit.

### Task 6: App und Erweiterung – Stapel in der Live-Aktivität, Steuerelement

**Files:** Modify `Shared/WorkTime/WorkTimeIntents.swift` (`ToggleWorkTimeIntent: SetValueIntent, LiveActivityIntent`, `MarkGradedIntent: LiveActivityIntent`, nur iOS), `Shared/WorkTime/WorkTimeActivityAttributes.swift` (`stackDone`, `stackTotal` optional), `Frontstage/WorkTime/WorkTimeIntentBridge.swift` (`toggle(_ on: Bool)`, `markGraded()`), `WorkTimeSurfaces.swift` (Stapel in `running`, Steuerelement neu laden), `WorkTimeLiveActivityController.swift`, `FrontstageWidgets/WorkTimeLiveActivity.swift`, `FrontstageWidgets/FrontstageWidgetsBundle.swift`; Create `FrontstageWidgets/WorkTimeControl.swift` (Art `WorkTimeControl`); Tests in `WorkTimeIntentBridgeTests.swift`, `WorkTimeSurfacesTests.swift`
- [ ] Tests: `toggleOnStartsMostUsed`, `toggleOffStops`, `toggleOnWhileRunningDoesNothing`, `markGradedWithoutStackDoesNothing`, `snapshotCarriesStackProgress`.
- [ ] Umsetzen, `swift-parse`, Commit.

### Task 7: App – iPhone-Oberfläche

**Files:** Create in `Frontstage/UI/Phone/`: `PhoneRootView.swift`, `PhoneTodayView.swift`, `DayReviewCard.swift`, `GradingStackCard.swift`, `PhoneSetupView.swift`; Modify `Frontstage/App/FrontstageApp.swift` (Verzweigung), `Frontstage/App/RootView.swift` (gemeinsame Umgebung als Modifikator herausziehen), `Frontstage/App/DebugLaunch.swift` (Startbereich, Demo mit Lücke), `project.yml` (`TARGETED_DEVICE_FAMILY: "1,2"` für App und Widgets, iPhone-Ausrichtung Hochformat und quer), `Localizable.xcstrings`, Hilfeartikel
- [ ] Umsetzen; Startargument `-FrontstagePhoneTab today|report|setup`; `swift-parse`; xcstrings gültig; alle benutzten Schlüssel vorhanden; Commit.

### Task 8: Dokumente

- [ ] PRD (Glossar, FR-20.10 bis FR-20.12, AK, RISK, Q, Lieferstufen, Änderungen), ADR-0025, `docs/adr/README.md`, ARCHITECTURE, DESIGN UI-32, README, `wiki/`, `docs/release/`, Sitzungsnotiz. Nummern vorher gegen `main` prüfen. Commit.

### Task 9: Prüfen und ausliefern

- [ ] Frischer Reviewer über den ganzen Branch, Design-Prüfung mit `apple-design`; Befunde selbst nachprüfen.
- [ ] Nach dem Merge von `feature/intel-runner` auf `main` aufsetzen; iPhone-Bilder in den Job `ipad` von `ci.yml`; ein CI-Lauf; Bilder ansehen.
- [ ] PR, Merge, Tag `v0.1.8` (vorher frei prüfen), `release.yml` und Verteilung beobachten.
