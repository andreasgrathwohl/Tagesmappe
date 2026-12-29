import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Merkt sich, was geplant würde, statt Mitteilungen des Systems anzulegen.
@MainActor private final class FakeNotifications: ReviewNotificationCenter {
  private(set) var planned: [DateComponents] = []
  private(set) var replacements = 0

  func requestPermission() async -> Bool { true }

  func isDenied() async -> Bool { false }

  func replaceAll(with dates: [DateComponents]) async {
    planned = dates
    replacements += 1
  }
}

/// Erinnerung an den Tagesrückblick (FR-20.12).
@MainActor @Suite struct ReviewReminderTests {
  private typealias Fixtures = DayReviewFixtures

  private func makeReminder(
    _ center: FakeNotifications, now: Date, enabled: Bool = true, minutes: Int? = nil
  ) -> ReviewReminder {
    let defaults = Fixtures.makeDefaults()
    if enabled { defaults.set(true, forKey: ReviewReminder.enabledKey) }
    if let minutes { defaults.set(minutes, forKey: ReviewReminder.minutesKey) }
    return ReviewReminder(center: center, defaults: defaults, now: { now }, calendar: Fixtures.calendar)
  }

  @Test("Ohne Einschalten wird nichts geplant, Altes aber entfernt")
  func offByDefault() async {
    let center = FakeNotifications()
    await makeReminder(center, now: Fixtures.at(12), enabled: false).refresh(store: Fixtures.makeStore())
    #expect(center.planned.isEmpty)
    #expect(center.replacements == 1)
  }

  @Test("Nur Unterrichtstage der nächsten Woche, um 18 Uhr")
  func plansTeachingDays() async {
    let center = FakeNotifications()
    await makeReminder(center, now: Fixtures.at(12)).refresh(
      store: Fixtures.makeStore(weekdays: [.monday, .thursday]))
    #expect(
      center.planned == [
        DateComponents(year: 2026, month: 11, day: 30, hour: 18, minute: 0),
        DateComponents(year: 2026, month: 12, day: 3, hour: 18, minute: 0),
      ])
  }

  @Test("Sind heute alle Lücken beantwortet, bleibt es heute still")
  func silentWhenTodayIsComplete() async throws {
    let center = FakeNotifications()
    let store = Fixtures.makeStore()
    for (start, end) in [(Fixtures.at(9, 35), Fixtures.at(11, 45)), (Fixtures.at(12, 30), Fixtures.at(13, 30))] {
      try store.saveWorkTimeEntry(
        WorkTimeEntry(start: start, end: end, activity: .preparation, createdAt: start))
    }
    await makeReminder(center, now: Fixtures.at(14)).refresh(store: store)
    #expect(center.planned.isEmpty)
  }

  @Test("Eigene Uhrzeit; ist sie heute vorbei, kommt heute nichts")
  func customTime() async {
    let center = FakeNotifications()
    let store = Fixtures.makeStore()
    await makeReminder(center, now: Fixtures.at(12), minutes: 19 * 60 + 30).refresh(store: store)
    #expect(center.planned == [DateComponents(year: 2026, month: 11, day: 30, hour: 19, minute: 30)])
    await makeReminder(center, now: Fixtures.at(20), minutes: 19 * 60 + 30).refresh(store: store)
    #expect(center.planned.isEmpty)
  }
}
