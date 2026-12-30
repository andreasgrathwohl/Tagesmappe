#if os(iOS)
  import ActivityKit
  import Foundation

  /// Live-Aktivität der laufenden Erfassung (FR-20.7, iPad und iPhone): fest ist die Kennung der Erfassung, veränderlich
  /// Tätigkeit, Beginn und Klasse (Wechsel aktualisiert dieselbe Aktivität nicht – eine andere Kennung beendet die
  /// alte und startet eine neue, siehe `WorkTimeLiveActivityController`).
  ///
  /// Swift-Hinweis: ActivityKit gibt es am Mac erst ab macOS 27.3; deshalb nur unter iOS übersetzt.
  struct WorkTimeActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
      var activityRaw: String
      var start: Date
      var schoolClassText: String?
      /// Fertige und alle Hefte eines Korrekturstapels (FR-20.11); optional, damit eine laufende Live-Aktivität der
      /// Vorversion lesbar bleibt.
      var stackDone: Int?
      var stackTotal: Int?
      /// Nach oder in einer Pause (FR-20.13); Bedeutung wie in `WorkTimeSnapshot.Running`.
      var sessionStart: Date?
      var earlierSeconds: Double?
      var pausedAt: Date?
    }

    var entryID: UUID
  }
#endif
