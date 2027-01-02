import Foundation
import FrontstageCore
import SwiftData

/// Stundenangaben und Tafelseiten je Unterrichtsstunde (FR-11.1, FR-12.1, FR-12.2).
/// Zeichnen, Kamera und Vorlage baut Teilplan 07; hier liegt nur die Ablage.
///
/// Gesucht wird je Stunde über das Verzeichnis (`records(_:matching:)`), sortiert im Speicher.
extension DataStore {
  // MARK: - Stundenangaben (FR-11.1)

  /// Ohne Datensatz: leere Angaben.
  func lessonInfo(for key: LessonKey) throws -> LessonInfo {
    try infoRecords(for: key).first?.makeInfo() ?? LessonInfo()
  }

  /// Thema je Stunde wie auf der Stundenbühne: das eingetragene, sonst das geplante aus dem Jahresplan. Für viele
  /// Stunden auf einmal (Suche im Schnellzugriff, FR-23.3); liest Angaben und Pläne je nur einmal.
  func lessonTopics(for lessons: [Lesson]) throws -> [LessonKey: String] {
    guard !lessons.isEmpty else { return [:] }
    let records = try modelContext.fetchReadable(FetchDescriptor<LessonInfoRecord>())
    let byKey = Dictionary(grouping: records) { $0.content.lessonKeyText }
    var topics = try plannedTopics(for: lessons)
    for lesson in lessons {
      guard let own = byKey[lesson.key.storageText] else { continue }
      if let topic = own.min(by: { Self.isOlder($0, $1) })?.makeInfo().topic { topics[lesson.key] = topic }
    }
    return topics
  }

  /// Normalisiert und schreibt. Zwei Geräte können je einen Datensatz angelegt haben: Der älteste
  /// wird beschrieben (das Zusammenführen räumt die übrigen auf), sonst entsteht ein neuer.
  func setLessonInfo(_ info: LessonInfo, for key: LessonKey) throws {
    try writeLessonInfo(info, for: key)
    try saveAndBump()
  }

  /// Wie `setLessonInfo`, ohne zu speichern (Teil eines größeren Schritts, FR-8.1).
  func writeLessonInfo(_ info: LessonInfo, for key: LessonKey) throws {
    let record: LessonInfoRecord
    if let existing = try infoRecords(for: key).first {
      record = existing
    } else {
      record = LessonInfoRecord()
      modelContext.insert(record)
      record.content.lessonKeyText = key.storageText
    }
    record.apply(info, now: .now)
  }

  // MARK: - Tafelseiten (FR-12.1, FR-12.2)

  /// Sortiert nach (position, createdAt, id).
  func boardPages(for key: LessonKey) throws -> [BoardPageRecord] {
    try records(BoardPageRecord.self, matching: key.storageText)
      .sorted {
        let (lhs, rhs) = ($0.content.position, $1.content.position)
        if lhs != rhs { return lhs < rhs }
        if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
        return $0.id.uuidString < $1.id.uuidString
      }
  }

  /// Hängt die Seite ans Ende an (`position` = größte vorhandene + 1).
  @discardableResult
  func addBoardPage(
    for key: LessonKey, background: BoardBackground, backgroundImageData: Data? = nil
  ) throws -> BoardPageRecord {
    let last = try boardPages(for: key).map(\.content.position).max() ?? -1
    let page = BoardPageRecord()
    modelContext.insert(page)
    var content = page.content
    content.lessonKeyText = key.storageText
    content.position = last + 1
    content.backgroundRaw = background.rawValue
    page.content = content
    page.backgroundImage = backgroundImageData
    try saveAndBump()
    return page
  }

  func setBoardPageBackground(
    _ page: BoardPageRecord, background: BoardBackground, imageData: Data?
  ) throws {
    page.background = background
    page.backgroundImage = imageData
    page.updatedAt = .now
    try saveAndBump()
  }

  func saveBoardPageDrawing(_ page: BoardPageRecord, drawingData: Data) throws {
    page.drawing = drawingData
    page.updatedAt = .now
    try saveAndBump()
  }

  /// Die übrigen Positionen bleiben; die Sortierung trägt Lücken.
  func deleteBoardPage(_ page: BoardPageRecord) throws {
    modelContext.delete(page)
    try saveAndBump()
  }

  /// Entfernt alle Tafelseiten der Stunde.
  func deleteBoardDrawing(for key: LessonKey) throws {
    let pages = try boardPages(for: key)
    guard !pages.isEmpty else { return }
    for page in pages { modelContext.delete(page) }
    try saveAndBump()
  }

  /// Stunden mit mindestens einer Tafelseite (für „letztes Tafelbild“, FR-12.3). Texte, die sich
  /// nicht als Schlüssel lesen lassen, werden übergangen.
  func lessonKeysWithBoardPages() throws -> Set<LessonKey> {
    Set(
      try modelContext.fetchReadable(FetchDescriptor<BoardPageRecord>()).compactMap {
        LessonKey(storageText: $0.content.lessonKeyText)
      })
  }

  // MARK: - Hilfen

  /// Älteste zuerst (createdAt, dann id).
  private func infoRecords(for key: LessonKey) throws -> [LessonInfoRecord] {
    try records(LessonInfoRecord.self, matching: key.storageText)
      .sorted { Self.isOlder($0, $1) }
  }

  private static func isOlder(_ lhs: LessonInfoRecord, _ rhs: LessonInfoRecord) -> Bool {
    if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
    return lhs.id.uuidString < rhs.id.uuidString
  }
}
