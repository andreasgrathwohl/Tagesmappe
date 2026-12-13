import Foundation
import Testing

@testable import FrontstageCore

/// „Wie es weitergeht“ in leeren Zuständen der Tagesansicht (UI-28.10).
@Suite("DayView FirstLessonAfter (UI-28.10)")
struct FirstLessonAfterTests {
  private let fixture = timetable([
    entry(.tuesday, 3, "9c", "Deutsch"),
    entry(.tuesday, 1, "8b", "Englisch"),
    entry(.thursday, 2, "7a", "Mathe"),
  ])

  private func first(
    after day: CalendarDay, nonTeaching: [NonTeachingPeriod] = [], changes: [ScheduleChange] = [],
    maxDays: Int = 370
  ) -> Lesson? {
    TimetableCalculator.firstLesson(
      after: day, timetable: fixture, nonTeachingPeriods: nonTeaching, changes: changes, maxDays: maxDays)
  }

  @Test("Sonntag: nächste Stunde ist Dienstag, 1. Stunde (früheste des Tages)")
  func sundayLeadsToTuesdayFirstPeriod() throws {
    let lesson = try #require(first(after: d(2026, 11, 15)))
    #expect(lesson.key.date == d(2026, 11, 17))
    #expect(lesson.period == 1)
    #expect(lesson.key.schoolClass == SchoolClass("8b"))
  }

  @Test("Der Ausgangstag selbst zählt nicht")
  func startDayIsExcluded() throws {
    let lesson = try #require(first(after: d(2026, 11, 17)))
    #expect(lesson.key.date == d(2026, 11, 19))
  }

  @Test("Ausgefallene Stunden zählen nicht; ein Tag nur mit Ausfällen wird übersprungen")
  func cancelledLessonsAreSkipped() throws {
    let tuesday = d(2026, 11, 17)
    let english = LessonKey(date: tuesday, schoolClass: SchoolClass("8b"), subject: Subject("Englisch"), ordinal: 1)
    let german = LessonKey(date: tuesday, schoolClass: SchoolClass("9c"), subject: Subject("Deutsch"), ordinal: 1)
    let oneCancelled = try #require(first(after: d(2026, 11, 15), changes: [.cancellation(english, .manual)]))
    #expect(oneCancelled.key == german)
    let bothCancelled = try #require(
      first(after: d(2026, 11, 15), changes: [.cancellation(english, .manual), .cancellation(german, .source)]))
    #expect(bothCancelled.key.date == d(2026, 11, 19))
  }

  @Test("Nach den Ferien: erster Unterrichtstag hinter dem Zeitraum")
  func resumesAfterHolidays() throws {
    let autumn = NonTeachingPeriod(from: d(2026, 11, 16), to: d(2026, 11, 27), title: "Herbstferien")
    let lesson = try #require(first(after: d(2026, 11, 18), nonTeaching: [autumn]))
    #expect(lesson.key.date == d(2026, 12, 1))
  }

  @Test("Vertretung an einem sonst freien Tag zählt")
  func substituteCounts() throws {
    let change = ScheduleChange.substituteLesson(
      date: d(2026, 11, 16), period: 4, schoolClass: SchoolClass("10a"), subject: Subject("Physik"), .manual)
    let lesson = try #require(first(after: d(2026, 11, 15), changes: [change]))
    #expect(lesson.key.date == d(2026, 11, 16))
    #expect(lesson.isSubstituteLesson)
  }

  @Test("Leerer Stundenplan oder zu kurze Suche: nil")
  func nothingFound() {
    #expect(
      TimetableCalculator.firstLesson(
        after: d(2026, 11, 15), timetable: timetable([]), nonTeachingPeriods: [], changes: []) == nil)
    #expect(first(after: d(2026, 11, 17), maxDays: 1) == nil)
  }
}
