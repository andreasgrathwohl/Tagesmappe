import Foundation
import FrontstageCore
import UserNotifications

/// Mitteilung über eine Erfassung auf einem anderen Gerät, hinter einem Protokoll für Tests.
@MainActor protocol RemoteStartNotifying: AnyObject {
  func post()
  func remove()
}

/// „Arbeitszeit läuft“ (FR-20.14): iOS lässt eine App im Hintergrund keine Live-Aktivität beginnen. Startet ein anderes
/// Gerät, sagt es deshalb eine gewöhnliche Mitteilung; ein Tipp öffnet die App, und die Live-Aktivität erscheint.
///
/// Vorgabe aus, nur dieses Gerät. Der Text nennt weder Klasse noch Tätigkeit, weil er auf dem Sperrbildschirm steht.
@MainActor final class RemoteStartNotice {
  /// Woher der neue Stand kommt.
  enum Origin {
    /// Stille Mitteilung aus iCloud: Ein anderes Gerät hat etwas geändert.
    case signal
    /// Knopf in Widget, Siri oder Live-Aktivität auf diesem Gerät.
    case thisDevice
    /// Beobachtung des Speichers oder Wechsel in den Vordergrund; sagt nichts über das Gerät.
    case unknown
  }

  static let enabledKey = "workTime.remoteStartNotice"
  /// Erfassung, die hier schon gemeldet oder gesehen wurde.
  static let knownEntryIDKey = "workTime.remoteStartNoticeEntryID"

  private let center: any RemoteStartNotifying
  private let defaults: UserDefaults

  init(center: any RemoteStartNotifying, defaults: UserDefaults) {
    self.center = center
    self.defaults = defaults
  }

  /// - Parameters:
  ///   - running: laufende oder pausierte Erfassung.
  ///   - isShownHere: Die Live-Aktivität dieser Erfassung steht hier schon oder wurde hier weggewischt.
  func update(running: WorkTimeSnapshot.Running?, isShownHere: Bool, isAppActive: Bool, origin: Origin) {
    let known = defaults.string(forKey: Self.knownEntryIDKey)
    guard defaults.bool(forKey: Self.enabledKey), let running, running.pausedAt == nil else {
      // Gestoppt, pausiert oder ausgeschaltet: „läuft“ stimmt nicht mehr. Nach dem Fortsetzen wird neu gemeldet.
      if known != nil {
        defaults.removeObject(forKey: Self.knownEntryIDKey)
        center.remove()
      }
      return
    }
    let id = running.stableID.uuidString
    if isShownHere || isAppActive || origin == .thisDevice {
      defaults.set(id, forKey: Self.knownEntryIDKey)
      center.remove()
    } else if origin == .signal, known != id {
      defaults.set(id, forKey: Self.knownEntryIDKey)
      center.post()
    }
  }
}

/// `UNUserNotificationCenter` des Systems.
@MainActor final class SystemRemoteStartNotifications: RemoteStartNotifying {
  private static let identifier = "workTime.remoteStart"

  func post() {
    let content = UNMutableNotificationContent()
    content.title = String(localized: "workTime.remoteStart.title")
    content.body = String(localized: "workTime.remoteStart.body")
    // Ohne Ton: Die Lehrkraft hat eben selbst gestartet. Gleiche Kennung: Eine neue Mitteilung ersetzt die alte.
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil),
      withCompletionHandler: nil)
  }

  func remove() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
    center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
  }
}
