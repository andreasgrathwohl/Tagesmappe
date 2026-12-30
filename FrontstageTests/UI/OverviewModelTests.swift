import FrontstageCore
import Foundation
import Testing

@testable import Frontstage

/// Logik der Mac-Übersicht (UI-29.1, FR-4.1): „Jetzt“, „Danach“, offene Stunden, Arbeitswoche, Ferien.
@MainActor @Suite struct OverviewModelTests {
  private let data: DataStore
  private let storage = FakeStorage()

  init() throws {
    data = try makeStore()
  }

  /// „Heute“ ist Dienstag, der 17.11.2026; `now` legt die Uhrzeit fest.
  private func makeModel(now: Date = Fixtures.date(.tue17, 7, 0)) -> OverviewModel {
    OverviewModel(
      environment: Fixtures.environment(store: data, storage: storage, today: Fixtures.tue17, now: now),
      workTime: data)
  }

  @Test("Jetzt: die laufende Stunde mit Restzeit wie LessonMoment")
  func focusIsRunningLesson() throws {
    try Fixtures.seed(
      data,
      [Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch")])
    let vm = makeModel(now: Fixtures.date(.tue17, 10, 0))
    let focus = try #require(vm.focus)
    guard case .running(let row, let remaining, let progress) = focus else {
      Issue.record("Erwartet: laufende Stunde, erhalten \(focus)")
      return
    }
    #expect(row.lesson.key == Fixtures.key(.tue17, "9c", "Englisch"))
    let expected = LessonMoment.make(for: row.lesson, now: TimeOfDay(hour: 10, minute: 0))
    #expect(expected?.remainingMinutes == remaining)
    #expect(remaining == 25)
    #expect(expected == .running(remainingMinutes: remaining, progress: progress))
  }

  @Test("Jetzt: in der Pause die nächste Stunde mit „beginnt in“")
  func focusIsNextLessonInBreak() throws {
    try Fixtures.seed(
      data,
      [Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch")])
    let vm = makeModel(now: Fixtures.date(.tue17, 9, 30))
    let focus = try #require(vm.focus)
    guard case .upcoming(let row, let startsIn) = focus else {
      Issue.record("Erwartet: nächste Stunde, erhalten \(focus)")
      return
    }
    #expect(row.lesson.key == Fixtures.key(.tue17, "9c", "Englisch"))
    #expect(startsIn == 10)
  }

  @Test("Vergangene Stunden sind vorbei, die laufende nicht; Fächer kommen aus dem ganzen Stundenplan")
  func pastLessonsAndSubjects() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch"),
        Fixtures.entry(.friday, 1, "8b", "Physik"),
      ])
    let vm = makeModel(now: Fixtures.date(.tue17, 10, 0))
    let past = vm.rows.compactMap { row -> Bool? in
      if case .lesson(let lessonRow) = row { return vm.isPast(lessonRow.lesson) }
      return nil
    }
    #expect(past == [true, false])
    #expect(vm.subjects.count == 3)
  }

  @Test("Danach: die Stunde nach der laufenden, ohne Ausfall")
  func nextLessonSkipsCancelled() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.tuesday, 2, "8b", "Mathe"), Fixtures.entry(.tuesday, 3, "9c", "Englisch"),
        Fixtures.entry(.tuesday, 4, "10a", "Deutsch"),
      ])
    try data.markCancelled(Fixtures.key(.tue17, "9c", "Englisch"))
    let vm = makeModel(now: Fixtures.date(.tue17, 9, 0))
    #expect(vm.nextLesson?.lesson.key == Fixtures.key(.tue17, "10a", "Deutsch"))
  }

  @Test("Ferientag: kein Jetzt, die Aussage des Tages bleibt")
  func noFocusOnNonTeachingDay() throws {
    try Fixtures.seed(data, [Fixtures.entry(.tuesday, 3, "9c", "Englisch")])
    try data.addNonTeachingPeriod(
      NonTeachingPeriod(from: .tue17, to: CalendarDay(year: 2026, month: 11, day: 20), title: "Projekttage"))
    let vm = makeModel(now: Fixtures.date(.tue17, 10, 0))
    #expect(vm.focus == nil)
    #expect(vm.nextLesson == nil)
    #expect(vm.content == .nonTeachingDay(title: "Projekttage"))
    #expect(vm.holiday?.days == 0)
  }

  @Test("Offen: nur die Stunde ohne Material und ohne Ausfall")
  func openLessonsSkipCancelledAndPrepared() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.wednesday, 1, "8b", "Mathe"), Fixtures.entry(.wednesday, 2, "9c", "Englisch"),
        Fixtures.entry(.wednesday, 3, "10a", "Deutsch"),
      ])
    _ = try data.assignItem(
      Fixtures.reference("Arbeitsblatt Brüche.pdf", .pdf), to: Fixtures.key(.wed18, "8b", "Mathe"), at: nil)
    try data.markCancelled(Fixtures.key(.wed18, "9c", "Englisch"))
    let vm = makeModel()
    let tomorrow = vm.openLessons.filter { $0.lesson.key.date == .wed18 }
    #expect(tomorrow.map(\.lesson.key) == [Fixtures.key(.wed18, "10a", "Deutsch")])
  }

  @Test("Offen: nur die nächsten fünf Schultage ab morgen")
  func openLessonsStopAfterFiveSchoolDays() throws {
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.monday, 1, "8b", "Mathe"), Fixtures.entry(.tuesday, 1, "8b", "Mathe"),
        Fixtures.entry(.wednesday, 1, "8b", "Mathe"), Fixtures.entry(.thursday, 1, "8b", "Mathe"),
        Fixtures.entry(.friday, 1, "8b", "Mathe"),
      ])
    let vm = makeModel()
    let days = vm.openLessons.map(\.lesson.key.date)
    #expect(
      days == [
        .wed18, .thu19, CalendarDay(year: 2026, month: 11, day: 20),
        CalendarDay(year: 2026, month: 11, day: 23), .tue24,
      ])
    #expect(!days.contains(.wed25))
    #expect(!days.contains(.tue17))
  }

  @Test("Ferien in 7 Tagen")
  func holidayCountdown() throws {
    try data.addNonTeachingPeriod(
      NonTeachingPeriod(from: .tue24, to: .wed25, title: "Herbstferien"))
    let vm = makeModel()
    #expect(vm.holiday?.title == "Herbstferien")
    #expect(vm.holiday?.days == 7)
  }

  @Test("Arbeitswoche: fünf Werktage, Soll aus den Einstellungen")
  func workWeekHasFiveDays() throws {
    let vm = makeModel()
    #expect(vm.workWeek.days.map(\.weekday) == [.monday, .tuesday, .wednesday, .thursday, .friday])
    #expect(vm.workWeek.totalMinutes == vm.workWeek.days.map(\.minutes).reduce(0, +))
    #expect(vm.workWeek.targetMinutes == WorkTimeSettings.standard.weeklyTargetMinutes)
  }

  @Test("Arbeitswoche: Zeit am Samstag zählt in der Summe und bekommt einen Balken")
  func workWeekCountsSaturdayWork() throws {
    let saturday = CalendarDay(year: 2026, month: 11, day: 21)
    try data.saveWorkTimeEntry(
      WorkTimeEntry(
        start: Fixtures.date(saturday, 9, 0), end: Fixtures.date(saturday, 11, 0), activity: .preparation,
        createdAt: Fixtures.date(.tue17, 7, 0)))
    let vm = makeModel()
    #expect(vm.workWeek.days.last == OverviewWorkDay(weekday: .saturday, minutes: 120))
    #expect(vm.workWeek.totalMinutes == 120)
  }

  @Test("Arbeitswoche: Samstagsunterricht im Stundenplan zeigt den Samstag")
  func workWeekShowsTimetableSaturday() throws {
    try Fixtures.seed(data, [Fixtures.entry(.saturday, 1, "8b", "Mathe")])
    let vm = makeModel()
    #expect(vm.workWeek.days.map(\.weekday) == [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday])
    #expect(vm.workWeek.totalMinutes == vm.workWeek.days.map(\.minutes).reduce(0, +))
  }
}
