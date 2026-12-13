# Teilplan 24 — Eigene Mac-Oberfläche Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Der Mac bekommt eine eigene Oberfläche: „Heute“ startet mit der Übersicht (Kacheln), eine Stunde öffnet als
Stundenbühne, Vorbereiten ist ein Wochenraster mit Materialregal, und die Menüleiste zeigt die laufende Stunde.

**Architecture:** Neue Ansichten nur hinter `#if os(macOS)`; das iPad bleibt unverändert. Reine Rechenlogik (Zeitstrahl,
Fachfarbe, nächste Ferien) liegt im Kern-Paket und ist unter Windows testbar. Die Modelle (`OverviewModel`,
`WeekGridModel`) bauen auf vorhandenem Code auf: `DayViewModel.content(for:store:storage:)`, `LessonMoment`,
`WorkTimeModel`, `PreparationViewModel`, `LessonActions`. `DayScreen` und `PreparationScreen` wählen am Mac die neuen
Ansichten.

**Tech Stack:** Swift 6, SwiftUI (macOS 26), SwiftData, Swift Testing; FrontstageCore (nur Foundation).

**Spec:** `DESIGN.md` › UI-29 (UI-29.1 bis UI-29.5); `docs/PRD.md` › FR-3.6, FR-3.7 [Later], FR-4.1, FR-4.2, FR-4.3,
Glossar (Übersicht `Overview`, Stundenbühne `LessonStage`, Wochenraster `WeekGrid`, Materialregal `MaterialShelf`),
AK-110 bis AK-114, Q-68. Mockup: `mockup/mac-richtungen.html` (Reiter C = Übersicht, A = Stundenbühne, B =
Wochenraster).

## Decisions & rationale (aus der Sitzung vom 2026-12-13)

- **Kombination statt einer Richtung:** Andreas wählte „C als Startbildschirm, B für Vorbereiten, A für die laufende
  Stunde – passt so“. Abgelehnt: Ist-Zustand mit mehr Feinschliff („das UI für macOS ist wirklich Müll … ich will Design
  und Funktionalität“).
- **Keine Smartboard-Bedienung in der Stundenbühne:** Der Zweitbildschirm ist heute iOS-only
  (`Frontstage/SecondScreen/*` hinter `#if os(iOS)`), der Mac dient dem Vorbereiten (PRD Q-2). Ob der Mac den Beamer
  bespielt, ist Q-68 (offen). Die rechte Spalte zeigt deshalb nur Sitzplan, Leistungsnachweise und „Danach“.
- **Hell und dunkel folgen dem System** (UI-8, FR-16.2); das Mockup zeigte die Übersicht nur dunkel. Delegiert.
- **Fachfarbe wird abgeleitet, nicht gespeichert:** kein Modellfeld (ADR-0020 erlaubt nur additive Änderungen, eine
  Farbe je Fach wäre neue Datenpflege). Fester Index 0…5 aus dem Fachnamen.
- **Fachfarbe aus der Position unter den angezeigten Fächern** (`SubjectTint.index(for:among:)`, delegiert,
  2026-12-13): Fächer normalisiert, ohne Doppelte, alphabetisch sortiert; Index = Position % 6. Grund: Mit FNV-1a % 6
  fallen Mathe und Englisch auf denselben Ton; über die Position sind bis zu sechs Fächer einer Lehrkraft immer
  verschieden. Kosten: Kommt ein neues Fach dazu, können sich Farben verschieben. `index(for:)` (FNV-1a) bleibt
  Rückfall für ein Fach außerhalb der Liste.
- **Überschneidende Stunden im Zeitstrahl als Spuren** (Ausfall + Vertretung bleiben beide anklickbar; Entscheidung
  des Koordinators, 2026-12-13): `DayTimeline.Block` trägt `lane`/`laneCount`, die Ansicht teilt die Blockhöhe.
  Grund: `DayViewModel` legt je Stunde mehrere `.lesson`-Zeilen an; übereinander gezeichnet wäre nur eine anklickbar.
- **⌘K-Suche nicht in diesem Plan** (FR-3.7 ist Later).
- **Kein neuer `AppSection`-Fall:** „Heute“ (`.dayView`) zeigt am Mac die Übersicht; so bleiben ⌘1–⌘5
  (`NavigationCommands.swift`) und `AppSection.initial` unverändert.
- **Ziehen aus dem Regal:** Dateien aus freigegebenen Ordnern werden als `URL` gezogen (vorhandener Weg
  `LessonActions.assign(fileURLs:to:)`), OneDrive-Einträge als `MaterialReference` (vorhandener Weg
  `LessonActions.assign(references:to:)`). Ein gemeinsamer `Transferable`-Typ nimmt beides an.
- **CI-Sparregel:** genau ein CI-Lauf am Ende (CLAUDE.md); Kern-Tests lokal mit `.\scripts\swift-test.ps1`, App-Code vor
  dem Lauf mit `.\scripts\swift-parse.ps1`. Jede vom Prüfer gemeldete Stelle vor dem Lauf selbst nachprüfen, auch
  „nur Warnung“; keine Protokoll-Konformitäten von App-Typen im Testziel.

## Global Constraints

- Mindestversion macOS 26 / iPadOS 26 (ADR-0007); neue Ansichten in `#if os(macOS)`, iPad-Verhalten unverändert.
- Code-Sprache ADR-0009: Bezeichner englisch nach Glossar (`Overview`, `LessonStage`, `WeekGrid`, `MaterialShelf`),
  Kommentare und `///` deutsch, Oberflächentexte deutsch in `Frontstage/Resources/Localizable.xcstrings`, Schlüssel
  englisch. Nicht offensichtliche SwiftUI-Idiome mit `// Swift-Hinweis:` erklären (wie im vorhandenen Code).
- Keine Modelländerung (kein neues `VersionedSchema`).
- Datenhygiene: nur erfundene Beispiele (`8b`, `9c`, `10a`, `Q1`, erfundene Materialnamen); keine Namen in Logs.
- Farben: Gelb nur für „jetzt“ (Kapsel, Ring, Zeitlinie, Ring um die laufende Karte), nie als Textfarbe auf Elfenbein
  (UI-28.1); Signalfarbe nur im Symbol (UI-11); Schrift SF Rounded (UI-7) wie in der App gesetzt.
- Werte aus UI-29: Kacheln Radius 18, Abstand 12; „Jetzt“-Titel 40 pt halbfett; Bühne Radius 20, Thema 34 pt halbfett;
  Glasspalte der Bühne 242 pt; Karten Radius 12, Fachstreifen 4 pt; Materialregal 280 pt.
- `Localizable.xcstrings` nie zeilenweise mergen; neue Schlüssel nur mit `scripts/add_strings.py` (Task 1).

## Review Focus

1. **Kein Unterricht heute / Wochenende / Ferien:** Die Übersicht zeigt in „Jetzt“ die Aussage des Tages (UI-13) statt
   einer leeren Kachel; das Wochenraster zeigt Ferientage als Fläche. Tests in Task 3 und Task 6.
2. **Ausgefallene Stunden (`Lesson.isCancelled`)** zählen nicht als „ohne Material“ und nicht in „x von y
   vorbereitet“. Tests in Task 3 und Task 6.
3. **Keine Glockenzeiten (`Lesson.time == nil`)**: Zeitstrahl fällt auf gleich breite Blöcke zurück, Restzeit fehlt
   statt falsch zu sein. Test in Task 2.
4. **Datei außerhalb freigegebener Ordner** auf eine Karte gezogen: vorhandener Hinweis (`PreparationNotice`), keine
   Kopie. Test in Task 7.
5. **Nicht bei Microsoft angemeldet / offline:** Das Regal zeigt den OneDrive-Teil mit Hinweis statt Fehler; Ordnerteil
   funktioniert weiter. Test in Task 7.

---

### Task 1: Kern-Logik und Werkzeug für Texte

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/MacOverview/DayTimeline.swift`
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/MacOverview/SubjectTint.swift`
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/MacOverview/NonTeachingOutlook.swift`
- Create: `Packages/FrontstageCore/Tests/FrontstageCoreTests/MacOverview/MacOverviewTests.swift`
- Create: `scripts/add_strings.py`

**Interfaces:**
- Produces:
  - `public struct DayTimeline: Equatable, Sendable { public struct Block: Equatable, Sendable { public let index: Int; public let start: Double; public let end: Double; public let lane: Int; public let laneCount: Int }; public let blocks: [Block]; public let nowFraction: Double? }` — Blöcke, deren Spannen sich überschneiden (auch über eine Kette), bilden eine Gruppe: `lane` 0…n-1 in Eingabereihenfolge, `laneCount` = n; sonst `lane 0`, `laneCount 1`. Aneinanderstoßende Blöcke überschneiden sich nicht.
  - `public static func DayTimeline.make(slots: [ClosedRange<TimeOfDay>?], now: TimeOfDay?) -> DayTimeline` — `start`/`end` als Anteil 0…1 der Spanne erste Anfangszeit … letzte Endzeit; `index` = Position in `slots`.
  - `public enum SubjectTint { public static let count = 6; public static func index(for subject: String) -> Int; public static func index(for subject: String, among subjects: [String]) -> Int }` — beide normalisieren getrimmt, klein, NFC (`precomposedStringWithCanonicalMapping`). `index(for:among:)`: Position unter den eindeutigen, alphabetisch sortierten `subjects` % 6; fehlt `subject` darin, gilt `index(for:)` (FNV-1a 32 Bit % 6).
  - `public enum NonTeachingOutlook { public static func next(in periods: [NonTeachingPeriod], after today: CalendarDay) -> (period: NonTeachingPeriod, days: Int)? }`
  - `scripts/add_strings.py <json-datei>`: liest `{"key": "Deutscher Text", …}`, hängt die Schlüssel in `Frontstage/Resources/Localizable.xcstrings` in Einfügereihenfolge hinten an (die Datei ist nicht sortiert), behält Format (`json.dumps(…, indent=2, ensure_ascii=False, separators=(",", " : "))`) und Zeilenende (CRLF/LF), Zustand `translated`, Sprache `de`; bricht bei doppeltem Schlüssel ab. Eingabe als UTF-8 mit oder ohne BOM; fehlende oder unlesbare Eingabe → `FEHLER: …`, Rückgabewert 1.

- [ ] **Step 1: Failing tests** in `MacOverviewTests.swift` (Swift Testing, Muster wie `CalendarDayTests.swift`):
  - `timelineSpansFirstStartToLastEnd`: Slots 7:45–8:30, 8:35–9:20 → Block 0 `start == 0`, Block 1 `end == 1`; `now` 8:30 → `nowFraction` ≈ 45/95.
  - `timelineWithoutTimesUsesEqualBlocks`: drei `nil`-Slots → Blöcke je 1/3 breit, `nowFraction == nil`.
  - `timelineNowOutsideDayIsNil`: `now` 6:00 → `nil`.
  - `subjectTintIsStableAndInRange`: `index(for: "Mathe") == index(for: " mathe ")`, alle Werte in `0..<6`, „Mathe“ ≠ „Deutsch“ für die gewählte Hashfunktion (FNV-1a 32 Bit über klein geschriebenen, getrimmten UTF-8-Text, dann `% 6`; „Mathe“ und „Englisch“ kollidieren dort, daher `index(for:among:)`).
  - `tintAmongSubjectsIsDistinct`: Mathe, Englisch, Deutsch, Physik → vier verschiedene Werte.
  - `tintAmongSubjectsIgnoresCaseAndSpace`, `tintUnknownSubjectFallsBack` (Fach außerhalb der Liste = `index(for:)`), `tintNormalizesUnicode` (zerlegtes „ä“ = zusammengesetztes).
  - `timelineOverlappingSlotsShareLanes` (zwei Slots 9:50–10:35 → Spuren 0 und 1, `laneCount` 2), `timelineSeparateSlotsSingleLane`.
  - `timelineUnsortedSlotsKeepIndex`, `timelineNowAtEndIsOne` (`now` 9:20 → `nowFraction == 1`), `outlookLastHolidayDayIsZero` (heute = letzter Ferientag → `days == 0`).
  - `outlookFindsNextPeriod`: Perioden 22.12.–6.1. und 10.2.–14.2., heute 15.12. → erste, `days == 7`.
  - `outlookTodayInsidePeriodIsZero`: heute 23.12. → erste, `days == 0`.
  - `outlookNoneAfterLastIsNil`.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter MacOverviewTests` → FAIL (Typen fehlen).
- [ ] **Step 3:** Implementieren wie in Interfaces.
- [ ] **Step 4:** `.\scripts\swift-test.ps1 -Filter MacOverviewTests` → PASS; dann ohne Filter → alles grün.
- [ ] **Step 5:** `scripts/add_strings.py` schreiben; mit einer Probedatei `{"zz.probe": "Probe"}` laufen lassen, prüfen, dass `git diff` nur diesen Schlüssel zeigt, wieder zurücksetzen (`git checkout -- Frontstage/Resources/Localizable.xcstrings`).
- [ ] **Step 6:** Commit `feat(kern): Zeitstrahl, Fachfarbe und nächste Ferien für die Mac-Übersicht`.

### Task 2: Zeitstrahl-Ansicht und Debug-Start der Bühne

**Files:**
- Create: `Frontstage/UI/MacOverview/DayTimelineView.swift` (`#if os(macOS)`)
- Modify: `Frontstage/App/DebugLaunch.swift` (neues Startargument)

**Interfaces:**
- Consumes: `DayTimeline.make(slots:now:)` (Task 1); `DayRow`, `LessonRow` (`Frontstage/UI/Shared/LessonRow.swift`).
- Produces:
  - `struct DayTimelineView: View { init(rows: [DayRow], selected: LessonKey?, now: TimeOfDay?, onSelect: (LessonKey) -> Void) }` — Glasstreifen (`glassEffect` wie `SmartboardBar`), Blöcke je Zeile (gewählte im Akzent, `.noLesson` schraffiert mit „Frei“, ausgefallen durchgestrichen), gelbe Zeitlinie mit Uhrzeit-Marke. Slots = `DayRow`-Zeiten (`.lesson(row) → row.lesson.time`, `.noLesson(_, time)`).
  - `DebugLaunch.openStage: Bool` aus `-FrontstageOpenStage YES` (nur Bildschirmfotos; öffnet in Task 4 die Bühne der laufenden oder ersten Stunde).

- [ ] **Step 1:** Ansicht schreiben (keine Logik außer Zuordnung; Rechnung in `DayTimeline`).
- [ ] **Step 2:** `DebugLaunch.openStage` ergänzen, Kopfkommentar der Datei um die Zeile ergänzen.
- [ ] **Step 3:** `.\scripts\swift-parse.ps1` → 0 Syntaxfehler.
- [ ] **Step 4:** Commit `feat(mac): Zeitstrahl des Tages`.

### Task 3: OverviewModel

**Files:**
- Create: `Frontstage/UI/MacOverview/OverviewModel.swift` (plattformneutral, damit die Tests laufen)
- Test: `FrontstageTests/UI/OverviewModelTests.swift`

**Interfaces:**
- Consumes: `DayViewModel.content(for:store:storage:)` (`Frontstage/UI/DayView/DayViewModel.swift:170`), `LessonMoment.current(lessons:now:)` (FrontstageCore `DayView/LessonMoment.swift`), `PreparationStore.nonTeachingPeriods()`, `NonTeachingOutlook.next` (Task 1), `WorkTimeModel(store:now:calendar:)` (`Frontstage/UI/WorkTime/WorkTimeModel.swift:13`, Zeitraum `.week`, `report?.days`, Soll über `periodTargetMinutes`/Einstellungen).
- Produces:
  - `@MainActor @Observable final class OverviewModel { init(environment: AppEnvironment, workTime: any WorkTimeStore) }`
  - `var today: CalendarDay`, `var rows: [DayRow]`, `var content: DayContent`
  - `var focus: OverviewFocus?` mit `enum OverviewFocus: Equatable { case running(LessonRow, remainingMinutes: Int, progress: Double); case upcoming(LessonRow, startsInMinutes: Int?) }` — laufend, sonst nächste Stunde des Tages, sonst `nil`.
  - `var nextLesson: LessonRow?` (die Zeile nach `focus`, für „Danach“)
  - `var openLessons: [LessonRow]` — Stunden der nächsten fünf Schultage (ab morgen, Tage mit `DayContent.rows`), ohne Material, nicht ausgefallen, chronologisch.
  - `var workWeek: (days: [Int], totalMinutes: Int, targetMinutes: Int)` — Minuten Mo–Fr.
  - `var holiday: (title: String, days: Int)?`
  - `func reload()`, `func tick()` (30-s-Takt wie `DayView.swift:142`).

- [ ] **Step 1: Failing tests** (Muster `FrontstageTests/UI/DayViewModelTests.swift`, Store aus `makeStore()` in `FrontstageTests/Data/Fixtures.swift`, Umgebung aus `Fixtures.environment(…)` in `FrontstageTests/TestSupport/UIFixtures.swift:75`):
  - `focusIsRunningLesson`: 9c Englisch 3. Stunde, `now` mitten drin → `.running`, `remainingMinutes` stimmt mit `LessonMoment` überein.
  - `focusIsNextLessonInBreak`: `now` in der Pause → `.upcoming` mit der nächsten Stunde.
  - `noFocusOnNonTeachingDay`: Tag in Ferien → `focus == nil`, `content == .nonTeachingDay`.
  - `openLessonsSkipCancelledAndPrepared`: drei Stunden morgen (eine mit Material, eine ausgefallen, eine leer) → genau die leere.
  - `openLessonsStopAfterFiveSchoolDays`: leere Stunde am sechsten Schultag fehlt.
  - `holidayCountdown`: Ferien in 7 Tagen → `holiday?.days == 7`.
- [ ] **Step 2–4:** Implementieren; Tests laufen erst im CI-Lauf (App-Ziel). Lokal `.\scripts\swift-parse.ps1`.
- [ ] **Step 5:** Commit `feat(mac): Modell der Übersicht`.

### Task 4: Übersicht und Stundenbühne

**Files:**
- Create: `Frontstage/UI/MacOverview/OverviewView.swift` (neu)
- Create: `Frontstage/UI/MacOverview/LessonStageView.swift`
- Modify: `Frontstage/UI/DayView/DayView.swift` (`DayScreen`/`DayViewHost`, Zeile 57–73: am Mac `OverviewHost` statt `DayView`)

**Interfaces:**
- Consumes: `OverviewModel` (Task 3), `DayTimelineView` (Task 2), `DayViewModel` (für Blättern, Öffnen: `openAction(for:)`, `open(_:anchor:)`, `ViewerView(linkID:)` als Sheet wie `DayView.swift:208`), `MaterialTile` (`Frontstage/UI/DayView/MaterialTile.swift`), `SignalCapsule(.now(remainingMinutes:), size: .detail)`, `LessonProgressLine` (`DayLessonDetail.swift:219`), `PlanHintLabel(markers:)`, `SeatingPlanButton(schoolClass:day:capsule:isPresented:)` + `.seatingPlanSheet(isPresented:schoolClass:day:)` (`Frontstage/UI/Seating/SeatingPlanSheet.swift`), `SubjectTint.index(for:among:)` mit den Fächern des angezeigten Tages.
- Produces: `struct OverviewView: View`, `struct LessonStageView: View { init(row: LessonRow, rows: [DayRow], now: TimeOfDay?, next: LessonRow?, actions: DayRowActions) }`.

Verhalten (UI-29.1, UI-29.2):
- Übersicht: `Grid` 3 Spalten (1,55 : 1 : 1), 2 Zeilen; Kachel „Jetzt“ über beide Zeilen links. Kacheln „Heute“, „Arbeitszeit · diese Woche“, „Noch offen“ (Knopf „In der Woche öffnen“ setzt `selection` auf `.preparation` über `RootView`-Binding `focusedSceneValue(\.appSection)` bzw. eine Umgebungsaktion wie `\.showSetup`), „Bald“. Ohne `focus` zeigt „Jetzt“ die Aussage des Tages (UI-13) über das vorhandene `enum DayEmptyState` (`Frontstage/UI/DayView/DayEmptyState.swift:5`, `DayEmptyState.make(content:sourceKind:fetchedAt:lastError:hasTimetableEntries:)`, Darstellung wie `DayView.emptyView(_:)` in `DayView.swift:423`).
- Klick auf „Jetzt“ oder eine Zeile in „Heute“ öffnet die Stundenbühne in einem `NavigationStack` (Push, Zurück-Knopf in der Werkzeugleiste).
- `focusedSceneValue(\.dayNavigation, …)` bleibt gesetzt (wie `DayView.swift:125-133`), damit ⌘T/⌘←/⌘→ funktionieren.
- Bühne: Zeitstrahl oben, Bühne deckend Radius 20, Material als `MaterialTile` in Reihenfolge, erstes mit Akzent-Rahmen; Hinweis (`info.toPrepare`) und Hausaufgabe als ruhige Flächen, „Danach“. Rechte Glasspalte 242 pt: Sitzplan-Knopf (nur mit Klassenliste), `PlanHintLabel`. **Keine** Smartboard-Bedienung (Q-68).
- Mit `DebugLaunch.openStage` öffnet die Übersicht beim Start die Bühne der laufenden, sonst ersten Stunde.

- [ ] **Step 1:** Ansichten schreiben; Texte per `scripts/add_strings.py` (Schlüssel `overview.now`, `overview.today`, `overview.workWeek`, `overview.open`, `overview.open.action` = „In der Woche öffnen“, `overview.soon`, `overview.soon.days %lld` = „%lld Tage“, `overview.soon.until %@` = „bis %@“, `stage.next %@` = „Danach: %@“, `stage.homework`, `stage.hint`; deutsche Werte wie im Mockup).
- [ ] **Step 2:** `.\scripts\swift-parse.ps1` → 0 Fehler. Diff selbst auf Typfehler lesen (Swift auf Windows nicht typprüfbar).
- [ ] **Step 3:** Commit `feat(mac): Übersicht als Start von Heute, Stundenbühne`.

### Task 5: Laufende Stunde in der Menüleiste

**Files:**
- Modify: `Frontstage/UI/WorkTime/WorkTimeMenuBarExtra.swift`
- Create: `Frontstage/UI/MacOverview/LessonStatusSource.swift`
- Modify: `Frontstage/App/FrontstageApp.swift` (Bindung beim Start, wie `WorkTimeSurfaces.shared.bind(to:)`)
- Test: `FrontstageTests/UI/LessonStatusSourceTests.swift`

**Interfaces:**
- Consumes: `RunningLesson.key(in:at:calendar:)` (`Frontstage/ClassScreen/RunningLesson.swift:10`), `LessonMoment`.
- Produces: `@MainActor @Observable final class LessonStatusSource { static let shared; func bind(store: DataStore); var current: (label: String, remainingMinutes: Int, next: String?)?; func refresh(now: Date) }` — `label` = „9c“ (Klasse normalisiert), Text der Kapsel `"\(label) · \(remainingMinutes) Min."` über Schlüssel `menuBar.lesson %@ %lld`.

- [ ] **Step 1: Failing tests:** `currentDuringLesson` (Label und Restzeit), `nilInBreak`, `nilWithoutStore`.
- [ ] **Step 2:** Implementieren; Takt 30 s, solange die Menüleiste aktiv ist.
- [ ] **Step 3:** `WorkTimeMenuBarExtra`: Label zeigt bei `current != nil` zusätzlich die Kapsel (Text, gelber Grund nur im Menüleisten-Label über `Image`/Text-Stil, sonst Text); Menü oben „9c Englisch · noch 23 Min.“, „Danach: …“, „Stunde zeigen“ (öffnet Hauptfenster wie „Arbeitszeit zeigen“, Bereich `.dayView`, Bühne). Abschaltbar über den vorhandenen Schalter `menuBarEnabled`.
- [ ] **Step 4:** `.\scripts\swift-parse.ps1`; Commit `feat(mac): laufende Stunde in der Menüleiste`.

### Task 6: WeekGridModel und Wochenraster

**Files:**
- Create: `Frontstage/UI/MacPreparation/WeekGridModel.swift` (plattformneutral)
- Create: `Frontstage/UI/MacPreparation/WeekGridView.swift` (`#if os(macOS)`)
- Modify: `Frontstage/UI/Preparation/PreparationView.swift` (`PreparationScreen`/`PreparationHost`, Zeile 79–95: am Mac `WeekGridView`)
- Test: `FrontstageTests/UI/WeekGridModelTests.swift`

**Interfaces:**
- Consumes: `PreparationViewModel` (`days: [PreparationDay]`, `weekStart`, `showPrevious/Next/ThisWeek()`, `reload()`), `SubjectTint.index(for:among:)` mit den Fächern der angezeigten Woche, `LessonDetailView` (vorhandenes Bearbeiten), `MaterialDropTarget`-Weg.
- Produces:
  - `struct WeekGridModel { init(days: [PreparationDay], today: CalendarDay, runningKey: LessonKey?) }`
  - `let columns: [CalendarDay]` (Mo–Fr; Sa/So nur, wenn `PreparationViewModel` sie liefert)
  - `let periods: [Int]` (alle vorkommenden Stundennummern, sortiert)
  - `func cell(day: CalendarDay, period: Int) -> WeekGridCell` mit `enum WeekGridCell: Equatable { case lesson(LessonRow, isOpen: Bool, isRunning: Bool); case free; case nonTeaching(title: String) }`
  - `let prepared: Int`, `let total: Int` (ohne ausgefallene Stunden)
- Ansicht (UI-29.3): Kopf „KW n“ + Datumsspanne, Blättern über vorhandene Methoden, `focusedSceneValue(\.weekNavigation, …)` wie `PreparationView.swift:132-141`. Karten wie UI-29.3; Ferien als schraffierte Fläche über die betroffenen Tage; Fuß „%lld von %lld Stunden vorbereitet“ mit Balken. Klick auf eine Karte → `LessonDetailView` per Push in `NavigationStack`. Wochen-Leistungsnachweise (`weekAssessments`) als Zeile über dem Raster.

- [ ] **Step 1: Failing tests:** `gridHasWeekdaysAndPeriods`, `cancelledLessonNotCounted`, `openMeansNoMaterial`, `nonTeachingDayBecomesArea`, `runningLessonMarked`.
- [ ] **Step 2:** Modell implementieren; Ansicht schreiben; Texte per `scripts/add_strings.py` (`weekGrid.week %lld` = „KW %lld“, `weekGrid.prepared %lld %lld` = „%lld von %lld Stunden vorbereitet“, `weekGrid.missing` = „Material fehlt“, `weekGrid.dropHere` = „Hier ablegen“).
- [ ] **Step 3:** `.\scripts\swift-parse.ps1`; Commit `feat(mac): Vorbereiten als Wochenraster`.

### Task 7: Materialregal und Ziehen auf Karten

**Files:**
- Create: `Frontstage/UI/MacPreparation/MaterialShelfView.swift` (`#if os(macOS)`)
- Create: `Frontstage/UI/MacPreparation/MaterialDrop.swift`
- Modify: `Frontstage/Storage/StorageService.swift` (neu: Ordnerinhalt einer Freigabe auflisten)
- Modify: `Frontstage/UI/MacPreparation/WeekGridView.swift` (Ablageziel je Karte)
- Modify: `project.yml` (exportierter Datentyp für `MaterialDrop`, nur macOS-Ziel, `UTExportedTypeDeclarations` mit `com.frontstage.material-reference`, konform zu `public.data`)
- Test: `FrontstageTests/Storage/StorageServiceListingTests.swift`, `FrontstageTests/UI/MaterialDropTests.swift`

**Interfaces:**
- Consumes: `StorageService.grants: [FolderGrant]`, `FolderGrantStore.resolvedURL(for:)` (`Frontstage/Storage/FolderGrantStore.swift:88`, privat in `StorageService` – deshalb die neue Methode dort), `OneDrivePickerModel(storage:kinds:)` (`Frontstage/UI/Shared/OneDrivePicker.swift`), `OneDriveEntry.directReference` (FrontstageCore `Storage/OneDrive/OneDriveEntry.swift:41`), `LessonActions.assign(fileURLs:to:)` und `assign(references:to:)` (`Frontstage/UI/Shared/LessonActions.swift:58,84`), `PreparationNotice`.
- Produces:
  - `StorageService.files(in grant: FolderGrant) throws -> [URL]` — eine Ebene, nur Dateien, unter Security Scope, sortiert nach Name, ohne versteckte Dateien.
  - `enum MaterialDrop: Transferable { case file(URL); case reference(MaterialReference) }` — `ProxyRepresentation` für `URL` beim Import, `CodableRepresentation(contentType: .frontstageMaterialReference)` für Referenzen; `extension UTType { static let frontstageMaterialReference = UTType(exportedAs: "com.frontstage.material-reference") }`.
  - `struct MaterialShelfView: View` — Glas 280 pt; oben Quelle als Menü (jede Freigabe, „OneDrive“ nur mit `isMicrosoftSignedIn`), darunter Dateien mit Symbol und Name; jede Zeile `.draggable(MaterialDrop…)`. Offline oder abgemeldet: Hinweiszeile statt Liste. Fuß: Tipp „Datei aus dem Finder direkt auf eine Stunde ziehen.“
  - Karte: `.dropDestination(for: MaterialDrop.self)` → `.file` sammelt URLs für `assign(fileURLs:to:)`, `.reference` für `assign(references:to:)`; Fehler über `PreparationNotice` wie `MaterialDropTarget`.

- [ ] **Step 1: Failing tests:** `listsFilesOfGrantOneLevel` (temporärer Ordner mit zwei Dateien, einem Unterordner, einer versteckten Datei → zwei Dateien), `dropFileOutsideGrantsShowsNotice` (Fake-Aktionen werfen `.outsideGrantedFolders` → Hinweis, keine Zuordnung), `referenceDropAssigns` (Fake zählt `assign(references:)`).
- [ ] **Step 2:** Implementieren; Texte per `scripts/add_strings.py` (`shelf.title` = „Materialregal“, `shelf.source.oneDrive` = „OneDrive“, `shelf.oneDrive.signedOut` = „Bei Microsoft anmelden, um OneDrive hier zu sehen.“, `shelf.offline` = „Offline – OneDrive ist gerade nicht erreichbar.“, `shelf.tip` = „Datei aus dem Finder direkt auf eine Stunde ziehen.“).
- [ ] **Step 3:** `.\scripts\swift-parse.ps1`; Commit `feat(mac): Materialregal mit Ziehen auf Stunden`.

### Task 8: Bildschirmfotos, Doku, ein CI-Lauf

**Files:**
- Modify: `.github/workflows/ci.yml` (Schritt „Screenshots (macOS)“: zusätzlich `NAME="mac-$MODE-stage"` mit `-FrontstageInitialSection dayView -FrontstageOpenStage YES`)
- Modify: `DESIGN.md` (`## Changes`: „UI-29 umgesetzt …“ mit tatsächlich gebauten Werten), `docs/sessions/2026-12-13.md` (Abschnitt Teilplan 24)

- [ ] **Step 1:** ci.yml ergänzen (eine weitere Schleifenzeile, kein neuer Bau).
- [ ] **Step 2:** Gesamten Diff gegen `origin/main` selbst lesen: fehlende Importe, `#if os(macOS)` um jede neue Ansicht, Namen gleich den Interfaces, jede neue Zeichenkette in `Localizable.xcstrings`.
- [ ] **Step 3:** Abschluss-Review (ganzer Branch, Fokus Compilerfehler und Review Focus); jede gemeldete Stelle selbst prüfen.
- [ ] **Step 4:** Ein CI-Lauf: `gh workflow run ci.yml --ref feature/mac-oberflaeche`; bei Fehler erst Log und `TestResults.xcresult` lesen, beheben, dann ein neuer Lauf.
- [ ] **Step 5:** Bildschirmfotos `mac-light-dayView`, `mac-dark-dayView`, `mac-*-stage`, `mac-*-preparation` aus dem Artefakt Andreas zeigen; Doku nachziehen; PR und Merge nach Grün.
