import Foundation
import FrontstageCore

#if os(iOS)
  import UIKit
#endif

/// Zugang der App Intents (Kurzbefehle, Siri, Widget, Live-Aktivität) zum aktuellen `DataStore` (FR-20.7, ADR-0018).
/// Geschrieben wird damit im App-Prozess mit demselben Store wie in der App; die Änderung geht sofort in den Abgleich.
///
/// `storeProvider` setzt `FrontstageApp.init` – das läuft auch, wenn das System die App nur für einen Intent im
/// Hintergrund startet. Nach jedem Start und Stopp aktualisiert die Brücke Schnappschuss und Live-Aktivität sofort,
/// nicht erst über die Beobachtung, und wartet, bis ActivityKit das angenommen hat: Im Hintergrund kann das System
/// die App direkt nach dem Intent anhalten.
@MainActor final class WorkTimeIntentBridge {
  static let shared = WorkTimeIntentBridge()

  /// Liefert den Store des aktuellen Datenorts; `nil`, wenn der Datenspeicher nicht geöffnet werden konnte.
  var storeProvider: (@MainActor () -> DataStore?)?
  /// Vor einem Stopp: Stand der anderen Geräte holen (ADR-0027). Sonst beendete ein veraltetes Widget eine Erfassung, die
  /// am Mac längst gestoppt ist, noch einmal und damit zu spät.
  var willChange: (@MainActor () async -> Void)?
  /// Nach dem Schreiben: hochladen und die anderen Geräte wecken, bevor iOS die App wieder anhält.
  var didChange: (@MainActor () async -> Void)?

  enum BridgeError: Error, CustomLocalizedStringResourceConvertible {
    /// Kein Datenspeicher (Fehler beim Öffnen).
    case unavailable
    /// Unterricht zählt aus dem Stundenplan (FR-20.3, AK-73).
    case teachingCounted
    /// Die Uhr läuft so lange, dass sie wahrscheinlich vergessen wurde; das Ende legt die Lehrkraft in der App fest.
    case forgotten

    // Swift-Hinweis: Diesen Text spricht bzw. zeigt Siri statt einer allgemeinen Fehlermeldung.
    var localizedStringResource: LocalizedStringResource {
      switch self {
      case .unavailable: "workTime.intent.error.unavailable"
      case .teachingCounted: "workTime.intent.error.teachingCounted"
      case .forgotten: "workTime.intent.error.forgotten"
      }
    }
  }

  private let surfacesOverride: WorkTimeSurfaces?
  private let now: @MainActor () -> Date
  private let stacksOverride: GradingStackStore?

  /// Ohne Angaben: gemeinsame `WorkTimeSurfaces` und echte Uhr; Tests geben beides vor.
  init(
    surfaces: WorkTimeSurfaces? = nil, now: @escaping @MainActor () -> Date = { Date() },
    stacks: GradingStackStore? = nil
  ) {
    self.surfacesOverride = surfaces
    self.now = now
    self.stacksOverride = stacks
  }

  /// Startet `activity` jetzt; eine laufende Erfassung endet dabei (Wechsel). Leere Klasse zählt als keine.
  /// `false`: dieselbe Tätigkeit läuft schon, nichts wurde geschrieben.
  @discardableResult
  func start(_ activity: WorkActivity, schoolClassText: String?) async throws -> Bool {
    let store = try currentStore()
    let check = WorkTimeModel.startCheck(
      activity, schoolClassText: schoolClassText, running: try store.runningWorkTimeEntry(),
      countsTeaching: try store.workTimeSettings().countsTeaching)
    switch check {
    case .allowed: break
    case .alreadyRunning:
      await surfaces.bindAndRefresh(store: store)
      return false
    case .teachingCounted: throw BridgeError.teachingCounted
    }
    _ = try store.startWork(
      activity, schoolClassText: WorkTimeModel.cleaned(schoolClassText), subjectText: nil, at: now())
    UsageRecorder.shared.record(.workTimeStartSystem)
    await surfaces.bindAndRefresh(store: store)
    await planReminder(store: store)
    await didChange?()
    return true
  }

  /// Stoppt jetzt und liefert die Dauer der gestoppten Erfassung in Minuten. `nil`: es lief nichts, nichts wurde
  /// geschrieben.
  func stop() async throws -> Int? {
    await willChange?()
    return try await stopRunning()
  }

  private func stopRunning() async throws -> Int? {
    let store = try currentStore()
    let end = now()
    // Auch eine Pause lässt sich so beenden (FR-20.13).
    let running = try store.runningWorkTimeEntry()
    let paused = try store.pausedWorkTimeEntry(now: end)
    guard let current = running ?? paused else { return nil }
    let minutes = Self.workedMinutes(current, entries: try store.workTimeEntries(), now: end)
    try store.stopWork(at: end)
    await finish(store: store)
    return minutes
  }

  /// Pausiert jetzt und liefert die bisher gearbeiteten Minuten; `nil`: es lief nichts.
  func pause() async throws -> Int? {
    await willChange?()
    let store = try currentStore()
    let end = now()
    guard let running = try store.runningWorkTimeEntry() else {
      await surfaces.bindAndRefresh(store: store)
      return nil
    }
    let minutes = Self.workedMinutes(running, entries: try store.workTimeEntries(), now: end)
    try store.pauseWork(at: end)
    UsageRecorder.shared.record(.workTimePause)
    await finish(store: store)
    return minutes
  }

  /// Setzt die Pause fort und liefert die Tätigkeit; `nil`: es war nichts pausiert.
  func resume() async throws -> WorkActivity? {
    await willChange?()
    return try await resumePaused()
  }

  private func resumePaused() async throws -> WorkActivity? {
    let store = try currentStore()
    guard let paused = try store.pausedWorkTimeEntry(now: now()) else {
      await surfaces.bindAndRefresh(store: store)
      return nil
    }
    try store.resumeWork(at: now())
    await finish(store: store)
    return paused.activity
  }

  /// Nach jedem Schreiben: Anzeigen, Erinnerung, Abgleich.
  private func finish(store: DataStore) async {
    await surfaces.bindAndRefresh(store: store)
    await planReminder(store: store)
    await didChange?()
  }

  /// Gearbeitete Minuten samt den Teilen vor einer Pause.
  private static func workedMinutes(_ entry: WorkTimeEntry, entries: [WorkTimeEntry], now: Date) -> Int {
    Int((WorkTimeSession(current: entry, entries: entries).workedSeconds(now: now) / 60).rounded(.down))
  }

  /// Ergebnis von `toggle()`.
  enum ToggleResult: Equatable {
    case started(WorkActivity)
    case stopped(minutes: Int)
  }

  /// Läuft etwas, wird gestoppt; eine Pause wird fortgesetzt; sonst startet die meistgenutzte Tätigkeit (FR-20.12).
  ///
  /// Eine wahrscheinlich vergessene Erfassung stoppt der Umschalter nicht: Wer morgens den NFC-Aufkleber berührt, will
  /// beginnen und nicht die Nacht als Arbeitszeit eintragen.
  func toggle() async throws -> ToggleResult {
    await willChange?()
    if let running = try currentStore().runningWorkTimeEntry(),
      WorkTimeRules.isProbablyForgotten(running, now: now())
    {
      throw BridgeError.forgotten
    }
    if try currentStore().runningWorkTimeEntry() != nil, let minutes = try await stopRunning() {
      return .stopped(minutes: minutes)
    }
    if let activity = try await resumePaused() { return .started(activity) }
    return .started(try await startMostUsed())
  }

  private func startMostUsed() async throws -> WorkActivity {
    let store = try currentStore()
    let activity =
      WorkTimeQuickActivities.top(
        entries: try store.workTimeEntries(), countsTeaching: try store.workTimeSettings().countsTeaching,
        now: now(), calendar: .current, limit: 1
      ).first ?? .preparation
    try await start(activity, schoolClassText: nil)
    return activity
  }

  /// Bringt die Uhr in den gewünschten Zustand; ist er schon erreicht (anderes Gerät, veraltete Anzeige), wird nichts
  /// geschrieben und nur die Anzeige aufgefrischt.
  func setRunning(_ running: Bool) async throws {
    await willChange?()
    let store = try currentStore()
    guard (try store.runningWorkTimeEntry() != nil) != running else {
      await surfaces.bindAndRefresh(store: store)
      return
    }
    guard running else {
      _ = try await stopRunning()
      return
    }
    if try await resumePaused() == nil { _ = try await startMostUsed() }
  }

  /// Ein Heft mehr im Stapel der laufenden Erfassung; ohne laufende Erfassung oder ohne Stapel nichts (FR-20.11).
  func markGraded() async throws {
    let store = try currentStore()
    let stacks = stacksOverride ?? .shared
    if let stack = stacks.stack(forEntry: try store.runningWorkTimeEntry()?.id) { stacks.markDone(id: stack.id) }
    await surfaces.bindAndRefresh(store: store)
  }

  /// Stand jetzt, für „Arbeitszeit heute“.
  func todaySnapshot() throws -> WorkTimeSnapshot {
    surfaces.makeSnapshot(store: try currentStore())
  }

  // MARK: - Hilfen

  private var surfaces: WorkTimeSurfaces { surfacesOverride ?? .shared }

  /// Am iPhone plant sonst die Oberfläche die Erinnerung (`PhoneRootView`); ein Intent läuft auch ohne sie, und eine
  /// damit geschlossene Lücke soll abends nicht mehr gemeldet werden.
  private func planReminder(store: DataStore) async {
    #if os(iOS)
      guard UIDevice.current.userInterfaceIdiom == .phone else { return }
      await ReviewReminder.shared.refresh(store: store)
    #endif
  }

  private func currentStore() throws -> DataStore {
    guard let store = storeProvider?() else { throw BridgeError.unavailable }
    return store
  }
}
