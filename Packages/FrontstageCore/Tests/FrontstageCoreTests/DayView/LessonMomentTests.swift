import Foundation
import Testing

@testable import FrontstageCore

@Suite("DayView LessonMoment (UI-28.1)")
struct LessonMomentTests {
  /// 2. Stunde, 08:35 bis 09:20 (45 Minuten).
  private let lesson = CoreFixtures.lesson("8b", "Englisch", period: 2, from: (8, 35), to: (9, 20))

  @Test("Laufende Stunde: Restminuten bis zum Ende")
  func runningRemainingMinutes() {
    #expect(LessonMoment.make(for: lesson, now: t(8, 57))?.remainingMinutes == 23)
  }

  @Test("Laufende Stunde: Fortschritt als Anteil der Dauer")
  func runningProgress() throws {
    let moment = try #require(LessonMoment.make(for: lesson, now: t(8, 50)))
    guard case .running(_, let progress) = moment else {
      Issue.record("erwartet .running, bekam \(moment)")
      return
    }
    #expect(abs(progress - 15.0 / 45.0) < 0.0001)
  }

  @Test("Beginn gehört zur Stunde: Fortschritt 0, volle Dauer übrig")
  func startOfLesson() {
    #expect(LessonMoment.make(for: lesson, now: t(8, 35)) == .running(remainingMinutes: 45, progress: 0))
  }

  @Test("Letzte Minute: noch 1 Min.")
  func lastMinute() {
    #expect(LessonMoment.make(for: lesson, now: t(9, 19))?.remainingMinutes == 1)
  }

  @Test("Das Ende gehört nicht mehr zur Stunde")
  func endIsNotRunning() {
    #expect(LessonMoment.make(for: lesson, now: t(9, 20)) == nil)
  }

  @Test("Pause davor: beginnt in 8 Min.")
  func startsInDuringBreak() {
    #expect(LessonMoment.make(for: lesson, now: t(8, 27)) == .startsIn(minutes: 8))
  }

  @Test("Weit vor Beginn: keine Angabe (Fenster 60 Minuten)")
  func farBeforeStartIsNil() {
    #expect(LessonMoment.make(for: lesson, now: t(7, 34)) == nil)
    #expect(LessonMoment.make(for: lesson, now: t(7, 35)) == .startsIn(minutes: 60))
  }

  @Test("Ausgefallene Stunde hat keinen Jetzt-Moment")
  func cancelledLessonIsNil() {
    let cancelled = CoreFixtures.lesson(
      "8b", "Englisch", period: 2, from: (8, 35), to: (9, 20), cancelled: true)
    #expect(LessonMoment.make(for: cancelled, now: t(8, 50)) == nil)
  }

  @Test("Stunde ohne Uhrzeit hat keinen Jetzt-Moment")
  func lessonWithoutTimeIsNil() {
    let untimed = Lesson(
      key: lesson.key, period: 2, time: nil, isSubstituteLesson: false, isCancelled: false,
      cancellationOrigin: nil)
    #expect(LessonMoment.make(for: untimed, now: t(8, 50)) == nil)
  }

  // MARK: Welche Stunde des Tages den Moment trägt

  private let first = CoreFixtures.lesson("8b", "Englisch", period: 1, from: (7, 45), to: (8, 30))
  private let third = CoreFixtures.lesson("7a", "Mathe", period: 3, from: (9, 40), to: (10, 25))
  private var day: [Lesson] { [first, lesson, third] }

  @Test("Während einer Stunde trägt die laufende den Moment")
  func currentIsRunningLesson() {
    let current = LessonMoment.current(lessons: day, now: t(8, 40))
    #expect(current?.key == lesson.key)
    #expect(current?.moment == .running(remainingMinutes: 40, progress: 5.0 / 45.0))
  }

  @Test("In der Pause trägt nur die nächste Stunde „beginnt in“, nicht die übernächste")
  func currentInBreakIsNextLessonOnly() {
    let current = LessonMoment.current(lessons: day, now: t(9, 30))
    #expect(current == LessonMoment.Current(key: third.key, moment: .startsIn(minutes: 10)))
  }

  @Test("Ausgefallene nächste Stunde wird übersprungen")
  func currentSkipsCancelled() {
    let cancelled = CoreFixtures.lesson(
      "9c", "Deutsch", period: 2, from: (8, 35), to: (9, 20), cancelled: true)
    let current = LessonMoment.current(lessons: [first, cancelled, third], now: t(8, 32))
    #expect(current == nil)
    #expect(LessonMoment.current(lessons: [first, cancelled, third], now: t(9, 0))?.key == third.key)
  }

  @Test("Nach der letzten Stunde: kein Moment")
  func currentAfterLastIsNil() {
    #expect(LessonMoment.current(lessons: day, now: t(11, 0)) == nil)
  }

  @Test("Fortschritt bleibt in 0…1")
  func progressIsClamped() {
    #expect(LessonMoment.progress(of: t(8, 35)...t(9, 20), now: t(7, 0)) == 0)
    #expect(LessonMoment.progress(of: t(8, 35)...t(9, 20), now: t(10, 0)) == 1)
    #expect(LessonMoment.progress(of: t(8, 35)...t(8, 35), now: t(8, 35)) == 1)
  }
}
