import Foundation

#if os(iOS)
  import UIKit
#endif

/// Arbeit, die auch zu Ende laufen soll, wenn die App in den Hintergrund geht.
///
/// Swift-Hinweis: iOS hält eine App kurz nach dem Verlassen an. `beginBackgroundTask` erbittet noch etwa 30 Sekunden;
/// danach ruft das System die Ablauf-Closure auf, und die Aufgabe muss beendet sein. Am Mac läuft die App weiter.
@MainActor enum BackgroundWork {
  @discardableResult
  static func run(_ name: String, _ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
    #if os(iOS)
      let token = Token()
      token.id = UIApplication.shared.beginBackgroundTask(withName: name) {
        MainActor.assumeIsolated { token.end() }
      }
      return Task {
        await work()
        token.end()
      }
    #else
      return Task { await work() }
    #endif
  }

  #if os(iOS)
    /// Hält die Kennung, damit Ablauf-Closure und Task dieselbe sehen und sie nur einmal beenden.
    @MainActor private final class Token {
      var id: UIBackgroundTaskIdentifier = .invalid

      func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
      }
    }
  #endif
}
