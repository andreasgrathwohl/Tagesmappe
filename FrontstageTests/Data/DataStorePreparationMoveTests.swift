import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Vorbereitung einer Stunde verschieben, tauschen und zurücknehmen (FR-8.1).
@MainActor @Suite struct DataStorePreparationMoveTests {
  private let store: DataStore
  private let penNotes = FakePenNoteRelocation()
  private let actions: LessonActions
  private let tuesday = Fixtures.key(.tue17, "8b", "Englisch")
  private let wednesday = Fixtures.key(.wed18, "9c", "Mathe")

  init() throws {
    store = try makeStore()
    try Fixtures.seed(
      store, [Fixtures.entry(.tuesday, 5, "8b", "Englisch"), Fixtures.entry(.wednesday, 3, "9c", "Mathe")])
    actions = LessonActions(store: store, storage: FakeStorage(), penNotes: penNotes)
  }

  private func link(_ address: String, _ title: String) throws -> WebLink {
    WebLink(url: try #require(WebAddress.url(from: address)), title: title)
  }

  private func names(_ key: LessonKey) throws -> [String] {
    try store.materialLinkItems(for: key).map(\.reference.displayName)
  }

  /// Dienstag: Datei, Link, Datei (in dieser Reihenfolge), Stundenangaben und eine Tafelseite.
  private func prepareTuesday() throws {
    _ = try store.assignItem(Fixtures.reference("Blatt.pdf", .pdf), to: tuesday, at: nil)
    let video = try store.addWebLinkItem(try link("example.com/versuch.mp4", "Versuch"), to: tuesday)
    try store.setVideoClips([VideoClip(title: "Aufbau", start: 1, end: 2)], forLinkID: video.id)
    let words = try store.assignItem(Fixtures.reference("Wörter.pdf", .pdf), to: tuesday, at: nil)
    try store.setSolution(Fixtures.reference("Lösung.pdf", .pdf), forLinkID: words.id)
    try store.setLessonInfo(LessonInfo(topic: "Passiv", homework: "S. 12"), for: tuesday)
    try store.addBoardPage(for: tuesday, background: .blank)
  }

  private func moveTuesday() throws -> PreparationMove {
    let result = try #require(actions.movePreparation(from: tuesday, to: wednesday))
    guard case .moved(let move) = result else {
      Issue.record("erwartet: verschoben, war \(result)")
      throw CancellationError()
    }
    return move
  }

  @Test("FR-8.1: Datei, Link, Lösung, Ausschnitte, Angaben und Tafel wandern in gleicher Reihenfolge")
  func movesEverything() throws {
    try prepareTuesday()
    let revision = store.revision
    let move = try moveTuesday()
    #expect(!move.isSwap)
    #expect(store.revision == revision + 1)  // ein Speichervorgang
    #expect(try names(wednesday) == ["Blatt.pdf", "Versuch", "Wörter.pdf"])
    let items = try store.materialLinkItems(for: wednesday)
    #expect(items.map(\.position) == [0, 1, 2])
    #expect(items[1].videoClips.first?.title == "Aufbau")
    #expect(items[2].solution?.displayName == "Lösung.pdf")
    #expect(try store.lessonInfo(for: wednesday) == LessonInfo(topic: "Passiv", homework: "S. 12"))
    #expect(try store.boardPages(for: wednesday).count == 1)
    #expect(try !store.hasPreparation(tuesday))
    // Nur Dateien haben Notiz-Dateien, der Link nicht.
    #expect(penNotes.moves.map(\.reference.displayName) == ["Blatt.pdf", "Wörter.pdf"])
    #expect(penNotes.moves.allSatisfy { $0.from == tuesday && $0.to == wednesday })
  }

  @Test("FR-8.1: Rückgängig stellt Reihenfolge, Link, Angaben und Tafel wieder her")
  func undoRestores() throws {
    try prepareTuesday()
    let move = try moveTuesday()
    #expect(actions.undoPreparationMove(move))
    #expect(try names(tuesday) == ["Blatt.pdf", "Versuch", "Wörter.pdf"])
    #expect(try store.lessonInfo(for: tuesday) == LessonInfo(topic: "Passiv", homework: "S. 12"))
    #expect(try store.boardPages(for: tuesday).count == 1)
    #expect(try !store.hasPreparation(wednesday))
    #expect(penNotes.moves.suffix(2).allSatisfy { $0.from == wednesday && $0.to == tuesday })
  }

  @Test("FR-8.1: Vorbereitete Zielstunde (Datei und Link) tauscht, Rückgängig tauscht zurück")
  func swapsWithPreparedTarget() throws {
    try prepareTuesday()
    _ = try store.addWebLinkItem(try link("example.com/seite", "Seite"), to: wednesday)
    _ = try store.assignItem(Fixtures.reference("Terme.pdf", .pdf), to: wednesday, at: nil)
    try store.setLessonInfo(LessonInfo(topic: "Terme", toPrepare: "Lineal"), for: wednesday)
    let move = try moveTuesday()
    #expect(move.isSwap)
    #expect(try names(wednesday) == ["Blatt.pdf", "Versuch", "Wörter.pdf"])
    #expect(try names(tuesday) == ["Seite", "Terme.pdf"])
    #expect(try store.lessonInfo(for: wednesday) == LessonInfo(topic: "Passiv", homework: "S. 12"))
    #expect(try store.lessonInfo(for: tuesday) == LessonInfo(topic: "Terme", toPrepare: "Lineal"))
    #expect(try store.boardPages(for: tuesday).isEmpty)

    #expect(actions.undoPreparationMove(move))
    #expect(try names(tuesday) == ["Blatt.pdf", "Versuch", "Wörter.pdf"])
    #expect(try names(wednesday) == ["Seite", "Terme.pdf"])
    #expect(try store.lessonInfo(for: tuesday) == LessonInfo(topic: "Passiv", homework: "S. 12"))
    #expect(try store.lessonInfo(for: wednesday) == LessonInfo(topic: "Terme", toPrepare: "Lineal"))
    #expect(try store.boardPages(for: tuesday).count == 1)
  }

  @Test("FR-8.1: Was nach dem Verschieben dazukam, bleibt beim Rückgängigmachen stehen")
  func undoKeepsLaterChanges() throws {
    try prepareTuesday()
    let move = try moveTuesday()
    _ = try store.assignItem(Fixtures.reference("Neu.pdf", .pdf), to: wednesday, at: 0)
    try store.setLessonInfo(LessonInfo(topic: "Vertretung", homework: "S. 12"), for: wednesday)
    #expect(actions.undoPreparationMove(move))
    #expect(try names(tuesday) == ["Blatt.pdf", "Versuch", "Wörter.pdf"])
    #expect(try names(wednesday) == ["Neu.pdf"])
    #expect(try store.lessonInfo(for: wednesday) == LessonInfo(topic: "Vertretung"))
  }

  @Test("ADR-0011: Dieselbe Datei an beiden Stunden – Notizen wandern über einen Zwischenschlüssel")
  func sharedFileParksNotes() throws {
    for key in [tuesday, wednesday] {
      _ = try store.assignItem(Fixtures.reference("Blatt.pdf", .pdf), to: key, at: nil)
    }
    _ = try moveTuesday()
    let moves = penNotes.moves
    #expect(moves.count == 3)
    #expect(moves[0].from == tuesday && moves[0].to == moves[2].from)
    #expect(moves[1].from == wednesday && moves[1].to == tuesday)
    #expect(moves[2].to == wednesday)
    #expect(moves[0].to != tuesday && moves[0].to != wednesday)
  }

  @Test("FR-8.1: Ausgefallene Zielstunde und leere Stunde ändern nichts")
  func rejectsWithoutChange() throws {
    #expect(actions.movePreparation(from: tuesday, to: wednesday) == .rejected(.nothingPrepared))
    try prepareTuesday()
    try store.markCancelled(wednesday)
    #expect(actions.movePreparation(from: tuesday, to: wednesday) == .rejected(.targetNotTakingPlace))
    #expect(try names(tuesday).count == 3)
    #expect(penNotes.moves.isEmpty)
    // Aus einer ausgefallenen Stunde heraus geht es.
    try store.markCancelled(tuesday)
    _ = try store.removeCancellation(wednesday)
    _ = try moveTuesday()
    #expect(try names(wednesday).count == 3)
  }
}
