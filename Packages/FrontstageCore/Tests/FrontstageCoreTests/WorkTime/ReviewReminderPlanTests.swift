import Foundation
import Testing
@testable import FrontstageCore

@Suite("ReviewReminderPlan")
struct ReviewReminderPlanTests {
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
  }()
  private let monday = CalendarDay(year: 2026, month: 11, day: 30)

  private func days(hour: Int, needsReview: Bool) -> [CalendarDay] {
    let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: hour))!
    // Unterricht am Montag, Mittwoch und am Montag darauf (außerhalb von sieben Tagen).
    return ReviewReminderPlan.days(
      now: now, time: TimeOfDay(hour: 18, minute: 0),
      teachingDays: [monday, monday.adding(days: 2), monday.adding(days: 7)], todayNeedsReview: needsReview,
      horizon: 7, calendar: calendar)
  }

  @Test func plansOnlyTeachingDaysWithinHorizon() {
    #expect(days(hour: 12, needsReview: true) == [monday, monday.adding(days: 2)])
  }

  @Test func todayDropsOutWithoutGapsOrAfterTheTime() {
    #expect(days(hour: 12, needsReview: false) == [monday.adding(days: 2)])
    #expect(days(hour: 18, needsReview: true) == [monday.adding(days: 2)])
  }
}
