import Foundation
import Observation

/// Ein Bündel für beide Szenen; `classroomEnvironment()` hängt es an.
///
/// Der Halter ist `shared`, weil die Szene des Zweitbildschirms außerhalb des SwiftUI-Baums entsteht (06).
/// Was einen `DataStore` hält, entsteht erst in `bind(store:)` – aufgerufen aus `RootView`
/// (`.onChange(of: dataLocation.generation, initial: true)`), nach jedem Wechsel des Datenorts erneut.
/// `Unlock` und `LessonSessionState` hängen nicht am Datenort und bleiben.
@MainActor @Observable final class ClassroomServices {
  static let shared: ClassroomServices = {
    let session = LessonSessionState(signal: TimerSignalPlayer())
    // Endet eine Stunde oder folgt eine andere Klasse, schließt ein gezeigter Sitzplan (FR-22.6): die Namen bleiben
    // nicht vor der nächsten Klasse stehen.
    session.onLessonChange = { previous, current in
      SecondScreenState.shared.runningLessonChanged(from: previous, to: current)
    }
    return ClassroomServices(
      unlock: Unlock(
        listenForUpdates: true, isTestFlightBuild: ClassroomServices.isFreeBuild,
        isInUse: { ClassroomServices.shared.isShowing }),
      session: session)
  }()

  /// Die Klasse sieht gerade etwas oder die Tafel ist offen: So lange sperrt ein abgelaufener Kauf nichts (FR-13).
  private var isShowing: Bool {
    SecondScreenState.shared.isConnected || (board.map { $0.mode != .closed } ?? false)
  }

  /// Alles ohne Kauf frei: in TestFlight (FR-13), im Debug-Bau auch mit `-FrontstageUnlocked YES` (Bildschirmfotos).
  @Sendable nonisolated private static func isFreeBuild() async -> Bool {
    #if DEBUG
      if UserDefaults.standard.bool(forKey: "FrontstageUnlocked") { return true }
    #endif
    return await Unlock.runsFromTestFlight()
  }

  let unlock: Unlock
  let session: LessonSessionState
  /// Der Store, an den die Tafel gerade gebunden ist; `nil` nur kurz beim Start.
  private(set) var store: DataStore?
  private(set) var board: BoardSession?

  /// Intern, für Tests.
  init(unlock: Unlock, session: LessonSessionState = LessonSessionState(signal: nil)) {
    self.unlock = unlock
    self.session = session
  }

  /// Bindet die Tafel an den aktuellen `DataStore`. Gleicher Store: nichts. Anderer Store (Wechsel des
  /// Datenorts): neue `BoardSession`, und eine offene Tafel des alten Datenorts wird geschlossen – vorher gespeichert,
  /// damit Striche aus der Speicherverzögerung (1 s) in den alten Datenort gelangen, dem sie gehören.
  func bind(store newStore: DataStore) {
    guard store !== newStore else { return }
    // Scheitert das Speichern, ist der alte Datenort ohnehin nicht mehr erreichbar; die Tafel wird trotzdem ersetzt.
    try? board?.close()
    SecondScreenState.shared.setBoardLesson(nil)
    board = BoardSession(store: BoardStore(store: newStore), secondScreen: .shared)
    store = newStore
    #if os(macOS)
      // Erst mit dem Stundenplan steht fest, ob gerade Unterricht ist (FR-11.11).
      MacExternalDisplayController.shared.refresh()
    #endif
  }
}
