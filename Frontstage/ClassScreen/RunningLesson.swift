import FrontstageCore
import Foundation

/// Die gerade laufende Unterrichtsstunde, unabhängig davon, was der Zweitbildschirm zeigt.
///
/// Die Arbeitsform hängt an der laufenden Stunde (FR-11.3). Würde nur der Klassenbildschirm sie melden, ginge
/// eine Wahl verloren, die getroffen wird, während Material oder die Tafel am Zweitbildschirm steht.
@MainActor enum RunningLesson {
  /// Schlüssel der Stunde, die zum Zeitpunkt `screenDate` läuft; `nil` in Pausen, vor der ersten und nach der letzten.
  static func key(in store: DataStore, at screenDate: Date, calendar: Calendar = .current) -> LessonKey? {
    let (now, lessons) = today(in: store, at: screenDate, calendar: calendar)
    return ClassScreenCalculator.phase(now: now, lessons: lessons).runningLessonKey
  }

  /// Unterrichtszeit samt Vor- und Nachlauf (`ClassScreenPresence.isTeachingTime(now:lessons:)`, FR-11.11).
  static func isTeachingTime(in store: DataStore, at screenDate: Date, calendar: Calendar = .current) -> Bool {
    let (now, lessons) = today(in: store, at: screenDate, calendar: calendar)
    return ClassScreenPresence.isTeachingTime(now: now, lessons: lessons)
  }

  private static func today(
    in store: DataStore, at screenDate: Date, calendar: Calendar
  ) -> (now: TimeOfDay, lessons: [Lesson]) {
    #if DEBUG
      let date = DebugShowcase.clock(screenDate)
    #else
      let date = screenDate
    #endif
    let lessons = (try? store.lessons(on: CalendarDay(date, calendar: calendar))) ?? []
    return (TimeOfDay(date, calendar: calendar), lessons)
  }
}
