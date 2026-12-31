import Foundation
import FrontstageCore

/// Tafelseiten je Unterrichtsstunde speichern: dünne Hülle über dem einzigen Datenzugang `DataStore`
/// (FR-12.1, FR-12.2, FR-12.3). Sortierung, Speichern und Schlüssel-Rückwandlung liegen im `DataStore`.
@MainActor struct BoardStore {
  let store: DataStore

  init(store: DataStore) {
    self.store = store
  }

  /// Die Seiten der Stunde, sortiert nach (position, createdAt, id).
  func pages(for key: LessonKey) throws -> [BoardPageRecord] {
    try store.boardPages(for: key)
  }

  /// Eine Seite als Wert; die einzige Stelle, die Datensatz und Wert verbindet.
  static func snapshot(of page: BoardPageRecord) -> BoardPageSnapshot {
    BoardPageSnapshot(
      background: page.background, backgroundImageData: page.backgroundImageData, drawingData: page.drawingData)
  }

  /// Für die Tafel-Kachel (UI-49): die erste Seite mit Inhalt und die Zahl der Seiten mit Inhalt; `nil`, solange nichts
  /// auf der Tafel steht – eine nur geöffnete Tafel zählt nicht.
  func preview(for key: LessonKey) throws -> (page: BoardPageSnapshot, pageCount: Int)? {
    let filled = try pages(for: key).map { Self.snapshot(of: $0) }.filter {
      BoardHistory.pageHasContent(background: $0.background, hasDrawing: $0.drawingData != nil)
    }
    guard let first = filled.first else { return nil }
    return (first, filled.count)
  }

  /// Hängt eine neue Seite ans Ende an; die vorhandenen bleiben unverändert.
  @discardableResult
  func addPage(
    for key: LessonKey, background: BoardBackground, backgroundImageData: Data? = nil
  ) throws -> BoardPageRecord {
    try store.addBoardPage(for: key, background: background, backgroundImageData: backgroundImageData)
  }

  func setBackground(_ background: BoardBackground, imageData: Data?, of page: BoardPageRecord) throws {
    try store.setBoardPageBackground(page, background: background, imageData: imageData)
  }

  func saveDrawing(_ data: Data, to page: BoardPageRecord) throws {
    try store.saveBoardPageDrawing(page, drawingData: data)
  }

  /// Entfernt alle Seiten dieser Unterrichtsstunde.
  func deleteBoardDrawing(for key: LessonKey) throws {
    try store.deleteBoardDrawing(for: key)
  }

  /// FR-12.3: Schlüssel der letzten früheren Stunde derselben Klasse und desselben Fachs mit Tafelseiten **mit Inhalt**
  /// (`BoardHistory.pageHasContent`). Eine nur geöffnete Tafel ohne Striche – `BoardSession.open` legt Seite 1 sofort
  /// an – verdeckt sonst das echte letzte Tafelbild. Geprüft wird von der neuesten Kandidatin rückwärts, bis eine
  /// Stunde Inhalt hat; meist ist das die erste.
  func previousBoardDrawingKey(before key: LessonKey) throws -> LessonKey? {
    var candidates = Array(try store.lessonKeysWithBoardPages())
    while let candidate = BoardHistory.previousLessonKey(before: key, among: candidates) {
      let hasContent = try pages(for: candidate).contains {
        BoardHistory.pageHasContent(background: $0.background, hasDrawing: $0.drawingData != nil)
      }
      if hasContent { return candidate }
      candidates.removeAll { $0 == candidate }
    }
    return nil
  }
}
