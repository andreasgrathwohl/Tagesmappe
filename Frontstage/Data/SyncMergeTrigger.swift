import CoreData  // nur für den Namen der Mitteilung .NSPersistentStoreRemoteChange
import Foundation
import OSLog

/// Stößt das Zusammenführen an: beim Start, beim Wechsel in den Vordergrund und nach Fernänderungen (entprellt).
///
/// Swift-Hinweis: Der Beobachter-Block von `NotificationCenter` ist nicht als `@MainActor` markiert,
/// läuft mit `queue: .main` aber auf der Hauptwarteschlange. `MainActor.assumeIsolated` sagt dem
/// Compiler genau das zu (und bricht zur Laufzeit ab, falls es nicht stimmt).
@MainActor final class SyncMergeTrigger {
  private let store: DataStore
  private let debounce: Duration
  private var observer: NSObjectProtocol?
  private var pendingMerge: Task<Void, Never>?

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "sync")

  init(store: DataStore, debounce: Duration = .milliseconds(500)) {
    self.store = store
    self.debounce = debounce
  }

  /// Einmal zusammenführen und den Beobachter für Fernänderungen anmelden (nur einmal).
  func start() {
    merge()
    guard observer == nil else { return }
    observer = NotificationCenter.default.addObserver(
      forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.remoteChangeReceived() }
    }
  }

  /// Beim Wechsel in den Vordergrund sofort zusammenführen und die Oberfläche neu lesen lassen: Was iCloud im
  /// Hintergrund importiert hat, erhöht `revision` sonst nicht (`mergeDuplicates()` speichert nur mit Plan).
  func sceneDidBecomeActive() {
    merge()
    store.noteRemoteChange()
  }

  /// Eine laufende Wartezeit wird abgebrochen; nach `debounce` wird zusammengeführt.
  ///
  /// Die Wartezeit hält den Auslöser nur schwach (`[weak self]`): Der Auslöser besitzt den Container seines
  /// `DataStore` nicht. Hielte die Aufgabe ihn fest, überlebte er seinen Besitzer (`DataLocationController`)
  /// samt Container und führte danach auf einem Kontext ohne Speicher zusammen – SwiftData bricht dann ab.
  /// Da der Beobachter jede Fernänderung im Prozess meldet (`object: nil`), konnte so eine Kette von
  /// Wartezeiten einen längst verworfenen Auslöser am Leben halten.
  func remoteChangeReceived() { schedule(rekeying: false) }

  private func schedule(rekeying: Bool) {
    pendingMerge?.cancel()
    pendingMerge = Task { [weak self, debounce] in
      do {
        try await Task.sleep(for: debounce)
      } catch {
        return  // abgebrochen: eine neuere Fernänderung hat die Wartezeit neu gestartet
      }
      guard let self else { return }  // Auslöser verworfen: sein Speicher ist womöglich schon geschlossen
      Self.logger.info("Zusammenführen nach Fernänderung")
      self.merge(rekeying: rekeying)
      // Auch ohne Doppelte neu lesen lassen: ein Start oder Stopp am anderen Gerät ist keine Dublette.
      self.store.noteRemoteChange()
    }
  }

  /// Meldet den Beobachter ab und bricht eine Wartezeit ab.
  func stop() {
    pendingMerge?.cancel()
    pendingMerge = nil
    if let observer { NotificationCenter.default.removeObserver(observer) }
    observer = nil
  }

  /// Fehler werden protokolliert, nie angezeigt.
  private func merge(rekeying: Bool = true) {
    do {
      // Den Schlüssel bringt der iCloud-Schlüsselbund irgendwann nach, ohne Meldung.
      if !store.vault.isSealing || !store.vault.missingKeys.isEmpty { store.vault.reload() }
      // Lesbares von einem Gerät mit einer älteren Version. Ist mehr da als ein Schritt schafft, folgt nach der Wartezeit der nächste.
      if try store.sealRemaining(rekeying: rekeying) >= DataStore.sealingBatchSize { schedule(rekeying: rekeying) }
      try store.mergeDuplicates()
    } catch {
      Self.logger.error("Zusammenführen fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
    }
  }
}
