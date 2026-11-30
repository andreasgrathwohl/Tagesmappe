/// Eine gehaltene Unterrichtsstunde für die Arbeitszeit.
public struct TeachingSession: Hashable, Sendable {
  public let day: CalendarDay
  /// `nil`, wenn das Zeitraster für die Stunde keine Zeit hat.
  public let time: ClosedRange<TimeOfDay>?
  public let minutes: Int
  public let schoolClass: SchoolClass
  public let subject: Subject

  public init(
    day: CalendarDay, time: ClosedRange<TimeOfDay>?, minutes: Int, schoolClass: SchoolClass,
    subject: Subject
  ) {
    self.day = day
    self.time = time
    self.minutes = minutes
    self.schoolClass = schoolClass
    self.subject = subject
  }
}

/// Unterrichtszeit wird berechnet, nicht erfasst: der Stundenplan kennt sie (FR-20.3).
public enum TeachingTimeCalculator {
  /// Ersatzdauer einer Stunde ohne Zeit im Zeitraster.
  public static let fallbackMinutes = 45

  /// Stunden der Tage `from`…`through`. Ausfälle zählen nie. Am Tag `now.day` zählen nur Stunden,
  /// deren Ende ≤ `now.time` ist (Stunden ohne Zeit zählen); Tage nach `now.day` zählen nicht.
  public static func sessions(
    from: CalendarDay, through: CalendarDay, now: (day: CalendarDay, time: TimeOfDay),
    timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod], changes: [ScheduleChange]
  ) -> [TeachingSession] {
    var result: [TeachingSession] = []
    var day = from
    while day <= through && day <= now.day {
      let lessons = TimetableCalculator.lessons(
        on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes)
      for lesson in lessons where !lesson.isCancelled {
        if day == now.day, let time = lesson.time, time.upperBound > now.time { continue }
        var minutes = fallbackMinutes
        if let time = lesson.time {
          let length = time.upperBound.minutesSinceMidnight - time.lowerBound.minutesSinceMidnight
          if length > 0 { minutes = length }
        }
        result.append(
          TeachingSession(
            day: day, time: lesson.time, minutes: minutes, schoolClass: lesson.key.schoolClass,
            subject: lesson.key.subject))
      }
      day = day.adding(days: 1)
    }
    return result
  }
}
