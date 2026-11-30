import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Befehlszentrale des Menüs „Arbeitszeit“ und der Menüleisten-Uhr (FR-20.8, FR-20.9). Eigene Instanzen statt
/// `shared`, damit die Tests einander nicht beeinflussen.
@MainActor @Suite struct WorkTimeCommandCenterTests {
  private func makeCenter(_ store: FakeWorkTimeStore) -> WorkTimeCommandCenter {
    let center = WorkTimeCommandCenter()
    center.store = store
    center.refresh()
    return center
  }

  @Test("Stoppen ohne laufende Erfassung tut nichts")
  func stopWithoutRunningDoesNothing() {
    let store = FakeWorkTimeStore()
    let center = makeCenter(store)
    #expect(center.running == nil)

    center.stop()
    #expect(store.revision == 0)
    #expect(store.entries.isEmpty)
    #expect(center.running == nil)
  }

  @Test("Starten während einer laufenden Erfassung wechselt die Tätigkeit")
  func startSwitches() throws {
    let store = FakeWorkTimeStore()
    let center = makeCenter(store)
    #expect(!center.startableActivities.contains(.teaching))

    center.start(.grading)
    let first = try #require(center.running)
    #expect(first.activity == .grading)

    center.start(.preparation)
    #expect(center.running?.activity == .preparation)
    #expect(store.entries.filter(\.isRunning).count == 1)
    #expect(store.entries.first { $0.id == first.id }?.end != nil)

    center.stop()
    #expect(center.running == nil)
  }

  @Test("Ein Wunsch aus dem Menü steht bereit, bis die Oberfläche ihn erledigt")
  func requestSetsPendingAction() {
    let center = WorkTimeCommandCenter()
    #expect(center.pendingAction == nil)
    center.request(.showEntries)
    #expect(center.pendingAction == .showEntries)
    center.request(.addEntry)
    #expect(center.pendingAction == .addEntry)
  }

  @Test("Ohne Store tun Starten und Stoppen nichts")
  func withoutStoreDoesNothing() {
    let center = WorkTimeCommandCenter()
    center.start(.grading)
    center.stop()
    #expect(center.running == nil)
    #expect(center.startableActivities.isEmpty)
  }
}
