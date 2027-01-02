import Foundation
import FrontstageCore
import SwiftData

/// Verzeichnis „Suchtext → Kennungen“ für die Abfragen je Stunde.
///
/// Verschlüsselte Felder kann die Datenbank nicht filtern, und je Stunde die ganze Tabelle zu laden hat am Mac schon einmal lange Hänger
/// verursacht (2026-12-15). Deshalb wird die Tabelle nach einer Änderung einmal gelesen; danach holt jede Abfrage nur ihre Datensätze.
/// Das Verzeichnis hält Kennungen, keine Objekte: Ein inzwischen von iCloud gelöschter Datensatz fehlt dann einfach.
struct TextIndex {
  fileprivate(set) var count: Int
  fileprivate(set) var ids: [String: [UUID]]
}

/// Ein Datensatz, den die App nach einem Text sucht.
protocol TextIndexed: SealedRecord {
  static func indexText(_ content: Content) -> String
  /// Swift-Hinweis: `#Predicate` braucht den konkreten Typ, deshalb liefert jede Art ihre Abfrage selbst.
  static func descriptor(ids: [UUID]) -> FetchDescriptor<Self>
}

extension MaterialLinkRecord: TextIndexed {
  static func indexText(_ content: MaterialLinkPayload) -> String { content.lessonKeyText }
  static func descriptor(ids: [UUID]) -> FetchDescriptor<MaterialLinkRecord> {
    FetchDescriptor(predicate: #Predicate { ids.contains($0.id) })
  }
}

extension WebLinkRecord: TextIndexed {
  static func indexText(_ content: WebLinkPayload) -> String { content.lessonKeyText }
  static func descriptor(ids: [UUID]) -> FetchDescriptor<WebLinkRecord> {
    FetchDescriptor(predicate: #Predicate { ids.contains($0.id) })
  }
}

extension LessonInfoRecord: TextIndexed {
  static func indexText(_ content: LessonInfoPayload) -> String { content.lessonKeyText }
  static func descriptor(ids: [UUID]) -> FetchDescriptor<LessonInfoRecord> {
    FetchDescriptor(predicate: #Predicate { ids.contains($0.id) })
  }
}

extension BoardPageRecord: TextIndexed {
  static func indexText(_ content: BoardPagePayload) -> String { content.lessonKeyText }
  static func descriptor(ids: [UUID]) -> FetchDescriptor<BoardPageRecord> {
    FetchDescriptor(predicate: #Predicate { ids.contains($0.id) })
  }
}

extension DataStore {
  /// Datensätze mit genau diesem Text, unsortiert.
  func records<Record: TextIndexed>(_ type: Record.Type, matching text: String) throws -> [Record] {
    // Ungespeicherte Änderungen: das Verzeichnis kann sie nicht kennen, also direkt lesen.
    if modelContext.hasChanges {
      return try modelContext.fetchReadable(FetchDescriptor<Record>()).filter { Record.indexText($0.content) == text }
    }
    let index = try textIndex(type)
    guard let ids = index.ids[text] else { return [] }
    return try modelContext.fetchReadable(Record.descriptor(ids: ids)).filter { Record.indexText($0.content) == text }
  }

  private func textIndex<Record: TextIndexed>(_ type: Record.Type) throws -> TextIndex {
    let name = Record.syncModel
    let count = try modelContext.fetchCount(FetchDescriptor<Record>())
    if let known = textIndexes[name], known.count == count { return known }
    var ids: [String: [UUID]] = [:]
    for record in try modelContext.fetchReadable(FetchDescriptor<Record>()) {
      ids[Record.indexText(record.content), default: []].append(record.recordID)
    }
    let index = TextIndex(count: count, ids: ids)
    textIndexes[name] = index
    return index
  }
}
