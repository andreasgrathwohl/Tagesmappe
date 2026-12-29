import Foundation
import FrontstageCore
import UserNotifications

/// Mitteilungen des Systems, hinter einem Protokoll, damit Tests ohne Berechtigungsdialog auskommen.
protocol ReviewNotificationCenter: Sendable {
  func requestPermission() async -> Bool
  /// Mitteilungen der App sind in den Einstellungen des Systems aus.
  func isDenied() async -> Bool
  /// Ersetzt alle geplanten Erinnerungen an den Rückblick. Am Hauptakteur, damit sich zwei schnelle Planungen nicht
  /// verschränken und eine überholte Erinnerung stehen bleibt.
  @MainActor func replaceAll(with dates: [DateComponents]) async
}

/// Abendliche Erinnerung an den Tagesrückblick (FR-20.12): von Hand einzuschalten, nur auf diesem Gerät, nur an Tagen
/// mit Unterricht. Der Text nennt weder Klasse noch Tätigkeit, weil er auf dem Sperrbildschirm steht.
@MainActor final class ReviewReminder {
  static let shared = ReviewReminder(
    center: SystemReviewNotifications(), defaults: .standard, now: { Date() }, calendar: .current)

  static let enabledKey = "review.reminderEnabled"
  /// Minuten seit Mitternacht.
  static let minutesKey = "review.reminderMinutes"
  static let defaultMinutes = 18 * 60
  /// So viele Tage im Voraus wird geplant; jedes Öffnen der App plant neu.
  static let horizon = 7

  private let center: any ReviewNotificationCenter
  private let defaults: UserDefaults
  private let now: () -> Date
  private let calendar: Calendar

  init(
    center: any ReviewNotificationCenter, defaults: UserDefaults, now: @escaping () -> Date, calendar: Calendar
  ) {
    self.center = center
    self.defaults = defaults
    self.now = now
    self.calendar = calendar
  }

  /// Fragt das System um Erlaubnis; `false`, wenn Mitteilungen für die App aus sind.
  func requestPermission() async -> Bool { await center.requestPermission() }

  /// Auch später noch: Die Erlaubnis lässt sich in den Einstellungen des Systems jederzeit entziehen.
  func isDenied() async -> Bool { await center.isDenied() }

  /// Plant neu; ausgeschaltet oder ohne Stundenplan werden alle geplanten Erinnerungen entfernt.
  func refresh(store: any WorkTimeStore) async {
    guard defaults.bool(forKey: Self.enabledKey) else {
      await center.replaceAll(with: [])
      return
    }
    let facts = DayReviewFacts(store: store)
    let current = now()
    let today = CalendarDay(current, calendar: calendar)
    let days = (0..<Self.horizon).map { today.adding(days: $0) }
    let time = reminderTime
    // Heute zählt der Stand zur Erinnerungszeit, nicht der von jetzt: Am Mittag ist die Lücke am Nachmittag noch offen.
    // Gregorianisch wie `CalendarDay`, auch wenn das Gerät einen anderen Kalender nutzt.
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = calendar.timeZone
    let evening =
      gregorian.date(
        from: DateComponents(
          year: today.year, month: today.month, day: today.day, hour: time.hour, minute: time.minute)) ?? current
    let openToday = facts.gaps(
      on: today, dismissed: .load(from: defaults), now: max(current, evening), calendar: calendar)
    let planned = ReviewReminderPlan.days(
      now: current, time: time, teachingDays: Set(days.filter { !facts.blocks(on: $0).isEmpty && !facts.missesTimes(on: $0) }),
      todayNeedsReview: !openToday.isEmpty, horizon: Self.horizon, calendar: calendar)
    await center.replaceAll(
      with: planned.map {
        DateComponents(year: $0.year, month: $0.month, day: $0.day, hour: time.hour, minute: time.minute)
      })
  }

  private var reminderTime: TimeOfDay {
    let stored = defaults.object(forKey: Self.minutesKey) as? Int ?? Self.defaultMinutes
    let minutes = min(max(stored, 0), 24 * 60 - 1)
    return TimeOfDay(hour: minutes / 60, minute: minutes % 60)
  }
}

/// `UNUserNotificationCenter` des Systems.
struct SystemReviewNotifications: ReviewNotificationCenter {
  private static let identifiers = (0..<ReviewReminder.horizonLimit).map { "review.reminder.\($0)" }

  func requestPermission() async -> Bool {
    let options: UNAuthorizationOptions = [.alert, .sound]
    return (try? await UNUserNotificationCenter.current().requestAuthorization(options: options)) ?? false
  }

  func isDenied() async -> Bool {
    // Swift-Hinweis: `withCheckedContinuation` macht aus dem Rückruf ein `await`; so verlässt nur ein `Bool` den
    // Rückruf und nicht das Einstellungs-Objekt.
    await withCheckedContinuation { continuation in
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        continuation.resume(returning: settings.authorizationStatus == .denied)
      }
    }
  }

  @MainActor func replaceAll(with dates: [DateComponents]) async {
    schedule(dates)
  }

  // Swift-Hinweis: Eine gewöhnliche (nicht `async`) Funktion, damit `add` in der Fassung mit Rückruf gewählt wird. Die
  // `async`-Fassung reichte das nicht als `Sendable` erklärte Anfrage-Objekt über eine Isolationsgrenze.
  @MainActor private func schedule(_ dates: [DateComponents]) {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: Self.identifiers)
    for (identifier, date) in zip(Self.identifiers, dates) {
      let content = UNMutableNotificationContent()
      content.title = String(localized: "review.reminder.title")
      content.body = String(localized: "review.reminder.body")
      content.sound = .default
      var date = date
      date.calendar = Calendar(identifier: .gregorian)
      let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
      center.add(
        UNNotificationRequest(identifier: identifier, content: content, trigger: trigger),
        withCompletionHandler: nil)
    }
  }
}

extension ReviewReminder {
  /// Kennungen für mehr Tage als `horizon`, damit eine frühere, längere Planung sicher entfernt wird.
  ///
  /// Swift-Hinweis: `nonisolated`, weil `SystemReviewNotifications` nicht an den Hauptakteur gebunden ist.
  nonisolated static let horizonLimit = 14
}
