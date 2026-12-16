import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Logik des Wochenrasters am Mac (UI-29.3, FR-3.6): Tage als Spalten, Stunden als Zeilen, offene Stunden, Ferien als
/// Fläche, laufende Stunde, „x von y Stunden vorbereitet“.
@MainActor @Suite struct WeekGridModelTests {
  private let data: DataStore
  private let storage = FakeStorage()

  init() throws {
    data = try makeStore()
  }

  private let mon16 = Fixtures.referenceWeekA
  private let fri20 = CalendarDay(year: 2026, month: 11, day: 20)

  /// Die Tage der Woche vom 16.11.2026, gebaut wie im Vorbereiten (`PreparationViewModel`).
  private func weekDays() -> [PreparationDay] {
    PreparationViewModel(environment: Fixtures.environment(store: data, storage: storage, today: Fixtures.tue17))
      .days
  }

  private func makeGrid(runningKey: LessonKey? = nil) -> WeekGridModel {
    WeekGridModel(days: weekDays(), today: Fixtures.tue17, runningKey: runningKey)
  }

  /// Die Stunde einer Zelle samt Merkmalen; `nil`, wenn die Zelle keine Stunde ist.
  private func lesson(_ cell: WeekGridCell) -> (row: LessonRow, isOpen: Bool, isRunning: Bool)? {
    if case .lesson(let row, let isOpen, let isRunning) = cell { return (row, isOpen, isRunning) }
    return nil
  }

  @Test("Spalten Montag bis Freitag, Zeilen die vorkommenden Stunden")
  func gridHasWeekdaysAndPeriods() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch"),
        Fixtures.entry(.thursday, 5, "10a", "Deutsch"),
      ])
    let grid = makeGrid()
    #expect(grid.columns == (0..<5).map { mon16.adding(days: $0) })
    #expect(grid.periods == [2, 3, 4, 5])
    let tuesday = try #require(lesson(grid.cell(day: .tue17, period: 2)))
    #expect(tuesday.row.lesson.key == Fixtures.key(.tue17, "8b", "Mathe"))
    #expect(grid.cell(day: mon16, period: 2) == .free)
    #expect(grid.cell(day: .thu19, period: 3) == .free)
    #expect(grid.isToday(.tue17))
    #expect(!grid.isToday(mon16))
    #expect(grid.subjects.sorted() == ["deutsch", "englisch", "mathe"])
    #expect(grid.time(period: 2) == Fixtures.bellSchedule.periods[2])
    #expect(grid.time(period: 4) == nil)
  }

  @Test("Ausgefallene Stunde zählt nicht und ist nicht offen")
  func cancelledLessonNotCounted() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.wednesday, 1, "8b", "Mathe"), Fixtures.entry(.wednesday, 2, "9c", "Englisch"),
        Fixtures.entry(.wednesday, 3, "10a", "Deutsch"),
      ])
    _ = try data.assignItem(
      Fixtures.reference("Arbeitsblatt Brüche.pdf", .pdf), to: Fixtures.key(.wed18, "8b", "Mathe"), at: nil)
    try data.markCancelled(Fixtures.key(.wed18, "9c", "Englisch"))
    let grid = makeGrid()
    #expect(grid.total == 2)
    #expect(grid.prepared == 1)
    let cancelled = try #require(lesson(grid.cell(day: .wed18, period: 2)))
    #expect(cancelled.row.lesson.isCancelled)
    #expect(!cancelled.isOpen)
  }

  @Test("Offen heißt: stattfindende Stunde ohne Material")
  func openMeansNoMaterial() throws {
    try Fixtures.seed(
      data, [Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch")])
    _ = try data.assignItem(
      Fixtures.reference("Bruchrechnen Domino.pdf", .pdf), to: Fixtures.key(.tue17, "8b", "Mathe"), at: nil)
    let grid = makeGrid()
    #expect(try #require(lesson(grid.cell(day: .tue17, period: 2))).isOpen == false)
    #expect(try #require(lesson(grid.cell(day: .tue17, period: 3))).isOpen == true)
    #expect(grid.prepared == 1)
    #expect(grid.total == 2)
  }

  @Test("Ausfall und Vertretung in derselben Stunde: beide bleiben, die stattfindende zuerst")
  func cancelledAndSubstituteShareAPeriod() throws {
    try Fixtures.seed(data, [Fixtures.entry(.tuesday, 2, "8b", "Mathe")])
    try data.markCancelled(Fixtures.key(.tue17, "8b", "Mathe"))
    _ = try data.addSubstituteLesson(
      date: .tue17, period: 2, schoolClass: SchoolClass("9c"), subject: Subject("Englisch"))
    let grid = makeGrid()
    let first = try #require(lesson(grid.cell(day: .tue17, period: 2)))
    #expect(first.row.lesson.key.schoolClass.normalized == "9c")
    #expect(grid.cells(day: .tue17, period: 2).count == 2)
    #expect(grid.total == 1)
  }

  @Test("AK-113: unterrichtsfreier Tag wird zur Fläche mit Namen")
  func nonTeachingDayBecomesArea() throws {
    try Fixtures.seed(
      data, [Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.friday, 4, "9c", "Englisch")])
    try data.addNonTeachingPeriod(NonTeachingPeriod(from: fri20, to: fri20, title: "Weihnachtsferien"))
    let grid = makeGrid()
    #expect(grid.cell(day: fri20, period: 2) == .nonTeaching(title: "Weihnachtsferien"))
    #expect(grid.cell(day: fri20, period: 4) == .nonTeaching(title: "Weihnachtsferien"))
    #expect(grid.nonTeachingTitle(day: fri20) == "Weihnachtsferien")
    #expect(grid.nonTeachingTitle(day: .tue17) == nil)
    #expect(grid.total == 1)
    #expect(
      grid.segments == [
        .days([mon16, .tue17, .wed18, .thu19]), .nonTeaching(title: "Weihnachtsferien", days: [fri20]),
      ])
  }

  @Test("Zusammenhängende Ferientage bilden eine Fläche; ganze Ferienwoche ohne Zeilen")
  func adjacentNonTeachingDaysMerge() throws {
    try Fixtures.seed(data, [Fixtures.entry(.tuesday, 2, "8b", "Mathe")])
    try data.addNonTeachingPeriod(NonTeachingPeriod(from: mon16, to: fri20, title: "Herbstferien"))
    let grid = makeGrid()
    #expect(grid.periods.isEmpty)
    #expect(grid.total == 0)
    #expect(grid.segments == [.nonTeaching(title: "Herbstferien", days: (0..<5).map { mon16.adding(days: $0) })])
  }

  @Test("Laufende Stunde: aus der Uhrzeit bestimmt und in der Zelle markiert")
  func runningLessonMarked() throws {
    try Fixtures.seed(
      data, [Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch")])
    let days = weekDays()
    let running = WeekGridModel.runningKey(in: days, today: .tue17, now: TimeOfDay(hour: 10, minute: 0))
    #expect(running == Fixtures.key(.tue17, "9c", "Englisch"))
    // In der Pause läuft nichts.
    #expect(WeekGridModel.runningKey(in: days, today: .tue17, now: TimeOfDay(hour: 9, minute: 30)) == nil)
    // Liegt heute nicht in der Woche, läuft dort nichts.
    #expect(WeekGridModel.runningKey(in: days, today: .tue24, now: TimeOfDay(hour: 10, minute: 0)) == nil)

    let grid = WeekGridModel(days: days, today: .tue17, runningKey: running)
    #expect(try #require(lesson(grid.cell(day: .tue17, period: 3))).isRunning)
    #expect(try #require(lesson(grid.cell(day: .tue17, period: 2))).isRunning == false)
  }

  @Test("Zuordnen zu: die stattfindenden Stunden der Woche, ohne Ausfall, nach Tag und Stunde")
  func assignTargetsSkipCancelled() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.wednesday, 1, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch"),
        Fixtures.entry(.tuesday, 2, "10a", "Deutsch"),
      ])
    try data.markCancelled(Fixtures.key(.tue17, "10a", "Deutsch"))
    let targets = WeekGridModel.assignTargets(in: weekDays())
    #expect(targets.map(\.key) == [Fixtures.key(.tue17, "9c", "Englisch"), Fixtures.key(.wed18, "8b", "Mathe")])
  }
}
