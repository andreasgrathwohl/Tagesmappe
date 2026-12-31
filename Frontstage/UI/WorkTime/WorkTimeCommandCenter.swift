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

  /// Der zuletzt gewünschte Schritt. Ansichten reagieren auf `requestID`, nicht auf diesen Wert: So löst derselbe
  /// Wunsch zweimal hintereinander auch dann aus, wenn der erste nie erledigt wurde (Bereich zeigte etwa eine
  /// Fehleransicht).
  var pendingAction: PendingAction?
  /// Steigt mit jedem `request(_:)`.
  private(set) var requestID = 0
  /// Die laufende Erfassung; `nil`, wenn keine läuft.
  private(set) var running: WorkTimeEntry?
  /// Die laufende oder pausierte Erfassung mit ihren früheren Teilen (FR-20.13).
  private(set) var session: WorkTimeSession?
  /// Die pausierte Erfassung; `nil`, wenn eine läuft oder keine pausiert.
  var paused: WorkTimeEntry? { running == nil ? session?.current : nil }
  /// Tätigkeiten für „Starten“ (ohne Unterricht, solange er aus dem Stundenplan gezählt wird, AK-73).
  private(set) var startableActivities: [WorkActivity] = []
  /// Store des aktuellen Datenorts; ohne Store tun Starten und Stoppen nichts.
  ///
  /// Swift-Hinweis: `@ObservationIgnored` nimmt die Eigenschaft aus der Beobachtung; ein neuer Store soll keine
  /// Ansicht neu zeichnen, das tun erst `running` und `startableActivities`.
  @ObservationIgnored var store: (any WorkTimeStore)?

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "WorkTime")

  private let now: @MainActor () -> Date

  /// `now` nur für Tests austauschen.
  init(now: @escaping @MainActor () -> Date = { Date() }) {
    self.now = now
  }

  func update(running: WorkTimeEntry?, startable: [WorkActivity], session: WorkTimeSession? = nil) {
    // Nur bei Änderung setzen: jede Zuweisung meldet sich bei der Beobachtung, auch mit gleichem Wert.
    if self.running != running { self.running = running }
    if self.session != session { self.session = session }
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
    let running = try? store.runningWorkTimeEntry()
    let entries = (try? store.workTimeEntries()) ?? []
    var current = running
    if let candidate = WorkTimePause.candidate(in: entries) {
      current = WorkTimePause.paused(in: [candidate], now: now())
    }
    update(
      running: running, startable: WorkTimeModel.startableActivities(countsTeaching: settings.countsTeaching),
      session: current.map { WorkTimeSession(current: $0, entries: entries) })
  }

  /// Startet `activity` jetzt; eine laufende Erfassung endet dabei (Wechsel). Läuft sie schon, geschieht nichts;
  /// Unterricht, der aus dem Stundenplan zählt (etwa über eine Adresse), zeigt stattdessen den Bereich.
  /// `metric`: Weg für die Nutzungsdaten (FR-24); das Mac-Widget startet über eine Adresse und zählt als System.
  func start(_ activity: WorkActivity, countedAs metric: UsageMetric = .workTimeStartCommand) {
    guard let store else { return }
    let settings = (try? store.workTimeSettings()) ?? .standard
    switch WorkTimeModel.startCheck(
      activity, schoolClassText: nil, running: try? store.runningWorkTimeEntry(),
      countsTeaching: settings.countsTeaching)
    {
    case .allowed: break
    case .alreadyRunning:
      refresh()
      return
    case .teachingCounted:
      Self.logger.notice("Start abgelehnt: Unterricht zählt aus dem Stundenplan")
      request(.showSection)
      return
    }
    do {
      _ = try store.startWork(activity, schoolClassText: nil, subjectText: nil, at: now())
      UsageRecorder.shared.record(metric)
    } catch {
      Self.logger.error("Starten fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
    }
    refresh()
  }

  /// Stoppt jetzt; eine Pause endet damit endgültig. Läuft und pausiert nichts, tut der Store nichts.
  func stop() { change("Stoppen") { try $0.stopWork(at: now()) } }

  /// Pausiert die laufende Erfassung (FR-20.13).
  func pause() {
    change("Pausieren") {
      guard try $0.runningWorkTimeEntry() != nil else { return }
      try $0.pauseWork(at: now())
      UsageRecorder.shared.record(.workTimePause)
    }
  }

  /// Setzt die pausierte Erfassung fort.
  func resume() { change("Fortsetzen") { _ = try $0.resumeWork(at: now()) } }

  private func change(_ name: String, _ action: (any WorkTimeStore) throws -> Void) {
    guard let store else { return }
    do {
      try action(store)
    } catch {
      Self.logger.error("\(name, privacy: .public) fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
    }
    refresh()
  }

  func request(_ action: PendingAction) {
    pendingAction = action
    requestID += 1
  }

  /// ⌘Z nach dem Löschen (UI-19). Ziel des Rückgängig-Managers ist diese langlebige Zentrale, nicht das Modell des
  /// Bereichs: Der Manager hält sein Ziel nicht fest, und das Modell verschwindet mit dem Bereich. Wiederhergestellt
  /// wird nur in den Datenort, in dem gelöscht wurde (`storeID`); hat er inzwischen gewechselt, geschieht nichts.
  func restore(_ entry: WorkTimeEntry, storeID: ObjectIdentifier) {
    guard let store, ObjectIdentifier(store) == storeID else {
      Self.logger.notice("Rückgängig verworfen: Datenort gewechselt")
      return
    }
    do {
      try store.restoreWorkTimeEntry(entry)
    } catch {
      Self.logger.error("Wiederherstellen fehlgeschlagen: \(LogSafeError.describe(error), privacy: .public)")
    }
    refresh()
  }
}
