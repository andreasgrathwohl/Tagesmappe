import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Zeichnet auf, womit die Live-Aktivität abgeglichen wurde (statt ActivityKit).
@MainActor final class FakeLiveActivities: LiveActivityPresenting {
  private(set) var calls: [WorkTimeSnapshot.Running?] = []

  func sync(running: WorkTimeSnapshot.Running?) async {
    calls.append(running)
  }

  /// Wie im Vordergrund: Die Live-Aktivität steht, sobald sie abgeglichen ist.
  var startsOnSync = false

  func covers(_ running: WorkTimeSnapshot.Running) -> Bool { startsOnSync && calls.last == .some(running) }

  /// Letzter Abgleich ohne laufende Erfassung (alle Live-Aktivitäten beenden).
  var lastEndedAll: Bool {
    if case .some(.none) = calls.last { return true }
    return false
  }
}

/// Hilfen für die Tests der Arbeitszeit außerhalb des Bereichs (Teilplan 16, Task 3).
@MainActor enum WorkTimeSurfaceFixtures {
  static let t0 = Date(timeIntervalSince1970: 1_800_000_000)

  /// Eigene Gruppen-`UserDefaults` je Test, damit sich Tests nicht über den Schnappschuss beeinflussen.
  static func makeGroup() -> WorkTimeAppGroup {
    let defaults = UserDefaults(suiteName: "test.worktime.\(UUID().uuidString)")
    return WorkTimeAppGroup(defaults: defaults)
  }

  /// Eigene Stapel je Test statt der gemeinsamen des Geräts.
  static func makeStacks() -> GradingStackStore {
    GradingStackStore(defaults: UserDefaults(suiteName: "test.stacks.\(UUID().uuidString)")!)
  }

  static func makeSurfaces(
    group: WorkTimeAppGroup, liveActivities: FakeLiveActivities, center: WorkTimeCommandCenter,
    stacks: GradingStackStore? = nil, notice: RemoteStartNotice? = nil, onReload: @escaping () -> Void = {}
  ) -> WorkTimeSurfaces {
    WorkTimeSurfaces(
      appGroup: group, liveActivities: liveActivities, reloadWidgets: onReload, now: { t0 },
      calendar: .current, commandCenter: center, stacks: stacks ?? makeStacks(),
      remoteStartNotice: notice)
  }

  /// Wartet, bis `condition` gilt (höchstens 200 Durchläufe). Die Beobachtung von `revision` aktualisiert in
  /// einer eigenen Aufgabe auf dem Haupt-Actor; `Task.yield()` lässt sie laufen.
  static func waitUntil(_ condition: () -> Bool) async {
    var attempts = 0
    while !condition() && attempts < 200 {
      await Task.yield()
      attempts += 1
    }
  }
}

@MainActor @Suite struct WorkTimeSurfacesTests {
  @Test("Der Schnappschuss trägt den Fortschritt des Stapels, zu dem die laufende Erfassung gehört")
  func snapshotCarriesStackProgress() throws {
    let store = try makeStore()
    let stacks = WorkTimeSurfaceFixtures.makeStacks()
    let surfaces = WorkTimeSurfaceFixtures.makeSurfaces(
      group: WorkTimeSurfaceFixtures.makeGroup(), liveActivities: FakeLiveActivities(),
      center: WorkTimeCommandCenter(), stacks: stacks)
    let id = try store.startWork(
      .grading, schoolClassText: "8b", subjectText: nil, at: WorkTimeSurfaceFixtures.t0)
    #expect(surfaces.makeSnapshot(store: store).running?.stackTotal == nil)

    let stack = stacks.add(schoolClassText: "8b", total: 28, at: WorkTimeSurfaceFixtures.t0)
    stacks.attach(entryID: id, to: stack.id)
    stacks.markDone(id: stack.id)
    let running = try #require(surfaces.makeSnapshot(store: store).running)
    #expect(running.stackDone == 1)
    #expect(running.stackTotal == 28)
  }

  @Test("Stopp am anderen Gerät beendet die Live-Aktivität und leert die laufende Erfassung im Schnappschuss")
  func surfacesEndRunningAfterRemoteStop() async throws {
    let store = try makeStore()
    let group = WorkTimeSurfaceFixtures.makeGroup()
    let live = FakeLiveActivities()
    let center = WorkTimeCommandCenter()
    let surfaces = WorkTimeSurfaceFixtures.makeSurfaces(group: group, liveActivities: live, center: center)

    try store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: WorkTimeSurfaceFixtures.t0)
    surfaces.bind(store: store)
    let running = try #require(group.readSnapshot()?.running)
    #expect(running.activityRaw == "grading")
    // Die Live-Aktivität gleicht `bind` in einer eigenen Aufgabe ab.
    await WorkTimeSurfaceFixtures.waitUntil { live.calls.last == .some(running) }
    #expect(live.calls.last == .some(running))
    #expect(center.running?.activity == .grading)

    // Der Stopp kommt nicht über diese Oberflächen, sondern direkt im Store an (wie nach dem Abgleich):
    // `revision` steigt, die Beobachtung aktualisiert.
    try store.stopWork(at: WorkTimeSurfaceFixtures.t0.addingTimeInterval(600))
    await WorkTimeSurfaceFixtures.waitUntil { live.lastEndedAll }

    #expect(live.lastEndedAll)
    let snapshot = try #require(group.readSnapshot())
    #expect(snapshot.running == nil)
    #expect(center.running == nil)
  }

  @Test("Mitteilung nur beim Signal eines anderen Geräts: nicht nach eigenem Start, nicht mit Live-Aktivität (FR-20.14)")
  func surfacesPassOriginToNotice() async throws {
    // Je Fall: Start über einen Intent dieses Geräts, Live-Aktivität beginnt, erwartete Mitteilungen.
    for (isOwnStart, startsLiveActivity, expected) in [(false, false, 1), (true, false, 0), (false, true, 0)] {
      let store = try makeStore()
      let live = FakeLiveActivities()
      live.startsOnSync = startsLiveActivity
      let notifications = FakeRemoteStartNotifications()
      let defaults = try #require(UserDefaults(suiteName: "test.remotestart.\(UUID().uuidString)"))
      defaults.set(true, forKey: RemoteStartNotice.enabledKey)
      let surfaces = WorkTimeSurfaceFixtures.makeSurfaces(
        group: WorkTimeSurfaceFixtures.makeGroup(), liveActivities: live, center: WorkTimeCommandCenter(),
        notice: RemoteStartNotice(center: notifications, defaults: defaults))
      try store.startWork(.grading, schoolClassText: "8b", subjectText: nil, at: WorkTimeSurfaceFixtures.t0)

      if isOwnStart {
        await surfaces.bindAndRefresh(store: store)
      } else {
        surfaces.bind(store: store)
      }
      #expect(notifications.posts == 0)
      await surfaces.refreshAndWait(origin: .signal)
      #expect(notifications.posts == expected)
    }
  }

  @Test("Das Widget lädt nur neu, wenn sich der Inhalt des Schnappschusses ändert")
  func surfacesReloadWidgetsOnlyOnChange() async throws {
    let store = try makeStore()
    let group = WorkTimeSurfaceFixtures.makeGroup()
    var reloads = 0
    let surfaces = WorkTimeSurfaceFixtures.makeSurfaces(
      group: group, liveActivities: FakeLiveActivities(), center: WorkTimeCommandCenter(),
      onReload: { reloads += 1 })

    surfaces.bind(store: store)
    #expect(reloads == 1)  // frische Gruppe: erster Schnappschuss
    surfaces.refresh()
    #expect(reloads == 1)  // gleicher Inhalt

    try store.startWork(.preparation, schoolClassText: nil, subjectText: nil, at: WorkTimeSurfaceFixtures.t0)
    await WorkTimeSurfaceFixtures.waitUntil { reloads == 2 }
    #expect(reloads == 2)
    surfaces.refresh()
    #expect(reloads == 2)

    // Neue Instanz über derselben Gruppe (App neu gestartet): der gespeicherte Stand gilt als schon geladen.
    var reloadsAfterRestart = 0
    let restarted = WorkTimeSurfaceFixtures.makeSurfaces(
      group: group, liveActivities: FakeLiveActivities(), center: WorkTimeCommandCenter(),
      onReload: { reloadsAfterRestart += 1 })
    restarted.bind(store: store)
    #expect(reloadsAfterRestart == 0)
  }

  @Test("Neuer Tag mit gleichem Inhalt: Schnappschuss wird neu geschrieben")
  func surfacesRewriteOnNewDay() throws {
    let store = try makeStore()
    let group = WorkTimeSurfaceFixtures.makeGroup()
    var current = WorkTimeSurfaceFixtures.t0
    var reloads = 0
    let surfaces = WorkTimeSurfaces(
      appGroup: group, liveActivities: FakeLiveActivities(), reloadWidgets: { reloads += 1 }, now: { current },
      calendar: .current, commandCenter: WorkTimeCommandCenter())

    surfaces.bind(store: store)
    #expect(reloads == 1)
    current = current.addingTimeInterval(24 * 60 * 60)
    surfaces.refresh()
    #expect(reloads == 2)
    #expect(group.readSnapshot()?.updatedAt == current)
  }

  @Test("Ohne App-Gruppe wird nichts geschrieben und nichts geworfen")
  func surfacesWithoutGroup() async throws {
    let store = try makeStore()
    let group = WorkTimeAppGroup(defaults: nil)
    let live = FakeLiveActivities()
    let surfaces = WorkTimeSurfaceFixtures.makeSurfaces(
      group: group, liveActivities: live, center: WorkTimeCommandCenter())
    try store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: WorkTimeSurfaceFixtures.t0)

    surfaces.bind(store: store)
    #expect(group.readSnapshot() == nil)
    // Die Live-Aktivität hängt nicht an der Gruppe.
    await WorkTimeSurfaceFixtures.waitUntil { !live.calls.isEmpty }
    #expect(live.calls.last??.activityRaw == "grading")
  }

  @Test("Nicht aufgelöste oder leere Gruppenkennung zählt als keine")
  func groupIdentifier() {
    #expect(WorkTimeAppGroup.groupIdentifier(nil) == nil)
    #expect(WorkTimeAppGroup.groupIdentifier("  ") == nil)
    #expect(WorkTimeAppGroup.groupIdentifier("$(APP_GROUP_ID)") == nil)
    #expect(WorkTimeAppGroup.groupIdentifier("group.com.example.frontstage") == "group.com.example.frontstage")
  }

  @Test("Intents und Schnappschuss wurden im App-Ziel übersetzt (FRONTSTAGE_APP aktiv)")
  func appTargetCompilesWithFrontstageApp() {
    // Fehlte die Bedingung, wären `perform()` der Intents still Platzhalter, die nichts schreiben.
    #expect(WorkTimeBuildFlags.isAppTarget)
  }

  @Test("Wartet ein Intent, ist die Live-Aktivität beim Zurückkehren schon abgeglichen")
  func refreshAndWaitSyncsLiveActivity() async throws {
    let store = try makeStore()
    let live = FakeLiveActivities()
    let surfaces = WorkTimeSurfaceFixtures.makeSurfaces(
      group: WorkTimeSurfaceFixtures.makeGroup(), liveActivities: live, center: WorkTimeCommandCenter())
    try store.startWork(.grading, schoolClassText: nil, subjectText: nil, at: WorkTimeSurfaceFixtures.t0)

    await surfaces.bindAndRefresh(store: store)
    // Ohne Warten auf eine weitere Aufgabe: der Abgleich ist Teil des Aufrufs.
    #expect(live.calls.contains { $0?.activityRaw == "grading" })
  }

  @Test("Die Tätigkeit der Kurzbefehle spiegelt WorkActivity Fall für Fall")
  func appEnumMirrorsWorkActivity() {
    #expect(WorkActivityAppEnum.allCases.map(\.rawValue) == WorkActivity.allCases.map(\.rawValue))
    for activity in WorkActivity.allCases {
      #expect(WorkActivityAppEnum(activity).workActivity == activity)
    }
    #expect(WorkActivityAppEnum.caseDisplayRepresentations.count == WorkActivity.allCases.count)
  }
}
