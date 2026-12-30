#if os(iOS)
  import ActivityKit
  import Foundation
  import FrontstageCore
  import OSLog

  /// Live-Aktivität der laufenden Erfassung auf dem Sperrbildschirm (iPad, iPhone) und in der Dynamic Island (FR-20.7, UI-19).
  ///
  /// Regeln: nur wenn das System Live-Aktivitäten erlaubt und der Schalter dieses Geräts an ist
  /// (`workTime.liveActivityEnabled`, Vorgabe an). Laufende Erfassung ohne passende Aktivität → neue anfordern;
  /// Aktivität einer anderen Erfassung → beenden; keine laufende Erfassung → alle beenden, sofort. Hat die Lehrkraft
  /// die Aktivität einer Erfassung weggewischt, kommt sie für diese Erfassung nicht wieder
  /// (`workTime.liveActivityDismissedEntryID`, UI-19). Eine Pause behält die Aktivität und zeigt sie als pausiert; als
  /// Kennung gilt deshalb die des ersten Teils (`stableID`, FR-20.13).
  ///
  /// Swift-Hinweis: `Activity.request` geht nur im Vordergrund oder während ein `LiveActivityIntent` läuft (Start
  /// per Widget, Siri). Kommt eine laufende Erfassung im Hintergrund vom anderen Gerät, scheitert die Anforderung;
  /// das wird nur protokolliert, und beim nächsten Aktivwerden der App gleicht `WorkTimeSurfaces` erneut ab.
  @MainActor final class WorkTimeLiveActivityController: LiveActivityPresenting {
    /// Kennung der Erfassung, deren Live-Aktivität die Lehrkraft weggewischt hat (nur dieses Gerät).
    static let dismissedEntryIDKey = "workTime.liveActivityDismissedEntryID"

    private let defaults: UserDefaults
    /// Aktivitäten, die die App selbst beendet hat; deren Zustand `.dismissed` stammt nicht von der Lehrkraft.
    private var endedByApp: Set<String> = []

    private static let logger = Logger(
      subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "WorkTime")

    init(defaults: UserDefaults = .standard) {
      self.defaults = defaults
    }

    func sync(running: WorkTimeSnapshot.Running?) async {
      let enabled = defaults.object(forKey: WorkTimeDeviceSettings.liveActivityEnabledKey) as? Bool ?? true
      let all = Activity<WorkTimeActivityAttributes>.activities
      let activities = all.filter { $0.activityState != .ended && $0.activityState != .dismissed }

      guard let running, enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
        if running == nil { defaults.removeObject(forKey: Self.dismissedEntryIDKey) }
        for activity in activities { await end(activity) }
        return
      }

      let runningID = running.stableID.uuidString
      if dismissedEntryID != nil, dismissedEntryID != runningID {
        // Eine andere Erfassung läuft: die weggewischte gilt nicht mehr.
        defaults.removeObject(forKey: Self.dismissedEntryIDKey)
      }
      let userDismissed = all.contains {
        $0.attributes.entryID == running.stableID && $0.activityState == .dismissed && !endedByApp.contains($0.id)
      }
      if userDismissed, !activities.contains(where: { $0.attributes.entryID == running.stableID }) {
        defaults.set(runningID, forKey: Self.dismissedEntryIDKey)
      }

      let state = WorkTimeActivityAttributes.ContentState(
        activityRaw: running.activityRaw, start: running.start, schoolClassText: running.schoolClassText,
        stackDone: running.stackDone, stackTotal: running.stackTotal,
        sessionStart: running.sessionStart, earlierSeconds: running.earlierSeconds, pausedAt: running.pausedAt)
      let matching = activities.first { $0.attributes.entryID == running.stableID }
      // Erst anfordern, dann warten: Die Anforderung geschieht ohne Unterbrechung auf dem Haupt-Actor, so fordert
      // ein zweiter, gleichzeitiger Abgleich keine zweite Aktivität an.
      if matching == nil, dismissedEntryID != runningID {
        do {
          _ = try Activity.request(
            attributes: WorkTimeActivityAttributes(entryID: running.stableID),
            content: ActivityContent(state: state, staleDate: nil), pushType: nil)
        } catch {
          Self.logger.notice(
            "Live-Aktivität nicht gestartet: \(LogSafeError.describe(error), privacy: .public)")
        }
      }
      for activity in activities where activity.id != matching?.id {
        await end(activity)
      }
      if let matching, matching.content.state != state {
        await Self.update(id: matching.id, to: state)
      }
    }

    func covers(_ running: WorkTimeSnapshot.Running) -> Bool {
      dismissedEntryID == running.stableID.uuidString
        || Activity<WorkTimeActivityAttributes>.activities.contains {
          $0.attributes.entryID == running.stableID && $0.activityState != .ended && $0.activityState != .dismissed
        }
    }

    private var dismissedEntryID: String? {
      defaults.string(forKey: Self.dismissedEntryIDKey)
    }

    private func end(_ activity: Activity<WorkTimeActivityAttributes>) async {
      let id = activity.id
      endedByApp.insert(id)
      await Self.end(id: id)
    }

    // Swift-Hinweis: Die Hilfen bekommen nur die Kennung (`String`) und den eigenen `Sendable`-Zustand mit und
    // suchen die Aktivität selbst – so wandert kein `Activity`-Objekt vom Haupt-Actor in eine nicht isolierte
    // Funktion, was unter Swift 6 nur ginge, wenn das SDK `Activity` als `Sendable` erklärt.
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
