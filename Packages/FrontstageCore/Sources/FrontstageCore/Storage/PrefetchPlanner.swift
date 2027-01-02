import Foundation

/// Bestimmt, welche Stunden und Dateien für den Offline-Betrieb bereitgehalten werden (NFR-1).
public enum PrefetchPlanner {
  /// Unterrichtsstunden von heute (alle, auch vergangene) und vom nächsten Tag mit mindestens einer
  /// nicht ausgefallenen Unterrichtsstunde, höchstens `lookaheadDays` Tage voraus. Ausfälle zählen nicht.
  public static func lessonKeys(
    today: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod],
    changes: [ScheduleChange], lookaheadDays: Int = 14
  ) -> [LessonKey] {
    func activeKeys(on day: CalendarDay) -> [LessonKey] {
      TimetableCalculator.lessons(
        on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes
      )
      .filter { !$0.isCancelled }
      .map(\.key)
    }

    var result = activeKeys(on: today)
    // `1...n` ist bei n < 1 ungültig; deshalb über `stride` laufen.
    for offset in stride(from: 1, through: lookaheadDays, by: 1) {
      let next = activeKeys(on: today.adding(days: offset))
      if !next.isEmpty {
        result += next
        break
      }
    }
    return result
  }

  /// Unterrichtsstunden des eingestellten Zeitraums (FR-3.8): heute und die folgenden `horizon.days` Tage. Der nächste
  /// Unterrichtstag ist immer dabei, auch wenn er hinter dem Zeitraum liegt (Ferien).
  public static func lessonKeys(
    today: CalendarDay, timetable: Timetable, nonTeachingPeriods: [NonTeachingPeriod],
    changes: [ScheduleChange], horizon: PreloadHorizon
  ) -> [LessonKey] {
    let nearest = lessonKeys(
      today: today, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes)
    var result = nearest
    var covered = Set(nearest.map(\.date))
    covered.insert(today)
    for offset in stride(from: 1, through: horizon.days, by: 1) {
      let day = today.adding(days: offset)
      guard covered.insert(day).inserted else { continue }
      result += TimetableCalculator.lessons(
        on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes
      )
      .filter { !$0.isCancelled }
      .map(\.key)
    }
    return result
  }

  /// Verweise dieser Stunden, ohne Doppelte (gleicher locationKey), in der Reihenfolge der Stunden: Was zuerst
  /// gebraucht wird, lädt zuerst.
  public static func references(
    for keys: [LessonKey], links: [(key: LessonKey, reference: MaterialReference)]
  ) -> [MaterialReference] {
    let byKey = Dictionary(grouping: links, by: \.key)
    var seen = Set<String>()
    var result: [MaterialReference] = []
    for key in keys {
      for link in byKey[key] ?? [] where seen.insert(link.reference.locationKey).inserted {
        result.append(link.reference)
      }
    }
    return result
  }
}
