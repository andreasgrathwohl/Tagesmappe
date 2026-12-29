import Foundation
import FrontstageCore

/// Alles, was der Tagesrückblick aus dem Speicher braucht, einmal gelesen (FR-20.10). Gemeinsam für die Karte und die
/// Erinnerung, damit beide dieselben Lücken sehen.
struct DayReviewFacts {
  let timetable: Timetable?
  let nonTeachingPeriods: [NonTeachingPeriod]
  let changes: [ScheduleChange]
  let entries: [WorkTimeEntry]
  let settings: WorkTimeSettings

  @MainActor init(store: any WorkTimeStore) {
    // Swift-Hinweis: `try?` auf eine Funktion mit optionalem Ergebnis liefert ein einfaches Optional (Swift 5+).
    timetable = try? store.timetable()
    nonTeachingPeriods = (try? store.nonTeachingPeriods()) ?? []
    changes = (try? store.scheduleChanges()) ?? []
    entries = (try? store.workTimeEntries()) ?? []
    settings = (try? store.workTimeSettings()) ?? .standard
  }

  func blocks(on day: CalendarDay) -> [ClosedRange<TimeOfDay>] {
    guard let timetable else { return [] }
    return DayReview.teachingBlocks(
      on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes)
  }

  /// Nicht ausgefallene Stunden mit Uhrzeit, einzeln für das Tagesband (UI-33).
  func lessons(on day: CalendarDay) -> [(schoolClassText: String, time: ClosedRange<TimeOfDay>)] {
    guard let timetable else { return [] }
    return TimetableCalculator.lessons(
      on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes
    )
    .filter { !$0.isCancelled }
    .compactMap { lesson in lesson.time.map { (schoolClassText: lesson.key.schoolClass.normalized, time: $0) } }
  }

  /// Einer Stunde des Tages fehlt die Uhrzeit; dann gibt es an diesem Tag keine Lücken.
  func missesTimes(on day: CalendarDay) -> Bool {
    guard let timetable else { return false }
    return DayReview.missesTimes(
      on: day, timetable: timetable, nonTeachingPeriods: nonTeachingPeriods, changes: changes)
  }

  func gaps(on day: CalendarDay, dismissed: DismissedGaps, now: Date, calendar: Calendar) -> [DayGap] {
    guard !missesTimes(on: day) else { return [] }
    return DayReview.gaps(
      on: day, blocks: blocks(on: day), entries: entries, dismissed: dismissed, now: now, calendar: calendar)
  }
}

extension DismissedGaps {
  /// Mit „Frei“ beantwortete Lücken dieses Geräts (nicht abgeglichen, ADR-0025).
  static let defaultsKey = "review.dismissedGaps"

  static func load(from defaults: UserDefaults) -> DismissedGaps {
    let data = defaults.data(forKey: defaultsKey)
    return data.flatMap { try? JSONDecoder().decode(DismissedGaps.self, from: $0) } ?? DismissedGaps()
  }

  func save(to defaults: UserDefaults) {
    guard let data = try? JSONEncoder().encode(self) else { return }
    defaults.set(data, forKey: Self.defaultsKey)
  }
}
