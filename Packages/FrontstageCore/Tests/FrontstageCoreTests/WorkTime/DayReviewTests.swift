import Foundation
import Testing
@testable import FrontstageCore

@Suite("DayReview")
struct DayReviewTests {
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
  }()

  /// Montag, 30.11.2026.
  private let monday = CalendarDay(year: 2026, month: 11, day: 30)

  private func at(_ hour: Int, _ minute: Int = 0, day: Int = 30) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
  }

  private func block(_ h1: Int, _ m1: Int, _ h2: Int, _ m2: Int) -> ClosedRange<TimeOfDay> {
    TimeOfDay(hour: h1, minute: m1)...TimeOfDay(hour: h2, minute: m2)
  }

  /// 1., 2. und 5. Stunde.
  private var blocks: [ClosedRange<TimeOfDay>] {
    [block(8, 0, 8, 45), block(8, 50, 9, 35), block(11, 45, 12, 30)]
  }

  private func entry(_ activity: WorkActivity, _ start: Date, _ end: Date?) -> WorkTimeEntry {
    WorkTimeEntry(start: start, end: end, activity: activity, createdAt: start)
  }

  private func gaps(
    now: Date, entries: [WorkTimeEntry] = [], dismissed: DismissedGaps = DismissedGaps(),
    blocks: [ClosedRange<TimeOfDay>]? = nil
  ) -> [DayGap] {
    DayReview.gaps(
      on: monday, blocks: blocks ?? self.blocks, entries: entries, dismissed: dismissed, now: now,
      calendar: calendar)
  }

  private func spans(_ gaps: [DayGap]) -> [ClosedRange<Date>] { gaps.map { $0.start...$0.end } }

  @Test("Freistunde und eine Stunde nach Schluss sind Lücken, kurze Pausen nie")
  func gapsBetweenAndAfterTeaching() {
    let result = gaps(now: at(15))
    #expect(spans(result) == [at(9, 35)...at(11, 45), at(12, 30)...at(13, 30)])
    #expect(result.map(\.kind) == [.between, .afterTeaching])
    #expect(result.map(\.minutes) == [130, 60])
    #expect(result.map(\.latestEnd) == [at(11, 45), at(15)])
    #expect(Set(result.map(\.id)).count == 2)
  }

  @Test("Eine Lücke gilt erst, wenn sie vorbei ist")
  func gapsAppearOnlyOnceOver() {
    #expect(gaps(now: at(11)).isEmpty)
    #expect(spans(gaps(now: at(11, 45))) == [at(9, 35)...at(11, 45)])
    #expect(gaps(now: at(12, 50)).count == 1)
    #expect(gaps(now: at(13, 10)).last?.end == at(13, 10))
  }

  @Test("Einträge verkürzen die Lücke; Reste unter 30 Minuten zählen nicht")
  func entriesReduceGaps() {
    let partial = gaps(now: at(15), entries: [entry(.grading, at(9, 35), at(10, 30))])
    #expect(partial.first?.start == at(10, 30))
    let nearlyFull = gaps(now: at(15), entries: [entry(.grading, at(9, 35), at(11, 20))])
    #expect(nearlyFull.map(\.kind) == [.afterTeaching])
    let middle = gaps(now: at(15), entries: [entry(.grading, at(10, 15), at(11, 0))])
    #expect(spans(middle).prefix(2) == [at(9, 35)...at(10, 15), at(11, 0)...at(11, 45)])
  }

  @Test("Nach dem Unterricht: laufende Erfassung oder kurzer Eintrag erledigen die Frage")
  func afterTeachingIsAskedOnce() {
    #expect(gaps(now: at(15), entries: [entry(.grading, at(12, 30), nil)]).map(\.kind) == [.between])
    // Nur 30 Minuten eingetragen: nicht gleich nach dem Rest fragen.
    #expect(gaps(now: at(15), entries: [entry(.grading, at(12, 30), at(13))]).map(\.kind) == [.between])
    let later = gaps(now: at(15), entries: [entry(.meetings, at(13), at(14))])
    #expect(later.last?.end == at(13))
    #expect(later.last?.latestEnd == at(13))
  }

  @Test("Vergangener Tag: Das späteste Ende liegt am selben Tag, nicht bei jetzt")
  func latestEndStaysOnTheSameDay() {
    let tuesday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))!
    let result = gaps(now: tuesday)
    #expect(result.last?.end == at(13, 30))
    #expect(result.last?.latestEnd == calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))!)
  }

  @Test("„Frei“ blendet genau diese Lücke aus und lässt sich zurücknehmen")
  func dismissAndRestore() {
    let all = gaps(now: at(15))
    var dismissed = DismissedGaps()
    dismissed.dismiss(all[0])
    #expect(gaps(now: at(15), dismissed: dismissed) == [all[1]])
    dismissed.dismiss(all[1])
    // Später am Tag wächst die Lücke nach Schluss nicht wieder nach.
    #expect(gaps(now: at(18), dismissed: dismissed).isEmpty)
    dismissed.restore(all[0])
    #expect(gaps(now: at(15), dismissed: dismissed) == [all[0]])
    dismissed.prune(before: monday)
    #expect(dismissed.ranges(on: monday).count == 1)
    dismissed.prune(before: monday.adding(days: 1))
    #expect(dismissed == DismissedGaps())
  }

  @Test func dismissedGapsSurviveCoding() throws {
    var dismissed = DismissedGaps()
    dismissed.dismiss(gaps(now: at(15))[0])
    let data = try JSONEncoder().encode(dismissed)
    #expect(try JSONDecoder().decode(DismissedGaps.self, from: data) == dismissed)
  }

  @Test func overnightEntryAndDaysWithoutTeaching() {
    let night = entry(.events, at(20, day: 29), at(1, day: 30))
    #expect(gaps(now: at(15), entries: [night]).count == 2)
    #expect(gaps(now: at(15), blocks: []).isEmpty)
  }

  @Test("Ausgefallene Stunden und Stunden ohne Uhrzeit bilden keinen Block")
  func teachingBlocksSkipCancelledLessons() {
    let timetable = Timetable(
      weekVariantCount: 1, referenceWeekA: monday,
      bellSchedule: BellSchedule(periods: [1: block(8, 0, 8, 45), 2: block(8, 40, 9, 35), 3: block(10, 0, 10, 45)]),
      entries: [
        TimetableEntry(weekday: .monday, period: 1, schoolClass: SchoolClass("8b"), subject: Subject("Deutsch")),
        TimetableEntry(weekday: .monday, period: 2, schoolClass: SchoolClass("9c"), subject: Subject("Deutsch")),
        TimetableEntry(weekday: .monday, period: 3, schoolClass: SchoolClass("8b"), subject: Subject("Kunst")),
        TimetableEntry(weekday: .monday, period: 7, schoolClass: SchoolClass("9c"), subject: Subject("Kunst")),
      ])
    let cancelled = LessonKey(date: monday, schoolClass: SchoolClass("8b"), subject: Subject("Kunst"), ordinal: 1)
    let result = DayReview.teachingBlocks(
      on: monday, timetable: timetable, nonTeachingPeriods: [],
      changes: [.cancellation(cancelled, .manual)])
    // Überlappende Stunden werden ein Block.
    #expect(result == [block(8, 0, 9, 35)])
  }

  @Test("Fehlende Uhrzeit fällt nur bei gehaltenen Stunden auf")
  func missesTimesIgnoresCancelledLessons() {
    let timetable = Timetable(
      weekVariantCount: 1, referenceWeekA: monday,
      bellSchedule: BellSchedule(periods: [1: block(8, 0, 8, 45)]),
      entries: [
        TimetableEntry(weekday: .monday, period: 1, schoolClass: SchoolClass("8b"), subject: Subject("Deutsch")),
        TimetableEntry(weekday: .monday, period: 7, schoolClass: SchoolClass("9c"), subject: Subject("Kunst")),
      ])
    func misses(_ day: CalendarDay, _ changes: [ScheduleChange] = []) -> Bool {
      DayReview.missesTimes(on: day, timetable: timetable, nonTeachingPeriods: [], changes: changes)
    }
    let untimed = LessonKey(date: monday, schoolClass: SchoolClass("9c"), subject: Subject("Kunst"), ordinal: 1)
    #expect(misses(monday))
    #expect(!misses(monday, [.cancellation(untimed, .manual)]))
    #expect(!misses(monday.adding(days: 1)))
  }

  @Test("Vorschläge: gleicher Wochentag und Uhrzeit vor meistgenutzt")
  func suggestionsPreferHabit() {
    let gap = gaps(now: at(15))[0]
    let entries = [
      entry(.meetings, at(10, 0, day: 23), at(10, 30, day: 23)),  // Montag davor, gleiche Zeit
      entry(.grading, at(15, 0, day: 25), at(18, 0, day: 25)),  // Mittwoch, viel länger
      entry(.administration, at(10, 0, day: 24), at(10, 45, day: 24)),  // Dienstag
    ]
    let result = DayReview.suggestions(
      for: gap, entries: entries, countsTeaching: true, now: at(15), calendar: calendar, limit: 3)
    #expect(result == [.meetings, .grading, .administration])
    let all = DayReview.suggestions(
      for: gap, entries: [entry(.teaching, at(10, 0, day: 23), at(11, 0, day: 23))], countsTeaching: true,
      now: at(15), calendar: calendar, limit: 20)
    #expect(!all.contains(.teaching))
    #expect(all.count == WorkActivity.allCases.count - 1)
  }
}
