#if os(iOS)
  import ActivityKit
  import Foundation
  import FrontstageCore
  import OSLog

  /// Live-Aktivität der laufenden Erfassung auf dem iPad-Sperrbildschirm (FR-20.7, UI-19).
  ///
  /// Regeln: nur wenn das System Live-Aktivitäten erlaubt und der Schalter dieses Geräts an ist
  /// (`workTime.liveActivityEnabled`, Vorgabe an). Laufende Erfassung ohne passende Aktivität → neue anfordern;
  /// Aktivität einer anderen Erfassung → beenden; keine laufende Erfassung → alle beenden, sofort.
  ///
  /// Swift-Hinweis: `Activity.request` geht nur im Vordergrund oder während ein `LiveActivityIntent` läuft (Start
  /// per Widget, Siri). Kommt eine laufende Erfassung im Hintergrund vom anderen Gerät, scheitert die Anforderung;
  /// das wird nur protokolliert, und beim nächsten Aktivwerden der App gleicht `WorkTimeSurfaces` erneut ab.
  @MainActor final class WorkTimeLiveActivityController: LiveActivityPresenting {
    private let defaults: UserDefaults

    private static let logger = Logger(
      subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "WorkTime")

    init(defaults: UserDefaults = .standard) {
      self.defaults = defaults
    }

    func sync(running: WorkTimeSnapshot.Running?) {
      let enabled = defaults.object(forKey: WorkTimeDeviceSettings.liveActivityEnabledKey) as? Bool ?? true
      let activities = Activity<WorkTimeActivityAttributes>.activities.filter {
        $0.activityState != .ended && $0.activityState != .dismissed
      }

      guard let running, enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
        for activity in activities { end(activity) }
        return
      }

      let state = WorkTimeActivityAttributes.ContentState(
        activityRaw: running.activityRaw, start: running.start, schoolClassText: running.schoolClassText)
      var matched = false
      for activity in activities {
        if !matched, activity.attributes.entryID == running.id {
          matched = true
          if activity.content.state != state {
            let id = activity.id
            Task { await Self.update(id: id, to: state) }
          }
        } else {
          end(activity)
        }
      }
      guard !matched else { return }
      do {
        _ = try Activity.request(
          attributes: WorkTimeActivityAttributes(entryID: running.id),
          content: ActivityContent(state: state, staleDate: nil), pushType: nil)
      } catch {
        Self.logger.notice(
          "Live-Aktivität nicht gestartet: \(String(describing: error), privacy: .public)")
      }
    }

    private func end(_ activity: Activity<WorkTimeActivityAttributes>) {
      let id = activity.id
      Task { await Self.end(id: id) }
    }

    // Swift-Hinweis: Die Aufgaben bekommen nur die Kennung (`String`) und den eigenen `Sendable`-Zustand mit und
    // suchen die Aktivität darin selbst – so wandert kein `Activity`-Objekt über eine Aufgabengrenze, was unter
    // Swift 6 nur ginge, wenn das SDK `Activity` als `Sendable` erklärt.
    private nonisolated static func update(id: String, to state: WorkTimeActivityAttributes.ContentState) async {
      guard let activity = Activity<WorkTimeActivityAttributes>.activities.first(where: { $0.id == id }) else {
        return
      }
      await activity.update(ActivityContent(state: state, staleDate: nil))
    }

    /// Ohne letzten Inhalt: die Aktivität verschwindet sofort, es bleibt nichts Veraltetes stehen.
    private nonisolated static func end(id: String) async {
      guard let activity = Activity<WorkTimeActivityAttributes>.activities.first(where: { $0.id == id }) else {
        return
      }
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }
#endif
