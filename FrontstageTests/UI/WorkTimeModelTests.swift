import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Fake-Speicher der Arbeitszeit: hält alles in Arrays, mit derselben Bedeutung wie `DataStore`. Auch von
/// `WorkTimeCommandCenterTests` genutzt.
@MainActor final class FakeWorkTimeStore: WorkTimeStore {
  var revision = 0
  var entries: [WorkTimeEntry] = []
  var settings: WorkTimeSettings = .standard
  var timetableValue: Timetable?
  var years: [SchoolYear] = []

  func workTimeEntries() throws -> [WorkTimeEntry] { entries.sorted { $0.start > $1.start } }

  func runningWorkTimeEntry() throws -> WorkTimeEntry? {
    entries.filter(\.isRunning).max { $0.start < $1.start }
  }

  func startWork(_ activity: WorkActivity, schoolClassText: String?, subjectText: String?, at: Date) throws
    -> UUID
  {
    // Wie `DataStore`: beendet nur Laufendes; eine Pause behält ihre Kennzeichnung, sonst ginge ihr Zusammenhang verloren.
    for index in entries.indices where entries[index].isRunning {
      entries[index].end = max(at, entries[index].start)
    }
    let entry = WorkTimeEntry(
      start: at, activity: activity, schoolClassText: schoolClassText, subjectText: subjectText,
      origin: .timer, createdAt: at)
    entries.append(entry)
    revision += 1
    return entry.id
  }

  func pauseWork(at: Date) throws {
    guard entries.contains(where: \.isRunning) else { return }
    for index in entries.indices where entries[index].isRunning {
      entries[index].end = max(at, entries[index].start)
      entries[index].origin = .timerPaused
    }
    revision += 1
  }

  /// Wie `DataStore`: Ohne laufende Erfassung endet eine offene Pause.
  func stopWork(at: Date) throws {
    guard entries.contains(where: \.isRunning) else {
      guard let paused = WorkTimePause.paused(in: entries, now: at),
        let index = entries.firstIndex(where: { $0.id == paused.id })
      else { return }
      entries[index].origin = .timer
      revision += 1
      return
    }
    for index in entries.indices where entries[index].isRunning {
      entries[index].end = max(at, entries[index].start)
    }
    revision += 1
  }

  func stopWork(id: UUID, at: Date) throws {
    guard let index = entries.firstIndex(where: { $0.id == id && $0.isRunning }) else { return }
    entries[index].end = max(at, entries[index].start)
    revision += 1
  }

  /// Wie `DataStore`: ohne Ende kein Wiederöffnen eines beendeten und kein Wiederbeleben eines gelöschten Eintrags.
  func saveWorkTimeEntry(_ entry: WorkTimeEntry) throws {
    if let end = entry.end, end < entry.start { throw WorkTimeError.endBeforeStart }
    let existing = entries.first { $0.id == entry.id }
    if entry.end == nil, existing == nil { return }
    var saved = entry
    if entry.end == nil, let storedEnd = existing?.end {
      if storedEnd < entry.start { throw WorkTimeError.endBeforeStart }
      saved.end = storedEnd
    }
    entries.removeAll { $0.id == entry.id }
    entries.append(saved)
    revision += 1
  }

  func removeWorkTimeEntry(id: UUID) throws {
    entries.removeAll { $0.id == id }
    revision += 1
  }

  /// Wie `DataStore`: gleiche id, vorhandene id → nichts, danach die Regel des Abgleichs.
  func restoreWorkTimeEntry(_ entry: WorkTimeEntry) throws {
    guard !entries.contains(where: { $0.id == entry.id }) else { return }
    entries.append(entry)
    let endings = WorkTimeReconciler.endings(
      for: entries.filter(\.isRunning).map {
        RunningEntryCandidate(id: $0.id, start: $0.start, createdAt: $0.createdAt)
      })
    for index in entries.indices {
      if let end = endings[entries[index].id] { entries[index].end = end }
    }
    // Wie `applyWorkTimeEndings`: endet eine bei ihrem eigenen Beginn, fällt sie weg.
    entries.removeAll { entry in endings[entry.id].map { $0 <= entry.start } ?? false }
    revision += 1
  }

  func workTimeSettings() throws -> WorkTimeSettings { settings }
  func setWorkTimeSettings(_ settings: WorkTimeSettings) throws { self.settings = settings }
  func timetable() throws -> Timetable? { timetableValue }
  func nonTeachingPeriods() throws -> [NonTeachingPeriod] { [] }
  func scheduleChanges() throws -> [ScheduleChange] { [] }
  func schoolYears() throws -> [SchoolYear] { years }
  func assessmentMondays() throws -> Set<CalendarDay> { [] }
  func timetableClasses() throws -> [SchoolClass] { [] }
  func timetableSubjects() throws -> [Subject] { [] }
}

@MainActor @Suite struct WorkTimeModelTests {
  /// Feste Zeitzone, damit „heute“ nicht vom Testrechner abhängt.
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
  }()

  /// Montag, 30.11.2026 um `hour:minute` in Berlin.
  private func monday(_ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: hour, minute: minute))!
  }

  /// Stellbare Uhr.
  @MainActor private final class Clock {
    var now: Date
    init(_ now: Date) { self.now = now }
  }

  private func makeModel(_ store: FakeWorkTimeStore, now: Date) -> WorkTimeModel {
    WorkTimeModel(store: store, now: { now }, calendar: calendar)
  }

  @Test("AK-73: Unterricht fehlt an der Uhr, solange er aus dem Stundenplan gezählt wird")
  func startableActivitiesHideTeachingWhenCounted() {
    let store = FakeWorkTimeStore()
    let model = makeModel(store, now: monday(12))
    #expect(!model.startableActivities.contains(.teaching))
    #expect(model.startableActivities.count == WorkActivity.allCases.count - 1)

    model.updateSettings(WorkTimeSettings(weeklyTargetMinutes: 2460, daysOffPerYear: 40, countsTeaching: false))
    #expect(model.startableActivities.contains(.teaching))
  }

  @Test("Pausieren und Fortsetzen: Die Uhr zählt weiter, die Pause steht am ersten Eintrag")
  func pauseAndResume() throws {
    let store = FakeWorkTimeStore()
    let clock = Clock(monday(14))
    let model = WorkTimeModel(store: store, now: { clock.now }, calendar: calendar)
    let first = try #require(model.start(.grading, schoolClassText: "8b", subjectText: "Deutsch"))

    clock.now = monday(14, 30)
    model.pause()
    #expect(model.running == nil)
    #expect(model.paused?.id == first)
    #expect(model.session?.workedSeconds(now: monday(14, 40)) == 1800.0)
    #expect(model.pauses[first] == WorkTimePause.Interval(start: monday(14, 30), end: nil))

    clock.now = monday(14, 45)
    model.resume()
    let running = try #require(model.running)
    #expect(running.id != first)
    #expect(running.activity == .grading)
    #expect(running.schoolClassText == "8b")
    #expect(running.subjectText == "Deutsch")
    #expect(model.paused == nil)
    #expect(model.session?.id == first)
    #expect(model.session?.pauseSeconds == 900.0)
    #expect(model.session?.workedSeconds(now: monday(15)) == 2700.0)
    #expect(model.pauses[first]?.end == monday(14, 45))
  }

  @Test("Stoppen in der Pause beendet sie, ohne Zeiten zu ändern; Fortsetzen tut danach nichts")
  func stopEndsPause() throws {
    let store = FakeWorkTimeStore()
    let clock = Clock(monday(14))
    let model = WorkTimeModel(store: store, now: { clock.now }, calendar: calendar)
    model.start(.grading, schoolClassText: nil, subjectText: nil)
    clock.now = monday(14, 30)
    model.pause()
    clock.now = monday(14, 50)
    model.stop()
    #expect(model.session == nil)
    #expect(store.entries.map(\.end) == [monday(14, 30)])
    model.resume()
    #expect(store.entries.count == 1)
  }

  @Test("Woche: zwei Stunden heute vor jetzt zählen als 90 Minuten Unterricht")
  func reloadComputesWeekReportWithTeaching() throws {
    let store = FakeWorkTimeStore()
    let day = CalendarDay(year: 2026, month: 11, day: 30)
    store.timetableValue = Timetable(
      weekVariantCount: 1, referenceWeekA: day,
      bellSchedule: BellSchedule(periods: [
        1: TimeOfDay(hour: 8, minute: 0)...TimeOfDay(hour: 8, minute: 45),
        2: TimeOfDay(hour: 8, minute: 50)...TimeOfDay(hour: 9, minute: 35),
      ]),
      entries: [
        TimetableEntry(weekday: .monday, period: 1, schoolClass: SchoolClass("8b"), subject: Subject("Deutsch")),
        TimetableEntry(weekday: .monday, period: 2, schoolClass: SchoolClass("9c"), subject: Subject("Deutsch")),
      ])
    let model = makeModel(store, now: monday(12))

    #expect(model.period?.kind == .week)
    #expect(model.period?.range == day...day.adding(days: 6))
    let report = try #require(model.report)
    #expect(report.teachingMinutes == 90)
    #expect(report.lessonCount == 2)
  }

  @Test("Schuljahr ohne angelegtes Schuljahr: kein Zeitraum, keine Auswertung")
  func schoolYearPeriodWithoutYearIsNil() {
    let model = makeModel(FakeWorkTimeStore(), now: monday(12))
    model.periodKind = .schoolYear
    #expect(model.period == nil)
    #expect(model.report == nil)
    #expect(throws: WorkTimeExportError.noPeriod) { try model.exportCSV() }

    model.periodKind = .week
    #expect(model.period != nil)
  }

  @Test("Ohne Schuljahr: Jahreskonto, Ferienausgleich und Hochrechnung fehlen (Hinweis statt Zahl)")
  func yearBalanceNilWithoutYear() {
    let model = makeModel(FakeWorkTimeStore(), now: monday(12))
    #expect(model.yearBalanceMinutes == nil)
    #expect(model.teachingWeekTargetMinutes == nil)
    #expect(model.projectionMinutes == nil)
  }

  @Test("Mit Schuljahr: Jahreskonto ist Ist minus anteiliges Soll")
  func yearBalanceWithYear() throws {
    let store = FakeWorkTimeStore()
    store.settings = WorkTimeSettings(weeklyTargetMinutes: 2460, daysOffPerYear: 40, countsTeaching: false)
    store.years = [
      SchoolYear(
        firstDay: CalendarDay(year: 2026, month: 9, day: 14),
        secondTermStart: CalendarDay(year: 2027, month: 2, day: 1),
        lastDay: CalendarDay(year: 2027, month: 7, day: 30))
    ]
    let model = makeModel(store, now: monday(12))
    let year = try #require(store.years.first)
    let target = WorkTimeBalance.yearTarget(for: year, settings: store.settings)
    let proportional = WorkTimeBalance.targetMinutes(
      from: target.firstDay, through: CalendarDay(year: 2026, month: 11, day: 30), year: target,
      settings: store.settings)
    #expect(model.yearBalanceMinutes == -proportional)
    #expect(model.teachingWeekTargetMinutes != nil)
  }

  @Test("Stopp auf veraltetem Stand: das andere Gerät hat schon gestoppt, kein Fehler")
  func stopOnStaleStateDoesNotThrow() throws {
    let store = FakeWorkTimeStore()
    let model = makeModel(store, now: monday(12))
    model.start(.grading, schoolClassText: "8b", subjectText: nil)
    #expect(model.running?.activity == .grading)
    #expect(model.running?.schoolClassText == "8b")

    // Das andere Gerät stoppt; das Modell hat noch den alten Stand.
    try store.stopWork(at: monday(12, 30))
    #expect(model.running != nil)

    model.stop()
    #expect(model.errorMessageKey == nil)
    #expect(model.running == nil)
    #expect(store.entries.first?.end == monday(12, 30))
  }

  @Test("Ende vor Beginn wird nicht gespeichert und meldet den Grund")
  func saveEndBeforeStartSetsError() {
    let store = FakeWorkTimeStore()
    let model = makeModel(store, now: monday(12))
    model.save(WorkTimeEntry(start: monday(10), end: monday(9), activity: .preparation, createdAt: monday(12)))
    #expect(model.errorMessageKey == "workTime.error.endBeforeStart")
    #expect(store.entries.isEmpty)
  }

  @Test("Einträge nach Tagen: jüngster Tag zuerst, Tagessumme in Minuten")
  func entriesGroupedByDay() {
    let store = FakeWorkTimeStore()
    let sunday = calendar.date(byAdding: .day, value: -1, to: monday(10))!
    store.entries = [
      WorkTimeEntry(start: monday(8), end: monday(9), activity: .preparation, createdAt: monday(8)),
      WorkTimeEntry(start: monday(10), end: monday(10, 30), activity: .grading, createdAt: monday(10)),
      WorkTimeEntry(
        start: sunday, end: sunday.addingTimeInterval(45 * 60), activity: .grading, createdAt: sunday),
    ]
    let model = makeModel(store, now: monday(12))
    #expect(model.entriesByDay.map(\.day) == [
      CalendarDay(year: 2026, month: 11, day: 30), CalendarDay(year: 2026, month: 11, day: 29),
    ])
    #expect(model.entriesByDay.map(\.minutes) == [90, 45])
  }

  @Test("Eintrag über Mitternacht: Tagessummen wie in der Auswertung auf beide Tage")
  func entryOverMidnightSplitsDaySums() {
    let store = FakeWorkTimeStore()
    let start = monday(23)
    store.entries = [
      WorkTimeEntry(start: start, end: start.addingTimeInterval(2 * 3600), activity: .grading, createdAt: start)
    ]
    let model = makeModel(store, now: start.addingTimeInterval(3 * 3600))
    #expect(model.entriesByDay.map(\.minutes) == [60, 60])
    #expect(model.entriesByDay.map(\.entries.count) == [0, 1])
  }

  @Test("Tageswechsel: die laufende Woche springt mit, eine zurückgeblätterte bleibt")
  func reloadFollowsNewDay() {
    // Swift-Hinweis: `@MainActor` macht die Uhr `Sendable`; nur so darf sie der `@MainActor`-Rückruf `now` unter
    // Swift 6 einfangen (wie `Clock` in `DayViewSelectionTests`).
    @MainActor final class Clock { var now: Date = .distantPast }
    let clock = Clock()
    clock.now = monday(12)
    let model = WorkTimeModel(store: FakeWorkTimeStore(), now: { clock.now }, calendar: calendar)
    let first = model.period?.range

    clock.now = calendar.date(byAdding: .day, value: 7, to: monday(12))!
    model.reload()
    #expect(model.period?.range.lowerBound == first?.lowerBound.adding(days: 7))

    model.shift(by: -1)
    let browsed = model.period?.range
    clock.now = calendar.date(byAdding: .day, value: 8, to: monday(12))!
    model.reload()
    #expect(model.period?.range == browsed)
  }

  @Test("CSV: Datei des Zeitraums existiert und beginnt mit BOM")
  func exportWritesCSVFile() throws {
    let store = FakeWorkTimeStore()
    store.entries = [
      WorkTimeEntry(
        start: monday(14), end: monday(15, 30), activity: .grading, schoolClassText: "8b", note: "KA 1",
        createdAt: monday(14))
    ]
    let model = makeModel(store, now: monday(18))
    let url = try model.exportCSV()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    #expect(FileManager.default.fileExists(atPath: url.path))
    #expect(url.pathExtension == "csv")
    let data = try Data(contentsOf: url)
    #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
    #expect(String(decoding: data.dropFirst(3), as: UTF8.self).hasPrefix(WorkTimeCSV.header))
  }

  @Test("CSV im Hintergrund (Teilen am iPad): gleicher Inhalt wie exportCSV, ohne Zeitraum noPeriod")
  func backgroundExportMatchesSynchronous() async throws {
    let store = FakeWorkTimeStore()
    store.entries = [
      WorkTimeEntry(
        start: monday(14), end: monday(15, 30), activity: .grading, schoolClassText: "8b", note: "KA 1",
        createdAt: monday(14))
    ]
    let model = makeModel(store, now: monday(18))
    let direct = try model.exportCSV()
    let background = try await model.exportCSVInBackground()
    defer {
      try? FileManager.default.removeItem(at: direct.deletingLastPathComponent())
      try? FileManager.default.removeItem(at: background.deletingLastPathComponent())
    }

    #expect(background.lastPathComponent == direct.lastPathComponent)
    #expect(try Data(contentsOf: background) == Data(contentsOf: direct))

    model.periodKind = .schoolYear
    await #expect(throws: WorkTimeExportError.noPeriod) { try await model.exportCSVInBackground() }
  }

  @Test("Zeitraum wechseln: Woche zurück und wieder vor")
  func shiftMovesWeek() {
    let model = makeModel(FakeWorkTimeStore(), now: monday(12))
    let start = CalendarDay(year: 2026, month: 11, day: 30)
    model.shift(by: -1)
    #expect(model.period?.range.lowerBound == start.adding(days: -7))
    model.shift(by: 1)
    #expect(model.period?.range.lowerBound == start)
  }

  @Test("Löschen und Rückgängig: der Eintrag ist mit derselben id zurück, der Hinweis weg")
  func removeThenUndoRestores() {
    let store = FakeWorkTimeStore()
    let entry = WorkTimeEntry(start: monday(9), end: monday(10), activity: .grading, createdAt: monday(9))
    store.entries = [entry]
    let model = makeModel(store, now: monday(12))

    model.remove(id: entry.id)
    #expect(model.entries.isEmpty)
    #expect(model.lastDeleted == entry)

    model.undoDelete()
    #expect(model.entries == [entry])
    #expect(model.lastDeleted == nil)
  }

  @Test("Nach dem Schließen des Hinweises tut „Rückgängig“ nichts")
  func undoAfterDismissDoesNothing() {
    let store = FakeWorkTimeStore()
    let entry = WorkTimeEntry(start: monday(9), end: monday(10), activity: .grading, createdAt: monday(9))
    store.entries = [entry]
    let model = makeModel(store, now: monday(12))

    model.remove(id: entry.id)
    model.dismissUndo()
    #expect(model.lastDeleted == nil)
    model.undoDelete()
    #expect(model.entries.isEmpty)
  }
}
