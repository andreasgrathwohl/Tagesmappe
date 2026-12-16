import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Brücke der App Intents zum aktuellen `DataStore` (FR-20.7, ADR-0018). Eigene Brücke, Oberflächen und
/// Befehlszentrale je Test statt `shared`.
@MainActor @Suite struct WorkTimeIntentBridgeTests {
  private struct Setup {
    let store: DataStore
    let group: WorkTimeAppGroup
    let live: FakeLiveActivities
    let center: WorkTimeCommandCenter
    let bridge: WorkTimeIntentBridge
  }

  private func makeSetup() throws -> Setup {
    let store = try makeStore()
    let group = WorkTimeSurfaceFixtures.makeGroup()
    let live = FakeLiveActivities()
    let center = WorkTimeCommandCenter()
    let surfaces = WorkTimeSurfaceFixtures.makeSurfaces(group: group, liveActivities: live, center: center)
    let bridge = WorkTimeIntentBridge(surfaces: surfaces, now: { WorkTimeSurfaceFixtures.t0 })
    // Wie in `FrontstageApp.init`: Die Brücke kennt nur den Weg zum Store, gebunden wird erst beim ersten Intent –
    // so wie bei einem Kaltstart ohne Fenster, in dem noch keine Ansicht etwas gebunden hat.
    bridge.storeProvider = { store }
    return Setup(store: store, group: group, live: live, center: center, bridge: bridge)
  }

  @Test("Starten über die Brücke schreibt sofort Schnappschuss, Live-Aktivität und Menüstand")
  func bridgeStartWritesSnapshot() async throws {
    let setup = try makeSetup()

    try await setup.bridge.start(.grading, schoolClassText: "  8b ")

    let running = try #require(setup.group.readSnapshot()?.running)
    #expect(running.activityRaw == "grading")
    #expect(running.schoolClassText == "8b")
    #expect(running.start == WorkTimeSurfaceFixtures.t0)
    #expect(setup.live.calls.last == .some(running))
    #expect(setup.center.running?.activity == .grading)
    #expect(try setup.store.runningWorkTimeEntry()?.id == running.id)
  }

  @Test("Starten mit leerer Klasse speichert keine Klasse")
  func bridgeStartWithBlankClass() async throws {
    let setup = try makeSetup()
    try await setup.bridge.start(.preparation, schoolClassText: "   ")
    #expect(try setup.store.runningWorkTimeEntry()?.schoolClassText == nil)
  }

  @Test("Dieselbe Tätigkeit zweimal: ein Eintrag; andere Klasse: Wechsel")
  func bridgeStartTwice() async throws {
    let setup = try makeSetup()
    #expect(try await setup.bridge.start(.grading, schoolClassText: "8b"))
    #expect(try await setup.bridge.start(.grading, schoolClassText: nil) == false)
    #expect(try await setup.bridge.start(.grading, schoolClassText: " 8b ") == false)
    #expect(try setup.store.workTimeEntries().count == 1)
    #expect(try await setup.bridge.start(.grading, schoolClassText: "9c"))
    #expect(try setup.store.workTimeEntries().count == 2)
  }

  @Test("AK-73: Unterricht ist nicht startbar, solange er aus dem Stundenplan zählt")
  func bridgeRejectsCountedTeaching() async throws {
    let setup = try makeSetup()
    #expect(try setup.store.workTimeSettings().countsTeaching)
    await #expect(throws: WorkTimeIntentBridge.BridgeError.teachingCounted) {
      _ = try await setup.bridge.start(.teaching, schoolClassText: nil)
    }
    #expect(try setup.store.runningWorkTimeEntry() == nil)
  }

  @Test("Stoppen ohne laufende Erfassung meldet nil und schreibt nichts; sonst die Dauer in Minuten")
  func bridgeStopWithoutRunningReturnsNil() async throws {
    let setup = try makeSetup()

    let nothing = try await setup.bridge.stop()
    #expect(nothing == nil)
    #expect(setup.store.revision == 0)

    try await setup.bridge.start(.meetings, schoolClassText: nil)
    // Start und Stopp zur selben festen Uhrzeit: null Minuten.
    let minutes = try await setup.bridge.stop()
    #expect(minutes == 0)
    #expect(try setup.store.runningWorkTimeEntry() == nil)
    #expect(setup.group.readSnapshot()?.running == nil)
    #expect(setup.live.lastEndedAll)
  }

  @Test("Ohne Datenspeicher wirft die Brücke „nicht verfügbar“")
  func bridgeWithoutStoreThrows() async {
    let bridge = WorkTimeIntentBridge(
      surfaces: WorkTimeSurfaceFixtures.makeSurfaces(
        group: WorkTimeSurfaceFixtures.makeGroup(), liveActivities: FakeLiveActivities(),
        center: WorkTimeCommandCenter()))
    await #expect(throws: WorkTimeIntentBridge.BridgeError.unavailable) {
      try await bridge.start(.grading, schoolClassText: nil)
    }
    await #expect(throws: WorkTimeIntentBridge.BridgeError.unavailable) {
      _ = try await bridge.stop()
    }
  }

  @Test("„Arbeitszeit heute“ zählt die laufende Erfassung ab Mitternacht mit")
  func todayIncludesRunning() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
    // Montag, 30.11.2026, 9:00; die Erfassung läuft seit Sonntag 23:30.
    let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 9))!
    let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 23, minute: 30))!
    let snapshot = WorkTimeSnapshot(
      running: .init(id: UUID(), activityRaw: "grading", start: start, schoolClassText: nil),
      todayMinutes: 60, weekMinutes: 120, weekTargetMinutes: 2460, quickActivities: [], updatedAt: now)

    let minutes = WorkTimeTodayIntent.minutesIncludingRunning(snapshot, now: now, calendar: calendar)
    #expect(minutes.today == 60 + 9 * 60)
    #expect(minutes.week == 120 + 9 * 60)  // die Woche beginnt am Montag um 0:00
  }
}
