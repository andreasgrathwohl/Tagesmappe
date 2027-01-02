import Foundation
import FrontstageCore
import Testing

@testable import Frontstage

/// Vorbereitung verschieben im Vorbereiten-Bereich: Ziehen, Zielauswahl, Hinweis und Rückgängig (FR-8.1, UI-57).
@MainActor @Suite struct PreparationMoveModelTests {
  private let data: DataStore
  private let model: PreparationViewModel
  private let tuesday = Fixtures.key(.tue17, "8b", "Englisch")
  private let wednesday = Fixtures.key(.wed18, "9c", "Mathe")
  private let thursday = Fixtures.key(.thu19, "8b", "Englisch")

  init() throws {
    data = try makeStore()
    try Fixtures.seed(
      data,
      [
        Fixtures.entry(.tuesday, 5, "8b", "Englisch"), Fixtures.entry(.wednesday, 3, "9c", "Mathe"),
        Fixtures.entry(.thursday, 1, "8b", "Englisch"),
      ])
    model = PreparationViewModel(environment: Fixtures.environment(store: data, storage: FakeStorage()))
  }

  private var week: [Lesson] { WeekGridModel.assignTargets(in: model.days) }

  @Test("Ziehen auf eine andere Karte verschiebt und bietet Rückgängig an; jeder Schritt nur einmal zurück")
  func moveAndUndoOnce() throws {
    _ = try data.assignItem(Fixtures.reference("Blatt.pdf", .pdf), to: tuesday, at: nil)
    #expect(model.moves.move(from: tuesday, to: wednesday) == nil)
    let move = try #require(model.moves.last)
    #expect(PreparationMoveModel.hint(for: move).contains("9c · Mathe"))
    #expect(model.moves.undo(move) == nil)
    #expect(model.moves.last == nil)
    #expect(try data.materialLinkItems(for: tuesday).count == 1)
    // ⌘Z für denselben Schritt, nachdem das Blatt von Hand woanders liegt: nichts geschieht.
    _ = model.moves.move(from: tuesday, to: wednesday)
    #expect(model.moves.undo(move) == nil)
    #expect(try data.materialLinkItems(for: wednesday).count == 1)
  }

  @Test("Auf sich selbst gezogen: still; leere Stunde und Ausfall: Hinweis")
  func rejectionsBecomeNotices() throws {
    #expect(model.moves.move(from: tuesday, to: tuesday) == nil)
    #expect(model.moves.move(from: tuesday, to: wednesday) == .nothingToMove)
    try data.setLessonInfo(LessonInfo(topic: "Passiv"), for: tuesday)
    try data.markCancelled(wednesday)
    #expect(model.moves.move(from: tuesday, to: wednesday) == .moveTargetCancelled)
    #expect(model.moves.last == nil)
  }

  @Test("Ungesicherter Text eines offenen Felds wandert mit")
  func savesOpenEditorFirst() throws {
    let editor = LessonInfoEditor(key: tuesday, store: data)
    model.moves.editorOpened(for: tuesday) { editor.save() }
    editor.topic = "Passiv"
    #expect(model.moves.move(from: tuesday, to: wednesday) == nil)
    editor.reloadIfUnedited()
    #expect(editor.topic.isEmpty)
    #expect(try data.lessonInfo(for: wednesday).topic == "Passiv")
  }

  @Test("Zielauswahl: gleiche Klasse auch in anderen Wochen, sonst die Stunden dieser Woche; Vorbereitetes ist markiert")
  func targetsForPicker() throws {
    _ = try data.assignItem(Fixtures.reference("Blatt.pdf", .pdf), to: thursday, at: nil)
    let targets = model.moves.targets(for: tuesday, week: week)
    #expect(!targets.sameClass.map(\.key).contains(tuesday))
    #expect(targets.sameClass.map(\.key).contains(thursday))
    #expect(targets.sameClass.map(\.key).contains(Fixtures.key(.tue24, "8b", "Englisch")))
    #expect(targets.others.map(\.key) == [wednesday])
    #expect(targets.prepared == [thursday])
  }
}
