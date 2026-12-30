import Testing

@testable import FrontstageCore

/// Laufende, sonst nächste Stunde; vorige Stunde; Vorauswahl einer Woche (FR-23.1, UI-35).
@Suite("UpcomingLessons (FR-23.1, UI-35)")
struct UpcomingLessonsTests {
  private let tuesday = d(2026, 11, 17)
  private let bell: [Int: ClosedRange<TimeOfDay>] = [
    1: t(8, 0)...t(8, 45), 2: t(8, 50)...t(9, 35), 3: t(9, 55)...t(10, 40),
  ]
  private var fixture: Timetable {
    timetable(
      [
        entry(.tuesday, 1, "8b", "Englisch"), entry(.tuesday, 3, "9c", "Deutsch"),
        entry(.thursday, 2, "8b", "Englisch"), entry(.thursday, 3, "7a", "Mathe"),
      ], bell: bell)
  }

  private func key(_ day: CalendarDay, _ schoolClass: String, _ subject: String, _ ordinal: Int = 1) -> LessonKey {
    LessonKey(date: day, schoolClass: SchoolClass(schoolClass), subject: Subject(subject), ordinal: ordinal)
  }

  private func upcoming(_ day: CalendarDay, _ now: TimeOfDay, changes: [ScheduleChange] = []) -> LessonKey? {
    UpcomingLessons.currentOrNext(
      from: day, now: now, timetable: fixture, nonTeachingPeriods: [], changes: changes)?.key
  }

  // MARK: Laufende, sonst nächste

  @Test("Laufend, Pause, nach der letzten, freier Tag")
  func currentOrNext() {
    #expect(upcoming(tuesday, t(8, 10)) == key(tuesday, "8b", "Englisch"))
    #expect(upcoming(tuesday, t(9, 0)) == key(tuesday, "9c", "Deutsch"))
    #expect(upcoming(tuesday, t(11, 0)) == key(d(2026, 11, 19), "8b", "Englisch"))
    #expect(upcoming(d(2026, 11, 21), t(9, 0)) == key(d(2026, 11, 24), "8b", "Englisch"))
  }

  @Test("Ausgefallene Stunden zählen nicht")
  func skipsCancelled() {
    let cancelled = ScheduleChange.cancellation(key(tuesday, "8b", "Englisch"), .manual)
    #expect(upcoming(tuesday, t(8, 10), changes: [cancelled]) == key(tuesday, "9c", "Deutsch"))
  }

  @Test("Ohne Uhrzeiten zählt die erste Stunde des Tages")
  func withoutTimes() {
    let untimed = timetable([entry(.tuesday, 2, "9c", "Deutsch"), entry(.tuesday, 1, "8b", "Englisch")])
    let found = UpcomingLessons.currentOrNext(
      from: tuesday, now: t(12, 0), timetable: untimed, nonTeachingPeriods: [], changes: [])
    #expect(found?.key == key(tuesday, "8b", "Englisch"))
  }

  // MARK: Je Klasse

  @Test("Je Klasse ihre laufende oder nächste Stunde, nach Tag und Stunde geordnet")
  func perClass() {
    let lessons = UpcomingLessons.nextPerClass(
      from: tuesday, now: t(9, 0), timetable: fixture, nonTeachingPeriods: [], changes: [])
    #expect(
      lessons.map(\.key) == [
        key(tuesday, "9c", "Deutsch"), key(d(2026, 11, 19), "8b", "Englisch"), key(d(2026, 11, 19), "7a", "Mathe"),
      ])
  }

  @Test("Eine Klasse ohne Stunde im Suchzeitraum fehlt")
  func perClassWithoutLesson() {
    let lessons = UpcomingLessons.nextPerClass(
      from: tuesday, now: t(9, 0), timetable: fixture, nonTeachingPeriods: [], changes: [], maxDays: 1)
    #expect(lessons.map(\.key.schoolClass) == [SchoolClass("9c")])
  }

  // MARK: Vorige Stunde

  private func previous(
    _ key: LessonKey, in table: Timetable? = nil, changes: [ScheduleChange] = [], maxDays: Int = 60
  ) -> LessonKey? {
    TimetableCalculator.previousLesson(
      before: key, timetable: table ?? fixture, nonTeachingPeriods: [], changes: changes, maxDays: maxDays)?.key
  }

  @Test("Vorige Stunde derselben Klasse im selben Fach, Ausfälle übersprungen")
  func previousLesson() {
    let thursday = key(d(2026, 11, 19), "8b", "Englisch")
    #expect(previous(thursday) == key(tuesday, "8b", "Englisch"))
    let cancelled = ScheduleChange.cancellation(key(tuesday, "8b", "Englisch"), .manual)
    #expect(previous(thursday, changes: [cancelled]) == key(d(2026, 11, 12), "8b", "Englisch"))
  }

  @Test("Doppelstunde: die erste Stunde desselben Tages")
  func previousOnSameDay() {
    let double = timetable([entry(.tuesday, 1, "8b", "Englisch"), entry(.tuesday, 2, "8b", "Englisch")], bell: bell)
    #expect(previous(key(tuesday, "8b", "Englisch", 2), in: double) == key(tuesday, "8b", "Englisch", 1))
    #expect(previous(key(tuesday, "8b", "Englisch", 1), in: double) == key(d(2026, 11, 10), "8b", "Englisch", 2))
  }

  @Test("Weiter als maxDays zurück: nil")
  func previousLimit() {
    #expect(previous(key(tuesday, "9c", "Deutsch"), maxDays: 6) == nil)
    #expect(previous(key(tuesday, "9c", "Deutsch"), maxDays: 7) == key(d(2026, 11, 10), "9c", "Deutsch"))
  }

  // MARK: Vorauswahl einer Woche

  private func week(_ monday: CalendarDay) -> [Lesson] {
    (0..<5).flatMap {
      TimetableCalculator.lessons(
        on: monday.adding(days: $0), timetable: fixture, nonTeachingPeriods: [], changes: [])
    }
  }

  @Test("Laufende Woche: laufende, sonst nächste Stunde; nach der letzten die letzte")
  func currentWeek() {
    let lessons = week(d(2026, 11, 16))
    func target(_ day: CalendarDay, _ now: TimeOfDay) -> LessonKey? {
      UpcomingLessons.weekTarget(lessons: lessons, today: day, now: now)
    }
    #expect(target(d(2026, 11, 16), t(7, 0)) == key(tuesday, "8b", "Englisch"))
    #expect(target(tuesday, t(9, 0)) == key(tuesday, "9c", "Deutsch"))
    #expect(target(tuesday, t(12, 0)) == key(d(2026, 11, 19), "8b", "Englisch"))
    #expect(target(d(2026, 11, 20), t(9, 0)) == key(d(2026, 11, 19), "7a", "Mathe"))
  }

  @Test("Andere Woche: ihre erste stattfindende Stunde; leere Woche: nil")
  func otherWeek() {
    let next = UpcomingLessons.weekTarget(lessons: week(d(2026, 11, 23)), today: tuesday, now: t(9, 0))
    #expect(next == key(d(2026, 11, 24), "8b", "Englisch"))
    let past = UpcomingLessons.weekTarget(lessons: week(d(2026, 11, 9)), today: tuesday, now: t(9, 0))
    #expect(past == key(d(2026, 11, 10), "8b", "Englisch"))
    #expect(UpcomingLessons.weekTarget(lessons: [], today: tuesday, now: t(9, 0)) == nil)
  }

  @Test("Nur Ausfälle: die erste Stunde")
  func onlyCancelled() {
    let lesson = CoreFixtures.lesson("8b", "Englisch", period: 1, from: (8, 0), to: (8, 45), cancelled: true)
    #expect(UpcomingLessons.weekTarget(lessons: [lesson], today: tuesday, now: t(9, 0)) == lesson.key)
  }
}
