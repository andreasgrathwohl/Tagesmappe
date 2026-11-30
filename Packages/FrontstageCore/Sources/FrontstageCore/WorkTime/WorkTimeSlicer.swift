import Foundation

/// Teil eines Eintrags, der auf einen Kalendertag fällt.
public struct WorkTimeSlice: Hashable, Sendable {
  public let day: CalendarDay
  public let start: Date
  public let end: Date

  public init(day: CalendarDay, start: Date, end: Date) {
    self.day = day
    self.start = start
    self.end = end
  }

  /// Echte Dauer in Minuten (auch an Tagen mit Sommerzeitwechsel).
  public var minutes: Double { end.timeIntervalSince(start) / 60 }
}

/// Teilt einen Zeitraum an Mitternacht der Kalender-Zeitzone in Tagesscheiben.
public enum WorkTimeSlicer {
  /// `end <= start` ergibt keine Scheiben. Die Summe der Scheiben ist die echte Dauer.
  public static func slices(start: Date, end: Date, calendar: Calendar) -> [WorkTimeSlice] {
    guard end > start else { return [] }
    // Swift-Hinweis: Nur die Zeitzone des übergebenen Kalenders zählt (wie bei CalendarDay).
    let gregorian = CalendarDay.gregorian(in: calendar.timeZone)
    var result: [WorkTimeSlice] = []
    var cursor = start
    while cursor < end {
      let day = CalendarDay(cursor, calendar: calendar)
      let startOfDay = gregorian.startOfDay(for: cursor)
      guard let nextMidnight = gregorian.date(byAdding: .day, value: 1, to: startOfDay),
        nextMidnight > cursor
      else { break }
      let sliceEnd = min(end, nextMidnight)
      result.append(WorkTimeSlice(day: day, start: cursor, end: sliceEnd))
      cursor = sliceEnd
    }
    return result
  }
}
