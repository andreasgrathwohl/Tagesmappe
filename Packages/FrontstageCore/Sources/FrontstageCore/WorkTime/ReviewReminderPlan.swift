import Foundation

/// An welchen Tagen die Erinnerung an den Tagesrückblick kommt (FR-20.12).
public enum ReviewReminderPlan {
  /// Tage mit Unterricht in den nächsten `horizon` Tagen (heute mitgezählt), an denen `time` noch kommt. Heute nur bei
  /// offener Lücke; für spätere Tage steht das noch nicht fest.
  public static func days(
    now: Date, time: TimeOfDay, teachingDays: Set<CalendarDay>, todayNeedsReview: Bool, horizon: Int,
    calendar: Calendar
  ) -> [CalendarDay] {
    let today = CalendarDay(now, calendar: calendar)
    return (0..<max(0, horizon)).map { today.adding(days: $0) }.filter { day in
      guard teachingDays.contains(day) else { return false }
      guard day == today else { return true }
      return todayNeedsReview && TimeOfDay(now, calendar: calendar) < time
    }
  }
}
