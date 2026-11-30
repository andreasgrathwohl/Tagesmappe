import Testing
@testable import FrontstageCore

@Suite("TeachingTimeCalculator")
struct TeachingTimeCalculatorTests {
  private let monday = d(2026, 11, 16)
  private let lateEvening = (day: d(2026, 12, 31), time: t(23, 59))

  private var plan: Timetable {
    timetable(
      [
        entry(.monday, 1, "8b", "Englisch"), entry(.monday, 2, "8b", "Englisch"),
        entry(.monday, 3, "9c", "Mathe"),
      ],
      bell: [1: t(8, 0)...t(8, 45), 2: t(8, 50)...t(9, 35)])
  }

  private func sessions(
    now: (day: CalendarDay, time: TimeOfDay), changes: [ScheduleChange] = [],
    nonTeaching: [NonTeachingPeriod] = []
  ) -> [TeachingSession] {
    TeachingTimeCalculator.sessions(
      from: monday, through: monday, now: now, timetable: plan,
      nonTeachingPeriods: nonTeaching, changes: changes)
  }

  @Test("Zählt Stunden aus Zeitraster und Ersatzdauer (AK-73)")
  func countsLessonsFromBellScheduleAndFallback() {
    let cancel = ScheduleChange.cancellation(
      LessonKey(
        date: monday, schoolClass: SchoolClass("8b"), subject: Subject("Englisch"), ordinal: 2),
      .manual)
    let substitute = ScheduleChange.substituteLesson(
      date: monday, period: 4, schoolClass: SchoolClass("6c"), subject: Subject("Kunst"), .manual)
    let result = sessions(now: lateEvening, changes: [cancel, substitute])
    #expect(result.count == 3)
    #expect(result.map(\.minutes).reduce(0, +) == 135)
    #expect(result[0].minutes == 45)
    #expect(result[0].time == t(8, 0)...t(8, 45))
    #expect(result[1].schoolClass == SchoolClass("9c"))
    #expect(result[1].time == nil)
    #expect(result[2].schoolClass == SchoolClass("6c"))
    #expect(result[2].time == nil)
  }

  @Test("Heutige Stunden zählen erst nach ihrem Ende")
  func excludesFutureLessonsToday() {
    let early = sessions(now: (monday, t(8, 40)))
    #expect(early.map(\.schoolClass) == [SchoolClass("9c")])
    let later = sessions(now: (monday, t(8, 45)))
    #expect(later.count == 2)
    #expect(later.contains { $0.time == t(8, 0)...t(8, 45) })
  }

  @Test("Tage nach jetzt zählen nicht")
  func excludesLaterDays() {
    #expect(sessions(now: (d(2026, 11, 15), t(12, 0))).isEmpty)
  }

  @Test("Nichts an unterrichtsfreien Tagen")
  func nothingOnNonTeachingDays() {
    let free = NonTeachingPeriod(from: monday, to: monday, title: "Ferien")
    #expect(sessions(now: lateEvening, nonTeaching: [free]).isEmpty)
  }
}
