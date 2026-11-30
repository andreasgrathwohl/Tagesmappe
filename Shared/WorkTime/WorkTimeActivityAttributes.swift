#if os(iOS)
  import ActivityKit
  import Foundation

  /// Live-Aktivität der laufenden Erfassung (FR-20.7, nur iPad): fest ist die Kennung der Erfassung, veränderlich
  /// Tätigkeit, Beginn und Klasse (Wechsel aktualisiert dieselbe Aktivität nicht – eine andere Kennung beendet die
  /// alte und startet eine neue, siehe `WorkTimeLiveActivityController`).
  ///
  /// Swift-Hinweis: ActivityKit gibt es am Mac erst ab macOS 27.3; deshalb nur unter iOS übersetzt.
  struct WorkTimeActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
      var activityRaw: String
      var start: Date
      var schoolClassText: String?
    }

    var entryID: UUID
  }
#endif
