import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Befehlszentrale des Menüs „Arbeitszeit“ und der Menüleisten-Uhr (FR-20.8, FR-20.9). Eigene Instanzen statt
/// `shared`, damit die Tests einander nicht beeinflussen.
@MainActor @Suite struct WorkTimeCommandCenterTests {
  /// Feste Uhr: 15:00, nach jedem Ablesen zehn Minuten später – so hängt kein Test an der echten Zeit.
  @MainActor private final class SteppingClock {
    private var current = Date(timeIntervalSince1970: 1_800_000_000)
    func next() -> Date {
      defer { current = current.addingTimeInterval(10 * 60) }
      return current
    }
  }

  private func makeCenter(_ store: FakeWorkTimeStore) -> WorkTimeCommandCenter {
    let clock = SteppingClock()
    let center = WorkTimeCommandCenter(now: { clock.next() })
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
    let second = try #require(center.running)
    #expect(second.activity == .preparation)
    #expect(store.entries.filter(\.isRunning).count == 1)
    // Lückenlos: die erste endet genau beim Beginn der zweiten, zehn Minuten nach ihrem Start.
    #expect(store.entries.first { $0.id == first.id }?.end == second.start)
    #expect(second.start == first.start.addingTimeInterval(10 * 60))

    center.stop()
    #expect(center.running == nil)
  }

  @Test("Pausieren und Fortsetzen über Menü und Schnellzugriff")
  func pauseAndResume() throws {
    let store = FakeWorkTimeStore()
    let center = makeCenter(store)
    center.pause()
    #expect(store.entries.isEmpty)

    center.start(.grading)
    let first = try #require(center.running)
    center.pause()
    #expect(center.running == nil)
    #expect(center.paused?.id == first.id)

    center.resume()
    #expect(center.paused == nil)
    #expect(center.running?.activity == .grading)
    #expect(center.session?.id == first.id)
    #expect(store.entries.count == 2)
  }

  @Test("Laufende Tätigkeit erneut und gezählter Unterricht starten nichts")
  func startIgnoresRunningAndCountedTeaching() throws {
    let store = FakeWorkTimeStore()
    let center = makeCenter(store)
    center.start(.grading)
    let first = try #require(center.running)

    center.start(.grading)
    center.start(.teaching)
    #expect(store.entries.count == 1)
    #expect(center.running?.id == first.id)
    #expect(center.pendingAction == .showSection)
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

  @Test("Ein Wunsch zweimal hintereinander zählt zweimal, auch unerledigt")
  func repeatedRequestChangesID() {
    let center = WorkTimeCommandCenter()
    center.request(.addEntry)
    let first = center.requestID
    center.request(.addEntry)
    #expect(center.requestID == first + 1)
    #expect(center.pendingAction == .addEntry)
  }

  @Test("⌘Z stellt im selben Datenort wieder her, nach einem Wechsel nicht")
  func restoreOnlyIntoSameStore() {
    let store = FakeWorkTimeStore()
    let center = makeCenter(store)
    let entry = WorkTimeEntry(
      start: Date(timeIntervalSince1970: 1_800_000_000), end: Date(timeIntervalSince1970: 1_800_003_600),
      activity: .grading, createdAt: Date(timeIntervalSince1970: 1_800_000_000))

    let other = FakeWorkTimeStore()
    center.restore(entry, storeID: ObjectIdentifier(other))
    #expect(store.entries.isEmpty)
    #expect(other.entries.isEmpty)

    center.restore(entry, storeID: ObjectIdentifier(store))
    #expect(store.entries == [entry])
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
