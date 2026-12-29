import Foundation
import FrontstageCore
import OSLog
import Observation

/// Angeheftetes und zuletzt geöffnetes Material auf diesem Gerät (FR-23.2). In `UserDefaults` stehen nur Kennungen von
/// Zuordnungen, keine Namen; verworfen: im Datenort, das bräuchte für eine Bequemlichkeit eine neue Schema-Version.
///
/// Swift-Hinweis: `@Observable` meldet Ansichten jede Änderung von `history`. `static let shared` teilen sich die
/// Tagesansicht (vermerkt Geöffnetes) und der Schnellzugriff (zeigt es); Tests legen eigene Instanzen mit einer eigenen
/// `UserDefaults`-Domäne an.
@MainActor @Observable final class QuickAccessHistoryStore {
  static let shared = QuickAccessHistoryStore(defaults: .standard)

  private static let storageKey = "quickAccess.history"
  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "QuickAccess")

  private(set) var history: QuickAccessHistory
  @ObservationIgnored private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
    var stored = QuickAccessHistory()
    if let data = defaults.data(forKey: Self.storageKey),
      let decoded = try? JSONDecoder().decode(QuickAccessHistory.self, from: data)
    {
      stored = decoded
    }
    self.history = stored
  }

  func noteOpened(_ linkID: UUID) {
    var changed = history
    changed.noteOpened(linkID)
    save(changed)
  }

  /// `false`, wenn alle Plätze belegt sind (`QuickAccessHistory.pin`).
  @discardableResult func pin(_ linkID: UUID, known: Set<UUID>) -> Bool {
    var changed = history
    let done = changed.pin(linkID, known: known)
    save(changed)
    return done
  }

  func unpin(_ linkID: UUID) {
    var changed = history
    changed.unpin(linkID)
    save(changed)
  }

  private func save(_ changed: QuickAccessHistory) {
    guard changed != history else { return }
    history = changed
    do {
      defaults.set(try JSONEncoder().encode(changed), forKey: Self.storageKey)
    } catch {
      Self.logger.error("Verlauf sichern gescheitert: \(LogSafeError.describe(error), privacy: .public)")
    }
  }
}
