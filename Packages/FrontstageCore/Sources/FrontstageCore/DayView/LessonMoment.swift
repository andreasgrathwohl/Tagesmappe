import Foundation

/// Wo die Uhr in einer Unterrichtsstunde steht (UI-28.1): „Jetzt · noch 23 Min.“ mit Fortschritt oder in der
/// Pause „beginnt in 8 Min.“. Liest nie die Uhr; gerechnet wird auf die Minute wie bei `TimeOfDay`.
public enum LessonMoment: Hashable, Sendable {
  /// Die Stunde läuft; `remainingMinutes` ≥ 1, `progress` in 0…1.
  case running(remainingMinutes: Int, progress: Double)
  /// Die Stunde beginnt in `minutes` Minuten (1…Fenster).
  case startsIn(minutes: Int)

  /// Wie weit vor Beginn „beginnt in“ erscheint. Eine Stunde: deckt jede Pause und den Morgen kurz vor der
  /// ersten Stunde; früher steht nur die Uhrzeit da.
  public static let upcomingWindow = 60

  /// Restminuten der laufenden Stunde, sonst `nil`.
  public var remainingMinutes: Int? {
    if case .running(let minutes, _) = self { return minutes }
    return nil
  }

  /// Wie `ClassScreenCalculator`: Der Beginn gehört zur Stunde, das Ende nicht mehr (9:20 ist nicht mehr in
  /// 8:35 bis 9:20). Ausgefallene Stunden und Stunden ohne Uhrzeit haben keinen Moment.
  public static func make(for lesson: Lesson, now: TimeOfDay, upcomingWindow: Int = upcomingWindow)
    -> LessonMoment?
  {
    guard !lesson.isCancelled, let time = lesson.time else { return nil }
    let start = time.lowerBound.minutesSinceMidnight
    let end = time.upperBound.minutesSinceMidnight
    let minute = now.minutesSinceMidnight
    if start <= minute && minute < end {
      return .running(remainingMinutes: end - minute, progress: progress(of: time, now: now))
    }
    let until = start - minute
    if until > 0 && until <= upcomingWindow { return .startsIn(minutes: until) }
    return nil
  }

  /// Die Stunde des Tages, die den Moment trägt, mit ihrem Moment.
  public struct Current: Hashable, Sendable {
    public let key: LessonKey
    public let moment: LessonMoment

    public init(key: LessonKey, moment: LessonMoment) {
      self.key = key
      self.moment = moment
    }
  }

  /// Während einer Stunde die laufende; davor und in Pausen nur die nächste (nicht die übernächste), sofern sie im
  /// Fenster beginnt; nach der letzten keine. Folgt `ClassScreenCalculator` (Ausfälle zählen nicht).
  public static func current(lessons: [Lesson], now: TimeOfDay) -> Current? {
    switch ClassScreenCalculator.phase(now: now, lessons: lessons) {
    case .inLesson(let lesson), .finalMinutes(let lesson), .upcoming(let lesson):
      return make(for: lesson, now: now).map { Current(key: lesson.key, moment: $0) }
    case .noMoreLessons:
      return nil
    }
  }

  /// Verstrichener Anteil der Stunde, begrenzt auf 0…1; eine Stunde ohne Dauer gilt als vorbei.
  public static func progress(of time: ClosedRange<TimeOfDay>, now: TimeOfDay) -> Double {
    let start = time.lowerBound.minutesSinceMidnight
    let duration = time.upperBound.minutesSinceMidnight - start
    guard duration > 0 else { return 1 }
    let elapsed = Double(now.minutesSinceMidnight - start) / Double(duration)
    return min(1, max(0, elapsed))
  }
}
