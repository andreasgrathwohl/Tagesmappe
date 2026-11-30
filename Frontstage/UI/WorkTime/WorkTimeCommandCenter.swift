import Foundation
import FrontstageCore
import OSLog
import Observation

/// Gemeinsamer Stand für alles, was die Arbeitszeit außerhalb des Bereichs bedient (FR-20.8, FR-20.9): Menü
/// „Arbeitszeit“ (Mac-Menüleiste, Tastaturkürzel am iPad) und Menüleisten-Uhr. Hält die laufende Erfassung und die
/// startbaren Tätigkeiten, schreibt über den gebundenen Store und leitet Wünsche („Einträge zeigen“) an die
/// Oberfläche weiter.
///
/// Swift-Hinweis: `static let shared` ist nötig, weil `Commands` und `MenuBarExtra` außerhalb des Ansichtenbaums
/// entstehen und keine Umgebung des Fensters sehen (wie `SupportCoordinator`). Für Tests gibt es eigene Instanzen.
@MainActor @Observable final class WorkTimeCommandCenter {
  static let shared = WorkTimeCommandCenter()

  /// Was die Oberfläche als Nächstes zeigen soll; die Ansicht, die es erledigt, setzt es auf `nil` zurück.
  enum PendingAction: Equatable {
    case showSection, addEntry, showEntries
  }

  var pendingAction: PendingAction?
  /// Die laufende Erfassung; `nil`, wenn keine läuft.
  private(set) var running: WorkTimeEntry?
  /// Tätigkeiten für „Starten“ (ohne Unterricht, solange er aus dem Stundenplan gezählt wird, AK-73).
  private(set) var startableActivities: [WorkActivity] = []
  /// Store des aktuellen Datenorts; ohne Store tun Starten und Stoppen nichts.
  ///
  /// Swift-Hinweis: `@ObservationIgnored` nimmt die Eigenschaft aus der Beobachtung; ein neuer Store soll keine
  /// Ansicht neu zeichnen, das tun erst `running` und `startableActivities`.
  @ObservationIgnored var store: (any WorkTimeStore)?

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "WorkTime")

  init() {}

  func update(running: WorkTimeEntry?, startable: [WorkActivity]) {
    // Nur bei Änderung setzen: jede Zuweisung meldet sich bei der Beobachtung, auch mit gleichem Wert.
    if self.running != running { self.running = running }
    if startableActivities != startable { startableActivities = startable }
  }

  /// Liest laufende Erfassung und startbare Tätigkeiten neu aus dem Store.
  func refresh() {
    guard let store else {
      update(running: nil, startable: [])
      return
    }
    let settings = (try? store.workTimeSettings()) ?? .standard
    // Swift-Hinweis: `try?` auf eine Funktion mit optionalem Ergebnis liefert ein einfaches Optional (Swift 5+).
    update(
      running: try? store.runningWorkTimeEntry(),
      startable: WorkTimeModel.startableActivities(countsTeaching: settings.countsTeaching))
  }

  /// Startet `activity` jetzt; eine laufende Erfassung endet dabei (Wechsel).
  func start(_ activity: WorkActivity) {
    guard let store else { return }
    do {
      _ = try store.startWork(activity, schoolClassText: nil, subjectText: nil, at: .now)
    } catch {
      Self.logger.error("Starten fehlgeschlagen: \(String(describing: error), privacy: .public)")
    }
    refresh()
  }

  /// Stoppt jetzt; ohne laufende Erfassung tut der Store nichts.
  func stop() {
    guard let store else { return }
    do {
      try store.stopWork(at: .now)
    } catch {
      Self.logger.error("Stoppen fehlgeschlagen: \(String(describing: error), privacy: .public)")
    }
    refresh()
  }

  func request(_ action: PendingAction) {
    pendingAction = action
  }
}
