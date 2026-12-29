import Foundation
import Testing

@testable import FrontstageCore

/// Angeheftet und zuletzt geöffnet (FR-23.2).
@Suite("QuickAccessHistory (FR-23.2)")
struct QuickAccessHistoryTests {
  private let ids = (0..<20).map { _ in UUID() }

  @Test("Zuletzt geöffnet: neuestes zuerst, kein Doppel")
  func recentOrder() {
    var history = QuickAccessHistory()
    for id in [ids[0], ids[1], ids[0]] { history.noteOpened(id) }
    #expect(history.recent == [ids[0], ids[1]])
  }

  @Test("Höchstens acht zuletzt geöffnete")
  func recentLimit() {
    var history = QuickAccessHistory()
    for id in ids { history.noteOpened(id) }
    #expect(history.recent == Array(ids.reversed().prefix(8)))
  }

  @Test("Angeheftetes steht nicht zusätzlich unter Zuletzt; die acht Plätze dort bleiben gefüllt")
  func pinnedIsFilteredFromRecent() {
    var history = QuickAccessHistory()
    for id in ids.prefix(10) { history.noteOpened(id) }
    let ok1 = history.pin(ids[9], known: Set(ids))
    #expect(ok1)
    #expect(history.pinned == [ids[9]])
    #expect(history.recent == [8, 7, 6, 5, 4, 3, 2, 1].map { ids[$0] })
    history.unpin(ids[9])
    #expect(history.pinned.isEmpty)
    #expect(history.recent.first == ids[9])
  }

  @Test("Anheften: neuestes zuerst, zweimal ändert nichts")
  func pinTwice() {
    var history = QuickAccessHistory()
    let ok2 = history.pin(ids[0], known: Set(ids))
    #expect(ok2)
    let ok3 = history.pin(ids[1], known: Set(ids))
    #expect(ok3)
    let ok4 = history.pin(ids[0], known: Set(ids))
    #expect(ok4)
    #expect(history.pinned == [ids[1], ids[0]])
    #expect(history.isPinned(ids[0]))
  }

  @Test("Das neunte wird abgelehnt, nichts fällt still heraus")
  func pinLimit() {
    var history = QuickAccessHistory()
    for id in ids.prefix(8) { _ = history.pin(id, known: Set(ids)) }
    let before = history.pinned
    let ok5 = history.pin(ids[8], known: Set(ids))
    #expect(!ok5)
    #expect(history.pinned == before)
  }

  @Test("Voll, aber ein Platz gehört einer Zuordnung, die es nicht mehr gibt: Der Platz wird frei")
  func pinReusesVanishedPlace() {
    var history = QuickAccessHistory()
    for id in ids.prefix(8) { _ = history.pin(id, known: Set(ids)) }
    let ok6 = history.pin(ids[8], known: Set(ids).subtracting([ids[3]]))
    #expect(ok6)
    #expect(history.pinned.count == 8)
    #expect(!history.isPinned(ids[3]))
    #expect(history.pinned.first == ids[8])
  }

  @Test("Hin und zurück als JSON; Überzähliges und Doppeltes fällt beim Lesen weg")
  func codable() throws {
    var history = QuickAccessHistory()
    history.noteOpened(ids[0])
    _ = history.pin(ids[1], known: Set(ids))
    let copy = try JSONDecoder().decode(QuickAccessHistory.self, from: JSONEncoder().encode(history))
    #expect(copy == history)

    let doubled = ([ids[0], ids[0]] + ids).map { "\"\($0.uuidString)\"" }.joined(separator: ",")
    let read = try JSONDecoder().decode(
      QuickAccessHistory.self, from: Data("{\"pinned\":[\(doubled)],\"opened\":[]}".utf8))
    #expect(read.pinned == Array(ids.prefix(8)))
  }
}
