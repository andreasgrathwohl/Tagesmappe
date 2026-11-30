# Arbeitszeit erfassen und auswerten — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Neuer Bereich „Arbeitszeit“: Start/Stopp an iPad und Mac über den vorhandenen Abgleich, Nachtragen, Unterricht automatisch aus dem Stundenplan, Übersicht mit Jahreskonto und Auswertungen, CSV (FR-20 bis FR-20.6, UI-18).

**Architecture:** Ein Arbeitszeit-Eintrag ist ein abgeglichener Datensatz mit Beginn und optionalem Ende; „läuft“ = Ende leer (ADR-0017). Alle Regeln (laufende Erfassung, Aufteilen über Tage, Unterrichtszeit, Soll/Jahreskonto, Auswertung, CSV) liegen als reine Logik im Kern `Packages/FrontstageCore/Sources/FrontstageCore/WorkTime/` und sind unter Windows testbar. Die App ergänzt zwei SwiftData-Modelle nach dem Muster von `ThemeRecord` (beide Datenorte), einen `DataStore`-Teil, einen Schritt im Zusammenführen und eine Seite mit Swift Charts.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Charts, Swift Testing (`@Test`, `#expect`), XcodeGen.

**Spec:** `docs/superpowers/specs/2026-11-30-arbeitszeit-design.md` (bindend: Verhalten, Regeln, Zahlen). Dazu PRD FR-20 bis FR-20.7, AK-70 bis AK-76, RISK-13; ADR-0017; ARCHITECTURE.md Area daten „Arbeitszeit“ und Nebenläufigkeit; DESIGN.md UI-18.

## Global Constraints

- iCloud-Regeln (ADR-0002): kein `@Attribute(.unique)`/`#Unique`, jede Eigenschaft optional oder mit Vorgabewert, keine Pflicht-Beziehungen.
- Code-Sprache (ADR-0009): Bezeichner englisch nach Glossar-Spalte „Im Code“ (`WorkTime`, `WorkTimeEntry`, `WorkActivity`, `runningEntry`, `TeachingTime`, `weeklyTargetMinutes`, `WorkTimeBalance`, `WorkTimeReport`); Kommentare und `///` deutsch; Swift-Idiome als `Swift-Hinweis:` kommentieren.
- Oberflächentexte deutsch in `Frontstage/Resources/Localizable.xcstrings` (Format: `"key": {"localizations": {"de": {"stringUnit": {"state": "translated", "value": "…"}}}}`), Schlüssel englisch mit Präfix `workTime.`; Wortlaut nach UI-15 (du, Verb zuerst, Systemformate).
- Vorgaben: Wochensoll 2460 Minuten (41 h), freie Arbeitstage 40, Unterricht zählen an; Ersatzdauer einer Stunde ohne Zeit 45 Minuten; „vergessen?“ ab 10 h Laufzeit; abends = ab 18:00 Mo–Fr; langer Tag = über 600 Minuten.
- Kern lokal: `.\scripts\swift-test.ps1` (`-Filter <Suite>`). App-Code: `.\scripts\swift-parse.ps1` vor dem CI-Lauf. **Genau ein** CI-Lauf (`gh workflow run ci.yml --ref feature/arbeitszeit`) am Ende (Task 8); schlägt er fehl: erst `TestResults.xcresult` und Log lesen, Ursache beheben, dann ein neuer Lauf.
- Datenhygiene: nur erfundene Beispiele (Klassen `8b`, `9c`, `6c`, Notiz „KA 1“).
- Kostenlos: kein Kauf-Check (FR-13, Kern kostenlos).
- Branch `feature/arbeitszeit` (Doku-Commit `e76e16a` liegt schon darauf). Merge per PR, selbst mit `gh pr merge`, sobald Kern-Tests, Review und CI grün sind.

## Entscheidungen & Begründung (Wunsch von Andreas am 2026-11-30, alle Einzelregeln delegiert – keine Rückfragen)

- Laufende Erfassung = Eintrag ohne Ende im Datenort, nicht nur lokal (Stopp am anderen Gerät wäre sonst unmöglich), kein Live-Kanal/Server (NFR-2, beide Geräte müssten gleichzeitig wach sein), kein Ereignisprotokoll (Auswerten und Korrigieren unnötig schwer). → ADR-0017.
- Höchstens eine laufende Erfassung; nach dem Abgleich läuft die zuletzt begonnene, ältere enden beim Beginn der nächstjüngeren – deterministisch, damit beide Geräte gleich entscheiden.
- Unterricht wird berechnet, nicht erfasst (der Stundenplan kennt ihn); abschaltbar; dann ist Tätigkeit Unterricht wählbar. Grenze: heutiger Stundenplan gilt rückwirkend (RISK-13).
- Feste Tätigkeitsliste (vergleichbar über Jahre), Freitext in der Notiz.
- Einstellungen als ein abgeglichener Datensatz, zusammengeführt wie das Erscheinungsbild (`ThemeMerger` wiederverwenden: gleiche Regel „ältester bleibt, Inhalt des zuletzt geänderten“).
- Eine Seite (Uhr oben, Auswertung darunter), nicht zwei Seiten – die laufende Dauer bleibt beim Lesen sichtbar (UI-18).
- Q-48 (HIG-Befunde zur Lösungsspalte, DESIGN.md) wird in diesem Plan mit erledigt, weil DESIGN.md sie „mit der nächsten App-Änderung“ verlangt und so kein eigener CI-Lauf nötig ist (Task 7).

## Review Focus

1. **Laufende Erfassung über Mitternacht und Sommerzeitwechsel** — Minuten landen auf den richtigen Tagen, Summe = echte Dauer (Task 1, `WorkTimeSlicerTests.splitsAcrossMidnight`, `…acrossDSTChange`).
2. **Zwei laufende Erfassungen nach dem Abgleich** (beide offline gestartet, auch gleicher Beginn) — genau eine läuft, keine Überlappung (Task 1 Kern, Task 5 `WorkTimeStoreTests.mergeEndsOlderRunningEntries`).
3. **Stopp/Wechsel auf veraltetem Stand** — das andere Gerät hat schon gestoppt: `stopWork` ohne laufende Erfassung tut nichts und wirft nicht; `stopWork(at:)` vor dem Beginn setzt Ende = Beginn (Task 5).
4. **Kein Schuljahr / kein Stundenplan / Stunde ohne Zeit** — Auswertung funktioniert, Jahreskonto `nil`, Unterricht 45 min ohne Uhrzeit, nicht im Raster nach Uhrzeit (Task 2, Task 3, Task 6 Modelltest).
5. **Ende vor Beginn / Datenordner einer älteren Version** — nicht speicherbar (`WorkTimeError.endBeforeStart`); fehlende optionale Schlüssel dekodieren als `nil` (Task 4 `workTimeEntryPayloadDecodesWithoutOptionals`, Task 5).

---

### Task 1: Kern – Werte, Regeln, laufende Erfassung, Aufteilen über Tage

**Files:**
- Create: `Packages/FrontstageCore/Sources/FrontstageCore/WorkTime/WorkTimeEntry.swift` (WorkActivity, WorkTimeOrigin, WorkTimeEntry, WorkTimeSettings)
- Create: `…/WorkTime/WorkTimeRules.swift`, `…/WorkTime/WorkTimeReconciler.swift`, `…/WorkTime/WorkTimeSlicer.swift`
- Test: `Packages/FrontstageCore/Tests/FrontstageCoreTests/WorkTime/WorkTimeEntryTests.swift`, `WorkTimeReconcilerTests.swift`, `WorkTimeSlicerTests.swift`

**Interfaces (Produces):**
```swift
public enum WorkActivity: String, CaseIterable, Codable, Sendable {
  case teaching, preparation, grading, meetings, conversations, supervision, training, administration, events, other
  public init(raw: String?)            // unbekannt/nil → .other
}
public enum WorkTimeOrigin: String, Codable, Sendable { case timer, manual }   // init(raw:) unbekannt → .manual
public struct WorkTimeEntry: Hashable, Sendable, Identifiable {
  public var id: UUID; public var start: Date; public var end: Date?
  public var activity: WorkActivity; public var schoolClassText: String?; public var subjectText: String?
  public var note: String?; public var origin: WorkTimeOrigin; public var createdAt: Date
  public var isRunning: Bool { end == nil }
  public var schoolClass: SchoolClass? { get }   // nil bei leerem/Leerraum-Text
  public var subject: Subject? { get }
  public func duration(now: Date) -> TimeInterval   // max(0, (end ?? now) − start)
}
public struct WorkTimeSettings: Hashable, Codable, Sendable {
  public var weeklyTargetMinutes: Int; public var daysOffPerYear: Int; public var countsTeaching: Bool
  public static let standard: WorkTimeSettings   // 2460, 40, true
}
public enum WorkTimeRules {
  public static let forgottenThreshold: TimeInterval   // 36_000
  public static func isProbablyForgotten(_ entry: WorkTimeEntry, now: Date) -> Bool   // läuft und > Schwelle
  public static func isValid(start: Date, end: Date?) -> Bool                        // end == nil || end > start
  public static func overlapping(_ entry: WorkTimeEntry, in others: [WorkTimeEntry], now: Date) -> [UUID] // ohne entry selbst
}
public struct RunningEntryCandidate: Hashable, Sendable { public let id: UUID; public let start: Date; public let createdAt: Date }
public enum WorkTimeReconciler {
  /// id → neues Ende für jede laufende Erfassung, die beendet werden muss; leer bei ≤ 1.
  public static func endings(for running: [RunningEntryCandidate]) -> [UUID: Date]
}
public struct WorkTimeSlice: Hashable, Sendable { public let day: CalendarDay; public let start: Date; public let end: Date
  public var minutes: Double { get } }
public enum WorkTimeSlicer {
  public static func slices(start: Date, end: Date, calendar: Calendar) -> [WorkTimeSlice]   // an Mitternacht geteilt; end <= start → []
}
```

- [ ] **Step 1: Tests schreiben** (Kalender: `var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!`)
  - `activityFromUnknownRawIsOther`: `WorkActivity(raw: "gardening") == .other`, `WorkActivity(raw: nil) == .other`, `WorkActivity(raw: "grading") == .grading`.
  - `durationOfRunningEntryUsesNow`: Beginn 10:00, `end == nil`, `duration(now: 10:30) == 1800`; Beginn nach `now` → 0.
  - `classAndSubjectFromText`: `schoolClassText = "8 b"` → `schoolClass?.normalized == "8b"`; `"  "` → `nil`.
  - `forgottenAfterTenHours`: läuft seit 10 h → false, seit 10 h 1 min → true; beendeter Eintrag → false.
  - `validity`: `isValid(start: t, end: t) == false`, `end: t+1 → true`, `end: nil → true`.
  - `overlappingFindsOthers`: A 9–10, B 9:30–11, C 11–12 → für A `[B.id]`; C berührt B nur am Rand → nicht überlappend.
  - `reconcilerKeepsLatestStart`: Läufer 15:00 (A) und 15:10 (B) → `[A.id: 15:10]`; drei Läufer 14:00/15:00/16:00 → älteste endet 15:00, mittlere 16:00.
  - `reconcilerTieBreaksByCreatedAtThenID`: gleicher Beginn → der mit späterem `createdAt` läuft weiter; gleiches `createdAt` → größere `uuidString` läuft; der andere endet = gemeinsamer Beginn.
  - `reconcilerSingleOrNone`: 0 oder 1 Läufer → leer.
  - `splitsAcrossMidnight`: 22:30–01:15 → zwei Scheiben (90 min am ersten Tag, 75 min am zweiten).
  - `acrossDSTChange`: 2026-10-25 01:00–04:00 Berlin → eine Scheibe mit 240 Minuten (echte Dauer), Tag 25.10.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter WorkTime` → FAIL (Typen fehlen).
- [ ] **Step 3:** Typen nach den Interfaces implementieren. Reconciler: Läufer sortiert nach `(start, createdAt, id.uuidString)` aufsteigend; jeder außer dem letzten endet beim `start` seines Nachfolgers.
- [ ] **Step 4:** `.\scripts\swift-test.ps1 -Filter WorkTime` → PASS; danach volle Suite ohne Filter → PASS.
- [ ] **Step 5:** Commit `feat(kern): Arbeitszeit-Eintrag, laufende Erfassung, Aufteilen über Tage (FR-20.1)`.

### Task 2: Kern – Unterrichtszeit, Zeitraum, Soll und Jahreskonto

**Files:**
- Create: `…/WorkTime/TeachingTimeCalculator.swift`, `…/WorkTime/WorkTimePeriod.swift`, `…/WorkTime/WorkTimeBalance.swift`
- Test: `…/Tests/FrontstageCoreTests/WorkTime/TeachingTimeCalculatorTests.swift`, `WorkTimePeriodTests.swift`, `WorkTimeBalanceTests.swift`

**Interfaces:**
- Consumes: vorhandene `TimetableCalculator.lessons(on:timetable:nonTeachingPeriods:changes:) -> [Lesson]` (`Lessons/TimetableCalculator.swift`), `Lesson.time`, `Lesson.isCancelled`, `Lesson.key.schoolClass/.subject`; `SchoolYear` (`CoursePlan/SchoolYear.swift`); `TeachingWeekCalculator.weeks(of:nonTeachingPeriods:) -> [TeachingWeek]`; `CalendarDay.adding(days:)`, `.weekday`, `.mondayOfWeek`, `.dayNumber`.
- Produces:
```swift
public struct TeachingSession: Hashable, Sendable {
  public let day: CalendarDay; public let time: ClosedRange<TimeOfDay>?; public let minutes: Int
  public let schoolClass: SchoolClass; public let subject: Subject }
public enum TeachingTimeCalculator {
  public static let fallbackMinutes: Int   // 45
  /// Tage from…through; am Tag `now.day` nur Stunden, deren Ende ≤ now.time ist (ohne Zeit: zählen). Ausfälle nie.
  public static func sessions(from: CalendarDay, through: CalendarDay, now: (day: CalendarDay, time: TimeOfDay),
    timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod], changes: [ScheduleChange]) -> [TeachingSession]
}
public enum WorkTimePeriodKind: String, CaseIterable, Sendable { case week, month, schoolYear }
public struct WorkTimePeriod: Hashable, Sendable {
  public let kind: WorkTimePeriodKind; public let range: ClosedRange<CalendarDay>
  /// schoolYear: Bilanzjahr des Schuljahrs, das `day` enthält bzw. in dessen Bilanzjahr `day` fällt; sonst nil.
  public static func containing(_ day: CalendarDay, kind: WorkTimePeriodKind, schoolYears: [SchoolYear]) -> WorkTimePeriod?
  public func shifted(by steps: Int, schoolYears: [SchoolYear]) -> WorkTimePeriod?   // Woche ±7 Tage, Monat ±1, Schuljahr: nächstes/voriges vorhandenes
}
public struct WorkTimeYearTarget: Hashable, Sendable {
  public let firstDay: CalendarDay; public let lastDay: CalendarDay; public let workdays: Int; public let targetMinutes: Int }
public enum WorkTimeBalance {
  /// lastDay = gleicher Kalendertag ein Jahr später minus 1 Tag (29.2. → 1.3. des Folgejahrs minus 1).
  public static func yearTarget(for year: SchoolYear, settings: WorkTimeSettings) -> WorkTimeYearTarget
  public static func workdays(from: CalendarDay, through: CalendarDay) -> Int   // Mo–Fr, inklusive; from > through → 0
  /// Je Werktag: im Bilanzjahr targetMinutes/workdays, sonst weeklyTargetMinutes/5 (Double, gerundet am Ende).
  public static func targetMinutes(from: CalendarDay, through: CalendarDay, year: WorkTimeYearTarget?, settings: WorkTimeSettings) -> Int
  public static func teachingWeekTargetMinutes(year: WorkTimeYearTarget, teachingWeekCount: Int) -> Int?   // 0 Wochen → nil
  public static func projectionMinutes(actualMinutes: Int, elapsedWorkdays: Int, year: WorkTimeYearTarget) -> Int?  // 0 → nil
}
```

- [ ] **Step 1: Tests schreiben** (AK-73 und AK-74 als Fälle)
  - `countsLessonsFromBellScheduleAndFallback` (AK-73): Mo 1. 8b 8:00–8:45, 2. 8b 8:50–9:35 (Ausfall), 3. 9c ohne Zeit, Vertretung 4. 6c ohne Zeit → Summe 135 Minuten, drei Sitzungen, 9c und 6c mit `time == nil`.
  - `excludesFutureLessonsToday`: `now` = Mo 8:40 → nur Stunden ohne Zeit und nichts mit Ende > 8:40; Mo 8:45 → 1. Stunde zählt.
  - `nothingOnNonTeachingDays`.
  - `yearTargetMatchesAK74`: Schuljahr ab 14.9.2026 → `lastDay == 13.9.2027`, `workdays == 261`, `targetMinutes == 108_732` (41/5 × 221 h = 1812,2 h).
  - `teachingWeekTarget`: 108_732 / 39 → 2788 (≈ 46,5 h).
  - `targetMinutesOutsideYearUsesWeeklyFifth`: eine Woche ohne Schuljahr → 2460.
  - `projection`: 30_000 Ist nach 100 Werktagen → 78_300.
  - `periodWeekAndMonth`: `containing(Mi 2.12.2026, .week)` → 30.11.–6.12.; `.month` → 1.–31.12.; `shifted(by: -1)` der Woche → 23.–29.11.; Monat Januar −1 → Dezember Vorjahr.
  - `periodSchoolYearNilWithoutYear`; mit zwei Schuljahren: `shifted(by: 1)` springt auf das nächste, über das letzte hinaus → nil.
- [ ] **Step 2:** `.\scripts\swift-test.ps1 -Filter WorkTime` → FAIL.
- [ ] **Step 3:** Implementieren nach Interfaces; Minuten einer Stunde = `upper.minutesSinceMidnight − lower.minutesSinceMidnight`, ohne Zeit `fallbackMinutes`.
- [ ] **Step 4:** Tests → PASS (gefiltert und voll).
- [ ] **Step 5:** Commit `feat(kern): Unterrichtszeit, Zeitraum, Soll und Jahreskonto (FR-20.3, FR-20.4)`.

### Task 3: Kern – Auswertung und CSV

**Files:**
- Create: `…/WorkTime/WorkTimeReport.swift`, `…/WorkTime/WorkTimeCSV.swift`
- Test: `…/WorkTime/WorkTimeReportTests.swift`, `WorkTimeCSVTests.swift`

**Interfaces:**
- Consumes: Task 1 (`WorkTimeEntry`, `WorkTimeSlicer`), Task 2 (`TeachingSession`).
- Produces:
```swift
public struct WorkTimeReportInput: Sendable {
  public var entries: [WorkTimeEntry]; public var teaching: [TeachingSession]
  public var range: ClosedRange<CalendarDay>; public var now: Date; public var calendar: Calendar
  public var nonTeachingPeriods: [NonTeachingPeriod]; public var assessmentMondays: Set<CalendarDay>
  public init(...)   // memberwise, alle Felder
}
public struct WorkTimeDayTotal: Hashable, Sendable { public let day: CalendarDay; public let minutesByActivity: [WorkActivity: Int] }
public struct WorkTimeWeekTotal: Hashable, Sendable { public let monday: CalendarDay; public let minutesByActivity: [WorkActivity: Int]; public let isHolidayWeek: Bool }
public struct WorkTimeHeatCell: Hashable, Sendable { public let weekday: Weekday; public let hour: Int; public let minutes: Int }
public struct WorkTimeClassTotal: Hashable, Sendable { public let schoolClass: SchoolClass; public let displayName: String; public let teachingMinutes: Int; public let otherMinutes: Int }
public enum WorkTimeFinding: Hashable, Sendable {
  case longDays(count: Int)                         // Tage > 600 min
  case holidayWork(weeks: Int, minutes: Int)        // Ferienwochen mit Arbeit
  case gradingPeak(monday: CalendarDay, minutes: Int)
  case longestDay(CalendarDay, minutes: Int)
}
public struct WorkTimeReport: Hashable, Sendable {
  public let totalMinutes: Int; public let teachingMinutes: Int; public let minutesByActivity: [WorkActivity: Int]
  public let days: [WorkTimeDayTotal]               // jeder Tag des Zeitraums, auch leere
  public let weeks: [WorkTimeWeekTotal]             // je Montag, dessen Woche den Zeitraum schneidet
  public let heatmap: [WorkTimeHeatCell]            // nur > 0
  public let eveningMinutes: Int; public let weekendMinutes: Int
  public let workedDays: Int; public let averagePerWorkedDayMinutes: Int?
  public let classes: [WorkTimeClassTotal]          // absteigend nach Summe
  public let lessonCount: Int; public let prepMinutesPerLesson: Int?   // (preparation + grading) / lessonCount
  public let findings: [WorkTimeFinding]            // höchstens 3, Reihenfolge longDays, holidayWork, gradingPeak, longestDay
  public static func make(_ input: WorkTimeReportInput) -> WorkTimeReport
}
public struct WorkTimeCSVLabels: Sendable { public var activity: [WorkActivity: String]; public var timer: String; public var manual: String; public var timetable: String; public init(...) }
public enum WorkTimeCSV {
  /// UTF-8 mit BOM, CRLF, Semikolon; nur beendete Einträge im Zeitraum; Unterricht als Zeilen; nach Beginn sortiert.
  public static func make(entries: [WorkTimeEntry], teaching: [TeachingSession], range: ClosedRange<CalendarDay>,
    calendar: Calendar, labels: WorkTimeCSVLabels) -> Data
}
```
Regeln: Einträge zählen mit ihren Scheiben im Zeitraum (laufende bis `now`); Unterricht als Tätigkeit `.teaching`; Raster: Scheiben in Stundenstücke je Wochentag (6–23 nur Anzeige, die Daten enthalten alle Stunden); Unterricht ohne Zeit fehlt im Raster und in abends/Wochenende; Ferienwoche = alle Mo–Fr der Woche in `nonTeachingPeriods`; `holidayWork` nur, wenn mindestens eine Ferienwoche Minuten > 0 hat; `gradingPeak` = Woche mit den meisten Korrektur-Minuten unter den Wochen aus `assessmentMondays`, nur wenn ≥ 1,5 × Durchschnitt aller Wochen mit Korrektur > 0; `longestDay` nur wenn `workedDays ≥ 2`. Klassen: Unterricht je Klasse + Einträge mit Klasse; `displayName` = erster eingegebener Text (Unterricht: `normalized`). CSV-Spalten exakt `Datum;Beginn;Ende;Stunden;Tätigkeit;Klasse;Fach;Notiz;Herkunft`, Datum `dd.MM.yyyy`, Zeiten `HH:mm` (Unterricht ohne Zeit leer), Stunden mit zwei Nachkommastellen und Komma; Felder mit `;`, `"` oder Zeilenumbruch in `"…"`, `"` verdoppelt.

- [ ] **Step 1: Tests schreiben**
  - `weekReportMatchesAK75`: Woche 30.11.–6.12.2026, Mo 19–21 Korrektur 9c, Sa 10–12 Vorbereitung 8b, 10 Unterrichtssitzungen à 45 min (Klassen 8b/9c, mit Zeiten 8:00–8:45 …) → `totalMinutes == 690`, `eveningMinutes == 120`, `weekendMinutes == 120`, `prepMinutesPerLesson == 24`, `days.count == 7`, Heatmap enthält Mo 19, Mo 20, Sa 10, Sa 11 mit je 60.
  - `runningEntryCountsUntilNow`: läuft seit 9:00, now 9:30 → 30.
  - `midnightEntrySplitsOntoDays`: 23:00–01:00 über Mo/Di → je 60 Minuten.
  - `untimedTeachingNotInHeatmap`.
  - `classesSortedDescending` mit Unterricht + Einträgen; Eintrag „8 B“ und Unterricht „8b“ landen in einer Zeile.
  - `findingsAtMostThreeInOrder`: Daten mit langem Tag (11 h), Ferienwoche mit Arbeit, Korrekturspitze, → `[.longDays(1), .holidayWork(…), .gradingPeak(…)]`.
  - `emptyReport`: keine Daten → `totalMinutes == 0`, `averagePerWorkedDayMinutes == nil`, `findings.isEmpty`.
  - CSV `headerAndRows`: Datenstart `EF BB BF`, erste Zeile genau die Kopfzeile, Korrektur 2 h → `…;2,00;Korrektur;9c;…`, Notiz `KA 1; Teil "2"` → `"KA 1; Teil ""2"""`, Unterricht ohne Zeit hat leere Beginn/Ende-Felder, laufende Einträge fehlen, Zeilenende `\r\n`.
- [ ] **Step 2:** `-Filter WorkTime` → FAIL.
- [ ] **Step 3:** Implementieren. Zahlenformat ohne Locale-Abhängigkeit (selbst formatieren, nicht `NumberFormatter`, weil Foundation unter Windows abweicht).
- [ ] **Step 4:** Tests → PASS (gefiltert und voll).
- [ ] **Step 5:** Commit `feat(kern): Auswertung und CSV der Arbeitszeit (FR-20.5, FR-20.6)`.

### Task 4: Kern – Datenordner-Format und Hilfethema

**Files:**
- Create: `…/DataFolder/WorkTimePayloads.swift`
- Modify: `…/DataFolder/SyncModel.swift` (zwei Fälle nach `theme`), `…/DataFolder/RecordPayload.swift` (Fälle, `model`, `encode`, `init(model:from:)`), `…/Help/HelpTopic.swift` (Fall `workTime` nach `coursePlan`, Gruppe `.planning`, verwandt `[.timetable, .schoolYears]`; `coursePlan` bleibt), `Frontstage/Resources/Localizable.xcstrings` (Schlüssel `help.workTime.title/summary/keywords/body` – Body im Format der vorhandenen `help.coursePlan.body` mit Schritten: starten/stoppen, anderes Gerät, nachtragen, Unterricht zählt automatisch, Soll und Jahreskonto, CSV)
- Test: `…/Tests/FrontstageCoreTests/DataFolder/RecordFormatTests.swift` (erweitern), vorhandene `Help/HelpTopicTests.swift`, `HelpContentTests.swift` müssen grün bleiben

**Interfaces (Produces):**
```swift
public struct WorkTimeEntryPayload: Codable, Hashable, Sendable {
  public var createdAt: Date; public var startedAt: Date; public var endedAt: Date?; public var activityRaw: String
  public var schoolClassText: String?; public var subjectText: String?; public var note: String?
  public var originRaw: String; public var updatedAt: Date }
public struct WorkTimeSettingsPayload: Codable, Hashable, Sendable {
  public var createdAt: Date; public var weeklyTargetMinutes: Int; public var daysOffPerYear: Int
  public var countsTeaching: Bool; public var updatedAt: Date }
// SyncModel: case workTimeEntry = "WorkTimeEntry", case workTimeSettings = "WorkTimeSettings"
// RecordPayload: case workTimeEntry(WorkTimeEntryPayload), case workTimeSettings(WorkTimeSettingsPayload); keine Anhänge, kein parentID
// HelpTopic: case workTime
```
- [ ] **Step 1: Tests** in `RecordFormatTests`: `workTimeEntryPayloadRoundTrips` (mit `endedAt == nil` und mit Wert, wie `themePayloadRoundTrips`), `workTimeSettingsPayloadRoundTrips`, `workTimeEntryPayloadDecodesWithoutOptionals` (JSON ohne `endedAt`, `note`, `schoolClassText`, `subjectText` → `nil`), Anpassung des vorhandenen `#expect(SyncModel.applyOrder.last == .theme)` zu `.workTimeSettings` und `SyncModel(rawValue: "WorkTimeEntry") == .workTimeEntry`.
- [ ] **Step 2:** `-Filter RecordFormat` → FAIL.
- [ ] **Step 3:** Implementieren; Hilfetexte in xcstrings (UI-15: du, Verb zuerst; keine Personennamen).
- [ ] **Step 4:** Volle Kern-Suite → PASS (inkl. `HelpContentTests`, das die xcstrings-Texte prüft).
- [ ] **Step 5:** Commit `feat(kern): Datenordner-Format und Hilfethema der Arbeitszeit`.

### Task 5: App-Daten – Modelle, Abgleich, DataStore, Zusammenführen

**Files:**
- Create: `Frontstage/Data/Records/WorkTimeEntryRecord.swift`, `Frontstage/Data/Records/WorkTimeSettingsRecord.swift`, `Frontstage/Data/DataStore+WorkTime.swift`, `Frontstage/UI/WorkTime/WorkTimeStore.swift` (Protokoll)
- Modify: `Frontstage/Data/ModelContainerFactory.swift` (`modelTypes`), `Frontstage/Data/Folder/RecordCodec.swift` (`exportAll`, `export(_:from:)`, `liveIDs`, `export`-Überladungen, `upsert`, `delete`, `HasRecordID`), `Frontstage/Data/DataStore+Merge.swift` (`LoadedRecords` + Schritt 8 vor dem Speichern, früher Ausgang um beide Pläne erweitern)
- Test: `FrontstageTests/Data/WorkTimeStoreTests.swift`, `FrontstageTests/Data/Folder/RecordCodecTests.swift` (erweitern), `FrontstageTests/Data/RecordSchemaTests.swift` (erweitern)

**Interfaces:**
- Consumes: Task 1–4; vorhandene `DataStore.saveAndBump()`, `timetable()`, `nonTeachingPeriods()`, `scheduleChanges()`, `schoolYears()`, `timetableClasses()`, `timetableSubjects()`; `ThemeMerger.plan(for: [ThemeMergeEntry])` (`Theme/ThemeMerger.swift`, gleiche Regel, mit Kommentar wiederverwendet).
- Produces:
```swift
@Model final class WorkTimeEntryRecord { var id = UUID(); var createdAt = Date.now; var startedAt = Date.now; var endedAt: Date?
  var activityRaw = "other"; var schoolClassText: String?; var subjectText: String?; var note: String?
  var originRaw = "manual"; var updatedAt = Date.now; func makeEntry() -> WorkTimeEntry; func apply(_ entry: WorkTimeEntry) }
@Model final class WorkTimeSettingsRecord { var id = UUID(); var createdAt = Date.now; var weeklyTargetMinutes = 2460
  var daysOffPerYear = 40; var countsTeaching = true; var updatedAt = Date.now; func makeSettings() -> WorkTimeSettings; func apply(_:) }
enum WorkTimeError: Error, Equatable { case endBeforeStart; case entryMissing(UUID) }
@MainActor protocol WorkTimeStore: AnyObject {
  var revision: Int { get }
  func workTimeEntries() throws -> [WorkTimeEntry]                 // alle, nach Beginn absteigend
  func runningWorkTimeEntry() throws -> WorkTimeEntry?              // spätester Beginn
  @discardableResult func startWork(_ activity: WorkActivity, schoolClassText: String?, subjectText: String?, at: Date) throws -> UUID
  func stopWork(at: Date) throws                                    // ohne Läufer: nichts; Ende = max(at, start)
  func saveWorkTimeEntry(_ entry: WorkTimeEntry) throws             // nach id einfügen/ersetzen; ungültig → endBeforeStart
  func removeWorkTimeEntry(id: UUID) throws
  func workTimeSettings() throws -> WorkTimeSettings                // kein Datensatz → .standard
  func setWorkTimeSettings(_ settings: WorkTimeSettings) throws     // gleicher Inhalt → nichts schreiben
  func timetable() throws -> Timetable?
  func nonTeachingPeriods() throws -> [NonTeachingPeriod]
  func scheduleChanges() throws -> [ScheduleChange]
  func schoolYears() throws -> [SchoolYear]
  func assessmentMondays() throws -> Set<CalendarDay>               // Montage aller Leistungsnachweise mit Woche
  func timetableClasses() throws -> [SchoolClass]
  func timetableSubjects() throws -> [Subject]
}
extension DataStore: WorkTimeStore {}
```
`startWork` beendet alle Läufer bei `at` (Ende = max(at, Beginn)), legt den neuen an (`origin = .timer`), alles in einem `saveAndBump()`. Jede Schreiboperation setzt `updatedAt = .now`. Zusammenführen Schritt 8: `WorkTimeReconciler.endings` auf alle Datensätze mit `endedAt == nil` anwenden (`updatedAt` = jetzt), Einstellungen wie Schritt 7 (Erscheinungsbild).

- [ ] **Step 1: Tests** (`@MainActor @Suite`, Store aus `FrontstageTests/Data/Fixtures.swift` wie in `ThemeStoreTests`):
  - `startStopSwitch` (AK-70 im Kleinen): Start Korrektur 8b 15:00, Start Vorbereitung 15:20 → zwei Einträge, Korrektur endet 15:20, Läufer = Vorbereitung; `stopWork(15:40)` → kein Läufer.
  - `stopWithoutRunningIsNoOp` und `stopBeforeStartClampsToStart`.
  - `saveRejectsEndBeforeStart` → wirft `.endBeforeStart`, nichts gespeichert.
  - `mergeEndsOlderRunningEntries` (AK-71): zwei Datensätze direkt eingefügt (15:00 und 15:10, beide ohne Ende) → nach `mergeDuplicates()` endet der ältere 15:10, der jüngere läuft.
  - `settingsDefaultAndDuplicateMerge`: ohne Datensatz `.standard`; zwei Datensätze → nach Zusammenführen einer, Inhalt des zuletzt geänderten.
  - RecordCodec: Rundreise beider Modelle (wie der vorhandene Theme-Fall in `RecordCodecTests`), `delete` beider; RecordSchema: beide Modelle einfügbar.
- [ ] **Step 2:** Lokal nicht ausführbar (SwiftData) – `.\scripts\swift-parse.ps1` muss ohne Fehler laufen; Diff auf Typfehler lesen (Namen gegen Task 1–4 abgleichen).
- [ ] **Step 3:** Implementieren.
- [ ] **Step 4:** `.\scripts\swift-parse.ps1` → keine Fehler; Kern-Suite weiter grün.
- [ ] **Step 5:** Commit `feat(daten): Arbeitszeit-Einträge und Einstellungen abgleichen (FR-20.1, ADR-0017)`.

### Task 6: Oberfläche – Bereich Arbeitszeit

Vor der ersten Zeile Chart-Code den Skill `dataviz` laden (Tätigkeitsfarben, Balken, Raster); Titel der Abschnitte nach UI-18.

**Files:**
- Modify: `Frontstage/App/AppSection.swift` (Fall `workTime` zwischen `coursePlan` und `setup`, Titel `app.section.workTime` = „Arbeitszeit“, Symbol `clock`), `Frontstage/App/RootView.swift` (Tab mit `scoped { WorkTimeScreen() }`, `.fontDesign(.rounded)`)
- Create in `Frontstage/UI/WorkTime/`: `WorkTimeScreen.swift` (Host wie `CoursePlanScreen`, `.onChange(of: store.revision) { model.reload() }`), `WorkTimeModel.swift`, `WorkTimeView.swift` (Seite nach UI-18, Leiste mit Nachtragen, Einträge, Teilen, Einstellungen, `HelpButton(topic: .workTime)`), `WorkTimeClockCard.swift` (`TimelineView(.periodic(from: .now, by: 1))`, `.monospacedDigit()`, „vergessen?“ + „Ende festlegen …“), `WorkTimeCharts.swift` (Verlauf gestapelt mit `RuleMark` für Soll, Wofür als waagerechte Balken, Wann als `RectangleMark`-Raster 6–23 Uhr, `accessibilityLabel` je Marke), `WorkTimeEntrySheet.swift` (Beginn/Ende oder Dauer, Klasse/Fach mit Vorschlägen aus dem Stundenplan, Überschneidungs-Hinweis, Sichern deaktiviert bei ungültig), `WorkTimeEntriesView.swift` (nach Tagen, Tagessumme, Wischen/Kontextmenü löschen), `WorkTimeSettingsSheet.swift` (Wochensoll in 0,5-h-Schritten, freie Tage, Schalter Unterricht zählen), `WorkActivityStyle.swift` (Titelschlüssel `workTime.activity.<raw>`, Symbol, Farbe)
- Modify: `Frontstage/Resources/Localizable.xcstrings` (alle neuen Texte)
- Test: `FrontstageTests/UI/WorkTimeModelTests.swift`

**Interfaces:**
- Consumes: Task 1–3 (Kern), Task 5 (`WorkTimeStore`).
- Produces:
```swift
@MainActor @Observable final class WorkTimeModel {
  init(store: WorkTimeStore, now: @escaping () -> Date, calendar: Calendar)
  var periodKind: WorkTimePeriodKind; private(set) var period: WorkTimePeriod?   // Schuljahr ohne Schuljahr → nil
  private(set) var report: WorkTimeReport?; private(set) var running: WorkTimeEntry?
  private(set) var settings: WorkTimeSettings; private(set) var periodTargetMinutes: Int
  private(set) var yearBalanceMinutes: Int?; private(set) var teachingWeekTargetMinutes: Int?; private(set) var projectionMinutes: Int?
  private(set) var entriesByDay: [(day: CalendarDay, entries: [WorkTimeEntry], minutes: Int)]
  var startableActivities: [WorkActivity] { get }   // ohne .teaching, wenn settings.countsTeaching
  private(set) var errorMessageKey: String?
  func reload(); func shift(by steps: Int)
  func start(_ activity: WorkActivity, schoolClassText: String?, subjectText: String?)
  func stop(); func stop(at end: Date)
  func save(_ entry: WorkTimeEntry); func remove(id: UUID); func updateSettings(_ settings: WorkTimeSettings)
  func exportCSV() throws -> URL      // Datei `Arbeitszeit <Zeitraum>.csv` im temporären Ordner
}
```
- [ ] **Step 1: Tests** mit einem Fake-`WorkTimeStore` (im Testziel, speichert in Arrays) oder dem In-Memory-`DataStore`:
  - `startableActivitiesHideTeachingWhenCounted` (AK-73 Teil 2).
  - `reloadComputesWeekReportWithTeaching`: Stundenplan mit zwei Stunden heute (vor `now`) → `report.teachingMinutes == 90`.
  - `schoolYearPeriodWithoutYearIsNil` und `yearBalanceNilWithoutYear` (Hinweis statt Zahl).
  - `stopOnStaleStateDoesNotThrow`: Läufer im Modell, im Store schon gestoppt → `stop()` setzt keinen Fehler.
  - `exportWritesCSVFile`: Datei existiert, beginnt mit BOM.
- [ ] **Step 2:** `.\scripts\swift-parse.ps1` → keine Fehler.
- [ ] **Step 3:** Implementieren (Ansichten gemäß UI-18; leere Abschnitte mit Aussage nach UI-13; ohne Schuljahr Kachel „Jahreskonto“ mit Hinweis und `@Environment(\.showSetup)`-Sprung).
- [ ] **Step 4:** `.\scripts\swift-parse.ps1` → keine Fehler; xcstrings ist gültiges JSON (`python -c "import json;json.load(open('Frontstage/Resources/Localizable.xcstrings',encoding='utf-8'))"`); Kern-Suite grün.
- [ ] **Step 5:** Commit `feat(oberflaeche): Bereich Arbeitszeit mit Uhr und Auswertung (FR-20, UI-18)`.

### Task 7: Q-48 – HIG-Befunde der Lösungsspalte

**Files:** Modify `Frontstage/Viewer/SolutionPane.swift`, `Frontstage/Viewer/ViewerView.swift` (Leistenknopf „Lösung“), `Frontstage/Resources/Localizable.xcstrings`, `DESIGN.md` (Q-48 durchstreichen mit Antwort, `## Changes`).

- [ ] **Step 1:** (1) Kopfzeilen-Knöpfe mit `.frame(minWidth: 44, minHeight: 44)` und `.contentShape(Rectangle())`; (2) „Ausblenden“-Symbol `eye.slash` statt `xmark`; (3) Leistensymbol je Anordnung: nebeneinander `sidebar.right`, übereinander `rectangle.split.1x2`; (4) VoiceOver-Wert der Lösungsseite „Lösung, Seite x von y“ (eigener Schlüssel `solution.pageOfPages.accessibility`); (5) „Seiten koppeln“ mit `.help("solution.couplePages")` und `accessibilityLabel`; (6) Leistenknopf „Lösung“ als `Menu` mit primärer Aktion Ein/Aus und Einträgen „Lösung ersetzen …“/„Lösung entfernen“ (vorhandene Aktionen aus `Frontstage/UI/Shared/SolutionPicking.swift` bzw. dem Kontextmenü der Kachel wiederverwenden).
- [ ] **Step 2:** `.\scripts\swift-parse.ps1` → keine Fehler.
- [ ] **Step 3:** DESIGN.md: `- ~~Q-48~~: … → answered 2026-11-30: alle sechs Befunde umgesetzt (…)`; Changes-Zeile.
- [ ] **Step 4:** Commit `fix(anzeige): HIG-Befunde der Lösungsspalte (Q-48)`.

### Task 8: Prüfen, CI, Rückfluss, PR

- [ ] **Step 1:** Kern-Suite voll grün (`.\scripts\swift-test.ps1`), `.\scripts\swift-parse.ps1` ohne Fehler.
- [ ] **Step 2:** Abschluss-Review des ganzen Branch (fremder Reviewer, `superpowers:requesting-code-review`); Design-Prüfung der neuen Oberfläche mit dem projektlokalen Skill `apple-design` (Projektregel statt `impeccable critique`); Befunde beheben.
- [ ] **Step 3:** Genau **ein** CI-Lauf: `gh workflow run ci.yml --ref feature/arbeitszeit`, beobachten; bei Fehler `TestResults.xcresult` und Log lesen, beheben, ein neuer Lauf.
- [ ] **Step 4:** Rückfluss: `README.md` (Funktionsliste um Arbeitszeit), `wiki/Ueberblick.md` und `wiki/Fahrplan.md` (Teilplan 15), Sitzungsnotiz `docs/sessions/2026-11-30.md` (Entscheidungen, Verworfenes, Kosten, wo weiter: AK-70/71 am echten Gerätepaar, FR-20.7).
- [ ] **Step 5:** PR erstellen (Body endet mit der Attributionszeile), nach grünem CI selbst mergen (`gh pr merge --merge`).
