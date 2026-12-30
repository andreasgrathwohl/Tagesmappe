import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Hilfen für Tagesrückblick und Erinnerung: Montag, 30.11.2026, in Berlin; Unterricht 8:00–9:35 und 11:45–12:30.
@MainActor enum DayReviewFixtures {
  static let monday = CalendarDay(year: 2026, month: 11, day: 30)

  static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
  }()

  static func at(_ hour: Int, _ minute: Int = 0, day: Int = 30) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
  }

  static func makeDefaults() -> UserDefaults { UserDefaults(suiteName: "test.review.\(UUID().uuidString)")! }

  static func makeStore(weekdays: [Weekday] = [.monday]) -> FakeWorkTimeStore {
    let store = FakeWorkTimeStore()
    store.timetableValue = Timetable(
      weekVariantCount: 1, referenceWeekA: monday,
      bellSchedule: BellSchedule(periods: [
        1: TimeOfDay(hour: 8, minute: 0)...TimeOfDay(hour: 8, minute: 45),
        2: TimeOfDay(hour: 8, minute: 50)...TimeOfDay(hour: 9, minute: 35),
        5: TimeOfDay(hour: 11, minute: 45)...TimeOfDay(hour: 12, minute: 30),
      ]),
      entries: weekdays.flatMap { weekday in
        [1, 2, 5].map {
          TimetableEntry(weekday: weekday, period: $0, schoolClass: SchoolClass("8b"), subject: Subject("Deutsch"))
        }
      })
    return store
  }
}

/// Tagesrückblick am iPhone (FR-20.10, UI-32).
@MainActor @Suite struct DayReviewModelTests {
  private typealias Fixtures = DayReviewFixtures

  private func makeModel(_ store: FakeWorkTimeStore, now: Date, defaults: UserDefaults? = nil) -> DayReviewModel {
    DayReviewModel(
      store: store, defaults: defaults ?? Fixtures.makeDefaults(), now: { now }, calendar: Fixtures.calendar)
  }

  @Test("Freistunde und Nachmittag sind Lücken; der Unterricht steht als Summe daneben")
  func showsGapsAndTeaching() {
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(15))
    #expect(model.gaps.map(\.kind) == [.between, .afterTeaching])
    #expect(model.teachingCount == 3)
    #expect(model.teachingMinutes == 135)
    #expect(model.hasTimetable)
    #expect(model.hasTeaching)
  }

  @Test("Ein Tipp trägt die Lücke ein, ein zweiter tut nichts, „Rückgängig“ nimmt sie zurück")
  func fillOnceAndUndo() throws {
    let store = Fixtures.makeStore()
    let model = makeModel(store, now: Fixtures.at(15))
    let gap = try #require(model.gaps.first)

    model.fill(gap, with: .grading)
    model.fill(gap, with: .preparation)

    let entry = try #require(store.entries.first)
    #expect(store.entries.count == 1)
    #expect(entry.activity == .grading)
    #expect(entry.start == Fixtures.at(9, 35))
    #expect(entry.end == Fixtures.at(11, 45))
    #expect(entry.origin == .manual)
    #expect(model.gaps.count == 1)
    #expect(model.lastAction == .filled(entry))

    model.undoLast()
    #expect(store.entries.isEmpty)
    #expect(model.gaps.count == 2)
    #expect(model.lastAction == nil)
  }

  @Test("Band, Summe und Frage folgen jeder Antwort; „Rückgängig“ führt zur selben Lücke zurück")
  func bandFollowsAnswers() throws {
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(15))
    #expect(model.workedMinutes == 135)
    #expect(model.band.segments.count == 5)
    let first = try #require(model.gaps.first)
    let last = try #require(model.gaps.last)
    #expect(model.focusedGap == first)

    model.fill(first, with: .grading)
    #expect(model.workedMinutes == 135 + 130)
    #expect(model.focusedGap == last)
    #expect(model.band.segments.count == 5)

    model.undoLast()
    #expect(model.workedMinutes == 135)
    #expect(model.focusedGap == first)

    model.focus(last)
    #expect(model.focusedGap == last)
    // Nach der letzten Lücke geht es mit der ersten offenen weiter.
    model.dismiss(last)
    #expect(model.focusedGap == first)
    #expect(model.workedMinutes == 135)
  }

  @Test("Das Band zeigt die gewählte Dauer")
  func bandShowsChosenDuration() throws {
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(15))
    model.setMinutes(90, for: try #require(model.gaps.last))
    let end = try #require(model.band.end)
    #expect(end == Fixtures.at(14))

    // „Frei“ gilt für dieselbe Zeit, nicht für den Vorschlag von einer Stunde.
    model.dismiss(try #require(model.gaps.last))
    let freeEnd = try #require(model.band.end)
    #expect(freeEnd == Fixtures.at(14))
  }

  @Test("Die Wochenleiste endet mit heute und markiert Tage mit Lücken")
  func weekStrip() {
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(2 * 24 + 15))
    #expect(model.week.count == 7)
    #expect(model.week.last?.day == CalendarDay(year: 2026, month: 12, day: 2))
    #expect(model.week.filter(\.hasGaps).map(\.day) == [Fixtures.monday])
    // Die Marke hängt nicht am gewählten Tag.
    model.select(Fixtures.monday)
    #expect(model.week.filter(\.hasGaps).map(\.day) == [Fixtures.monday])
  }

  @Test("Alle sieben Tage liegen bereit; Blättern wechselt nur den gezeigten")
  func pagesForSwiping() throws {
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(2 * 24 + 15))
    let wednesday = CalendarDay(year: 2026, month: 12, day: 2)
    #expect(model.pages.map(\.day) == (0...6).reversed().map { wednesday.adding(days: -$0) })
    let monday = try #require(model.pages.first { $0.day == Fixtures.monday })
    #expect(monday.gaps.count == 2)
    #expect(monday.workedMinutes == 135)
    #expect(model.focusedGap(on: monday) == monday.gaps.first)
    #expect(model.gaps.isEmpty)

    model.select(Fixtures.monday)
    #expect(model.gaps == monday.gaps)
    #expect(model.band == monday.band)
  }

  @Test("„Rückgängig“ führt auch nach dem Weiterwischen zum Tag der Antwort zurück")
  func undoReturnsToTheDay() throws {
    let store = Fixtures.makeStore()
    let model = makeModel(store, now: Fixtures.at(2 * 24 + 15))
    model.select(Fixtures.monday)
    let gap = try #require(model.gaps.first)
    model.fill(gap, with: .grading)
    model.select(model.today)

    model.undoLast()
    #expect(store.entries.isEmpty)
    #expect(model.day == Fixtures.monday)
    #expect(model.focusedGap == gap)
  }

  @Test("Wischen: weit oder schnell genug blättert, Zurückziehen nicht")
  func swipeSteps() {
    #expect(PageSwipeGesture.step(distance: 120, speed: 0) == -1)
    #expect(PageSwipeGesture.step(distance: -120, speed: -50) == 1)
    #expect(PageSwipeGesture.step(distance: 40, speed: 900) == -1)
    #expect(PageSwipeGesture.step(distance: 40, speed: 50) == nil)
    #expect(PageSwipeGesture.step(distance: 120, speed: -600) == nil)
  }

  @Test("Inzwischen geändert: „Rückgängig“ löscht den Eintrag nicht")
  func undoKeepsEditedEntry() throws {
    let store = Fixtures.makeStore()
    let model = makeModel(store, now: Fixtures.at(15))
    model.fill(try #require(model.gaps.first), with: .grading)
    var edited = try #require(store.entries.first)
    edited.note = "Diktat"
    try store.saveWorkTimeEntry(edited)

    model.undoLast()
    #expect(store.entries.first?.note == "Diktat")
    #expect(model.lastAction == nil)
  }

  @Test("Fehlt einer Stunde die Uhrzeit, fragt der Rückblick nicht und sagt warum")
  func lessonWithoutTime() {
    let store = Fixtures.makeStore()
    store.timetableValue?.entries.append(
      TimetableEntry(weekday: .monday, period: 3, schoolClass: SchoolClass("8b"), subject: Subject("Deutsch")))
    let model = makeModel(store, now: Fixtures.at(15))
    #expect(model.missesTimes)
    #expect(model.hasTeaching)
    #expect(model.gaps.isEmpty)
    #expect(model.teachingCount == 4)
  }

  @Test("Nach der letzten Stunde ist die Dauer wählbar, höchstens bis jetzt")
  func durationAfterTeaching() throws {
    let store = Fixtures.makeStore()
    let model = makeModel(store, now: Fixtures.at(15))
    let gap = try #require(model.gaps.last)
    #expect(model.end(for: gap) == Fixtures.at(13, 30))
    #expect(model.durations(for: gap) == [30, 60, 90, 120])

    model.setMinutes(120, for: gap)
    #expect(model.end(for: gap) == Fixtures.at(14, 30))
    model.setMinutes(180, for: gap)
    #expect(model.end(for: gap) == Fixtures.at(15))

    model.setMinutes(90, for: gap)
    model.fill(gap, with: .meetings)
    #expect(store.entries.first?.end == Fixtures.at(14))
  }

  @Test("Die Lücke zwischen zwei Stunden hat keine Wahl der Dauer")
  func noDurationsBetweenLessons() throws {
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(15))
    let gap = try #require(model.gaps.first)
    #expect(model.durations(for: gap).isEmpty)
    model.setMinutes(30, for: gap)
    #expect(model.end(for: gap) == gap.end)
  }

  @Test("„Frei“ schreibt keinen Eintrag, gilt nach dem Neustart weiter und lässt sich zurücknehmen")
  func dismissPersists() throws {
    let store = Fixtures.makeStore()
    let defaults = Fixtures.makeDefaults()
    let model = makeModel(store, now: Fixtures.at(15), defaults: defaults)
    model.dismiss(try #require(model.gaps.first))
    #expect(store.entries.isEmpty)
    #expect(model.gaps.count == 1)
    #expect(makeModel(store, now: Fixtures.at(15), defaults: defaults).gaps.count == 1)

    model.undoLast()
    #expect(model.gaps.count == 2)
    #expect(makeModel(store, now: Fixtures.at(15), defaults: defaults).gaps.count == 2)
  }

  @Test("Frühere Tage mit Lücken stehen zur Wahl, spätere und ältere nicht")
  func openDaysAndSelection() {
    // Mittwoch, 2.12.; Unterricht nur montags.
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(2 * 24 + 15))
    let wednesday = CalendarDay(year: 2026, month: 12, day: 2)
    #expect(model.day == wednesday)
    #expect(!model.hasTeaching)
    #expect(model.openDays == [Fixtures.monday])

    model.select(Fixtures.monday)
    #expect(model.day == Fixtures.monday)
    #expect(model.gaps.count == 2)

    model.select(wednesday.adding(days: 1))
    #expect(model.day == Fixtures.monday)
    model.select(wednesday.adding(days: -7))
    #expect(model.day == Fixtures.monday)
  }

  @Test("Am neuen Tag zeigt der Rückblick wieder heute")
  func followsTheDay() {
    // Als Klasse, weil die Closure eine Variable nicht nachträglich geändert sehen darf (Swift 6).
    @MainActor final class Clock { var now = Fixtures.at(15) }
    let clock = Clock()
    let model = DayReviewModel(
      store: Fixtures.makeStore(), defaults: Fixtures.makeDefaults(), now: { clock.now }, calendar: Fixtures.calendar)
    clock.now = Fixtures.at(24 + 9)
    model.reload()
    #expect(model.day == Fixtures.monday.adding(days: 1))
    #expect(model.gaps.isEmpty)
    #expect(model.openDays == [Fixtures.monday])
  }

  @Test("Ohne Stundenplan gibt es keine Lücken")
  func withoutTimetable() {
    let model = makeModel(FakeWorkTimeStore(), now: Fixtures.at(15))
    #expect(!model.hasTimetable)
    #expect(model.gaps.isEmpty)
    #expect(model.openDays.isEmpty)
  }

  @Test("Vorschläge und „Andere“ zeigen zusammen jede Tätigkeit einmal, Unterricht nicht")
  func activitiesCoverEverything() throws {
    let model = makeModel(Fixtures.makeStore(), now: Fixtures.at(15))
    let choices = model.activities(for: try #require(model.gaps.first))
    #expect(choices.suggested.count == 3)
    let all = choices.suggested + choices.others
    #expect(all.count == WorkActivity.allCases.count - 1)
    #expect(Set(all).count == all.count)
    #expect(!all.contains(.teaching))
  }
}
