import Foundation
import FrontstageCore

/// Zugang der App Intents (Kurzbefehle, Siri, Widget, Live-Aktivität) zum aktuellen `DataStore` (FR-20.7, ADR-0018).
/// Geschrieben wird damit im App-Prozess mit demselben Store wie in der App; die Änderung geht sofort in den Abgleich.
///
/// `storeProvider` setzt `FrontstageApp.init` – das läuft auch, wenn das System die App nur für einen Intent im
/// Hintergrund startet. Nach jedem Start und Stopp aktualisiert die Brücke Schnappschuss und Live-Aktivität sofort,
/// nicht erst über die Beobachtung: Im Hintergrund kann das System die App direkt nach dem Intent anhalten.
@MainActor final class WorkTimeIntentBridge {
  static let shared = WorkTimeIntentBridge()

  /// Liefert den Store des aktuellen Datenorts; `nil`, wenn der Datenspeicher nicht geöffnet werden konnte.
  var storeProvider: (@MainActor () -> DataStore?)?

  enum BridgeError: Error, CustomLocalizedStringResourceConvertible {
    /// Kein Datenspeicher (Fehler beim Öffnen).
    case unavailable

    // Swift-Hinweis: Diesen Text spricht bzw. zeigt Siri statt einer allgemeinen Fehlermeldung.
    var localizedStringResource: LocalizedStringResource {
      switch self {
      case .unavailable: "workTime.intent.error.unavailable"
      }
    }
  }

  private let surfacesOverride: WorkTimeSurfaces?
  private let now: @MainActor () -> Date

  /// Ohne Angaben: gemeinsame `WorkTimeSurfaces` und echte Uhr; Tests geben beides vor.
  init(surfaces: WorkTimeSurfaces? = nil, now: @escaping @MainActor () -> Date = { Date() }) {
    self.surfacesOverride = surfaces
    self.now = now
  }

  /// Startet `activity` jetzt; eine laufende Erfassung endet dabei (Wechsel). Leere Klasse zählt als keine.
  func start(_ activity: WorkActivity, schoolClassText: String?) throws {
    let store = try currentStore()
    _ = try store.startWork(
      activity, schoolClassText: Self.cleaned(schoolClassText), subjectText: nil, at: now())
    updateSurfaces(store)
  }

  /// Stoppt jetzt. `false`: es lief nichts, nichts wurde geschrieben.
  func stop() throws -> Bool {
    let store = try currentStore()
    guard try store.runningWorkTimeEntry() != nil else { return false }
    try store.stopWork(at: now())
    updateSurfaces(store)
    return true
  }

  /// Stand jetzt, für „Arbeitszeit heute“.
  func todaySnapshot() throws -> WorkTimeSnapshot {
    surfaces.makeSnapshot(store: try currentStore())
  }

  // MARK: - Hilfen

  private var surfaces: WorkTimeSurfaces { surfacesOverride ?? .shared }

  private func currentStore() throws -> DataStore {
    guard let store = storeProvider?() else { throw BridgeError.unavailable }
    return store
  }

  /// Bindet bei Bedarf (gleicher Store: nichts) und aktualisiert sofort.
  private func updateSurfaces(_ store: DataStore) {
    surfaces.bind(store: store)
    surfaces.refresh()
  }

  /// Leerer Text oder reiner Leerraum → `nil`.
  private static func cleaned(_ text: String?) -> String? {
    guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
      return nil
    }
    return trimmed
  }
}
