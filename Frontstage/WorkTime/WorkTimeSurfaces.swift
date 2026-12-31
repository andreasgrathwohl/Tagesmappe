import Foundation
import FrontstageCore
import Observation
import OSLog
import WidgetKit

#if os(iOS)
  import UIKit
#endif

/// Zeigt eine laufende Erfassung als Live-Aktivität bzw. beendet sie (FR-20.7). Hinter einem Protokoll, damit Tests
/// ohne ActivityKit aufzeichnen können, was abgeglichen wurde.
///
/// Swift-Hinweis: `async`, damit ein Intent warten kann, bis ActivityKit das Beenden bzw. Aktualisieren angenommen hat.
/// Läuft der Intent im Hintergrund (Knopf in Widget oder Live-Aktivität), darf das System die App direkt nach
/// `perform()` anhalten – eine nur angestoßene Aufgabe käme dann womöglich nie an.
protocol LiveActivityPresenting: AnyObject {
  /// `running`: die laufende oder pausierte Erfassung (`pausedAt`); `nil`: alle Live-Aktivitäten der Arbeitszeit beenden.
  @MainActor func sync(running: WorkTimeSnapshot.Running?) async
  /// Die Live-Aktivität dieser Erfassung steht hier oder wurde hier weggewischt.
  @MainActor func covers(_ running: WorkTimeSnapshot.Running) -> Bool
}

/// Alles, was die Arbeitszeit außerhalb des Bereichs zeigt (FR-20.7 bis FR-20.9, ADR-0018): Schnappschuss in der
/// App-Gruppe für das Widget, Neuladen des Widgets, Live-Aktivität, Stand von Menü und Menüleisten-Uhr
/// (`WorkTimeCommandCenter`). Gebunden beim App-Start in `FrontstageApp.init` – also auch, wenn die App nur für einen
/// Intent im Hintergrund startet und nie ein Fenster zeigt.
///
/// Aktualisiert wird nach jeder Änderung des gebundenen Stores (eigene oder vom anderen Gerät: `revision` steigt),
/// beim Wechsel in den Vordergrund und von der `WorkTimeIntentBridge` unmittelbar nach Start und Stopp.
@MainActor final class WorkTimeSurfaces {
  /// Kennung (`kind`) des Widgets „Arbeitszeit“.
  static let widgetKind = "WorkTimeWidget"

  static let shared: WorkTimeSurfaces = {
    #if os(iOS)
      let liveActivities: LiveActivityPresenting? = WorkTimeLiveActivityController()
      let notice: RemoteStartNotice? = RemoteStartNotice(center: SystemRemoteStartNotifications(), defaults: .standard)
      let isAppActive: @MainActor () -> Bool = { UIApplication.shared.applicationState == .active }
    #else
      let liveActivities: LiveActivityPresenting? = nil
      // Am Mac zeigt die Menüleiste die Uhr auch ohne Fenster.
      let notice: RemoteStartNotice? = nil
      let isAppActive: @MainActor () -> Bool = { true }
    #endif
    return WorkTimeSurfaces(
      appGroup: WorkTimeAppGroup(), liveActivities: liveActivities,
      reloadWidgets: {
        WidgetCenter.shared.reloadTimelines(ofKind: WorkTimeSurfaces.widgetKind)
        #if os(iOS)
          // Steuerelement in Kontrollzentrum und Aktionstaste (FR-20.12).
          ControlCenter.shared.reloadControls(ofKind: WorkTimeControlKind.value)
        #endif
      },
      now: { Date() }, calendar: .current, remoteStartNotice: notice, isAppActive: isAppActive)
  }()

  /// Der gebundene Store; `nil` vor dem ersten `bind`.
  private(set) var store: DataStore?

  private let appGroup: WorkTimeAppGroup
  private let liveActivities: LiveActivityPresenting?
  private let reloadWidgets: () -> Void
  private let now: () -> Date
  private let calendar: Calendar
  private let commandCenter: WorkTimeCommandCenter
  private let stacks: GradingStackStore
  /// Mitteilung über einen Start auf einem anderen Gerät (FR-20.14), nur iOS.
  private let remoteStartNotice: RemoteStartNotice?
  private let isAppActive: @MainActor () -> Bool
  /// Zuletzt geschriebener Inhalt (vom Zeitpunkt nur der Tag), um das Widget nur bei Änderung neu zu laden.
  private var lastWritten: WorkTimeSnapshot?

  private static let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.example.frontstage", category: "WorkTime")

  /// `commandCenter` und `stacks` nur für Tests austauschen; ohne Angabe die gemeinsamen Objekte.
  init(
    appGroup: WorkTimeAppGroup, liveActivities: LiveActivityPresenting?,
    reloadWidgets: @escaping () -> Void, now: @escaping () -> Date, calendar: Calendar,
    commandCenter: WorkTimeCommandCenter? = nil, stacks: GradingStackStore? = nil,
    remoteStartNotice: RemoteStartNotice? = nil, isAppActive: @escaping @MainActor () -> Bool = { false }
  ) {
    self.remoteStartNotice = remoteStartNotice
    self.isAppActive = isAppActive
    self.appGroup = appGroup
    self.liveActivities = liveActivities
    self.reloadWidgets = reloadWidgets
    self.now = now
    self.calendar = calendar
    self.commandCenter = commandCenter ?? .shared
    self.stacks = stacks ?? .shared
    // Was schon in der Gruppe steht (letzter Lauf), muss das Widget nicht noch einmal laden.
    // Ein lesbarer aus einer älteren Version zählt nicht: Er wird sofort ersetzt.
    self.lastWritten =
      appGroup.hasLegacySnapshot ? nil : appGroup.readSnapshot().map { Self.comparable($0, calendar: calendar) }
  }

  // MARK: - Binden

  /// Folgt dem Store des Datenorts: bindet den aktuellen und nach jedem Wechsel des Datenorts den neuen.
  func bind(to controller: DataLocationController) {
    bind(store: controller.store)
    // Swift-Hinweis: `withObservationTracking` meldet die nächste Änderung der im ersten Block gelesenen
    // Eigenschaften genau einmal, und zwar *bevor* der neue Wert gesetzt ist. Deshalb erst in einer neuen
    // Aufgabe auf dem Haupt-Actor neu lesen und dabei wieder anmelden.
    withObservationTracking {
      _ = controller.store
    } onChange: {
      Task { @MainActor in self.bind(to: controller) }
    }
  }

  /// Bindet `store`: Befehlszentrale, sofortiges Aktualisieren und Beobachten von `revision`. Gleicher Store: nichts.
  func bind(store: DataStore) {
    guard attach(store) else { return }
    refresh()
  }

  /// Für Intents: bindet `store`, falls nötig, und aktualisiert alles – wartet dabei, bis die Live-Aktivität
  /// abgeglichen ist (I-1 der Abschlussprüfung, ADR-0018).
  func bindAndRefresh(store: DataStore) async {
    _ = attach(store)
    await refreshAndWait(origin: .thisDevice)
  }

  /// Merkt sich `store` und beobachtet ihn; `false`, wenn er schon gebunden war.
  private func attach(_ store: DataStore) -> Bool {
    guard store !== self.store else { return false }
    self.store = store
    commandCenter.store = store
    observe(store)
    return true
  }

  private func observe(_ observed: DataStore) {
    withObservationTracking {
      _ = observed.revision
    } onChange: {
      Task { @MainActor in
        // Inzwischen anderer Datenort: die alte Beobachtung endet hier.
        guard observed === self.store else { return }
        self.refresh()
        self.observe(observed)
      }
    }
  }

  // MARK: - Aktualisieren

  /// Schnappschuss bauen und schreiben, Widget bei Änderung neu laden, Befehlszentrale auf den Stand bringen – sofort;
  /// die Live-Aktivität gleicht eine eigene Aufgabe ab. Für Beobachtung und Vordergrund; Intents nehmen
  /// `refreshAndWait()`. Ohne gebundenen Store nichts.
  func refresh() {
    guard let snapshot = updateSnapshot() else { return }
    // Swift-Hinweis: Die Aufgabe erbt den Haupt-Actor der Klasse; mitgenommen werden nur `self` (Haupt-Actor, damit
    // `Sendable`) und der `Sendable`-Schnappschuss.
    Task { await self.show(snapshot, origin: .unknown) }
  }

  /// Wie `refresh()`, wartet aber, bis die Live-Aktivität abgeglichen ist.
  func refreshAndWait(origin: RemoteStartNotice.Origin) async {
    guard let snapshot = updateSnapshot() else { return }
    await show(snapshot, origin: origin)
  }

  /// Erst die Live-Aktivität: Nur wo sie nicht beginnen konnte, braucht es die Mitteilung.
  private func show(_ snapshot: WorkTimeSnapshot, origin: RemoteStartNotice.Origin) async {
    let running = snapshot.running ?? snapshot.paused
    await liveActivities?.sync(running: running)
    remoteStartNotice?.update(
      running: running, isShownHere: running.map { liveActivities?.covers($0) ?? false } ?? false,
      isAppActive: isAppActive(), origin: origin)
  }

  /// Schreibt Schnappschuss (Widget bei Änderung neu laden) und Menüstand; `nil` ohne gebundenen Store.
  private func updateSnapshot() -> WorkTimeSnapshot? {
    guard let store else { return nil }
    carryStackOverPause(store: store)
    let snapshot = makeSnapshot(store: store)
    let content = Self.comparable(snapshot, calendar: calendar)
    if content != lastWritten {
      appGroup.write(snapshot)
      lastWritten = content
      reloadWidgets()
    }
    commandCenter.refresh()
    return snapshot
  }

  /// Stand jetzt: Einträge, Unterricht der Woche (nur wenn er zählt), Einstellungen, Bilanzjahr.
  func makeSnapshot(store: any WorkTimeStore) -> WorkTimeSnapshot {
    let current = now()
    let today = CalendarDay(current, calendar: calendar)
    let monday = today.mondayOfWeek
    let settings = (try? store.workTimeSettings()) ?? .standard
    let entries = (try? store.workTimeEntries()) ?? []
    let years = (try? store.schoolYears()) ?? []
    let teaching: [TeachingSession]
    if settings.countsTeaching {
      teaching = WorkTimeModel.teachingSessions(
        monday...monday.adding(days: 6), timetable: try? store.timetable(),
        nonTeaching: (try? store.nonTeachingPeriods()) ?? [], changes: (try? store.scheduleChanges()) ?? [],
        now: (day: today, time: TimeOfDay(current, calendar: calendar)))
    } else {
      teaching = []
    }
    let year = WorkTimeModel.schoolYear(containing: today, in: years).map {
      WorkTimeBalance.yearTarget(for: $0, settings: settings, followingYears: years)
    }
    var snapshot = WorkTimeSnapshot.make(
      entries: entries, teaching: teaching, settings: settings, year: year, now: current, calendar: calendar)
    // Fortschritt des Korrekturstapels, wenn die laufende Erfassung zu einem gehört (FR-20.11).
    if let stack = stacks.stack(forEntry: snapshot.running?.id) {
      snapshot.running?.stackDone = stack.done
      snapshot.running?.stackTotal = stack.total
    }
    if let stack = stacks.stack(forEntry: snapshot.paused?.id) {
      snapshot.paused?.stackDone = stack.done
      snapshot.paused?.stackTotal = stack.total
    }
    return snapshot
  }

  /// Nach einer Pause läuft ein neuer Eintrag; ein Korrekturstapel zählt ihn weiter mit (FR-20.11, FR-20.13). Hier statt
  /// beim Fortsetzen, weil auch ein anderes Gerät fortgesetzt haben kann.
  private func carryStackOverPause(store: any WorkTimeStore) {
    guard !stacks.stacks.isEmpty, let running = try? store.runningWorkTimeEntry(),
      stacks.stack(forEntry: running.id) == nil, let entries = try? store.workTimeEntries()
    else { return }
    for part in WorkTimePause.earlierParts(of: running, in: entries) {
      guard let stack = stacks.stack(forEntry: part.id) else { continue }
      stacks.attach(entryID: running.id, to: stack.id)
      return
    }
  }

  /// Vergleichswert: Von `updatedAt`, das sich bei jedem Bauen ändert, zählt nur der Kalendertag. Am neuen Tag
  /// muss auch bei gleichem Inhalt neu geschrieben werden, sonst hält das Widget den Stand für gestrig und zeigt
  /// „Heute“ als null.
  private static func comparable(_ snapshot: WorkTimeSnapshot, calendar: Calendar) -> WorkTimeSnapshot {
    var copy = snapshot
    copy.updatedAt = calendar.startOfDay(for: snapshot.updatedAt)
    return copy
  }
}
