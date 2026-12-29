import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Korrekturstapel dieses Geräts (FR-20.11).
@MainActor @Suite struct GradingStackStoreTests {
  private func makeDefaults() -> UserDefaults { UserDefaults(suiteName: "test.stacks.\(UUID().uuidString)")! }

  @Test("Anlegen, zählen und zuordnen überstehen einen Neustart")
  func persists() throws {
    let defaults = makeDefaults()
    let store = GradingStackStore(defaults: defaults)
    let stack = store.add(schoolClassText: " 8b ", total: 28, at: WorkTimeSurfaceFixtures.t0)
    let entryID = UUID()
    store.attach(entryID: entryID, to: stack.id)
    store.markDone(id: stack.id)
    store.markDone(id: stack.id)
    store.undoDone(id: stack.id)

    let reloaded = GradingStackStore(defaults: defaults)
    #expect(reloaded.stacks == store.stacks)
    let saved = try #require(reloaded.stack(forEntry: entryID))
    #expect(saved.schoolClassText == "8b")
    #expect(saved.done == 1)
    #expect(saved.total == 28)
  }

  @Test("Der neueste Stapel steht oben; entfernte und unbekannte sind weg")
  func orderAndRemoval() {
    let store = GradingStackStore(defaults: makeDefaults())
    let first = store.add(schoolClassText: "8b", total: 28, at: WorkTimeSurfaceFixtures.t0)
    let second = store.add(schoolClassText: nil, total: 5, at: WorkTimeSurfaceFixtures.t0)
    #expect(store.stacks.map(\.id) == [second.id, first.id])

    store.remove(id: second.id)
    store.markDone(id: second.id)
    #expect(store.stacks.map(\.id) == [first.id])
    #expect(store.stack(forEntry: nil) == nil)
    #expect(store.stack(forEntry: UUID()) == nil)
  }
}
