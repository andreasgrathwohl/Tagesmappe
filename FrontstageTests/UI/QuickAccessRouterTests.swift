import FrontstageCore
import Foundation
import Testing

@testable import Frontstage

/// Wünsche aus dem Schnellzugriff (FR-23): Jeder Abnehmer verbraucht genau einmal nur seinen Teil.
@MainActor @Suite struct QuickAccessRouterTests {
  private let key = Fixtures.key(.tue17, "8b", "Englisch")

  @Test("Öffnen: Bereich „Heute“ und Stunde, je einmal")
  func openHasTwoParts() {
    let router = QuickAccessRouter()
    router.open(.board(key))
    #expect(router.requestID == 1)
    let section = router.takePendingSection()
    #expect(section == .dayView)
    // Die Wurzel hat ihren Teil genommen; der Stundenwunsch steht noch.
    let request = router.takePendingLesson()
    #expect(request == .board(key))
    let sectionAgain = router.takePendingSection()
    let requestAgain = router.takePendingLesson()
    #expect(sectionAgain == nil)
    #expect(requestAgain == nil)
  }

  @Test("Derselbe Wunsch zweimal löst zweimal aus")
  func sameRequestTwice() {
    let router = QuickAccessRouter()
    router.open(.lesson(key))
    router.open(.lesson(key))
    #expect(router.requestID == 2)
  }

  @Test("Ein anderer Bereich verwirft den offenen Stundenwunsch")
  func sectionDropsLesson() {
    let router = QuickAccessRouter()
    router.open(.material(linkID: UUID(), key: key))
    router.show(.seatingPlans)
    let section = router.takePendingSection()
    let request = router.takePendingLesson()
    #expect(section == .seatingPlans)
    #expect(request == nil)
  }

  @Test("⌘K: Schnellzugriff und Suchfeld, einmal")
  func startSearch() {
    let router = QuickAccessRouter()
    router.startSearch()
    let section = router.takePendingSection()
    let search = router.takePendingSearch()
    let searchAgain = router.takePendingSearch()
    #expect(section == .quickAccess)
    #expect(search)
    #expect(!searchAgain)
  }

  @Test("Die Stunde eines Wunsches")
  func requestKey() {
    #expect(QuickAccessRequest.lesson(key).key == key)
    #expect(QuickAccessRequest.board(key).key == key)
    #expect(QuickAccessRequest.material(linkID: UUID(), key: key).key == key)
  }
}

/// Verlauf in `UserDefaults` (FR-23.2).
@MainActor @Suite struct QuickAccessHistoryStoreTests {
  private let suite = "test-\(UUID().uuidString)"

  private func defaults() throws -> UserDefaults { try #require(UserDefaults(suiteName: suite)) }

  @Test("Angeheftetes und Geöffnetes überstehen den Neustart")
  func persists() throws {
    let opened = UUID()
    let pinned = UUID()
    let store = QuickAccessHistoryStore(defaults: try defaults())
    store.noteOpened(opened)
    let done = store.pin(pinned, known: [])
    #expect(done)
    let restarted = QuickAccessHistoryStore(defaults: try defaults())
    #expect(restarted.history.recent == [opened])
    #expect(restarted.history.pinned == [pinned])
    restarted.unpin(pinned)
    let afterUnpin = QuickAccessHistoryStore(defaults: try defaults())
    #expect(afterUnpin.history.pinned.isEmpty)
  }

  @Test("Unlesbarer Stand: leer beginnen")
  func toleratesGarbage() throws {
    try defaults().set(Data([0x01]), forKey: "quickAccess.history")
    let store = QuickAccessHistoryStore(defaults: try defaults())
    #expect(store.history == QuickAccessHistory())
  }
}
