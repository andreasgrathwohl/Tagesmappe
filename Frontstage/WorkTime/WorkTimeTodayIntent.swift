import AppIntents
import Foundation
import FrontstageCore

/// „Arbeitszeit heute“ (FR-20.7): Siri antwortet mit heute, dieser Woche und ob gerade etwas läuft – ohne die App zu
/// öffnen. Nur im App-Ziel (liest den Store), deshalb nicht in `Shared/`.
struct WorkTimeTodayIntent: AppIntent {
  static let title: LocalizedStringResource = "workTime.intent.today.title"
  static var description: IntentDescription? { IntentDescription("workTime.intent.today.description") }

  init() {}

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let snapshot = try WorkTimeIntentBridge.shared.todaySnapshot()
    let current = Date()
    let minutes = Self.minutesIncludingRunning(snapshot, now: current, calendar: .current)
    let today = WorkTimeFormat.duration(minutes: minutes.today)
    let week = WorkTimeFormat.duration(minutes: minutes.week)
    let target = WorkTimeFormat.duration(minutes: snapshot.weekTargetMinutes)
    if let running = snapshot.running {
      let activity = WorkActivity(raw: running.activityRaw).shortTitleText
      let since = WorkTimeFormat.time(running.start)
      return .result(
        dialog: "workTime.intent.today.running \(today) \(week) \(target) \(activity) \(since)")
    }
    return .result(dialog: "workTime.intent.today.idle \(today) \(week) \(target)")
  }

  /// Heute und diese Woche einschließlich der laufenden Erfassung (der Schnappschuss lässt sie bewusst weg, weil
  /// Widget und Live-Aktivität selbst hochzählen). Gezählt wird nur ab Mitternacht bzw. ab Montag.
  static func minutesIncludingRunning(_ snapshot: WorkTimeSnapshot, now: Date, calendar: Calendar)
    -> (today: Int, week: Int)
  {
    guard let running = snapshot.running, running.start < now else {
      return (snapshot.todayMinutes, snapshot.weekMinutes)
    }
    let startOfToday = calendar.startOfDay(for: now)
    let monday = CalendarDay(now, calendar: calendar).mondayOfWeek
    let startOfWeek =
      calendar.date(from: DateComponents(year: monday.year, month: monday.month, day: monday.day))
      ?? startOfToday
    func minutes(since lower: Date) -> Int {
      Int((now.timeIntervalSince(max(running.start, lower)) / 60).rounded(.down))
    }
    return (snapshot.todayMinutes + minutes(since: startOfToday), snapshot.weekMinutes + minutes(since: startOfWeek))
  }
}
