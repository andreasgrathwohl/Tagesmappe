import Foundation

extension TimetableCalculator {
  /// Erste stattfindende Unterrichtsstunde nach `day` (der Tag selbst zählt nicht), höchstens `maxDays` Tage
  /// später; die früheste des gefundenen Tages. Für leere Zustände der Tagesansicht (UI-28.10): „Unterricht
  /// wieder ab …“ an Ferientagen, „Nächste Stunde: …“ an Tagen ohne Unterricht.
  ///
  /// Ausfälle zählen nicht, Vertretungen schon; unterrichtsfreie Tage haben keine Stunden (`lessons(on:)`).
  /// Die Vorgabe von 370 Tagen reicht über die Sommerferien. `nextLesson` hat dagegen nur 28 Tage Vorgabe;
  /// wer dort über die Ferien suchen will, übergibt `maxDays` selbst.
  public static func firstLesson(
    after day: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod],
    changes: [ScheduleChange], maxDays: Int = 370
  ) -> Lesson? {
    guard maxDays >= 1 else { return nil }
    for offset in 1...maxDays {
      let candidate = day.adding(days: offset)
      let found = lessons(
        on: candidate, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes)
      // `lessons(on:)` ist nach Stunde sortiert, reguläre Stunden vor Vertretungen derselben Stunde.
      if let first = found.first(where: { !$0.isCancelled }) { return first }
    }
    return nil
  }
}
